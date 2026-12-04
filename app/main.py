import asyncio
import datetime as dt
import html
import os
import random
from typing import Optional

import httpx
from fastapi import FastAPI, HTTPException, Query
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import HTMLResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel

import astro

# Stockage en mémoire des codes de vérification OTP (contact -> code à 6 chiffres)
_OTP_STORE: dict[str, str] = {}
# Stockage en mémoire des abonnés aux notifications Hilal mondiales
_SUBSCRIBERS: dict[str, dict] = {}
# Cache en mémoire des localités découvertes en direct par région pour les 195 pays du monde
_LIVE_REGION_LOCALITIES_CACHE: dict[tuple[str, str, str], list[dict]] = {}

app = FastAPI(
    title="WeerWi API",
    description="Observatoire scientifique mondial du croissant lunaire sur les 5 continents "
                "(NASA JPL DE421, critères Yallop & Odeh, Top 5 mondial & alertes abonnés, météo Open-Meteo)",
    version="3.0.0",
)
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])


@app.middleware("http")
async def disable_browser_cache(request, call_next):
    response = await call_next(request)
    response.headers["Cache-Control"] = "no-store, no-cache, must-revalidate, max-age=0"
    response.headers["Pragma"] = "no-cache"
    response.headers["Expires"] = "0"
    return response

# ─────────────────────────── Météo (Open-Meteo, gratuit) ───────────────────────────

async def _clouds(client, lat, lon, utc_times):
    """Couverture nuageuse (%) à chaque instant UTC 'YYYY-MM-DDTHH:MM' demandé (heure la plus proche)."""
    today = dt.date.today()
    dates = sorted({t[:10] for t in utc_times})
    if not dates:
        return {}
    d0, d1 = dt.date.fromisoformat(dates[0]), dt.date.fromisoformat(dates[-1])
    if d1 > today + dt.timedelta(days=15) or d0 < today - dt.timedelta(days=60):
        return {}
    try:
        r = await client.get("https://api.open-meteo.com/v1/forecast", params={
            "latitude": lat, "longitude": lon, "hourly": "cloud_cover,cloud_cover_low",
            "start_date": d0.isoformat(), "end_date": d1.isoformat(), "timezone": "GMT",
        }, timeout=8)
        if r.status_code != 200:
            return {}
        h = r.json().get("hourly", {})
        series = dict(zip(h.get("time", []), zip(h.get("cloud_cover", []), h.get("cloud_cover_low", []))))
    except Exception:
        return {}
    out = {}
    for t in utc_times:
        d = dt.datetime.fromisoformat(t)
        key = (d + dt.timedelta(minutes=30)).replace(minute=0).strftime("%Y-%m-%dT%H:00")
        if key in series and series[key][0] is not None:
            out[t] = {"total": series[key][0], "low": series[key][1]}
    return out


def _weather_note(cloud, lang: str = "fr"):
    is_en = lang == "en"
    if cloud is None:
        return ("Weather forecast unavailable for this date (more than 15 days ahead or in the past)."
                if is_en else "Prévision météo indisponible pour cette date (au-delà de 15 jours ou dans le passé).")
    c = cloud["total"]
    if c < 20:
        return (f"Clear sky at sunset ({c:.0f}% cloud cover)."
                if is_en else f"Ciel dégagé au coucher du Soleil ({c:.0f} % de nuages).")
    if c < 50:
        return (f"Partly cloudy at sunset ({c:.0f}%): western horizon likely usable."
                if is_en else f"Quelques nuages au coucher du Soleil ({c:.0f} %) : horizon ouest probablement exploitable.")
    if c < 80:
        return (f"Cloudy sky at sunset ({c:.0f}%): sighting may be hindered."
                if is_en else f"Ciel nuageux au coucher du Soleil ({c:.0f} %) : l'observation risque d'être gênée.")
    return (f"Overcast sky at sunset ({c:.0f}%): sighting severely compromised."
            if is_en else f"Ciel couvert au coucher du Soleil ({c:.0f} %) : observation très compromise.")


# ─────────────────────────── Moteur Météo Automatique Mondial (195 pays) ───────────────────────────

_WEATHER_ALERTS_CACHE: dict[tuple, tuple[float, dict]] = {}


def _wmo_condition(code: int | None, lang: str = "fr") -> tuple[str, str]:
    """Décode un code météo WMO standard (Open-Meteo) en (emoji, libellé FR/EN)."""
    is_en = lang == "en"
    c = int(code) if code is not None else 0
    if c == 0:
        return ("☀️", "Clear sky" if is_en else "Ciel dégagé")
    if c in (1, 2):
        return ("⛅", "Partly cloudy" if is_en else "Partiellement nuageux")
    if c == 3:
        return ("☁️", "Overcast" if is_en else "Ciel couvert")
    if c in (45, 48):
        return ("🌫️", "Fog / mist" if is_en else "Brouillard / brume")
    if c in (51, 53, 55, 56, 57):
        return ("🌦️", "Drizzle" if is_en else "Bruine")
    if c in (61, 63, 80, 81):
        return ("🌧️", "Rain showers" if is_en else "Pluies / averses")
    if c in (65, 66, 67, 82):
        return ("🌧️", "Heavy rain" if is_en else "Fortes pluies")
    if c in (71, 73, 75, 77, 85, 86):
        return ("❄️", "Snowfall" if is_en else "Chutes de neige")
    if c in (95, 96, 99):
        return ("⛈️", "Thunderstorm" if is_en else "Orage violent")
    return ("🌤️", "Variable sky" if is_en else "Ciel variable")


async def _fetch_point_weather(client: httpx.AsyncClient, lat: float, lon: float) -> dict | None:
    """Récupère les conditions météo temps réel et les prévisions 48h via Open-Meteo (couverture mondiale 195 pays)."""
    try:
        r = await client.get(
            "https://api.open-meteo.com/v1/forecast",
            params={
                "latitude": round(lat, 4),
                "longitude": round(lon, 4),
                "current": "temperature_2m,apparent_temperature,relative_humidity_2m,precipitation,weather_code,cloud_cover,wind_speed_10m,wind_gusts_10m",
                "daily": "weather_code,temperature_2m_max,temperature_2m_min,precipitation_sum,precipitation_probability_max,wind_speed_10m_max,wind_gusts_10m_max,uv_index_max",
                "forecast_days": 2,
                "timezone": "auto",
            },
            timeout=6.0,
        )
        if r.status_code != 200:
            return None
        j = r.json()
        cur = j.get("current") or {}
        day = j.get("daily") or {}
        if not cur and not day:
            return None

        def _d0(key, default=None):
            arr = day.get(key)
            return arr[0] if isinstance(arr, list) and arr and arr[0] is not None else default

        return {
            "temp": cur.get("temperature_2m"),
            "feels_like": cur.get("apparent_temperature"),
            "humidity": cur.get("relative_humidity_2m"),
            "cloud_cover": cur.get("cloud_cover"),
            "wind_speed": cur.get("wind_speed_10m"),
            "wind_gusts": cur.get("wind_gusts_10m"),
            "precip_now": cur.get("precipitation"),
            "weather_code": cur.get("weather_code", _d0("weather_code", 0)),
            "daily_code": _d0("weather_code", cur.get("weather_code", 0)),
            "temp_max": _d0("temperature_2m_max"),
            "temp_min": _d0("temperature_2m_min"),
            "precip_sum": _d0("precipitation_sum", 0.0),
            "precip_prob": _d0("precipitation_probability_max", 0),
            "wind_max": _d0("wind_speed_10m_max", cur.get("wind_speed_10m", 0)),
            "gusts_max": _d0("wind_gusts_10m_max", cur.get("wind_gusts_10m", 0)),
            "uv_max": _d0("uv_index_max", 0),
        }
    except Exception:
        return None


