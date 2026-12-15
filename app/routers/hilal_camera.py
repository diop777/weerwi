"""
WeerWi — Routeur Caméra Télescope Hilal (Zoom 30×, Anti-Triche & Diffusion Nationale par Pays).

Endpoints :
  - GET  /hilal-camera/status        : Fenêtre Ramadan (J-5 .. J+5) + dernière capture validée du pays
  - POST /hilal-camera/capture       : Analyse IA anti-écran + détection croissant + enregistrement + diffusion pays
  - GET  /hilal-camera/country-feed  : Flux des photos Hilal vérifiées pour tous les utilisateurs du pays
  - GET  /hilal-photos/{filename}    : Service sécurisé des photos Hilal filigranées
"""
import asyncio
import base64
import datetime as dt
import os
from typing import Optional

from fastapi import APIRouter, HTTPException, Query
from fastapi.responses import FileResponse
from pydantic import BaseModel

import db
import hilal_vision

router = APIRouter(tags=["hilal-camera"])


class HilalCaptureRequest(BaseModel):
    image_base64: str
    reporter: str = "Observateur WeerWi"
    country_code: str = "SN"
    city: str = "Dakar"
    lat: float = 14.6937
    lon: float = -17.4441
    utc_offset: float = 0.0
    date: Optional[str] = None
    zoom_level: float = 10.0
    pitch_deg: Optional[float] = None
    client_screen_score: float = 0.0
    is_pro: bool = False
    lang: str = "fr"


@router.get("/hilal-camera/status")
async def hilal_camera_status(
    country_code: str = Query("SN"),
    date: Optional[str] = None,
    utc_offset: float = Query(0.0),
):
    d = dt.date.fromisoformat(date[:10]) if date else dt.date.today()
    win = await asyncio.to_thread(hilal_vision.compute_ramadan_camera_window, d, utc_offset)
    photos = await asyncio.to_thread(db.list_hilal_photos, country_code.upper(), 6)
    return {
        "window": win,
        "country_code": country_code.upper(),
        "country_photos_count": len(photos),
        "latest_country_photo": photos[0] if photos else None,
        "photos": photos,
    }


@router.post("/hilal-camera/capture")
async def hilal_camera_capture(req: HilalCaptureRequest):
    """
    Reçoit une capture directe du capteur photo (zéro import galerie), vérifie :
      1. L'accès (fenêtre Ramadan J-5..J+5 ou WeerWi Pro)
      2. L'anti-triche (FFT anti-écran / moiré / bordures / inclinaison ciel)
      3. La présence réelle du croissant lunaire sur la photo + validation NASA DE421
    Si validée, enregistre la photo filigranée et la diffuse automatiquement à TOUS les utilisateurs du pays.
    """
    d = dt.date.fromisoformat(req.date[:10]) if req.date else dt.date.today()
    win = await asyncio.to_thread(hilal_vision.compute_ramadan_camera_window, d, req.utc_offset)
    if not win["in_window"] and not req.is_pro:
        is_en = (req.lang or "fr").lower()[:2] != "fr"
        return {
            "accepted": False,
            "status": "outside_ramadan_window",
            "window": win,
            "message": (
                f"Hilal Telescope Camera opens 5 days before Ramadan ({win['window_label_en']}), or anytime with WeerWi Pro."
                if is_en else
                f"La Caméra Télescope Hilal est active 5 jours avant et 5 jours après Ramadan ({win['window_label_fr']}), ou toute l'année avec WeerWi Pro."
            ),
        }

    raw_b64 = req.image_base64.strip()
    if "," in raw_b64:
        raw_b64 = raw_b64.split(",", 1)[1]
    try:
        img_bytes = base64.b64decode(raw_b64, validate=False)
    except Exception:
        raise HTTPException(status_code=400, detail="Invalid base64 image")
    if len(img_bytes) < 500 or len(img_bytes) > 8 * 1024 * 1024:
        raise HTTPException(status_code=400, detail="Image size out of range")

    res = await asyncio.to_thread(
        hilal_vision.analyze_and_prepare_hilal_capture,
        img_bytes,
        reporter=req.reporter,
        country_code=req.country_code,
        city=req.city,
        lat=req.lat,
        lon=req.lon,
        utc_offset=req.utc_offset,
        date_iso=d.isoformat(),
        zoom_level=req.zoom_level,
        pitch_deg=req.pitch_deg,
        client_screen_score=req.client_screen_score,
        lang=req.lang,
    )

    if res.get("accepted"):
        saved = await asyncio.to_thread(
            db.save_hilal_photo,
            photo_id=res["photo_id"],
            photo_url=res["photo_url"],
            reporter=req.reporter,
            country_code=req.country_code.upper(),
            city=req.city,
            lat=req.lat,
            lon=req.lon,
            date_iso=d.isoformat(),
            zoom_level=req.zoom_level,
            ai_confidence=int(res["confidence"]),
            exceeded_model=bool(res.get("exceeded_theoretical_model")),
            reason=res.get("reason", ""),
        )
        res["record"] = saved
        res["broadcast_country"] = req.country_code.upper()
        # Journalise la diffusion push nationale pour les abonnés du pays
        try:
            subs = db.list_active_subscribers()
            country_subs = [s for s in subs if (s.get("country_code") or "").upper() == req.country_code.upper()]
            res["notified_country_subscribers"] = len(country_subs)
            db.log_notification_dispatch(
                subscriber_id=f"BROADCAST_{req.country_code.upper()}",
                country_code=req.country_code.upper(),
                category="hilal_photo_broadcast",
                title=f"📸 Croissant photographié à {req.city} ({req.country_code.upper()}) !",
                body=res.get("reason", ""),
                status="broadcast_saved",
                provider="weerwi_national_feed",
            )
        except Exception:
            res["notified_country_subscribers"] = 0

    res["window"] = win
    return res


@router.get("/hilal-camera/country-feed")
async def hilal_camera_country_feed(
    country_code: str = Query("SN"),
    limit: int = Query(10, ge=1, le=30),
):
    photos = await asyncio.to_thread(db.list_hilal_photos, country_code.upper(), limit)
    return {
        "country_code": country_code.upper(),
        "count": len(photos),
        "photos": photos,
    }


@router.get("/hilal-photos/{filename}")
async def serve_hilal_photo(filename: str):
    clean = os.path.basename(filename)
    if not clean.endswith(".jpg") or "/" in filename or "\\" in filename:
        raise HTTPException(status_code=400, detail="Invalid filename")
    path = os.path.join(hilal_vision.PHOTOS_DIR, clean)
    if not os.path.isfile(path):
        raise HTTPException(status_code=404, detail="Photo not found")
    return FileResponse(path, media_type="image/jpeg")
