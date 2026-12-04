"""
WeerWi — Service d'envoi Push en arrière-plan (Firebase Cloud Messaging / APNs) & Planificateur serveur.

Fonctionne en 2 modes :
  1. Production FCM (si `FCM_SERVER_KEY` est défini dans les variables d'environnement) :
     envoie de vraies notifications push Android/iOS même lorsque l'application est fermée.
  2. Mode journalisé sécurisé (`dry_run`) en développement local :
     enregistre chaque notification planifiée dans la table SQLite `push_dispatch_log` sans erreur.
"""
import asyncio
import logging
import os
from typing import Callable, Awaitable

import httpx

import db
import notif_i18n

logger = logging.getLogger("weerwi.push")


async def send_fcm_push(
    token: str,
    title: str,
    body: str,
    data: dict | None = None,
) -> tuple[bool, str]:
    """Envoie un message push vers FCM si configuré, sinon retourne mode='dry_run'."""
    server_key = os.environ.get("FCM_SERVER_KEY", "").strip()
    if not server_key or not token:
        return True, "dry_run"
    try:
        async with httpx.AsyncClient() as client:
            r = await client.post(
                "https://fcm.googleapis.com/fcm/send",
                headers={
                    "Authorization": f"key={server_key}",
                    "Content-Type": "application/json",
                },
                json={
                    "to": token,
                    "notification": {"title": title, "body": body, "sound": "default"},
                    "data": data or {},
                    "priority": "high",
                },
                timeout=8.0,
            )
            if r.status_code == 200:
                return True, "fcm_sent"
            return False, f"fcm_http_{r.status_code}"
    except Exception as exc:
        logger.warning("FCM push error: %s", exc)
        return False, "fcm_error"


async def dispatch_weather_and_hilal_cycle(
    weather_builder: Callable[..., Awaitable[dict]],
    only_severe: bool = False,
) -> dict:
    """
    Parcourt tous les abonnés actifs enregistrés en SQLite, génère leurs alertes météo
    dans la langue officielle de leur pays et déclenche les push FCM/APNs.
    """
    subs = db.list_active_subscribers()
    sent = 0
    logged = 0
    for s in subs:
        topics = set(s.get("topics") or [])
        if "country_weather_warning" not in topics and "country_weather_daily" not in topics:
            continue
        cc = s.get("country_code") or "SN"
        lat = s.get("lat")
        lon = s.get("lon")
        city = s.get("city") or cc
        if lat is None or lon is None:
            continue
        nlang = notif_i18n.country_notification_lang(cc, s.get("lang"))
        try:
            bundle = await weather_builder(cc, city, float(lat), float(lon), nlang)
        except Exception:
            continue
        for alert in bundle.get("alerts", []):
            cat = alert.get("category", "country_weather_daily")
            if cat not in topics:
                continue
            if only_severe and alert.get("level") != "bad":
                continue
            ok, mode = await send_fcm_push(
                token=s.get("fcm_token", ""),
                title=alert.get("title", "WeerWi"),
                body=alert.get("body", ""),
                data={"category": cat, "country_code": cc, "lang": nlang},
            )
            db.log_push_dispatch(
                subscriber_id=s["subscriber_id"],
                category=cat,
                country_code=cc,
                lang=nlang,
                title=alert.get("title", ""),
                body=alert.get("body", ""),
                mode=mode,
            )
            logged += 1
            if ok and mode == "fcm_sent":
                sent += 1
            break  # 1 notification prioritaire par abonné par cycle
    return {"subscribers_checked": len(subs), "dispatched": logged, "fcm_sent": sent}


async def background_scheduler_loop(weather_builder: Callable[..., Awaitable[dict]], interval_seconds: int = 3600) -> None:
    """Boucle planifiée non bloquante (vérification horaire des alertes météo sévères mondiales)."""
    await asyncio.sleep(20)
    while True:
        try:
            await dispatch_weather_and_hilal_cycle(weather_builder, only_severe=True)
        except asyncio.CancelledError:
            break
        except Exception as exc:
            logger.debug("Scheduler cycle skipped: %s", exc)
        await asyncio.sleep(interval_seconds)
