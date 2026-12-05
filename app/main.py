import asyncio
from collections import defaultdict, deque
from contextlib import asynccontextmanager
import datetime as dt
import html
import math
import os
import random
import time
from typing import Optional

import httpx
from fastapi import FastAPI, HTTPException, Query, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import HTMLResponse, Response
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel

import astro
import db
import notif_i18n
import prayer_pdf
import push_service
import security

# Cache en mémoire des localités découvertes en direct par région pour les 195 pays du monde
_LIVE_REGION_LOCALITIES_CACHE: dict[tuple[str, str, str], list[dict]] = {}
# Protection anti-abus (Rate Limiter en mémoire par IP et route)
_RATE_BUCKETS: dict[tuple[str, str], deque] = defaultdict(deque)


def _check_rate_limit(request: Request, bucket: str, max_calls: int, window_sec: int = 60) -> None:
    ip = (request.client.host if request.client else "unknown")
    now = time.monotonic()
    q = _RATE_BUCKETS[(ip, bucket)]
    while q and (now - q[0]) > window_sec:
        q.popleft()
    if len(q) >= max_calls:
        raise HTTPException(429, "Trop de requêtes. Veuillez patienter un instant.")
    q.append(now)


@asynccontextmanager
async def _lifespan(app_instance: FastAPI):
    db.init_db()
    sched_task = asyncio.create_task(push_service.background_scheduler_loop(_build_country_weather_bundle))
    try:
        yield
    finally:
        sched_task.cancel()
        try:
            await sched_task
        except asyncio.CancelledError:
            pass


app = FastAPI(
    title="WeerWi API",
    description="Observatoire scientifique mondial du croissant lunaire sur les 5 continents "
                "(NASA JPL DE421, critères Yallop & Odeh, Top 5 mondial, Qibla 3 modes, alertes météo 195 pays, 13 langues)",
    version="7.0.0",
    lifespan=_lifespan,
)

_cors_env = os.environ.get("WEERWI_CORS_ORIGINS", "").strip()
_cors_origins = [o.strip() for o in _cors_env.split(",") if o.strip()] if _cors_env else [
    "http://localhost:8000",
    "http://127.0.0.1:8000",
    "https://weerwi.app",
    "https://www.weerwi.app",
]
app.add_middleware(
    CORSMiddleware,
    allow_origins=_cors_origins,
    allow_origin_regex=r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$",
    allow_methods=["GET", "POST", "DELETE", "OPTIONS"],
    allow_headers=["Content-Type", "Authorization", "Accept"],
)