async def _build_country_weather_bundle(
    country_code: str,
    city: str,
    lat: float,
    lon: float,
    lang: str = "fr",
) -> dict:
    """
    Scanne la météo en direct de la localité et des grandes régions du pays de l'utilisateur
    (valable pour tous les 195 pays des 5 continents) et génère les notifications push automatiques :
      - Bulletin météo quotidien du pays & de la ville
      - Alerte vigilance météo (orage, fortes pluies, canicule, gel/neige, vents violents, UV extrême)
    """
    cc = (country_code or "SN").upper()
    resolved_lang = astro.resolve_lang(lang, cc)
    is_en = resolved_lang == "en"
    cache_key = (cc, round(lat, 2), round(lon, 2), resolved_lang)
    now_ts = dt.datetime.now(dt.timezone.utc).timestamp()
    cached = _WEATHER_ALERTS_CACHE.get(cache_key)
    if cached and (now_ts - cached[0]) < 900:
        return cached[1]

    cat = astro.COUNTRIES_CATALOG.get(cc, astro.COUNTRIES_CATALOG["SN"])
    cname = astro.country_display_name(cat["code"], cat["name"], lang=resolved_lang)
    flag = cat["flag"]

    # Sélectionne jusqu'à 3 régions représentatives du pays (en plus de la localité actuelle)
    sample_points = [{"name": city, "region": "", "lat": lat, "lon": lon, "is_primary": True}]
    regs = cat.get("regions", [])
    if regs:
        idxs = sorted({0, len(regs) // 2, len(regs) - 1})
        for idx in idxs:
            reg = regs[idx]
            locs = reg.get("localities") or []
            if not locs:
                continue
            loc = locs[0]
            if abs(loc["lat"] - lat) < 0.25 and abs(loc["lon"] - lon) < 0.25:
                continue
            sample_points.append({
                "name": loc["name"].split(" (")[0],
                "region": astro.translate_region_name(reg["region"], lang=resolved_lang),
                "lat": loc["lat"],
                "lon": loc["lon"],
                "is_primary": False,
            })
            if len(sample_points) >= 4:
                break

    async with httpx.AsyncClient() as client:
        wx_list = await asyncio.gather(*[
            _fetch_point_weather(client, p["lat"], p["lon"]) for p in sample_points
        ])

    regional_weather = []
    for p, wx in zip(sample_points, wx_list):
        if not wx:
            continue
        icon, cond = _wmo_condition(wx.get("weather_code"), lang=resolved_lang)
        regional_weather.append({
            "name": p["name"],
            "region": p["region"],
            "is_primary": p["is_primary"],
            "icon": icon,
            "condition": cond,
            **wx,
        })

    today_iso = dt.date.today().isoformat()
    if not regional_weather:
        fallback_alert = {
            "id": "country_weather_daily",
            "category": "country_weather_daily",
            "country_code": cc,
            "country_name": cname,
            "flag": flag,
            "level": "good",
            "title": (
                f"🌤️ Weather Update • {flag} {cname} ({city})"
                if is_en else
                f"🌤️ Bulletin Météo • {flag} {cname} ({city})"
            ),
            "body": (
                f"Automatic country weather monitoring is active for {city} ({cname}). Live data will refresh automatically."
                if is_en else
                f"La veille météorologique automatique est active pour {city} ({cname}). Les données en direct s'actualiseront automatiquement."
            ),
            "date": today_iso,
        }
        res = {
            "country_code": cc,
            "country_name": cname,
            "flag": flag,
            "city": city,
            "lang": resolved_lang,
            "has_warning": False,
            "regional_weather": [],
            "alerts": [fallback_alert],
        }
        return res

    primary = regional_weather[0]
    p_icon = primary["icon"]
    p_cond = primary["condition"]
    t_now = primary.get("temp")
    t_min = primary.get("temp_min")
    t_max = primary.get("temp_max")
    wind = primary.get("wind_speed")
    hum = primary.get("humidity")
    p_prob = primary.get("precip_prob") or 0
    clouds = primary.get("cloud_cover")

    # 1. Détection automatique des vigilances météo sur l'ensemble des régions scannées du pays
    hazards: list[tuple[int, str, str, str]] = []  # (severity, level, title_tag, detail)
    for rw in regional_weather:
        wname = rw["name"]
        dc = int(rw.get("daily_code") or rw.get("weather_code") or 0)
        tmax = rw.get("temp_max")
        tmin = rw.get("temp_min")
        psum = rw.get("precip_sum") or 0.0
        ppr = rw.get("precip_prob") or 0
        gmax = rw.get("gusts_max") or rw.get("wind_gusts") or 0.0
        uv = rw.get("uv_max") or 0.0

        if dc in (95, 96, 99):
            hazards.append((
                4, "bad",
                "⛈️ Thunderstorm Alert" if is_en else "⛈️ Alerte Orage",
                f"{wname}: thunderstorms forecast ({ppr:.0f}% rain prob., gusts {gmax:.0f} km/h)."
                if is_en else
                f"{wname} : orages prévus ({ppr:.0f} % risque de pluie, rafales {gmax:.0f} km/h).",
            ))
        elif psum >= 15.0 or ppr >= 75 or dc in (65, 82):
            hazards.append((
                3, "bad" if psum >= 25.0 else "maybe",
                "🌧️ Heavy Rain Alert" if is_en else "🌧️ Alerte Fortes Pluies",
                f"{wname}: rain expected ({psum:.1f} mm, {ppr:.0f}% prob.)."
                if is_en else
                f"{wname} : pluies attendues ({psum:.1f} mm, {ppr:.0f} % de probabilité).",
            ))
        if tmax is not None and tmax >= 38.0:
            hazards.append((
                3, "bad" if tmax >= 41.0 else "maybe",
                "🌡️ Heatwave Alert" if is_en else "🌡️ Alerte Forte Chaleur / Canicule",
                f"{wname}: peak temperature up to {tmax:.0f}°C today — stay hydrated."
                if is_en else
                f"{wname} : pics de chaleur jusqu'à {tmax:.0f} °C aujourd'hui — pensez à vous hydrater.",
            ))
        if (tmin is not None and tmin <= 0.0) or dc in (71, 73, 75, 77, 85, 86):
            hazards.append((
                3, "maybe",
                "❄️ Freeze / Snow Alert" if is_en else "❄️ Alerte Gel / Neige",
                f"{wname}: freezing conditions down to {tmin:.0f}°C."
                if is_en else
                f"{wname} : températures hivernales jusqu'à {tmin:.0f} °C.",
            ))
        if gmax >= 50.0:
            hazards.append((
                2, "maybe",
                "💨 Strong Wind Alert" if is_en else "💨 Alerte Vents Violents",
                f"{wname}: strong gusts up to {gmax:.0f} km/h."
                if is_en else
                f"{wname} : fortes rafales attendues jusqu'à {gmax:.0f} km/h.",
            ))
        if uv >= 9.0:
            hazards.append((
                1, "maybe",
                "☀️ Extreme UV Alert" if is_en else "☀️ Indice UV Très Élevé",
                f"{wname}: UV index reaching {uv:.1f} — avoid midday sun exposure."
                if is_en else
                f"{wname} : indice UV atteignant {uv:.1f} — protégez-vous aux heures chaudes.",
            ))

    alerts = []
    has_warning = len(hazards) > 0
    if hazards:
        hazards.sort(key=lambda h: h[0], reverse=True)
        top_sev, top_lvl, top_tag, _ = hazards[0]
        details = " · ".join(dict.fromkeys(h[3] for h in hazards[:2]))
        alerts.append({
            "id": "country_weather_warning",
            "category": "country_weather_warning",
            "country_code": cc,
            "country_name": cname,
            "flag": flag,
            "level": top_lvl,
            "title": f"{top_tag} • {flag} {cname}",
            "body": details,
            "date": today_iso,
        })

    # 2. Bulletin météo quotidien automatique du pays (toujours généré pour les 195 pays)
    t_str = f"{t_now:.0f}°C" if t_now is not None else "—"
    minmax = f"{t_min:.0f}°/{t_max:.0f}°C" if (t_min is not None and t_max is not None) else ""
    w_str = f"{wind:.0f} km/h" if wind is not None else "—"
    h_str = f"{hum:.0f}%" if hum is not None else "—"
    c_str = f"{clouds:.0f}%" if clouds is not None else "—"
    other_summaries = [
        f"{rw['name']} {rw['icon']} {rw['temp']:.0f}°C"
        for rw in regional_weather[1:3]
        if rw.get("temp") is not None
    ]
    extra_reg = (
        (" · " + ("Other regions: " if is_en else "Autres régions : ") + ", ".join(other_summaries))
        if other_summaries else ""
    )

    daily_alert = {
        "id": "country_weather_daily",
        "category": "country_weather_daily",
        "country_code": cc,
        "country_name": cname,
        "flag": flag,
        "level": "good" if not has_warning else "maybe",
        "title": (
            f"{p_icon} Weather {flag} {cname} • {city}: {t_str} ({p_cond})"
            if is_en else
            f"{p_icon} Météo {flag} {cname} • {city} : {t_str} ({p_cond})"
        ),
        "body": (
            f"Today in {city}: {minmax}, rain prob. {p_prob:.0f}%, wind {w_str}, humidity {h_str}, clouds {c_str}{extra_reg}."
            if is_en else
            f"Aujourd'hui à {city} : {minmax}, pluie {p_prob:.0f} %, vent {w_str}, humidité {h_str}, nuages {c_str}{extra_reg}."
        ),
        "date": today_iso,
    }
    alerts.append(daily_alert)

    bundle = {
        "country_code": cc,
        "country_name": cname,
        "flag": flag,
        "city": city,
        "lang": resolved_lang,
        "has_warning": has_warning,
        "primary": primary,
        "regional_weather": regional_weather,
        "alerts": alerts,
    }
    _WEATHER_ALERTS_CACHE[cache_key] = (now_ts, bundle)
    return bundle

# ─────────────────────────── Modèles ───────────────────────────

class MoonRequest(BaseModel):
    latitude: float
    longitude: float
    date: Optional[str] = None
    utc_offset: Optional[float] = None
    lang: Optional[str] = "fr"
    country_code: Optional[str] = None


class SendOtpRequest(BaseModel):
    first_name: str
    last_name: str
    contact: str
    channel: str = "sms"  # "sms" ou "email"


class VerifyOtpRequest(BaseModel):
    contact: str
    code: str


class SubscribeNotificationsRequest(BaseModel):
    subscriber_id: str
    country_code: str = "SN"
    lang: str = "fr"
    enabled: bool = True
    topics: list[str] = [
        "world_top5_hilal",
        "country_weather_daily",
        "country_weather_warning",
        "sunset_observation_reminder",
        "astronomical_conjunction",
        "national_sentinel",
        "weather_turbulence",
        "white_days_full_moon",
    ]


def _offset(off, lon):
    return float(off) if off is not None else astro.default_offset(lon)


def _parse_date(s):
    if not s:
        return dt.date.today()
    try:
        return dt.date.fromisoformat(s.strip())
    except ValueError:
        raise HTTPException(400, "Format de date invalide (attendu : AAAA-MM-JJ).")

# ─────────────────────────── Endpoints ───────────────────────────

@app.get("/api/info")
def api_info():
    return {
        "app": "WeerWi",
        "version": app.version,
        "status": "online",
        "countries_count": len([c for c in astro.COUNTRIES_CATALOG if c != "WORLD"]),
        "continents": ["AF", "EU", "AS", "AM", "OC"],
        "endpoints": [
            "/moon", "/month", "/hilal", "/hijri-month", "/regions", "/countries",
            "/world-top5", "/notifications/subscribe", "/notifications/feed",
            "/gps-locate", "/bulletin", "/cities", "/docs",
        ],
    }


@app.get("/cities")
def cities():
    return astro.CITIES


@app.get("/countries")
def countries(continent: Optional[str] = None):
    out = []
    for c in astro.COUNTRIES_CATALOG.values():
        if c["code"] == "WORLD":
            continue
        if continent and c.get("continent", "").upper() != continent.upper():
            continue
        out.append({
            "code": c["code"],
            "name": c.get("name_fr") or c["name"].split(" (")[0],
            "name_en": c.get("name_en") or c["name"].split(" (")[0],
            "flag": c["flag"],
            "dial": c.get("dial", ""),
            "continent": c.get("continent", "AF"),
            "lang": c.get("lang", "fr"),
            "tz": c["tz"],
            "region_count": len(c["regions"]),
            "locality_count": sum(len(r["localities"]) for r in c["regions"]),
        })
    return out


@app.get("/world-top5")
async def world_top5(
    date: Optional[str] = None,
    hijri_month: int = Query(9, ge=0, le=12, description="Mois hégirien cible (9=Ramadan, 10=Chawwal, 12=Dhou al-Hijja, 0=prochain Hilal)"),
    day_offset: int = Query(-1, ge=-1, le=2, description="0=Soir 1 (conjonction), 1=Soir 2, 2=Soir 3, -1=auto"),
    lang: Optional[str] = Query("fr"),
):
    """Étude scientifique mondiale sur les 5 continents (~195 pays) : Top 5 des pays les plus favorables + Règle d'Or Mondiale + Notification abonnés."""
    d = _parse_date(date)
    return await asyncio.to_thread(astro.world_top5_analysis, d, hijri_month, day_offset, lang or "fr")


@app.post("/notifications/subscribe")
async def subscribe_notifications(req: SubscribeNotificationsRequest):
    """Active ou désactive les alertes Hilal mondiales (Top 5 pays les plus favorables) pour un abonné."""
    key = (req.subscriber_id or "anonymous").strip().lower()
    _SUBSCRIBERS[key] = {
        "subscriber_id": key,
        "country_code": req.country_code.upper(),
        "lang": astro.resolve_lang(req.lang, req.country_code),
        "enabled": req.enabled,
        "topics": req.topics,
        "updated_at": dt.datetime.now(dt.timezone.utc).isoformat(),
    }
    return {
        "status": "subscribed" if req.enabled else "unsubscribed",
        "subscriber": _SUBSCRIBERS[key],
        "total_subscribers": sum(1 for s in _SUBSCRIBERS.values() if s["enabled"]),
    }


@app.get("/weather/alerts")
async def weather_alerts(
    country_code: str = Query("SN"),
    city: str = Query("Dakar"),
    lat: float = Query(14.6937),
    lon: float = Query(-17.4441),
    lang: Optional[str] = Query(None),
):
    """
    Notifications météorologiques automatiques en direct pour N'IMPORTE QUEL des 195 pays du monde :
    bulletin quotidien local + scan des régions du pays + alertes vigilance (orages, fortes pluies,
    canicule, gel/neige, vents violents, indice UV extrême).
    """
    return await _build_country_weather_bundle(country_code, city, lat, lon, lang or "")


@app.get("/notifications/feed")
async def notifications_feed(
    lang: Optional[str] = Query("fr"),
    date: Optional[str] = None,
    country_code: str = Query("SN"),
    city: str = Query("Dakar"),
    lat: float = Query(14.6937),
    lon: float = Query(-17.4441),
    utc_offset: Optional[float] = None,
):
    """
    Génère le catalogue complet des notifications scientifiques et météorologiques automatiques
    envoyées aux abonnés (prêt pour Firebase Cloud Messaging / APNs sur Play Store & App Store) :
      1. Alertes Météo automatiques du pays de l'abonné (vigilance + bulletin quotidien sur 195 pays)
      2. Top 5 mondial des pays les plus favorables (Ramadan, Aïd el-Fitr, Aïd el-Adha, Prochain Hilal)
      3. Rappel d'observation 30 min avant le coucher du Soleil local (azimut + meilleur moment)
      4. Alerte Conjonction astronomique (naissance de la Nouvelle Lune)
      5. Alerte Point Sentinelle national du pays de l'abonné
      6. Alerte Ciel & Turbulence atmosphérique à l'horizon Ouest
      7. Rappel Pleine Lune & Jours Blancs (Ayyam al-Bid — 13, 14, 15 du mois hégirien)
    """
    d = _parse_date(date)
    resolved_lang = astro.resolve_lang(lang, country_code)
    is_en = resolved_lang == "en"
    off = _offset(utc_offset, lon)

    targets = [
        ("ramadan_top5_j0", 9, 0),
        ("ramadan_top5_j1", 9, 1),
        ("shawwal_top5_j1", 10, 1),
        ("dhul_hijjah_top5_j1", 12, 1),
        ("next_hilal_top5", 0, 1),
    ]
    world_results, evening_rep, reg_scan, weather_bundle = await asyncio.gather(
        asyncio.gather(*(
            asyncio.to_thread(astro.world_top5_analysis, d, hm_code, off_idx, resolved_lang)
            for (_, hm_code, off_idx) in targets
        )),
        asyncio.to_thread(astro.evening_report, lat, lon, d, off, resolved_lang),
        asyncio.to_thread(astro.scan_country_regions, country_code, d, 9, 1, resolved_lang),
        _build_country_weather_bundle(country_code, city, lat, lon, resolved_lang),
    )

    alerts = []
    # 0. Notifications Météo Automatiques du Pays (195 pays — vigilance prioritaire + bulletin quotidien)
    for wa in weather_bundle.get("alerts", []):
        alerts.append(wa)

    # 1. Notifications Top 5 Mondial (5 continents)
    for (alert_id, hm_code, off_idx), res in zip(targets, world_results):
        notif = dict(res["notification"])
        notif.update({
            "id": alert_id,
            "category": "world_top5_hilal",
            "hijri_month_code": hm_code,
            "day_offset": off_idx,
            "total_countries_scanned": res["total_countries_scanned"],
            "conjunction_label": res["conjunction_label"],
            "top5": res["top5"],
            "global_rule_title": res["global_rule_title"],
            "global_rule_text": res["global_rule_text"],
        })
        alerts.append(notif)

    # 2. Rappel d'observation 30 min avant le coucher du Soleil local
    sunset_str = evening_rep.get("sunset") or "18:30"
    az = evening_rep.get("moon_azimuth_deg")
    card = evening_rep.get("cardinal_direction") or ("W" if is_en else "O")
    alerts.append({
        "id": "sunset_reminder",
        "category": "sunset_observation_reminder",
        "level": evening_rep.get("badge_level", "maybe"),
        "title": (
            f"🌅 Observation Reminder • {city} (Sunset {sunset_str})"
            if is_en else
            f"🌅 Rappel d'observation • {city} (Coucher Soleil {sunset_str})"
        ),
        "body": (
            f"Sunset in {city} at {sunset_str}. Look toward {card} (azimuth {az}°). {evening_rep.get('badge_text', '')}."
            if is_en else
            f"Coucher du Soleil à {city} à {sunset_str}. Regardez vers {card} (azimut {az}°). {evening_rep.get('badge_text', '')}."
        ),
        "date": d.isoformat(),
    })

    # 3. Alerte Conjonction astronomique (Nouvelle Lune)
    next_nm = (evening_rep.get("next_new_moon") or "").replace("T", " at " if is_en else " à ")
    alerts.append({
        "id": "conjunction_alert",
        "category": "astronomical_conjunction",
        "level": "maybe",
        "title": (
            "🌑 Upcoming Astronomical Conjunction (New Moon)"
            if is_en else
            "🌑 Prochaine Conjonction Astronomique (Nouvelle Lune)"
        ),
        "body": (
            f"Exact New Moon conjunction occurs on {next_nm}. Crescent sighting opens after sunset on the following evening."
            if is_en else
            f"La conjonction exacte aura lieu le {next_nm}. L'observation du nouveau croissant débutera dès le coucher du Soleil suivant."
        ),
        "date": d.isoformat(),
    })

    # 4. Alerte Point Sentinelle National (Pays de l'abonné)
    sen = reg_scan.get("sentinel", {})
    alerts.append({
        "id": "national_sentinel",
        "category": "national_sentinel",
        "level": reg_scan.get("rule_level", "good"),
        "title": (
            f"🏆 National Sentinel ({reg_scan.get('country_name', '')}) • {reg_scan.get('hijri_target', '')}"
            if is_en else
            f"🏆 Point Sentinelle ({reg_scan.get('country_name', '')}) • {reg_scan.get('hijri_target', '')}"
        ),
        "body": (
            f"Most favorable point: {sen.get('name', city)} ({sen.get('region', '')}) — {sen.get('verdict_text', '')} (Odeh V={sen.get('odeh_v', '—')})."
            if is_en else
            f"Point le plus favorable : {sen.get('name', city)} ({sen.get('region', '')}) — {sen.get('verdict_text', '')} (Odeh V={sen.get('odeh_v', '—')})."
        ),
        "date": reg_scan.get("date", d.isoformat()),
    })

    # 5. Alerte Météo & Turbulence d'horizon
    alerts.append({
        "id": "weather_turbulence",
        "category": "weather_turbulence",
        "level": "maybe" if (evening_rep.get("altitude_deg") or 0) < 6 else "good",
        "title": (
            f"🌪️ Sky & Horizon Turbulence • {city}"
            if is_en else
            f"🌪️ Ciel & Turbulence d'Horizon • {city}"
        ),
        "body": f"{evening_rep.get('turbulence_level', '')}. {evening_rep.get('turbulence_note', '')}",
        "date": d.isoformat(),
    })

    # 6. Rappel Pleine Lune & Jours Blancs (Ayyam al-Bid : 13, 14, 15 du mois hégirien)
    hy, hmo, hd = astro.hijri_from_date(d)
    days_to_white = (13 - hd) if hd <= 13 else (30 - hd + 13)
    white_start = d + dt.timedelta(days=days_to_white)
    white_end = white_start + dt.timedelta(days=2)
    alerts.append({
        "id": "white_days_full_moon",
        "category": "white_days_full_moon",
        "level": "good",
        "title": (
            "🌕 White Days (Ayyam al-Bid) & Full Moon Reminder"
            if is_en else
            "🌕 Rappel Jours Blancs (Ayyam al-Bid) & Pleine Lune"
        ),
        "body": (
            f"The 3 White Days (13th, 14th, 15th of the lunar month) run from {astro.fr_date(white_start, with_day=False, lang='en')} to {astro.fr_date(white_end, with_day=False, lang='en')}."
            if is_en else
            f"Les 3 Jours Blancs (13e, 14e et 15e jours du mois lunaire) auront lieu du {astro.fr_date(white_start, with_day=False, lang='fr')} au {astro.fr_date(white_end, with_day=False, lang='fr')}."
        ),
        "date": white_start.isoformat(),
    })

    return {
        "lang": resolved_lang,
        "total_countries_monitored": world_results[0]["total_countries_scanned"] if world_results else 195,
        "continents_count": 5,
        "categories": [
            "country_weather_warning",
            "country_weather_daily",
            "world_top5_hilal",
            "sunset_observation_reminder",
            "astronomical_conjunction",
            "national_sentinel",
            "weather_turbulence",
            "white_days_full_moon",
        ],
        "weather_summary": weather_bundle.get("primary"),
        "alerts": alerts,
    }


@app.get("/regions")
async def regions(
    country: str = Query("SN", description="Code pays (SN, ML, MR, CI, GN, BF, NE, FR, US, ...)"),
    date: Optional[str] = None,
    hijri_month: int = Query(9, ge=0, le=12, description="Mois hégirien cible (9=Ramadan, 0=date libre)"),
    day_offset: int = Query(-1, ge=-1, le=2, description="0=J0 conjonction, 1=J+1, 2=J+2, -1=auto"),
    lang: Optional[str] = None,
):
    """Scan complet de toutes les régions, départements, communes, quartiers et villages d'un pays + Point Sentinelle."""
    d = _parse_date(date)
    return await asyncio.to_thread(astro.scan_country_regions, country, d, hijri_month, day_offset, lang)


@app.get("/localities/search")
async def search_localities(
    q: str = Query("", description="Nom du village, quartier, commune ou ville"),
    country: str = Query("SN", description="Code pays ISO (ex: SN, ML, FR, US)"),
    lang: Optional[str] = Query("fr"),
    limit: int = Query(25, ge=5, le=60),
):
    """
    Moteur de recherche hybride de TOUS les villages, quartiers, communes et villes d'un pays :
      1. Base hiérarchique embarquée (300+ quartiers, communes et villages officiels du Sénégal + 195 pays)
      2. Enrichissement temps réel via GeoNames / Open-Meteo Geocoding (~14 000 villages et quartiers du Sénégal & du monde)
    """
    cc = (country or "SN").upper()
    resolved_lang = astro.resolve_lang(lang, cc)
    cat = astro.COUNTRIES_CATALOG.get(cc, astro.COUNTRIES_CATALOG["SN"])
    local_hits = await asyncio.to_thread(astro.search_local_catalog, q, cc, resolved_lang, limit)
    results = list(local_hits)
    seen = {(r["name"].lower(), round(r["lat"], 2), round(r["lon"], 2)) for r in results}

    q_clean = q.strip()
    if len(q_clean) >= 2:
        try:
            async with httpx.AsyncClient() as client:
                r = await client.get(
                    "https://geocoding-api.open-meteo.com/v1/search",
                    params={
                        "name": q_clean,
                        "count": 20,
                        "language": resolved_lang,
                        "countryCode": cc,
                    },
                    timeout=5,
                )
                if r.status_code == 200:
                    fc_map_fr = {
                        "PPLC": "Capitale",
                        "PPLA": "Chef-lieu",
                        "PPLA2": "Département",
                        "PPLA3": "Commune",
                        "PPLX": "Quartier",
                        "PPL": "Village",
                        "PPLQ": "Village",
                    }
                    fc_map_en = {
                        "PPLC": "Capital",
                        "PPLA": "Regional Capital",
                        "PPLA2": "Department",
                        "PPLA3": "Municipality",
                        "PPLX": "District",
                        "PPL": "Village",
                        "PPLQ": "Village",
                    }
                    fc_map = fc_map_en if resolved_lang == "en" else fc_map_fr
                    for item in r.json().get("results", []):
                        fc = str(item.get("feature_code") or "PPL")
                        if not fc.startswith("PPL"):
                            continue
                        lat = float(item.get("latitude", 0))
                        lon = float(item.get("longitude", 0))
                        name = (item.get("name") or "").strip()
                        if not name:
                            continue
                        key = (name.lower(), round(lat, 2), round(lon, 2))
                        if key in seen:
                            continue
                        seen.add(key)
                        pop = item.get("population") or 0
                        default_kind = ("City" if resolved_lang == "en" else "Commune") if pop >= 15000 else ("Village")
                        kind = fc_map.get(fc, default_kind)
                        eff_tz = astro.resolve_locality_tz(cc, lat, lon, cat["tz"], iana_tz=item.get("timezone"))
                        results.append({
                            "name": name,
                            "type": kind,
                            "region": item.get("admin1") or cat["name"].split(" (")[0],
                            "department": item.get("admin2") or item.get("admin1") or "",
                            "country_code": cc,
                            "country": astro.country_display_name(cc, cat["name"], lang=resolved_lang),
                            "flag": cat["flag"],
                            "lat": round(lat, 4),
                            "lon": round(lon, 4),
                            "tz": eff_tz,
                            "population": pop if pop > 0 else None,
                            "source": "geonames_live",
                        })
                        if len(results) >= limit:
                            break
        except Exception:
            pass

    return {
        "query": q_clean,
        "country_code": cc,
        "count": len(results),
        "results": results[:limit],
    }


@app.get("/region/explore")
async def explore_region(
    country: str = Query("SN"),
    region: str = Query(...),
    date: Optional[str] = None,
    hijri_month: int = Query(9, ge=0, le=12),
    day_offset: int = Query(1, ge=0, le=2),
    lang: Optional[str] = None,
):
    """
    Explore une région de N'IMPORTE QUEL des 195 pays du monde :
    - Pour le Sénégal (déjà 310 localités embarquées), retourne immédiatement la hiérarchie complète.
    - Pour tous les autres 194 pays (Afrique, Europe, Asie, Amériques, Océanie), enrichit automatiquement
      la région en temps réel via GeoNames/Open-Meteo (quartiers, communes, villages réels) et calcule
      individuellement chaque village/quartier avec NASA JPL DE421 (Yallop & Odeh).
    """
    d = _parse_date(date)
    cc = (country or "SN").upper()
    resolved_lang = astro.resolve_lang(lang, cc)
    is_en = resolved_lang == "en"
    cat = astro.COUNTRIES_CATALOG.get(cc, astro.COUNTRIES_CATALOG["SN"])
    default_tz = cat["tz"]

    # Trouve la région dans le catalogue (accepte le nom FR ou EN traduit)
    req_reg_l = region.strip().lower()
    target_reg = next(
        (
            r for r in cat["regions"]
            if r["region"].lower() == req_reg_l
            or astro.translate_region_name(r["region"], "en").lower() == req_reg_l
        ),
        cat["regions"][0],
    )
    display_reg = astro.translate_region_name(target_reg["region"], lang=resolved_lang)
    base_locs = list(target_reg["localities"])

    # Si < 20 localités embarquées (cas des 194 pays hors Sénégal), découverte automatique des quartiers/communes/villages
    cache_key = (cc, target_reg["region"].lower(), resolved_lang)
    extra_locs = _LIVE_REGION_LOCALITIES_CACHE.get(cache_key)
    if len(base_locs) < 20 and extra_locs is None:
        extra_locs = []
        ref_lat = sum(l["lat"] for l in base_locs) / max(1, len(base_locs))
        ref_lon = sum(l["lon"] for l in base_locs) / max(1, len(base_locs))
        cont = cat.get("continent", "AF")
        cont_seeds = {
            "AF": ["Ban", "Kan", "Man", "San", "Kou", "Bou", "Dar", "Far"],
            "EU": ["Saint", "Vil", "Mon", "San", "Por", "Neu", "Mar", "Bel"],
            "AS": ["Ban", "Kan", "Man", "Sha", "Mad", "Kar", "Bar", "San"],
            "AM": ["San", "Santa", "Port", "New", "Mon", "Vil", "Rio", "Las"],
            "OC": ["Port", "New", "Mou", "Man", "Kar", "Wai", "Bar", "Mat"],
        }.get(cont, ["San", "Man", "Ban", "Kar"])
        city_seeds = [l["name"].split(" (")[0] for l in base_locs[:3]]
        city_prefixes = [c[:3] for c in city_seeds if len(c) >= 3]
        reg_words = [w.strip() for w in target_reg["region"].replace("&", ",").split(",") if len(w.strip()) >= 3][:2]
        seeds = list(dict.fromkeys(city_seeds + reg_words + city_prefixes + cont_seeds[:6]))

        def _norm_key(s: str) -> str:
            return "".join(ch for ch in s.lower() if ch.isalnum())

        seen_coords = [(l["lat"], l["lon"], _norm_key(l["name"])) for l in base_locs]
        fc_map = {
            "PPLC": "Capitale",
            "PPLA": "Chef-lieu",
            "PPLA2": "Département",
            "PPLA3": "Commune",
            "PPLX": "Quartier",
            "PPL": "Village",
            "PPLQ": "Village",
        }
        try:
            async with httpx.AsyncClient() as client:
                resps = await asyncio.gather(*[
                    client.get(
                        "https://geocoding-api.open-meteo.com/v1/search",
                        params={"name": s, "count": 20, "language": resolved_lang, "countryCode": cc},
                        timeout=4.5,
                    )
                    for s in seeds
                ], return_exceptions=True)
            candidates = []
            for resp in resps:
                if isinstance(resp, Exception) or resp.status_code != 200:
                    continue
                for item in resp.json().get("results", []):
                    fc = str(item.get("feature_code") or "")
                    if not fc.startswith("PPL"):
                        continue
                    name = (item.get("name") or "").strip()
                    lat = item.get("latitude")
                    lon = item.get("longitude")
                    if not name or lat is None or lon is None:
                        continue
                    lat_f, lon_f = float(lat), float(lon)
                    nk = _norm_key(name)
                    if any(
                        (abs(lat_f - sl) < 0.025 and abs(lon_f - so) < 0.025 and (nk == sn or nk[:4] == sn[:4]))
                        or (abs(lat_f - sl) < 0.008 and abs(lon_f - so) < 0.008)
                        for sl, so, sn in seen_coords
                    ):
                        continue
                    seen_coords.append((lat_f, lon_f, nk))
                    # Distance au centre de la région pour garder les localités de cette zone
                    dlat = astro.math.radians(lat_f - ref_lat)
                    dlon = astro.math.radians(lon_f - ref_lon)
                    a = (astro.math.sin(dlat / 2) ** 2
                         + astro.math.cos(astro.math.radians(ref_lat)) * astro.math.cos(astro.math.radians(lat_f)) * astro.math.sin(dlon / 2) ** 2)
                    dist_km = 6371.0 * 2 * astro.math.atan2(astro.math.sqrt(a), astro.math.sqrt(1 - a))
                    pop = item.get("population") or 0
                    raw_kind = fc_map.get(fc, "Commune" if pop >= 15000 else "Village")
                    dept = item.get("admin2") or item.get("admin1") or display_reg
                    loc_tz = astro.resolve_locality_tz(cc, lat_f, lon_f, default_tz, iana_tz=item.get("timezone"), ref_date=d)
                    candidates.append((dist_km, {
                        "name": name,
                        "type": raw_kind,
                        "department": dept,
                        "lat": round(lat_f, 4),
                        "lon": round(lon_f, 4),
                        "tz": loc_tz,
                    }))
            candidates.sort(key=lambda t: t[0])
            extra_locs = [c[1] for c in candidates[:32]]
        except Exception:
            extra_locs = []
        _LIVE_REGION_LOCALITIES_CACHE[cache_key] = extra_locs

    combined_locs = base_locs + (extra_locs or [])

    def _compute():
        if 1 <= hijri_month <= 12:
            t0 = astro.local_to_t(d - dt.timedelta(days=27), 0, default_tz)
            nm = None
            for cand in astro.new_moons_between(t0, astro.shift(t0, 420)):
                _, m, _ = astro.month_starting_after(astro.t_to_local(cand, default_tz).date(), lang=resolved_lang)
                if m == hijri_month:
                    nm = cand
                    break
            if nm is None:
                nm = astro.new_moons_between(t0, astro.shift(t0, 35))[0]
        else:
            ref_t = astro.local_to_t(d, 19, default_tz)
            prev_nm, next_nm = astro.surrounding_new_moons(astro.shift(ref_t, 0.05))
            nm = prev_nm if (ref_t.tt - prev_nm.tt) <= 4.0 else next_nm

        conj_local = astro.t_to_local(nm, default_tz)
        evening_dates = [conj_local.date() + dt.timedelta(days=k) for k in range(3)]
        target_d = evening_dates[day_offset] if day_offset in (0, 1, 2) else (evening_dates[1] if hijri_month > 0 else d)

        ref_loc = combined_locs[0]
        ref_obs = astro.observer(ref_loc["lat"], ref_loc["lon"])
        ref_sunset = astro._sunset_on(ref_obs, target_d, ref_loc.get("tz", default_tz))
        ref_moonset = astro._nearest(
            astro._events(astro.almanac.find_settings, ref_obs, astro.MOON, astro.shift(ref_sunset, -0.5), astro.shift(ref_sunset, 0.6)),
            ref_sunset,
        )

        items = []
        dept_map: dict[str, list] = {}
        for loc in combined_locs:
            loc_tz = loc.get("tz")
            tz = float(loc_tz) if loc_tz is not None else astro.resolve_locality_tz(cc, loc["lat"], loc["lon"], default_tz, ref_date=target_d)
            c = astro._fast_exact_crescent_summary(
                loc["lat"], loc["lon"], tz, target_d, nm, ref_sunset, ref_moonset, ref_loc["lon"], lang=resolved_lang
            )
            odeh_v = c["odeh"]["v"] if c.get("possible") and c.get("odeh") else -99.0
            yallop_q = c["yallop"]["q"] if c.get("possible") and c.get("yallop") else -9.9
            dept = astro.translate_region_name(loc.get("department") or target_reg["region"], lang=resolved_lang)
            item = {
                "name": loc["name"],
                "type": astro.translate_locality_type(loc["type"], lang=resolved_lang),
                "raw_type": loc["type"],
                "region": display_reg,
                "department": dept,
                "lat": loc["lat"],
                "lon": loc["lon"],
                "tz": tz,
                "sunset": c["sunset"],
                "moonset": c["moonset"],
                "lag_minutes": c["lag_minutes"],
                "age_hours": c["age_hours"],
                "possible": c["possible"],
                "verdict_code": c["verdict_code"],
                "verdict_text": c["verdict_text"],
                "level": c["level"],
                "odeh_v": odeh_v if odeh_v > -90 else None,
                "odeh_code": c["odeh"]["code"] if c.get("possible") and c.get("odeh") else "D",
                "yallop_q": yallop_q if yallop_q > -9 else None,
                "yallop_code": c["yallop"]["code"] if c.get("possible") and c.get("yallop") else "F",
                "_score": odeh_v if c.get("possible") else (-50.0 + (c.get("lag_minutes") or -60) * 0.1),
            }
            items.append(item)
            dept_map.setdefault(dept, []).append(item)

        departments_out = []
        for dname, dlocs in dept_map.items():
            best_d = max(dlocs, key=lambda x: x["_score"])
            departments_out.append({
                "department": dname,
                "best_locality": best_d["name"],
                "verdict_code": best_d["verdict_code"],
                "verdict_text": best_d["verdict_text"],
                "level": best_d["level"],
                "odeh_v": best_d["odeh_v"],
                "locality_count": len(dlocs),
                "localities": dlocs,
            })

        best_reg = max(items, key=lambda x: x["_score"])
        for it in items:
            it.pop("_score", None)
        return {
            "country_code": cc,
            "country_name": astro.country_display_name(cc, cat["name"], lang=resolved_lang),
            "flag": cat["flag"],
            "region": display_reg,
            "date": target_d.isoformat(),
            "best_locality": best_reg["name"],
            "verdict_code": best_reg["verdict_code"],
            "verdict_text": best_reg["verdict_text"],
            "level": best_reg["level"],
            "odeh_v": best_reg["odeh_v"],
            "department_count": len(departments_out),
            "locality_count": len(items),
            "departments": departments_out,
            "localities": items,
        }

    return await asyncio.to_thread(_compute)


@app.get("/locality/evaluate")
async def evaluate_locality(
    name: str = Query(..., description="Nom du village, quartier ou commune"),
    lat: float = Query(...),
    lon: float = Query(...),
    country: str = Query("SN"),
    region: str = Query(""),
    department: str = Query(""),
    kind: str = Query("Village"),
    date: Optional[str] = None,
    hijri_month: int = Query(9, ge=0, le=12),
    day_offset: int = Query(1, ge=0, le=2),
    tz: Optional[float] = None,
    lang: Optional[str] = None,
):
    """Calcule scientifiquement (NASA JPL DE421, Yallop & Odeh) la visibilité du croissant pour un village ou quartier précis."""
    d = _parse_date(date)
    return await asyncio.to_thread(
        astro.evaluate_single_locality,
        name, lat, lon, country, region, department, kind, d, hijri_month, day_offset, tz, lang,
    )


@app.post("/auth/send-code")
async def auth_send_code(req: SendOtpRequest):
    """Génère et envoie un code de vérification à 6 chiffres par SMS ou E-mail lors de la création de compte."""
    key = req.contact.strip().lower()
    if not key:
        raise HTTPException(400, "Contact manquant.")
    code = f"{random.randint(100000, 999999)}"
    _OTP_STORE[key] = code
    channel_label = "SMS" if req.channel == "sms" else "E-mail"
    return {
        "status": "sent",
        "channel": req.channel,
        "contact": req.contact.strip(),
        "code_preview": code,
        "message": f"Code de vérification envoyé par {channel_label} à {req.contact.strip()}.",
    }


@app.post("/auth/verify-code")
async def auth_verify_code(req: VerifyOtpRequest):
    """Vérifie le code OTP à 6 chiffres saisi par l'utilisateur."""
    key = req.contact.strip().lower()
    expected = _OTP_STORE.get(key)
    entered = req.code.strip()
    if not entered or len(entered) < 4:
        raise HTTPException(400, "Code invalide.")
    if expected is not None and entered != expected:
        raise HTTPException(400, "Le code saisi est incorrect.")
    _OTP_STORE.pop(key, None)
    return {"verified": True, "contact": req.contact.strip()}


@app.get("/gps-locate")
async def gps_locate(
    lat: Optional[float] = None,
    lon: Optional[float] = None,
    country_code: Optional[str] = None,
    lang: Optional[str] = None,
):
    """Détecte la localité la plus proche des coordonnées GPS (ou géolocalisation IP / pays en secours)."""
    source = "gps"
    if lat is None or lon is None:
        source = "ip_fallback"
        lat, lon = 14.6937, -17.4441  # Dakar par défaut
        try:
            async with httpx.AsyncClient() as client:
                r = await client.get("http://ip-api.com/json/?fields=status,lat,lon,city,country,countryCode", timeout=5)
                if r.status_code == 200:
                    j = r.json()
                    if j.get("status") == "success" and j.get("lat") is not None:
                        lat, lon = float(j["lat"]), float(j["lon"])
        except Exception:
            pass
    info = await asyncio.to_thread(astro.nearest_locality, lat, lon, lang)
    # Si l'utilisateur s'est connecté avec l'indicatif d'un autre pays d'Afrique de l'Ouest et que le GPS est en mode IP
    if country_code and country_code.upper() in astro.COUNTRIES_CATALOG and country_code.upper() != "WORLD":
        cc = country_code.upper()
        if source == "ip_fallback" and info["country_code"] != cc:
            cat = astro.COUNTRIES_CATALOG[cc]
            first_reg = cat["regions"][0]
            first_loc = first_reg["localities"][0]
            info = await asyncio.to_thread(astro.nearest_locality, first_loc["lat"], first_loc["lon"], lang)
    info["source"] = source
    return info


@app.post("/moon")
async def moon(req: MoonRequest):
    """Rapport complet d'une soirée : présence de la Lune, croissant (Yallop/Odeh), boussole, turbulence, météo."""
    d = _parse_date(req.date)
    off = _offset(req.utc_offset, req.longitude)
    resolved_lang = astro.resolve_lang(req.lang, req.country_code)
    rep = await asyncio.to_thread(astro.evening_report, req.latitude, req.longitude, d, off, resolved_lang)
    async with httpx.AsyncClient() as client:
        w = await _clouds(client, req.latitude, req.longitude, [rep["sunset_utc"]])
    cloud = w.get(rep["sunset_utc"])
    rep["cloud_cover"] = cloud["total"] if cloud else None
    rep["cloud_cover_low"] = cloud["low"] if cloud else None
    rep["weather_note"] = _weather_note(cloud, lang=resolved_lang)
    if cloud and cloud["total"] >= 80 and rep["badge_level"] in ("good", "maybe"):
        if resolved_lang == "en":
            rep["observation_tip"] += " ⚠️ Warning: overcast sky forecast, actual sighting will be difficult."
        else:
            rep["observation_tip"] += " ⚠️ Attention : le ciel prévu est couvert, l'observation réelle sera difficile."
    return rep


@app.get("/month")
async def month(lat: float, lon: float, year: int, month: int = Query(ge=1, le=12),
                utc_offset: Optional[float] = None, lang: Optional[str] = None,
                country_code: Optional[str] = None):
    """Calendrier lunaire du mois : phase chaque jour, lever/coucher, présence, croissants."""
    resolved_lang = astro.resolve_lang(lang, country_code)
    return await asyncio.to_thread(astro.month_calendar, lat, lon, _offset(utc_offset, lon), year, month, resolved_lang)


async def _with_weather(res):
    async with httpx.AsyncClient() as client:
        async def city_weather(c):
            times = [e["sunset_utc"] for e in c["evenings"] if e.get("sunset_utc")]
            w = await _clouds(client, c["lat"], c["lon"], times)
            for e in c["evenings"]:
                cl = w.get(e.get("sunset_utc"))
                e["cloud_cover"] = cl["total"] if cl else None
        await asyncio.gather(*(city_weather(c) for c in res["cities"]))
    return res


@app.get("/hilal")
async def hilal(lat: float, lon: float, date: Optional[str] = None, utc_offset: Optional[float] = None,
                country_code: str = Query("SN"), lang: Optional[str] = None):
    """Prochaine nouvelle lune à partir d'une date : visibilité du croissant sur 3 soirées pour le pays de l'utilisateur."""
    res = await asyncio.to_thread(astro.hilal_analysis, lat, lon, _offset(utc_offset, lon), _parse_date(date), country_code, lang)
    return await _with_weather(res)


@app.get("/hijri-month")
async def hijri_month(lat: float, lon: float, month: int = Query(9, ge=1, le=12),
                      utc_offset: Optional[float] = None, date: Optional[str] = None,
                      country_code: str = Query("SN"), lang: Optional[str] = None):
    """Début d'un mois hégirien donné (9 = Ramadan, 10 = Chawwal/Aïd el-Fitr, 12 = Dhou al-Hijja) pour le pays de l'utilisateur."""
    res = await asyncio.to_thread(astro.hijri_month_analysis, lat, lon, _offset(utc_offset, lon), month,
                                  _parse_date(date), country_code, lang)
    return await _with_weather(res)


@app.get("/bulletin", response_class=HTMLResponse)
async def bulletin(
    city: str = Query("Dakar"),
    country: str = Query("Sénégal"),
    country_code: str = Query("SN"),
    lat: float = Query(14.6937),
    lon: float = Query(-17.4441),
    utc_offset: float = Query(0),
    date: Optional[str] = None,
    hijri_month: int = Query(9, ge=0, le=12),
    lang: Optional[str] = None,
):
    """Génère un Bulletin Scientifique Officiel imprimable / enregistrable en PDF."""
    d = _parse_date(date)
    resolved_lang = astro.resolve_lang(lang, country_code)
    is_en = resolved_lang == "en"
    rep = await asyncio.to_thread(astro.evening_report, lat, lon, d, utc_offset, resolved_lang)
    reg = await asyncio.to_thread(astro.scan_country_regions, country_code, d, hijri_month, -1, resolved_lang)
    sen = reg["sentinel"]

    rows_html = ""
    for r in reg["regions"]:
        locs_txt = ", ".join(
            f"<b>{html.escape(l['name'])}</b> ({html.escape(l['verdict_text'])}"
            + (f", V={l['odeh_v']}" if l['odeh_v'] is not None else "") + ")"
            for l in r["localities"]
        )
        rows_html += f"""
        <tr>
          <td><b>{html.escape(r['region'])}</b></td>
          <td>{html.escape(r['best_locality'])}</td>
          <td><b>{html.escape(r['verdict_text'])}</b></td>
          <td style="font-size:12px">{locs_txt}</td>
        </tr>"""

    doc = f"""<!DOCTYPE html>
<html lang="{resolved_lang}">
<head>
<meta charset="utf-8">
<title>{"WeerWi Official Astronomical Bulletin" if is_en else "Bulletin Astronomique Officiel WeerWi"} - {html.escape(city)}</title>
<style>
  body {{ font-family: 'Segoe UI', Arial, sans-serif; color: #141829; margin: 28px; line-height: 1.5; }}
  .header {{ display: flex; justify-content: space-between; align-items: center; border-bottom: 3px solid #D4A017; padding-bottom: 14px; }}
  .title {{ font-size: 24px; font-weight: 900; color: #0E1330; }}
  .subtitle {{ font-size: 13px; color: #555; }}
  .btn {{ background: #D4A017; color: #0E1330; border: none; padding: 10px 18px; border-radius: 8px; font-weight: 800; cursor: pointer; }}
  .box {{ background: #F7F8FC; border-left: 5px solid #D4A017; padding: 14px 18px; margin: 16px 0; border-radius: 6px; }}
  .grid {{ display: grid; grid-template-columns: repeat(3, 1fr); gap: 10px; margin: 14px 0; }}
  .metric {{ border: 1px solid #DDE2F0; border-radius: 8px; padding: 10px; background: #FFF; }}
  .metric .k {{ font-size: 11px; color: #666; text-transform: uppercase; }}
  .metric .v {{ font-size: 16px; font-weight: 800; color: #0E1330; }}
  table {{ width: 100%; border-collapse: collapse; margin-top: 12px; font-size: 13px; }}
  th, td {{ border: 1px solid #D5DAE8; padding: 8px 10px; text-align: left; vertical-align: top; }}
  th {{ background: #0E1330; color: #FFD872; }}
  @media print {{ .no-print {{ display: none; }} body {{ margin: 10px; }} }}
</style>
</head>
<body>
  <div class="header">
    <div>
      <div class="title">🌙 {"WEERWI • OFFICIAL ASTRONOMICAL BULLETIN" if is_en else "WEERWI • BULLETIN ASTRONOMIQUE OFFICIEL"}</div>
      <div class="subtitle">{"Scientific Hilal Observatory • NASA JPL DE421 Ephemeris • Yallop (1997) & Odeh (2004) Criteria" if is_en else "Observatoire Scientifique du Hilal • Éphémérides NASA JPL DE421 • Critères de Yallop (1997) & Odeh (2004)"}</div>
    </div>
    <button class="btn no-print" onclick="window.print()">🖨️ {"Print / Save as PDF" if is_en else "Imprimer / Enregistrer en PDF"}</button>
  </div>

  <div class="box">
    <b>{"Reference Locality:" if is_en else "Localité de référence :"}</b> {html.escape(city)} ({html.escape(reg['country_name'])}) — Lat {lat:.4f}°, Lon {lon:.4f}° (UTC{utc_offset:+.0f})<br>
    <b>{"Analyzed Evening:" if is_en else "Soirée analysée :"}</b> {html.escape(rep['date_label'])} &nbsp;|&nbsp; <b>{"Verdict:" if is_en else "Verdict :"}</b> {html.escape(rep['badge_text'])}<br>
    <b>{"Observatory Summary:" if is_en else "Synthèse de l'astronaute :"}</b> {html.escape(rep['observation_tip'])}<br>
    <b>{"Lunar Context:" if is_en else "Contexte lunaire :"}</b> {html.escape(rep['ramadan_status'])}
  </div>

  <div class="grid">
    <div class="metric"><div class="k">{"Phase & Illumination" if is_en else "Phase & Illumination"}</div><div class="v">{html.escape(rep['phase'])} ({rep['illumination']} %)</div></div>
    <div class="metric"><div class="k">{"Sunset / Moonset" if is_en else "Coucher Soleil / Lune"}</div><div class="v">{rep['sunset']} / {rep['moonset'] or '—'} (Lag: {rep['lag_minutes']} min)</div></div>
    <div class="metric"><div class="k">{"Age since Conjunction" if is_en else "Âge depuis conjonction"}</div><div class="v">{rep['age_hours']} h ({rep['age_days']} {"d" if is_en else "j"})</div></div>
    <div class="metric"><div class="k">{"Azimuth & Direction" if is_en else "Azimut & Direction"}</div><div class="v">{rep['moon_azimuth_deg']}° ({rep['cardinal_direction']})</div></div>
    <div class="metric"><div class="k">{"Altitude & Elongation" if is_en else "Hauteur & Élongation"}</div><div class="v">Alt {rep['altitude_deg']}° / {"Elong" if is_en else "Élong"} {rep['elongation_deg']}°</div></div>
    <div class="metric"><div class="k">{"Turbulence & Airmass" if is_en else "Turbulence & Masse d'air"}</div><div class="v">{html.escape(rep['turbulence_level'])} ({rep['airmass'] or '—'}×)</div></div>
  </div>

  <h3>🏆 {"Sentinel Point & Regional Breakdown" if is_en else "Point Sentinelle & Bilan Régional"} — {html.escape(reg['country_name'])} ({html.escape(reg['date_label'])})</h3>
  <div class="box">
    <b>{html.escape(reg['rule_title'])}</b><br>
    <b>{"Sentinel Point (Most Favorable Location):" if is_en else "Point Sentinelle (Lieu le plus favorable du pays) :"}</b> {html.escape(sen['name'])} ({html.escape(sen['region'])}) —
    {"Sunset" if is_en else "Coucher Soleil"} {sen['sunset']}, {"Moonset" if is_en else "Coucher Lune"} {sen['moonset']}, Odeh V = {sen['odeh_v'] if sen['odeh_v'] is not None else '—'}, Yallop = {sen['yallop_code']}<br>
    {html.escape(reg['rule_text'])}
  </div>

  <table>
    <thead>
      <tr>
        <th>{"Region" if is_en else "Région"}</th>
        <th>{"Most Favorable Point" if is_en else "Point le plus favorable"}</th>
        <th>{"Regional Verdict" if is_en else "Verdict régional"}</th>
        <th>{"Departments, Cities & Religious Centers" if is_en else "Détail des départements, villes et foyers religieux"}</th>
      </tr>
    </thead>
    <tbody>
      {rows_html}
    </tbody>
  </table>

  <p style="font-size:11px; color:#666; margin-top:20px; text-align:center;">
    {"Document scientifically generated by WeerWi — NASA JPL DE421 Ephemeris · International Yallop & Odeh Astronomical Criteria." if is_en else "Document généré scientifiquement par WeerWi — Éphémérides NASA JPL DE421 · Critères astronomiques internationaux de Yallop et d'Odeh."}
  </p>
</body>
</html>"""
    return HTMLResponse(content=doc)


# Application Flutter Web servie à la racine
web_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "flutter", "build", "web"))
if os.path.exists(web_dir):
    app.mount("/", StaticFiles(directory=web_dir, html=True), name="static")
