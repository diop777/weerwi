"""
WeerWi — Routes légales (RGPD / App Store / Play Store), app-ads.txt, santé serveur,
configuration dynamique des tuiles cartographiques et télémétrie open-source des crashs.
"""
import os
from typing import Any

from fastapi import APIRouter, Query
from fastapi.responses import HTMLResponse, PlainTextResponse
from pydantic import BaseModel

import db

router = APIRouter()

APP_VERSION = "8.0.0"


class ClientErrorReport(BaseModel):
    platform: str = "unknown"
    app_version: str = ""
    error_type: str = "exception"
    message: str
    stack_trace: str = ""
    context: dict[str, Any] | None = None


@router.get("/health")
def health():
    return {"status": "ok", "version": APP_VERSION}


@router.get("/health/detailed")
def health_detailed():
    engine = db.db_engine_info()
    return {
        "status": "ok",
        "version": APP_VERSION,
        "database": engine,
        "sentry_enabled": bool(os.environ.get("SENTRY_DSN", "").strip()),
        "admob_app_ads_configured": bool(os.environ.get("ADMOB_PUBLISHER_ID", "").strip()),
        "custom_map_tiles": bool(os.environ.get("WEERWI_PLAN_TILE_URL", "").strip()),
    }


@router.get("/config/client")
def client_runtime_config():
    """
    Configuration dynamique envoyée à l'application Flutter (permet de changer de fournisseur
    de tuiles cartographiques en production sans republier l'APK/IPA).
    """
    plan_tile = (
        os.environ.get("WEERWI_PLAN_TILE_URL", "").strip()
        or "https://a.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png"
    )
    fallback_tile = (
        os.environ.get("WEERWI_FALLBACK_TILE_URL", "").strip()
        or "https://tile.openstreetmap.org/{z}/{x}/{y}.png"
    )
    sat_tile = (
        os.environ.get("WEERWI_SAT_TILE_URL", "").strip()
        or "https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}"
    )
    return {
        "api_version": APP_VERSION,
        "tiles": {
            "plan": plan_tile,
            "fallback": fallback_tile,
            "satellite": sat_tile,
        },
        "ads": {
            "search_interstitial_every": 2,
            "search_interstitial_cooldown_sec": 60,
            "tab_interstitial_cooldown_sec": 120,
        },
    }


@router.post("/telemetry/error")
def report_client_error(payload: ClientErrorReport):
    """Enregistre les erreurs non gérées de l'application Flutter (suivi de crashs open-source)."""
    res = db.log_client_error(
        platform=payload.platform,
        app_version=payload.app_version,
        error_type=payload.error_type,
        message=payload.message,
        stack_trace=payload.stack_trace,
        context=payload.context,
    )
    return res


@router.get("/app-ads.txt", response_class=PlainTextResponse)
def app_ads_txt():
    """Fichier IAB app-ads.txt requis par Google AdMob pour autoriser la monétisation."""
    pub_id = os.environ.get("ADMOB_PUBLISHER_ID", "").strip()
    if pub_id:
        clean_pub = pub_id if pub_id.startswith("pub-") else f"pub-{pub_id}"
        return PlainTextResponse(f"google.com, {clean_pub}, DIRECT, f08c47fec0942fa0\n")
    return PlainTextResponse(
        "# WeerWi app-ads.txt — définir ADMOB_PUBLISHER_ID=pub-XXXXXXXXXXXXXXXX sur le serveur\n"
    )


