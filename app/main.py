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
import hilal_vision
import lunar_months_guide
import notif_i18n
import prayer_pdf
import push_service
import security
import spiritual_alerts
from routers import hilal_camera as hilal_camera_router
from routers import legal as legal_router
from routers import observatory_3d as observatory_3d_router
from routers import qibla_poi as qibla_poi_router

# Initialisation optionnelle de Sentry en production (uniquement si SENTRY_DSN est configuré)
_SENTRY_DSN = os.environ.get("SENTRY_DSN", "").strip()
if _SENTRY_DSN:
    try:
        import sentry_sdk  # type: ignore
        sentry_sdk.init(dsn=_SENTRY_DSN, traces_sample_rate=0.1, environment=os.environ.get("WEERWI_ENV", "production"))
    except Exception:
        pass

# Cache en mémoire des localités découvertes en direct par région pour les 195 pays du monde
_LIVE_REGION_LOCALITIES_CACHE: dict[tuple[str, str, str], list[dict]] = {}
# Protection anti-abus (Rate Limiter en mémoire par IP et route)
_RATE_BUCKETS: dict[tuple[str, str], deque] = defaultdict(deque)


def _check_rate_limit(request: Request, bucket: str, max_calls: int, window_sec: int = 60) -> None:
    ip = (request.client.host if request.client else "unknown")
    now = time.monotonic()
    if len(_RATE_BUCKETS) > 2000:
        _RATE_BUCKETS.clear()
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
    version="8.1.0",
    lifespan=_lifespan,
)