@app.middleware("http")
async def security_and_cache_headers(request, call_next):
    response = await call_next(request)
    response.headers["Cache-Control"] = "no-store, no-cache, must-revalidate, max-age=0"
    response.headers["Pragma"] = "no-cache"
    response.headers["Expires"] = "0"
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["X-Frame-Options"] = "SAMEORIGIN"
    response.headers["Referrer-Policy"] = "strict-origin-when-cross-origin"
    response.headers["Permissions-Policy"] = "geolocation=(self), magnetometer=(self), gyroscope=(self), accelerometer=(self)"
    if request.url.scheme == "https" or request.headers.get("x-forwarded-proto", "").lower() == "https":
        response.headers["Strict-Transport-Security"] = "max-age=31536000; includeSubDomains"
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
    lang: str | None = None,
) -> dict:
    """
    Scanne la météo en direct de la localité et des grandes régions du pays de l'utilisateur
    (valable pour tous les 195 pays des 5 continents) et génère les notifications push automatiques
    dans la langue officielle du pays (13 langues mondiales : FR, EN, AR, ES, PT, DE, IT, TR, ID, RU, ZH, JA, KO) :
      - Alerte vigilance météo (orage, fortes pluies, canicule, gel/neige, vents violents, UV extrême)
      - Bulletin météo quotidien du pays & de la ville
    """
    cc = (country_code or "SN").upper()
    notif_lang = notif_i18n.country_notification_lang(cc, lang)
    astro_lang = "fr" if notif_lang == "fr" else "en"
    is_rtl = notif_lang in notif_i18n.RTL_LANGS
    lang_name = notif_i18n.LANG_DISPLAY_NAMES.get(notif_lang, notif_lang)
    cache_key = (cc, round(lat, 2), round(lon, 2), notif_lang)
    now_ts = dt.datetime.now(dt.timezone.utc).timestamp()
    cached = _WEATHER_ALERTS_CACHE.get(cache_key)
    if cached and (now_ts - cached[0]) < 900:
        return cached[1]

    cat = astro.COUNTRIES_CATALOG.get(cc, astro.COUNTRIES_CATALOG["SN"])
    cname = astro.country_display_name(cat["code"], cat["name"], lang=astro_lang)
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
                "region": astro.translate_region_name(reg["region"], lang=astro_lang),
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
        icon, cond = notif_i18n.wmo_condition_i18n(wx.get("weather_code"), lang=notif_lang)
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
            "lang": notif_lang,
            "lang_name": lang_name,
            "rtl": is_rtl,
            "level": "good",
            "title": notif_i18n.t_notif(notif_lang, "wx_fallback_title", flag=flag, country=cname, city=city),
            "body": notif_i18n.t_notif(notif_lang, "wx_fallback_body", city=city, country=cname),
            "date": today_iso,
        }
        return {
            "country_code": cc,
            "country_name": cname,
            "flag": flag,
            "city": city,
            "lang": notif_lang,
            "lang_name": lang_name,
            "rtl": is_rtl,
            "has_warning": False,
            "regional_weather": [],
            "alerts": [fallback_alert],
        }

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
    hazards: list[tuple[int, str, str, str]] = []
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
                notif_i18n.t_notif(notif_lang, "haz_storm_tag"),
                notif_i18n.t_notif(notif_lang, "haz_storm_det", city=wname, pprob=f"{ppr:.0f}", gusts=f"{gmax:.0f}"),
            ))
        elif psum >= 15.0 or ppr >= 75 or dc in (65, 82):
            hazards.append((
                3, "bad" if psum >= 25.0 else "maybe",
                notif_i18n.t_notif(notif_lang, "haz_rain_tag"),
                notif_i18n.t_notif(notif_lang, "haz_rain_det", city=wname, psum=f"{psum:.1f}", pprob=f"{ppr:.0f}"),
            ))
        if tmax is not None and tmax >= 38.0:
            hazards.append((
                3, "bad" if tmax >= 41.0 else "maybe",
                notif_i18n.t_notif(notif_lang, "haz_heat_tag"),
                notif_i18n.t_notif(notif_lang, "haz_heat_det", city=wname, tmax=f"{tmax:.0f}"),
            ))
        if (tmin is not None and tmin <= 0.0) or dc in (71, 73, 75, 77, 85, 86):
            hazards.append((
                3, "maybe",
                notif_i18n.t_notif(notif_lang, "haz_freeze_tag"),
                notif_i18n.t_notif(notif_lang, "haz_freeze_det", city=wname, tmin=f"{tmin:.0f}"),
            ))
        if gmax >= 50.0:
            hazards.append((
                2, "maybe",
                notif_i18n.t_notif(notif_lang, "haz_wind_tag"),
                notif_i18n.t_notif(notif_lang, "haz_wind_det", city=wname, gusts=f"{gmax:.0f}"),
            ))
        if uv >= 9.0:
            hazards.append((
                1, "maybe",
                notif_i18n.t_notif(notif_lang, "haz_uv_tag"),
                notif_i18n.t_notif(notif_lang, "haz_uv_det", city=wname, uv=f"{uv:.1f}"),
            ))

    alerts = []
    has_warning = len(hazards) > 0
    if hazards:
        hazards.sort(key=lambda h: h[0], reverse=True)
        _, top_lvl, top_tag, _ = hazards[0]
        details = " · ".join(dict.fromkeys(h[3] for h in hazards[:2]))
        alerts.append({
            "id": "country_weather_warning",
            "category": "country_weather_warning",
            "country_code": cc,
            "country_name": cname,
            "flag": flag,
            "lang": notif_lang,
            "lang_name": lang_name,
            "rtl": is_rtl,
            "level": top_lvl,
            "title": f"{top_tag} • {flag} {cname}",
            "body": details,
            "date": today_iso,
        })

    # 2. Bulletin météo quotidien automatique du pays (dans la langue du pays)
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
    extra_reg = (notif_i18n.t_notif(notif_lang, "other_regs") + ", ".join(other_summaries)) if other_summaries else ""

    daily_alert = {
        "id": "country_weather_daily",
        "category": "country_weather_daily",
        "country_code": cc,
        "country_name": cname,
        "flag": flag,
        "lang": notif_lang,
        "lang_name": lang_name,
        "rtl": is_rtl,
        "level": "good" if not has_warning else "maybe",
        "title": notif_i18n.t_notif(notif_lang, "wx_title", icon=p_icon, flag=flag, country=cname, city=city, temp=t_str, cond=p_cond),
        "body": notif_i18n.t_notif(notif_lang, "wx_body", city=city, minmax=minmax, pprob=f"{p_prob:.0f}", wind=w_str, hum=h_str, clouds=c_str, extra=extra_reg),
        "date": today_iso,
    }
    alerts.append(daily_alert)

    bundle = {
        "country_code": cc,
        "country_name": cname,
        "flag": flag,
        "city": city,
        "lang": notif_lang,
        "lang_name": lang_name,
        "rtl": is_rtl,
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
    prayer_method: Optional[str] = "auto"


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
    fcm_token: Optional[str] = None
    platform: str = "web"
    lat: Optional[float] = None
    lon: Optional[float] = None
    city: str = ""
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


class LoginRequest(BaseModel):
    contact: str
    password: str = ""
    first_name: str = ""
    last_name: str = ""
    channel: str = "sms"
    country_code: str = "SN"


class DeleteAccountRequest(BaseModel):
    contact: str


class RegisterTokenRequest(BaseModel):
    subscriber_id: str
    fcm_token: str
    platform: str = "android"
    country_code: str = "SN"
    lang: str = "fr"
    lat: Optional[float] = None
    lon: Optional[float] = None
    city: str = ""


class SightingReportRequest(BaseModel):
    reporter: str = "Observateur"
    country_code: str = "SN"
    city: str = "Dakar"
    region: str = ""
    lat: float
    lon: float
    date: Optional[str] = None
    utc_offset: Optional[float] = None
    sighting_time: str = ""
    method: str = "naked_eye"  # naked_eye, binoculars, telescope
    notes: str = ""
    lang: Optional[str] = None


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
    """Active ou désactive les alertes Hilal & Météo (persistantes en SQLite) pour un abonné."""
    nlang = notif_i18n.country_notification_lang(req.country_code, req.lang)
    res = db.upsert_subscriber(
        subscriber_id=req.subscriber_id,
        country_code=req.country_code,
        lang=nlang,
        enabled=req.enabled,
        topics=req.topics,
        fcm_token=req.fcm_token,
        platform=req.platform,
        lat=req.lat,
        lon=req.lon,
        city=req.city,
    )
    return {
        "status": "subscribed" if req.enabled else "unsubscribed",
        "subscriber": res["subscriber"],
        "total_subscribers": res["total_subscribers"],
    }


@app.post("/notifications/register-token")
async def register_fcm_token(req: RegisterTokenRequest):
    """Enregistre le jeton FCM/APNs d'un téléphone Android/iOS pour les notifications push en arrière-plan."""
    nlang = notif_i18n.country_notification_lang(req.country_code, req.lang)
    res = db.upsert_subscriber(
        subscriber_id=req.subscriber_id,
        country_code=req.country_code,
        lang=nlang,
        enabled=True,
        fcm_token=req.fcm_token,
        platform=req.platform,
        lat=req.lat,
        lon=req.lon,
        city=req.city,
    )
    return {"registered": True, "subscriber": res["subscriber"]}


@app.post("/notifications/dispatch-now")
async def dispatch_notifications_now(only_severe: bool = Query(False)):
    """Déclenche immédiatement un cycle d'envoi push météo/alerte vers les abonnés actifs (FCM/APNs ou journal SQLite)."""
    return await push_service.dispatch_weather_and_hilal_cycle(_build_country_weather_bundle, only_severe=only_severe)


@app.get("/weather/alerts")
async def weather_alerts(
    country_code: str = Query("SN"),
    city: str = Query("Dakar"),
    lat: float = Query(14.6937),
    lon: float = Query(-17.4441),
    lang: Optional[str] = Query(None),
):
    """
    Notifications météorologiques automatiques en direct pour N'IMPORTE QUEL des 195 pays du monde
    dans la langue officielle du pays (13 langues mondiales : FR, EN, AR, ES, PT, DE, IT, TR, ID, RU, ZH, JA, KO).
    """
    return await _build_country_weather_bundle(country_code, city, lat, lon, lang)


@app.get("/notifications/feed")
async def notifications_feed(
    lang: Optional[str] = Query(None),
    date: Optional[str] = None,
    country_code: str = Query("SN"),
    city: str = Query("Dakar"),
    lat: float = Query(14.6937),
    lon: float = Query(-17.4441),
    utc_offset: Optional[float] = None,
):
    """
    Génère le catalogue complet des notifications scientifiques et météorologiques automatiques
    dans la langue officielle du pays de l'abonné (195 pays, 13 langues mondiales) :
      1. Alertes Météo automatiques du pays de l'abonné (vigilance + bulletin quotidien)
      2. Top 5 mondial des pays les plus favorables (Ramadan, Aïd el-Fitr, Aïd el-Adha, Prochain Hilal)
      3. Rappel d'observation 30 min avant le coucher du Soleil local
      4. Alerte Conjonction astronomique (Nouvelle Lune)
      5. Alerte Point Sentinelle national
      6. Alerte Ciel & Turbulence atmosphérique à l'horizon Ouest
      7. Rappel Pleine Lune & Jours Blancs (Ayyam al-Bid)
    """
    d = _parse_date(date)
    notif_lang = notif_i18n.country_notification_lang(country_code, lang)
    astro_lang = "fr" if notif_lang == "fr" else "en"
    is_en = astro_lang == "en"
    is_rtl = notif_lang in notif_i18n.RTL_LANGS
    lang_name = notif_i18n.LANG_DISPLAY_NAMES.get(notif_lang, notif_lang)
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
            asyncio.to_thread(astro.world_top5_analysis, d, hm_code, off_idx, astro_lang)
            for (_, hm_code, off_idx) in targets
        )),
        asyncio.to_thread(astro.evening_report, lat, lon, d, off, astro_lang),
        asyncio.to_thread(astro.scan_country_regions, country_code, d, 9, 1, astro_lang),
        _build_country_weather_bundle(country_code, city, lat, lon, lang),
    )

    alerts = []
    # 0. Notifications Météo Automatiques du Pays (dans la langue officielle du pays)
    for wa in weather_bundle.get("alerts", []):
        alerts.append(wa)

    # 1. Notifications Top 5 Mondial (5 continents)
    for (alert_id, hm_code, off_idx), res in zip(targets, world_results):
        notif = dict(res["notification"])
        if notif_lang not in ("fr", "en"):
            notif["title"] = f"{notif_i18n.t_notif(notif_lang, 'top5_prefix')} • {res.get('hijri_target', '')}"
        notif.update({
            "id": alert_id,
            "category": "world_top5_hilal",
            "lang": notif_lang,
            "lang_name": lang_name,
            "rtl": is_rtl,
            "hijri_month_code": hm_code,
            "day_offset": off_idx,
            "total_countries_scanned": res["total_countries_scanned"],
            "conjunction_label": res["conjunction_label"],
            "top5": res["top5"],
            "global_rule_title": res["global_rule_title"],
            "global_rule_text": res["global_rule_text"],
        })
        alerts.append(notif)

    # 1b. Alerte automatique de changement des horaires de prière (tous les 195 pays, 13 langues)
    cc_u = (country_code or "SN").upper()
    p_shift = await asyncio.to_thread(
        astro.prayer_times_shift_summary, lat, lon, d, off, "auto", cc_u, astro_lang
    )
    if p_shift.get("changed"):
        ps_title, ps_body = notif_i18n.prayer_shift_notification(
            notif_lang, weather_bundle.get("flag", "🌍"), city, p_shift["changes_text"]
        )
        alerts.insert(0, {
            "id": f"prayer_times_change_{d.isoformat()}",
            "category": "prayer_times_change",
            "country_code": cc_u,
            "lang": notif_lang,
            "lang_name": lang_name,
            "rtl": is_rtl,
            "level": "good",
            "title": ps_title,
            "body": ps_body,
            "changes": p_shift["changes"],
            "date": d.isoformat(),
        })

    # 2. Rappel d'observation 30 min avant le coucher du Soleil local
    sunset_str = evening_rep.get("sunset") or "18:30"
    az = evening_rep.get("moon_azimuth_deg")
    card = evening_rep.get("cardinal_direction") or ("W" if is_en else "O")
    alerts.append({
        "id": "sunset_reminder",
        "category": "sunset_observation_reminder",
        "lang": notif_lang,
        "lang_name": lang_name,
        "rtl": is_rtl,
        "level": evening_rep.get("badge_level", "maybe"),
        "title": notif_i18n.t_notif(notif_lang, "sunset_title", city=city, sunset=sunset_str),
        "body": notif_i18n.t_notif(notif_lang, "sunset_body", city=city, sunset=sunset_str, card=card, az=az, badge=evening_rep.get("badge_text", "")),
        "date": d.isoformat(),
    })

    # 3. Alerte Conjonction astronomique (Nouvelle Lune)
    next_nm = (evening_rep.get("next_new_moon") or "").replace("T", " ")
    alerts.append({
        "id": "conjunction_alert",
        "category": "astronomical_conjunction",
        "lang": notif_lang,
        "lang_name": lang_name,
        "rtl": is_rtl,
        "level": "maybe",
        "title": notif_i18n.t_notif(notif_lang, "conj_title"),
        "body": notif_i18n.t_notif(notif_lang, "conj_body", dt=next_nm),
        "date": d.isoformat(),
    })

    # 4. Alerte Point Sentinelle National (Pays de l'abonné)
    sen = reg_scan.get("sentinel", {})
    alerts.append({
        "id": "national_sentinel",
        "category": "national_sentinel",
        "lang": notif_lang,
        "lang_name": lang_name,
        "rtl": is_rtl,
        "level": reg_scan.get("rule_level", "good"),
        "title": notif_i18n.t_notif(notif_lang, "sent_title", country=reg_scan.get("country_name", ""), hijri=reg_scan.get("hijri_target", "")),
        "body": notif_i18n.t_notif(notif_lang, "sent_body", loc=sen.get("name", city), reg=sen.get("region", ""), v=sen.get("odeh_v", "—")),
        "date": reg_scan.get("date", d.isoformat()),
    })

    # 5. Alerte Météo & Turbulence d'horizon
    alerts.append({
        "id": "weather_turbulence",
        "category": "weather_turbulence",
        "lang": astro_lang,
        "lang_name": lang_name,
        "rtl": False,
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
    ws_str = astro.fr_date(white_start, with_day=False, lang=astro_lang)
    we_str = astro.fr_date(white_end, with_day=False, lang=astro_lang)
    alerts.append({
        "id": "white_days_full_moon",
        "category": "white_days_full_moon",
        "lang": notif_lang,
        "lang_name": lang_name,
        "rtl": is_rtl,
        "level": "good",
        "title": notif_i18n.t_notif(notif_lang, "white_title"),
        "body": notif_i18n.t_notif(notif_lang, "white_body", start=ws_str, end=we_str),
        "date": white_start.isoformat(),
    })

    return {
        "lang": notif_lang,
        "notification_lang": notif_lang,
        "notification_lang_name": lang_name,
        "rtl": is_rtl,
        "total_countries_monitored": world_results[0]["total_countries_scanned"] if world_results else 195,
        "continents_count": 5,
        "categories": [
            "prayer_times_change",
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
    res = await asyncio.to_thread(astro.scan_country_regions, country, d, hijri_month, day_offset, lang)
    nlang = notif_i18n.country_notification_lang(country, lang)
    if nlang not in ("fr", "en"):
        res = dict(res)
        notif_i18n.localize_regions_rule(res, nlang)
    return res


@app.get("/localities/search")
async def search_localities(
    request: Request,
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
    _check_rate_limit(request, "search", max_calls=80, window_sec=60)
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


async def _deliver_otp_production(contact: str, code: str, channel: str, first_name: str = "") -> str:
    """Envoie un vrai OTP par Twilio SMS ou Resend E-mail si les clés d'environnement sont configurées."""
    if channel == "sms":
        sid = os.environ.get("TWILIO_ACCOUNT_SID", "").strip()
        tok = os.environ.get("TWILIO_AUTH_TOKEN", "").strip()
        frm = os.environ.get("TWILIO_FROM_NUMBER", "").strip()
        if sid and tok and frm:
            try:
                async with httpx.AsyncClient() as client:
                    r = await client.post(
                        f"https://api.twilio.com/2010-04-01/Accounts/{sid}/Messages.json",
                        auth=(sid, tok),
                        data={
                            "From": frm,
                            "To": contact,
                            "Body": f"WeerWi : votre code de vérification est {code} (valide 15 min).",
                        },
                        timeout=8,
                    )
                    if 200 <= r.status_code < 300:
                        return "twilio"
            except Exception:
                pass
    else:
        api_key = os.environ.get("RESEND_API_KEY", "").strip()
        sender = os.environ.get("RESEND_FROM", "WeerWi <noreply@weerwi.app>").strip()
        if api_key and "@" in contact:
            try:
                greet = f"Bonjour {first_name}," if first_name else "Bonjour,"
                async with httpx.AsyncClient() as client:
                    r = await client.post(
                        "https://api.resend.com/emails",
                        headers={"Authorization": f"Bearer {api_key}", "Content-Type": "application/json"},
                        json={
                            "from": sender,
                            "to": [contact],
                            "subject": f"WeerWi — Votre code de vérification : {code}",
                            "html": f"<p>{greet}</p><p>Votre code de vérification WeerWi est : <strong style='font-size:20px'>{code}</strong> (valide 15 minutes).</p>",
                        },
                        timeout=8,
                    )
                    if 200 <= r.status_code < 300:
                        return "resend"
            except Exception:
                pass
    return "preview"


@app.post("/auth/send-code")
async def auth_send_code(req: SendOtpRequest, request: Request):
    """Génère, persiste en SQLite et envoie un code de vérification à 6 chiffres par SMS (Twilio) ou E-mail (Resend)."""
    _check_rate_limit(request, "otp", max_calls=8, window_sec=60)
    key = req.contact.strip().lower()
    if not key:
        raise HTTPException(400, "Contact manquant.")
    code = f"{random.randint(100000, 999999)}"
    db.save_otp(key, code, req.first_name, req.last_name, req.channel)
    delivery_mode = await _deliver_otp_production(req.contact.strip(), code, req.channel, req.first_name)
    channel_label = "SMS" if req.channel == "sms" else "E-mail"
    is_prod = os.environ.get("WEERWI_ENV", "").strip().lower() == "production"
    res = {
        "status": "sent",
        "channel": req.channel,
        "delivery_mode": delivery_mode,
        "contact": req.contact.strip(),
        "message": f"Code de vérification envoyé par {channel_label} à {req.contact.strip()}.",
    }
    if not is_prod or delivery_mode == "preview":
        res["code_preview"] = code
    return res


@app.post("/auth/verify-code")
async def auth_verify_code(req: VerifyOtpRequest):
    """Vérifie le code OTP à 6 chiffres en SQLite, active le compte et émet un JWT HS256 signé."""
    key = req.contact.strip().lower()
    entered = req.code.strip()
    if not entered or len(entered) < 4:
        raise HTTPException(400, "Code invalide.")
    ok, otp_info = db.verify_and_consume_otp(key, entered)
    if not ok:
        raise HTTPException(400, "Le code saisi est incorrect ou expiré.")
    user = db.upsert_user(
        contact=key,
        first_name=(otp_info or {}).get("first_name", ""),
        last_name=(otp_info or {}).get("last_name", ""),
        channel=(otp_info or {}).get("channel", "sms"),
        verified=True,
    )
    token = security.create_access_token(key, extra={"channel": (otp_info or {}).get("channel", "sms")})
    return {"verified": True, "contact": req.contact.strip(), "user": user, "access_token": token, "token_type": "bearer"}


@app.post("/auth/login")
async def auth_login(req: LoginRequest):
    """Enregistre ou authentifie un compte utilisateur de façon persistante en SQLite et émet un JWT HS256 signé."""
    key = req.contact.strip().lower()
    if not key:
        raise HTTPException(400, "Contact manquant.")
    user = db.upsert_user(
        contact=key,
        first_name=req.first_name,
        last_name=req.last_name,
        password=req.password,
        channel=req.channel,
        country_code=req.country_code,
        verified=True,
    )
    token = security.create_access_token(key, extra={"channel": req.channel})
    return {"authenticated": True, "user": user, "access_token": token, "token_type": "bearer"}


@app.delete("/auth/account")
async def auth_delete_account(req: DeleteAccountRequest, request: Request):
    """Suppression définitive du compte et de ses abonnements (conformité App Store & Play Store + contrôle JWT)."""
    key = req.contact.strip().lower()
    if not key:
        raise HTTPException(400, "Contact manquant.")
    auth_hdr = request.headers.get("authorization", "").strip()
    if auth_hdr.lower().startswith("bearer "):
        payload = security.verify_access_token(auth_hdr[7:].strip())
        if payload is None or payload.get("sub") != key:
            raise HTTPException(401, "Jeton d'authentification invalide ou expiré.")
    return db.delete_account(key)


@app.post("/sightings/report")
async def report_sighting(req: SightingReportRequest, request: Request):
    """
    Déclaration communautaire d'observation du croissant lunaire avec contrôle scientifique automatique
    NASA JPL DE421 (Yallop 1997 & Odeh 2004) pour filtrer les observations géométriquement impossibles.
    """
    _check_rate_limit(request, "sighting", max_calls=12, window_sec=60)
    d = _parse_date(req.date)
    off = _offset(req.utc_offset, req.lon)
    resolved_lang = astro.resolve_lang(req.lang, req.country_code)
    rep = await asyncio.to_thread(astro.evening_report, req.lat, req.lon, d, off, resolved_lang)
    cresc = rep.get("crescent")
    if cresc:
        possible = bool(cresc.get("possible")) and cresc.get("verdict_code") != "not_visible"
        verdict_txt = cresc.get("verdict_text") or rep.get("badge_text", "")
        odeh_v = (cresc.get("odeh") or {}).get("v") if cresc.get("possible") else None
    else:
        possible = bool(rep.get("present_tonight")) and (rep.get("altitude_deg") or -10) > 0
        verdict_txt = rep.get("badge_text", "")
        odeh_v = None

    saved = db.add_sighting(
        reporter=req.reporter,
        country_code=req.country_code,
        city=req.city,
        region=req.region,
        lat=req.lat,
        lon=req.lon,
        date_iso=d.isoformat(),
        sighting_time=req.sighting_time or (rep.get("sunset") or ""),
        method=req.method,
        notes=req.notes,
        astro_verdict=verdict_txt,
        astro_odeh_v=odeh_v,
        scientifically_plausible=possible,
    )
    return {
        "sighting": saved,
        "scientifically_plausible": possible,
        "astro_verdict": verdict_txt,
        "odeh_v": odeh_v,
    }


@app.get("/sightings")
async def get_sightings(
    country_code: Optional[str] = Query(None),
    date: Optional[str] = Query(None),
    limit: int = Query(25, ge=1, le=100),
):
    """Liste des observations communautaires du croissant vérifiées scientifiquement."""
    items = db.list_sightings(country_code=country_code, date_iso=date, limit=limit)
    return {
        "count": len(items),
        "verified_count": sum(1 for x in items if x["scientifically_plausible"]),
        "flagged_count": sum(1 for x in items if not x["scientifically_plausible"]),
        "sightings": items,
    }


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
    """Rapport complet d'une soirée : présence de la Lune, croissant (Yallop/Odeh), boussole, turbulence, météo en direct."""
    d = _parse_date(req.date)
    off = _offset(req.utc_offset, req.longitude)
    resolved_lang = astro.resolve_lang(req.lang, req.country_code)
    notif_lang = notif_i18n.country_notification_lang(req.country_code or "SN", req.lang)
    rep = await asyncio.to_thread(
        astro.evening_report,
        req.latitude,
        req.longitude,
        d,
        off,
        resolved_lang,
        req.prayer_method or "auto",
        req.country_code,
    )
    async with httpx.AsyncClient() as client:
        w, wx_cur = await asyncio.gather(
            _clouds(client, req.latitude, req.longitude, [rep["sunset_utc"]]),
            _fetch_point_weather(client, req.latitude, req.longitude),
        )
    cloud = w.get(rep["sunset_utc"])
    rep["cloud_cover"] = cloud["total"] if cloud else None
    rep["cloud_cover_low"] = cloud["low"] if cloud else None
    rep["weather_note"] = _weather_note(cloud, lang=resolved_lang)
    if wx_cur:
        wx_icon, wx_cond = notif_i18n.wmo_condition_i18n(wx_cur.get("weather_code"), lang=notif_lang)
        rep["weather_current"] = {
            "icon": wx_icon,
            "condition": wx_cond,
            "temp": wx_cur.get("temp"),
            "feels_like": wx_cur.get("feels_like"),
            "temp_min": wx_cur.get("temp_min"),
            "temp_max": wx_cur.get("temp_max"),
            "humidity": wx_cur.get("humidity"),
            "wind_speed": wx_cur.get("wind_speed"),
            "wind_gusts": wx_cur.get("gusts_max"),
            "precip_prob": wx_cur.get("precip_prob"),
            "uv_max": wx_cur.get("uv_max"),
            "cloud_cover": wx_cur.get("cloud_cover"),
        }
    else:
        rep["weather_current"] = None
    if notif_lang not in ("fr", "en"):
        notif_i18n.localize_evening_report(rep, notif_lang, cloud)
    elif cloud and cloud["total"] >= 80 and rep["badge_level"] in ("good", "maybe"):
        if resolved_lang == "en":
            rep["observation_tip"] += " ⚠️ Warning: overcast sky forecast, actual sighting will be difficult."
        else:
            rep["observation_tip"] += " ⚠️ Attention : le ciel prévu est couvert, l'observation réelle sera difficile."
    p_shift = await asyncio.to_thread(
        astro.prayer_times_shift_summary,
        req.latitude,
        req.longitude,
        d,
        off,
        req.prayer_method or "auto",
        req.country_code,
        resolved_lang,
    )
    rep["prayer_shift"] = p_shift
    return rep


@app.get("/prayers/pdf")
async def prayers_pdf(
    lat: float = Query(..., ge=-90, le=90),
    lon: float = Query(..., ge=-180, le=180),
    city: str = Query("Dakar"),
    country: str = Query("Sénégal"),
    country_code: Optional[str] = Query(None),
    utc_offset: Optional[float] = Query(None),
    date: Optional[str] = Query(None),
    prayer_method: str = Query("auto"),
    lang: str = Query("fr"),
):
    """
    Génère et télécharge un PDF coloré (1 page A4) contenant les horaires de prière du jour
    (Fajr en tête avec sa carte colorée, Lever, Dhuhr, Asr, Maghrib, Isha) + le calendrier complet du mois
    et l'évolution des horaires pour tous les 195 pays du monde.
    """
    d = _parse_date(date)
    off = _offset(utc_offset, lon)
    lcode = (lang or "fr").lower()[:2]
    astro_lang = "fr" if lcode == "fr" else "en"
    sched = await asyncio.to_thread(
        astro.monthly_prayer_schedule,
        lat,
        lon,
        d.year,
        d.month,
        off,
        prayer_method,
        country_code,
        astro_lang,
    )
    pdf_bytes = await asyncio.to_thread(
        prayer_pdf.generate_prayer_schedule_pdf,
        city=city,
        country=country,
        schedule=sched,
        today_date=d,
        lang=lcode,
    )
    safe_city = "".join(ch if ch.isalnum() else "_" for ch in city)[:32].strip("_") or "WeerWi"
    filename = f"WeerWi_Prieres_{safe_city}_{d.year}-{d.month:02d}.pdf"
    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={
            "Content-Disposition": f'attachment; filename="{filename}"',
            "X-WeerWi-PDF-Days": str(len(sched.get("days") or [])),
        },
    )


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


_QIBLA_LANDMARKS_CACHE: dict[tuple[float, float, str], tuple[float, dict]] = {}


def _geo_bearing_and_dist_m(lat1: float, lon1: float, lat2: float, lon2: float) -> tuple[float, int]:
    r1, r2 = math.radians(lat1), math.radians(lat2)
    dlat = r2 - r1
    dlon = math.radians(lon2 - lon1)
    y = math.sin(dlon) * math.cos(r2)
    x = math.cos(r1) * math.sin(r2) - math.sin(r1) * math.cos(r2) * math.cos(dlon)
    brg = (math.degrees(math.atan2(y, x)) + 360.0) % 360.0
    a = math.sin(dlat / 2) ** 2 + math.cos(r1) * math.cos(r2) * math.sin(dlon / 2) ** 2
    dist_m = int(round(6371000.0 * 2 * math.atan2(math.sqrt(a), math.sqrt(max(0.0, 1.0 - a)))))
    return brg, dist_m


_POI_CAT_LABELS: dict[str, dict[str, str]] = {
    "mosque": {"fr": "Mosquée", "en": "Mosque", "ar": "مسجد", "es": "Mezquita", "pt": "Mesquita", "de": "Moschee", "it": "Moschea", "tr": "Cami", "id": "Masjid", "ru": "Мечеть", "zh": "清真寺", "ja": "モスク", "ko": "모스크"},
    "pharmacy": {"fr": "Pharmacie", "en": "Pharmacy", "ar": "صيدلية", "es": "Farmacia", "pt": "Farmácia", "de": "Apotheke", "it": "Farmacia", "tr": "Eczane", "id": "Apotek", "ru": "Аптека", "zh": "药店", "ja": "薬局", "ko": "약국"},
    "bakery": {"fr": "Boulangerie", "en": "Bakery", "ar": "مخبز", "es": "Panadería", "pt": "Padaria", "de": "Bäckerei", "it": "Panificio", "tr": "Fırın", "id": "Toko Roti", "ru": "Пекарня", "zh": "面包房", "ja": "パン屋", "ko": "빵집"},
    "restaurant": {"fr": "Restaurant", "en": "Restaurant", "ar": "مطعم", "es": "Restaurante", "pt": "Restaurante", "de": "Restaurant", "it": "Ristorante", "tr": "Restoran", "id": "Restoran", "ru": "Ресторан", "zh": "餐厅", "ja": "レストラン", "ko": "식당"},
    "shop": {"fr": "Commerce", "en": "Market", "ar": "متجر", "es": "Comercio", "pt": "Mercado", "de": "Markt", "it": "Negozio", "tr": "Market", "id": "Toko", "ru": "Магазин", "zh": "超市", "ja": "スーパー", "ko": "마트"},
    "health": {"fr": "Clinique", "en": "Clinic", "ar": "عيادة", "es": "Clínica", "pt": "Clínica", "de": "Klinik", "it": "Clinica", "tr": "Hastane", "id": "Klinik", "ru": "Клиника", "zh": "医院", "ja": "病院", "ko": "병원"},
    "bank": {"fr": "Banque", "en": "Bank", "ar": "بنك", "es": "Banco", "pt": "Banco", "de": "Bank", "it": "Banca", "tr": "Banka", "id": "Bank", "ru": "Банк", "zh": "银行", "ja": "銀行", "ko": "은행"},
    "school": {"fr": "École", "en": "School", "ar": "مدرسة", "es": "Escuela", "pt": "Escola", "de": "Schule", "it": "Scuola", "tr": "Okul", "id": "Sekolah", "ru": "Школа", "zh": "学校", "ja": "学校", "ko": "학교"},
    "fuel": {"fr": "Station", "en": "Gas Station", "ar": "محطة وقود", "es": "Gasolinera", "pt": "Posto", "de": "Tankstelle", "it": "Stazione", "tr": "Akaryakıt", "id": "SPBU", "ru": "АЗС", "zh": "加油站", "ja": "ガソリンスタンド", "ko": "주유소"},
    "landmark": {"fr": "Repère", "en": "Landmark", "ar": "معلم", "es": "Lugar", "pt": "Referência", "de": "Wahrzeichen", "it": "Punto", "tr": "Nokta", "id": "Penanda", "ru": "Ориентир", "zh": "地标", "ja": "目印", "ko": "랜드마크"},
}

_POI_QUERIES_BY_LANG: dict[str, list[str]] = {
    "fr": ["mosquee", "pharmacie", "boulangerie", "restaurant", "clinique", "banque"],
    "en": ["mosque", "pharmacy", "bakery", "restaurant", "hospital", "supermarket"],
    "ar": ["مسجد", "صيدلية", "مخبز", "مطعم", "مستشفى", "بنك"],
    "es": ["mezquita", "farmacia", "panaderia", "restaurante", "hospital", "banco"],
    "pt": ["mesquita", "farmacia", "padaria", "restaurante", "hospital", "banco"],
    "de": ["moschee", "apotheke", "bäckerei", "restaurant", "krankenhaus", "bank"],
    "it": ["moschea", "farmacia", "panificio", "ristorante", "ospedale", "banca"],
    "tr": ["cami", "eczane", "fırın", "restoran", "hastane", "banka"],
    "id": ["masjid", "apotek", "roti", "restoran", "rumah sakit", "bank"],
    "ru": ["мечеть", "аптека", "пекарня", "ресторан", "больница", "банк"],
    "zh": ["清真寺", "药店", "面包", "餐厅", "医院", "银行"],
    "ja": ["モスク", "薬局", "パン", "レストラン", "病院", "銀行"],
    "ko": ["모스크", "약국", "빵집", "식당", "병원", "은행"],
}


def _classify_photon_poi(props: dict, lang: str = "fr") -> tuple[str, str, str, str] | None:
    l = (lang or "fr").lower()[:2]
    val = (props.get("osm_value") or "").lower()
    key = (props.get("osm_key") or "").lower()
    name_l = (props.get("name") or "").lower()

    def _lbl(cat: str) -> str:
        m = _POI_CAT_LABELS.get(cat, {})
        return m.get(l, m.get("en", cat))

    if val == "place_of_worship" or any(k in name_l for k in ("mosqu", "masjid", "mezquit", "moschee", "moschea", "cami", "جامع", "مسجد", "мечет", "清真寺", "モスク", "모스크")):
        return ("mosque", "🕌", "#10B981", _lbl("mosque"))
    if val == "pharmacy" or any(k in name_l for k in ("pharmac", "farmac", "apothek", "eczane", "apotek", "صيدل", "аптек", "药店", "薬局", "약국")):
        return ("pharmacy", "💊", "#EF4444", _lbl("pharmacy"))
    if val == "bakery" or any(k in name_l for k in ("boulanger", "patisser", "bakery", "panader", "padaria", "bäcker", "panific", "fırın", "roti", "مخبز", "пекарн", "面包", "パン", "빵집")):
        return ("bakery", "🥖", "#F59E0B", _lbl("bakery"))
    if val in ("restaurant", "cafe", "fast_food", "bar", "food_court") or any(k in name_l for k in ("restaur", "restoran", "ristoran", "café", "cafe", "dibiterie", "grill", "مطعم", "ресторан", "餐厅", "レストラン", "식당")):
        return ("restaurant", "🍽️", "#F97316", _lbl("restaurant"))
    if val in ("supermarket", "convenience", "mall", "marketplace", "butcher", "department_store", "greengrocer") or key == "shop":
        return ("shop", "🛒", "#3B82F6", _lbl("shop"))
    if val in ("hospital", "clinic", "doctors", "dentist") or any(k in name_l for k in ("cliniqu", "hopital", "hôpital", "hospital", "clínic", "klinik", "krankenhaus", "ospedale", "hastane", "rumah sakit", "مستشف", "عياد", "больниц", "医院", "病院", "병원")):
        return ("health", "🏥", "#EC4899", _lbl("health"))
    if val in ("bank", "atm") or any(k in name_l for k in ("banque", "bank", "banco", "banca", "بنك", "банк", "银行", "銀行", "은행")):
        return ("bank", "🏦", "#06B6D4", _lbl("bank"))
    if val in ("school", "college", "university", "kindergarten") or any(k in name_l for k in ("école", "ecole", "lycée", "institut", "school", "escuela", "escola", "schule", "scuola", "okul", "sekolah", "مدرس", "школ", "学校", "학교")):
        return ("school", "🏫", "#8B5CF6", _lbl("school"))
    if val == "fuel" or any(k in name_l for k in ("station", "total", "shell", "elton", "gasolin", "tankstell")):
        return ("fuel", "⛽", "#64748B", _lbl("fuel"))
    if val in ("park", "square", "monument", "townhall", "stadium", "post_office"):
        return ("landmark", "📍", "#0EA5E9", _lbl("landmark"))
    return None


def _format_qibla_landmark_guidance(lm: dict | None, street: str, lang: str) -> str:
    l = (lang or "fr").lower()[:2]
    if lm:
        icon = lm["icon"]
        name = lm["name"]
        dist = lm["distance_m"]
        delta = lm["qibla_delta_deg"]
        if abs(delta) <= 20.0:
            tpl = {
                "fr": f"Depuis votre position, votre Qibla est en direction de {icon} {name} (à {dist} m)",
                "en": f"From your position, your Qibla is directly toward {icon} {name} ({dist} m away)",
                "ar": f"من موقعك الحالي، اتجاه القبلة مباشرة نحو {icon} {name} (على بُعد {dist} م)",
                "es": f"Desde tu posición, la Qibla está en dirección a {icon} {name} (a {dist} m)",
                "pt": f"Da sua posição, a Qibla está na direção de {icon} {name} (a {dist} m)",
                "de": f"Von Ihrem Standort aus zeigt die Qibla Richtung {icon} {name} ({dist} m)",
                "it": f"Dalla tua posizione, la Qibla è in direzione di {icon} {name} (a {dist} m)",
                "tr": f"Konumunuzdan Kıble doğrudan {icon} {name} yönündedir ({dist} m)",
                "id": f"Dari posisi Anda, arah Kiblat lurus menuju {icon} {name} ({dist} m)",
                "ru": f"От вашего места Кибла направлена к {icon} {name} ({dist} м)",
                "zh": f"从您当前位置出发，麦加朝向正对 {icon} {name}（距 {dist} 米）",
                "ja": f"現在地からのキブラは {icon} {name}（{dist}m先）の方向です",
                "ko": f"현재 위치에서 키블라는 {icon} {name}({dist}m) 방향입니다",
            }
            return tpl.get(l, tpl["en"])
        # Landmark légèrement à droite (delta > 0) -> Qibla juste à sa gauche ; sinon juste à sa droite
        if delta > 0:
            tpl = {
                "fr": f"Regardez vers {icon} {name} ({dist} m) : votre Qibla est juste à sa gauche",
                "en": f"Look toward {icon} {name} ({dist} m): your Qibla is just to its left",
                "ar": f"انظر باتجاه {icon} {name} ({dist} م): القبلة إلى يساره قليلاً",
                "es": f"Mira hacia {icon} {name} ({dist} m): la Qibla está justo a su izquierda",
                "pt": f"Olhe para {icon} {name} ({dist} m): a Qibla está logo à esquerda",
                "de": f"Schauen Sie Richtung {icon} {name} ({dist} m): Qibla liegt leicht links",
                "it": f"Guarda verso {icon} {name} ({dist} m): la Qibla è subito a sinistra",
                "tr": f"{icon} {name} ({dist} m) yönüne bakın: Kıble hemen solundadır",
                "id": f"Hadap ke {icon} {name} ({dist} m): Kiblat tepat di sebelah kirinya",
                "ru": f"Посмотрите на {icon} {name} ({dist} м): Кибла чуть левее",
                "zh": f"面向 {icon} {name}（{dist}米）：朝向在其左侧一点",
                "ja": f"{icon} {name}（{dist}m）を向くと、キブラはすぐ左です",
                "ko": f"{icon} {name}({dist}m)을 바라보면 키블라는 바로 왼쪽입니다",
            }
            return tpl.get(l, tpl["en"])
        tpl = {
            "fr": f"Regardez vers {icon} {name} ({dist} m) : votre Qibla est juste à sa droite",
            "en": f"Look toward {icon} {name} ({dist} m): your Qibla is just to its right",
            "ar": f"انظر باتجاه {icon} {name} ({dist} م): القبلة إلى يمينه قليلاً",
            "es": f"Mira hacia {icon} {name} ({dist} m): la Qibla está justo a su derecha",
            "pt": f"Olhe para {icon} {name} ({dist} m): a Qibla está logo à direita",
            "de": f"Schauen Sie Richtung {icon} {name} ({dist} m): Qibla liegt leicht rechts",
            "it": f"Guarda verso {icon} {name} ({dist} m): la Qibla è subito a destra",
            "tr": f"{icon} {name} ({dist} m) yönüne bakın: Kıble hemen sağındadır",
            "id": f"Hadap ke {icon} {name} ({dist} m): Kiblat tepat di sebelah kanannya",
            "ru": f"Посмотрите на {icon} {name} ({dist} м): Кибла чуть правее",
            "zh": f"面向 {icon} {name}（{dist}米）：朝向在其右侧一点",
            "ja": f"{icon} {name}（{dist}m）を向くと、キブラはすぐ右です",
            "ko": f"{icon} {name}({dist}m)을 바라보면 키블라는 바로 오른쪽입니다",
        }
        return tpl.get(l, tpl["en"])

    if street:
        tpl_s = {
            "fr": f"Depuis {street}, suivez le trait vert directement vers la Kaaba (La Mecque).",
            "en": f"From {street}, follow the green line straight toward the Kaaba (Makkah).",
            "ar": f"من {street}، اتبع الخط الأخضر مباشرة نحو الكعبة المشرفة (مكة).",
            "es": f"Desde {street}, sigue la línea verde directamente hacia la Kaaba (La Meca).",
            "pt": f"A partir de {street}, siga a linha verde direto para a Caaba (Meca).",
            "de": f"Folgen Sie ab {street} der grünen Linie direkt zur Kaaba (Mekka).",
            "it": f"Da {street}, segui la linea verde direttamente verso la Kaaba (La Mecca).",
            "tr": f"{street} konumundan yeşil çizgiyi doğrudan Kâbe’ye (Mekke) takip edin.",
            "id": f"Dari {street}, ikuti garis hijau langsung menuju Ka’bah (Makkah).",
            "ru": f"От {street} следуйте по зелёной линии прямо к Каабе (Мекка).",
            "zh": f"从 {street} 出发，沿绿线直指麦加天房（克尔白）。",
            "ja": f"{street} から緑のラインに沿ってメッカ（カアバ）の方角を向いてください。",
            "ko": f"{street}에서 녹색 선을 따라 메카(카바) 방향을 확인하세요.",
        }
        return tpl_s.get(l, tpl_s["en"])
    tpl_d = {
        "fr": "Votre rue exacte au centre — suivez le trait vert directement vers la Kaaba (La Mecque).",
        "en": "Your exact street at center — follow the green line straight to the Kaaba (Makkah).",
        "ar": "موقعك الدقيق في المركز — اتبع الخط الأخضر مباشرة نحو الكعبة المشرفة (مكة).",
        "es": "Tu calle en el centro — sigue la línea verde directamente hacia la Kaaba (La Meca).",
        "pt": "Sua rua no centro — siga a linha verde direto para a Caaba (Meca).",
        "de": "Ihre Straße in der Mitte — folgen Sie der grünen Linie direkt zur Kaaba (Mekka).",
        "it": "La tua strada al centro — segui la linea verde direttamente verso la Kaaba (La Mecca).",
        "tr": "Sokağınız merkezde — yeşil çizgiyi doğrudan Kâbe’ye (Mekke) takip edin.",
        "id": "Jalan Anda di tengah — ikuti garis hijau langsung menuju Ka’bah (Makkah).",
        "ru": "Ваша улица в центре — следуйте по зелёной линии прямо к Каабе (Мекка).",
        "zh": "您的位置在中心 — 沿绿线直指麦加天房（克尔白）。",
        "ja": "現在地が中心です — 緑のラインの方向がメッカ（カアバ）です。",
        "ko": "현재 위치가 중앙입니다 — 녹색 선을 따라 메카(카바) 방향을 확인하세요.",
    }
    return tpl_d.get(l, tpl_d["en"])


@app.get("/qibla/landmarks")
async def qibla_landmarks(
    lat: float = Query(..., ge=-90, le=90),
    lon: float = Query(..., ge=-180, le=180),
    lang: str = Query("fr"),
):
    """
    Récupère les vrais lieux proches du quartier (mosquées, pharmacies, boulangeries, restaurants,
    commerces, cliniques, écoles, banques) autour de la position GPS et identifie le repère
    le plus proche aligné sur la direction exacte de la Qibla (La Mecque).
    """
    lcode = (lang or "fr").lower()[:2]
    is_en = lcode != "fr"
    ckey = (round(lat, 4), round(lon, 4), lcode)
    now_ts = time.time()
    cached = _QIBLA_LANDMARKS_CACHE.get(ckey)
    if cached and (now_ts - cached[0]) < 1800:
        return cached[1]

    qibla_deg, qibla_m = _geo_bearing_and_dist_m(lat, lon, 21.4225, 39.8262)
    bbox = f"{lon - 0.011:.5f},{lat - 0.011:.5f},{lon + 0.011:.5f},{lat + 0.011:.5f}"
    headers = {"User-Agent": "WeerWi/6.5 (https://weerwi.app)"}

    async def _photon_reverse(client: httpx.AsyncClient):
        try:
            r = await client.get(
                "https://photon.komoot.io/reverse",
                params={"lat": f"{lat:.6f}", "lon": f"{lon:.6f}", "radius": 0.9, "limit": 35},
                headers=headers,
                timeout=4.5,
            )
            if r.status_code == 200:
                return r.json().get("features") or []
        except Exception:
            pass
        return []

    async def _photon_query(client: httpx.AsyncClient, q: str, osm_tag: str | None = None):
        try:
            params = {"q": q, "lat": f"{lat:.6f}", "lon": f"{lon:.6f}", "bbox": bbox, "limit": 8}
            if osm_tag:
                params["osm_tag"] = osm_tag
            r = await client.get("https://photon.komoot.io/api/", params=params, headers=headers, timeout=4.5)
            if r.status_code == 200:
                return r.json().get("features") or []
        except Exception:
            pass
        return []

    # 4 requêtes parallèles optimisées dans la langue du pays (13 langues mondiales — rapide et sans surcharge Photon)
    local_terms = _POI_QUERIES_BY_LANG.get(lcode, _POI_QUERIES_BY_LANG["en"])[:4]
    queries = [(term, None) for term in local_terms]

    async with httpx.AsyncClient() as client:
        batches = await asyncio.gather(
            _photon_reverse(client),
            *[_photon_query(client, q, tag) for q, tag in queries],
        )

    reverse_feats = batches[0]
    street_name = ""
    for f in reverse_feats:
        p = f.get("properties") or {}
        if p.get("osm_key") == "highway" and p.get("name"):
            sub = p.get("district") or p.get("locality") or p.get("city") or ""
            street_name = f"{p['name']}, {sub}" if sub and sub.lower() not in p["name"].lower() else p["name"]
            break
    if not street_name and reverse_feats:
        p0 = reverse_feats[0].get("properties") or {}
        street_name = p0.get("street") or p0.get("district") or p0.get("locality") or p0.get("city") or ""

    seen_names: set[str] = set()
    landmarks = []
    for batch in batches:
        for f in batch:
            props = f.get("properties") or {}
            coords = (f.get("geometry") or {}).get("coordinates") or []
            if len(coords) < 2:
                continue
            el_lon, el_lat = float(coords[0]), float(coords[1])
            raw_name = (props.get("name") or "").strip()
            if not raw_name:
                continue
            cls = _classify_photon_poi(props, lang=lcode)
            if not cls:
                continue
            cat_key, icon, color_hex, cat_label = cls
            brg, dist_m = _geo_bearing_and_dist_m(lat, lon, el_lat, el_lon)
            if dist_m > 950:
                continue
            dedup_key = f"{cat_key}:{raw_name.lower()}:{round(el_lat, 4)}:{round(el_lon, 4)}"
            if dedup_key in seen_names:
                continue
            seen_names.add(dedup_key)
            delta = ((brg - qibla_deg + 540.0) % 360.0) - 180.0
            landmarks.append({
                "name": raw_name[:34],
                "category": cat_key,
                "category_label": cat_label,
                "icon": icon,
                "color": color_hex,
                "lat": round(el_lat, 6),
                "lon": round(el_lon, 6),
                "distance_m": dist_m,
                "bearing_deg": round(brg, 1),
                "qibla_delta_deg": round(delta, 1),
                "on_qibla_line": abs(delta) <= 24.0,
            })

    # Priorité aux lieux alignés sur la Qibla puis diversité (mosquées, pharmacies, boulangeries, restos) les plus proches
    landmarks.sort(key=lambda x: (0 if x["on_qibla_line"] else 1, x["distance_m"]))
    landmarks = landmarks[:24]

    # Sélectionne le meilleur repère réel (avec un vrai nom distinctif) pour guider l'utilisateur vers La Mecque
    generic_names = {"restaurant", "pharmacie", "pharmacy", "boulangerie", "bakery", "mosquée", "mosque", "commerce"}
    named_candidates = [x for x in landmarks if x["distance_m"] >= 15]
    distinct_candidates = [x for x in named_candidates if x["name"].lower() not in generic_names] or named_candidates
    aligned_pool = [x for x in distinct_candidates if abs(x["qibla_delta_deg"]) <= 24.0]
    near_pool = [x for x in distinct_candidates if abs(x["qibla_delta_deg"]) <= 55.0]
    best_lm = None
    if aligned_pool:
        best_lm = min(aligned_pool, key=lambda x: abs(x["qibla_delta_deg"]) * 3.5 + x["distance_m"] * 0.25)
    elif near_pool:
        best_lm = min(near_pool, key=lambda x: abs(x["qibla_delta_deg"]) * 4.5 + x["distance_m"] * 0.2)
    elif distinct_candidates:
        best_lm = min(distinct_candidates, key=lambda x: abs(x["qibla_delta_deg"]))

    res = {
        "qibla_deg": round(qibla_deg, 1),
        "distance_km": round(qibla_m / 1000.0),
        "street": street_name,
        "qibla_landmark": best_lm,
        "qibla_guidance": _format_qibla_landmark_guidance(best_lm, street_name, lcode),
        "landmarks": landmarks,
        "count": len(landmarks),
    }
    _QIBLA_LANDMARKS_CACHE[ckey] = (now_ts, res)
    return res


@app.get("/health")
def health():
    return {"status": "ok", "version": app.version}


@app.get("/privacy", response_class=HTMLResponse)
def privacy_policy(lang: str = Query("fr")):
    is_en = lang.lower().startswith("en")
    title = "WeerWi — Privacy Policy" if is_en else "WeerWi — Politique de Confidentialité"
    body = (
        """
        <h1>WeerWi — Privacy Policy</h1>
        <p><strong>Effective date:</strong> December 2026</p>
        <h2>1. Location Data (GPS)</h2>
        <p>WeerWi uses your approximate or precise GPS coordinates solely to compute exact local lunar ephemeris (NASA JPL DE421), sunset/moonset times, country regions, and real-time weather alerts. Your coordinates are never sold or shared with advertisers.</p>
        <h2>2. Optional User Account</h2>
        <p>You can use WeerWi without creating an account. If you create an account (phone or email), we store only your chosen identifier, name, and notification preferences to deliver scientific alerts and certified PDF bulletins.</p>
        <h2>3. Notifications & Third-Party Services</h2>
        <p>Weather telemetry is fetched from Open-Meteo and geographic place names from GeoNames/Open-Meteo Geocoding. Push notifications use Firebase Cloud Messaging / APNs.</p>
        <h2>4. Account Deletion Rights</h2>
        <p>You can permanently delete your account and all associated subscription data at any time directly inside the WeerWi app (Profile → Delete My Account).</p>
        """
        if is_en
        else """
        <h1>WeerWi — Politique de Confidentialité</h1>
        <p><strong>Date d’entrée en vigueur :</strong> Décembre 2026</p>
        <h2>1. Données de localisation (GPS)</h2>
        <p>WeerWi utilise votre position GPS uniquement pour calculer vos éphémérides lunaires locales exactes (NASA JPL DE421), les horaires du coucher du Soleil/Lune, les régions de votre pays et vos alertes météorologiques en direct. Vos coordonnées ne sont jamais revendues ni partagées à des fins publicitaires.</p>
        <h2>2. Compte utilisateur facultatif</h2>
        <p>Vous pouvez utiliser WeerWi sans créer de compte. Si vous créez un compte (téléphone ou e-mail), nous conservons uniquement votre identifiant, votre nom et vos préférences d’alertes pour délivrer vos notifications scientifiques et bulletins PDF.</p>
        <h2>3. Notifications & Services tiers</h2>
        <p>Les données météorologiques proviennent d’Open-Meteo et la géolocalisation de localités de GeoNames / Open-Meteo Geocoding. Les notifications push utilisent Firebase Cloud Messaging / APNs.</p>
        <h2>4. Droit à la suppression du compte</h2>
        <p>Vous pouvez supprimer définitivement votre compte et toutes vos données d’abonnement à tout moment directement dans l’application WeerWi (Profil → Supprimer mon compte).</p>
        """
    )
    return HTMLResponse(
        f"<!DOCTYPE html><html lang='{'en' if is_en else 'fr'}'><head><meta charset='utf-8'>"
        f"<meta name='viewport' content='width=device-width,initial-scale=1'><title>{title}</title>"
        "<style>body{font-family:'Segoe UI',Arial,sans-serif;max-width:760px;margin:32px auto;padding:0 18px;"
        "background:#080B1E;color:#EEF1FF;line-height:1.65;}h1,h2{color:#FFD56B;}a{color:#5CE1E6;}</style>"
        f"</head><body>{body}</body></html>"
    )


@app.get("/terms", response_class=HTMLResponse)
def terms_of_service(lang: str = Query("fr")):
    is_en = lang.lower().startswith("en")
    title = "WeerWi — Terms of Service" if is_en else "WeerWi — Conditions d’Utilisation"
    body = (
        """
        <h1>WeerWi — Terms of Service</h1>
        <h2>1. Scientific Purpose</h2>
        <p>WeerWi provides astronomical calculations based on NASA JPL DE421 ephemerides and international Yallop (1997) & Odeh (2004) lunar crescent visibility criteria, alongside live weather forecasts.</p>
        <h2>2. Official Religious Announcements</h2>
        <p>Astronomical visibility calculations are scientific decision-support tools. Official starts of Islamic months (Ramadan, Eid al-Fitr, Eid al-Adha) remain under the authority of each country's official religious committees.</p>
        <h2>3. Community Sighting Reports</h2>
        <p>Users submitting crescent sightings agree to provide accurate location and observation data. Reports are automatically cross-checked against astronomical physics.</p>
        """
        if is_en
        else """
        <h1>WeerWi — Conditions d’Utilisation</h1>
        <h2>1. Vocation scientifique</h2>
        <p>WeerWi fournit des calculs astronomiques basés sur les éphémérides NASA JPL DE421 et les critères internationaux de Yallop (1997) et d’Odeh (2004), ainsi que des prévisions météorologiques en direct.</p>
        <h2>2. Annonces officielles des mois lunaires</h2>
        <p>Les calculs scientifiques constituent un outil d’aide à l’observation. L’annonce officielle du début des mois lunaires (Ramadan, Korité / Aïd el-Fitr, Tabaski / Aïd el-Adha) relève des autorités et commissions nationales compétentes de chaque pays.</p>
        <h2>3. Signalements communautaires</h2>
        <p>Les utilisateurs déclarant une observation du croissant s’engagent à fournir des informations sincères. Chaque signalement est automatiquement confronté aux lois de la mécanique céleste.</p>
        """
    )
    return HTMLResponse(
        f"<!DOCTYPE html><html lang='{'en' if is_en else 'fr'}'><head><meta charset='utf-8'>"
        f"<meta name='viewport' content='width=device-width,initial-scale=1'><title>{title}</title>"
        "<style>body{font-family:'Segoe UI',Arial,sans-serif;max-width:760px;margin:32px auto;padding:0 18px;"
        "background:#080B1E;color:#EEF1FF;line-height:1.65;}h1,h2{color:#FFD56B;}a{color:#5CE1E6;}</style>"
        f"</head><body>{body}</body></html>"
    )


# Application Flutter Web servie à la racine
web_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "flutter", "build", "web"))
if os.path.exists(web_dir):
    app.mount("/", StaticFiles(directory=web_dir, html=True), name="static")