@router.get("/privacy", response_class=HTMLResponse)
def privacy_policy(lang: str = Query("fr")):
    is_en = lang.lower().startswith("en")
    title = "WeerWi — Privacy Policy" if is_en else "WeerWi — Politique de Confidentialité"
    body = (
        """
        <h1>WeerWi — Privacy Policy</h1>
        <p><strong>Effective date:</strong> December 2026</p>
        <h2>1. Location Data (GPS)</h2>
        <p>WeerWi uses your approximate or precise GPS coordinates solely to compute exact local lunar ephemeris (NASA JPL DE421), prayer times, Qibla direction, nearby neighborhood landmarks, and live weather alerts. Your exact GPS coordinates are never sold.</p>
        <h2>2. Optional User Account</h2>
        <p>You can use WeerWi without creating an account. If you create an account (phone or email), we store only your chosen identifier, name, and notification preferences to deliver scientific alerts and certified PDF bulletins.</p>
        <h2>3. Advertising & GDPR Consent (Google AdMob)</h2>
        <p>The free version of WeerWi displays ads served by Google AdMob. In the EEA, UK, and Switzerland, WeerWi requests your consent via Google's User Messaging Platform (UMP) before serving personalized ads. You may review or change your advertising consent at any time inside Profile → Privacy & Ad Preferences.</p>
        <h2>4. Notifications & Third-Party Services</h2>
        <p>Weather telemetry is fetched from Open-Meteo and map/place data from OpenStreetMap / Photon / Carto. Push notifications use Firebase Cloud Messaging / APNs. Non-personal crash diagnostics may be collected to improve app stability.</p>
        <h2>5. Account Deletion Rights</h2>
        <p>You can permanently delete your account and all associated subscription data at any time directly inside the WeerWi app (Profile → Delete My Account).</p>
        """
        if is_en
        else """
        <h1>WeerWi — Politique de Confidentialité</h1>
        <p><strong>Date d’entrée en vigueur :</strong> Décembre 2026</p>
        <h2>1. Données de localisation (GPS)</h2>
        <p>WeerWi utilise votre position GPS uniquement pour calculer vos éphémérides lunaires exactes (NASA JPL DE421), vos horaires de prière, votre direction de la Qibla, les repères de votre quartier et vos alertes météo. Vos coordonnées GPS précises ne sont jamais revendues.</p>
        <h2>2. Compte utilisateur facultatif</h2>
        <p>Vous pouvez utiliser WeerWi sans créer de compte. Si vous créez un compte (téléphone ou e-mail), nous conservons uniquement votre identifiant, votre nom et vos préférences d’alertes pour délivrer vos notifications scientifiques et bulletins PDF.</p>
        <h2>3. Publicité & Consentement RGPD (Google AdMob)</h2>
        <p>La version gratuite de WeerWi affiche des publicités via Google AdMob. Dans l’Espace Économique Européen, au Royaume-Uni et en Suisse, votre consentement est recueilli via la plateforme officielle Google UMP avant toute publicité personnalisée. Vous pouvez modifier vos préférences à tout moment dans Profil → Préférences publicitaires.</p>
        <h2>4. Notifications & Services tiers</h2>
        <p>Les données météo proviennent d’Open-Meteo et la cartographie d’OpenStreetMap / Photon / Carto. Les notifications push utilisent Firebase Cloud Messaging / APNs. Des diagnostics techniques anonymes de plantage peuvent être enregistrés pour améliorer la stabilité.</p>
        <h2>5. Droit à la suppression du compte</h2>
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


@router.get("/terms", response_class=HTMLResponse)
def terms_of_service(lang: str = Query("fr")):
    is_en = lang.lower().startswith("en")
    title = "WeerWi — Terms of Service" if is_en else "WeerWi — Conditions d’Utilisation"
    body = (
        """
        <h1>WeerWi — Terms of Service</h1>
        <h2>1. Scientific Purpose</h2>
        <p>WeerWi provides astronomical calculations based on NASA JPL DE421 ephemerides, international Yallop (1997) & Odeh (2004) lunar crescent visibility criteria, NOAA solar ephemeris prayer schedules, and live weather forecasts.</p>
        <h2>2. Official Religious Announcements</h2>
        <p>Astronomical visibility calculations are scientific decision-support tools. Official starts of Islamic months (Ramadan, Eid al-Fitr, Eid al-Adha) remain under the authority of each country's official religious committees.</p>
        <h2>3. Community Sighting Reports</h2>
        <p>Users submitting crescent sightings agree to provide accurate location and observation data. Reports are automatically cross-checked against astronomical physics.</p>
        """
        if is_en
        else """
        <h1>WeerWi — Conditions d’Utilisation</h1>
        <h2>1. Vocation scientifique</h2>
        <p>WeerWi fournit des calculs astronomiques basés sur les éphémérides NASA JPL DE421, les critères internationaux de Yallop (1997) et d’Odeh (2004), les horaires solaires de prière NOAA et des prévisions météo en direct.</p>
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