app.include_router(legal_router.router)
app.include_router(observatory_3d_router.router)
app.include_router(qibla_poi_router.router)
app.include_router(hilal_camera_router.router)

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
    ckey = f"om_clouds:{round(lat, 2)}:{round(lon, 2)}:{d0.isoformat()}:{d1.isoformat()}"
    series = db.cache_get(ckey)
    if not isinstance(series, dict):
        try:
            r = await client.get("https://api.open-meteo.com/v1/forecast", params={
                "latitude": lat, "longitude": lon, "hourly": "cloud_cover,cloud_cover_low",
                "start_date": d0.isoformat(), "end_date": d1.isoformat(), "timezone": "GMT",
            }, timeout=8)
            if r.status_code != 200:
                return {}
            h = r.json().get("hourly", {})
            series = {t_k: [c_t, c_l] for t_k, c_t, c_l in zip(h.get("time", []), h.get("cloud_cover", []), h.get("cloud_cover_low", []))}
            if series:
                db.cache_set(ckey, series, ttl_seconds=1200)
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

    # 1-quater. Diffusion nationale des photos Hilal vérifiées du pays (notification avec photo intégrée)
    country_photos = await asyncio.to_thread(db.list_hilal_photos, cc_u, 2)
    if country_photos:
        cp = country_photos[0]
        alerts.insert(0, {
            "id": f"hilal_photo_{cp['photo_id']}",
            "category": "hilal_photo_broadcast",
            "country_code": cc_u,
            "lang": notif_lang,
            "lang_name": lang_name,
            "rtl": is_rtl,
            "level": "good",
            "title": (
                f"📸 Crescent Photographed in {cp['city']}!"
                if is_en else
                f"📸 Croissant photographié à {cp['city']} !"
            ),
            "body": cp.get("reason", ""),
            "photo_url": cp["photo_url"],
            "photo_record": cp,
            "date": cp["date_iso"],
        })

    # 1-ter. Notification spirituelle courte du mois lunaire en cours / à venir (rang en Islam, Jours Blancs, lundis/jeudis)
    lm_guide = await asyncio.to_thread(
        lunar_months_guide.compute_lunar_month_guide, d, off, astro_lang, notif_lang
    )
    lm_notif = lm_guide["notification"]
    alerts.insert(0, {
        "id": f"lunar_month_guide_{lm_guide['hijri_year']}_{lm_guide['hijri_month']}",
        "category": "lunar_month_spirituality",
        "country_code": cc_u,
        "lang": notif_lang,
        "lang_name": lang_name,
        "rtl": is_rtl,
        "level": "good",
        "title": lm_notif["short_title"],
        "body": lm_notif["short_body"],
        "date": d.isoformat(),
        "guide": lm_guide,
    })

    # 1-bis. Invitation interactive vers l'Observatoire Astronomique 3D (195 pays, 13 langues, clic -> onglet 3D)
    illum_val = round(float(evening_rep.get("illumination") or 0.0), 1)
    obs3d_title, obs3d_body = notif_i18n.observatory_3d_notification(
        notif_lang, weather_bundle.get("flag", "🌍"), city, illum_val
    )
    alerts.insert(0, {
        "id": f"observatory_3d_invite_{d.isoformat()}",
        "category": "observatory_3d_invite",
        "action_tab": 4,
        "country_code": cc_u,
        "lang": notif_lang,
        "lang_name": lang_name,
        "rtl": is_rtl,
        "level": "good",
        "title": obs3d_title,
        "body": obs3d_body,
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
async def auth_login(req: LoginRequest, request: Request):
    """Enregistre un nouveau compte ou vérifie strictement le mot de passe d'un compte existant, puis émet un JWT HS256."""
    _check_rate_limit(request, "login", max_calls=12, window_sec=60)
    key = req.contact.strip().lower()
    if not key:
        raise HTTPException(400, "Contact manquant.")
    ok, user = db.authenticate_or_register_user(
        contact=key,
        password=req.password,
        first_name=req.first_name,
        last_name=req.last_name,
        channel=req.channel,
        country_code=req.country_code,
    )
    if not ok or user is None:
        raise HTTPException(401, "Identifiant ou mot de passe incorrect.")
    token = security.create_access_token(key, extra={"channel": req.channel})
    return {"authenticated": True, "user": user, "access_token": token, "token_type": "bearer"}


@app.delete("/auth/account")
async def auth_delete_account(req: DeleteAccountRequest, request: Request):
    """Suppression définitive du compte et de ses abonnements (contrôle JWT obligatoire)."""
    key = req.contact.strip().lower()
    if not key:
        raise HTTPException(400, "Contact manquant.")
    auth_hdr = request.headers.get("authorization", "").strip()
    if not auth_hdr.lower().startswith("bearer "):
        raise HTTPException(401, "Authentification Bearer requise pour supprimer ce compte.")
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
    rep["lunar_month_guide"] = await asyncio.to_thread(
        lunar_months_guide.compute_lunar_month_guide, d, off, resolved_lang, notif_lang
    )
    cc_eff = (req.country_code or "SN").strip().upper()
    rep["hilal_camera_window"] = await asyncio.to_thread(hilal_vision.compute_ramadan_camera_window, d, off)
    rep["country_hilal_photos"] = await asyncio.to_thread(db.list_hilal_photos, cc_eff, 5)
    rep["smart_alerts"] = await asyncio.to_thread(
        spiritual_alerts.compute_smart_alerts_bundle,
        lat=req.latitude,
        lon=req.longitude,
        d=d,
        off=off,
        country_code=cc_eff,
        city=rep.get("city") or cc_eff,
        evening_report=rep,
        lunar_guide=rep["lunar_month_guide"],
        lang=resolved_lang,
    )
    return rep


@app.get("/smart-alerts")
async def smart_alerts_endpoint(
    lat: float = Query(14.6937),
    lon: float = Query(-17.4441),
    date: Optional[str] = None,
    utc_offset: Optional[float] = None,
    country_code: str = Query("SN"),
    city: str = Query("Dakar"),
    lang: Optional[str] = Query("fr"),
):
    """Alertes spirituelles & astronomiques automatiques : Joumou'a, Fenêtre Hilal, Suhoor/Iftar Ramadan, Éclipses."""
    d = _parse_date(date)
    off = _offset(utc_offset, lon)
    resolved_lang = astro.resolve_lang(lang, country_code)
    ev = await asyncio.to_thread(astro.evening_report, lat, lon, d, off, resolved_lang, "auto", country_code)
    return await asyncio.to_thread(
        spiritual_alerts.compute_smart_alerts_bundle,
        lat=lat,
        lon=lon,
        d=d,
        off=off,
        country_code=country_code.upper(),
        city=city,
        evening_report=ev,
        lang=resolved_lang,
    )


@app.get("/lunar-month/guide")
async def lunar_month_guide_endpoint(
    date: Optional[str] = None,
    utc_offset: Optional[float] = None,
    lon: float = Query(-17.4441),
    country_code: str = Query("SN"),
    lang: Optional[str] = Query("fr"),
):
    """Dossier spirituel complet du mois lunaire en cours et calendrier des notifications automatiques (12 mois, 195 pays)."""
    d = _parse_date(date)
    off = _offset(utc_offset, lon)
    resolved_lang = astro.resolve_lang(lang, country_code)
    notif_lang = notif_i18n.country_notification_lang(country_code, lang)
    return await asyncio.to_thread(
        lunar_months_guide.compute_lunar_month_guide, d, off, resolved_lang, notif_lang
    )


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


# Application Flutter Web servie à la racine
web_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "flutter", "build", "web"))
if os.path.exists(web_dir):
    app.mount("/", StaticFiles(directory=web_dir, html=True), name="static")
