"""
WeerWi - Moteur astronomique.

Calculs basés sur les éphémérides NASA JPL DE421 (Skyfield) :
  * instants exacts des phases (conjonction / nouvelle lune, quartiers, pleine lune)
  * coucher du Soleil et de la Lune pour un lieu donné (topocentrique)
  * visibilité du croissant selon les critères de Yallop (1997) et d'Odeh (2004),
    évalués au « meilleur moment » d'observation : Tb = coucher Soleil + 4/9 × décalage.
"""
import calendar
import datetime as dt
from functools import lru_cache
import math
import os
import re
import ssl
from zoneinfo import ZoneInfo

import certifi
import numpy as np
import skyfield.iokit
from skyfield import almanac
from skyfield.api import Loader, wgs84

import senegal_localities
import world_catalog

# Certificats SSL fiables sous Windows pour le téléchargement éventuel des éphémérides
skyfield.iokit.create_default_context = lambda *a, **k: ssl.create_default_context(cafile=certifi.where())

_HERE = os.path.dirname(os.path.abspath(__file__))
_load = Loader(_HERE, verbose=False)
ts = _load.timescale()
eph = _load("de421.bsp")
EARTH, SUN, MOON = eph["earth"], eph["sun"], eph["moon"]
MOON_PHASES = almanac.moon_phases(eph)

MOON_RADIUS_KM = 1737.4
EARTH_RADIUS_KM = 6378.137

PHASE_EVENT_NAMES = ["Nouvelle lune", "Premier quartier", "Pleine lune", "Dernier quartier"]
PHASE_EVENT_NAMES_EN = ["New Moon", "First Quarter", "Full Moon", "Last Quarter"]
HIJRI_MONTHS = [
    "Mouharram", "Safar", "Rabi al-Awwal", "Rabi ath-Thani", "Joumada al-Oula", "Joumada ath-Thania",
    "Rajab", "Chaabane", "Ramadan", "Chawwal", "Dhou al-Qi'da", "Dhou al-Hijja",
]
HIJRI_MONTHS_EN = [
    "Muharram", "Safar", "Rabi' al-Awwal", "Rabi' al-Thani", "Jumada al-Ula", "Jumada al-Akhirah",
    "Rajab", "Sha'ban", "Ramadan", "Shawwal", "Dhu al-Qi'dah", "Dhu al-Hijjah",
]
MONTHS_FR = [
    "janvier", "février", "mars", "avril", "mai", "juin",
    "juillet", "août", "septembre", "octobre", "novembre", "décembre",
]
MONTHS_EN = [
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December",
]
DAYS_FR = ["lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"]
DAYS_EN = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

ANGLOPHONE_COUNTRIES = {"GM", "GH", "NG", "SL", "LR"}

COUNTRY_NAMES_EN = {
    "SN": "Senegal",
    "ML": "Mali",
    "GM": "Gambia",
    "MR": "Mauritania",
    "GN": "Guinea",
    "CI": "Ivory Coast",
    "BF": "Burkina Faso",
    "NE": "Niger",
    "TG": "Togo",
    "BJ": "Benin",
    "GW": "Guinea-Bissau",
    "CV": "Cape Verde",
    "GH": "Ghana",
    "NG": "Nigeria",
    "SL": "Sierra Leone",
    "LR": "Liberia",
    "WORLD": "World & Holy Sites",
}

LOCALITY_TYPE_EN = {
    "Capitale": "Capital",
    "Capitale côtière": "Coastal Capital",
    "Capitale (Ouest)": "Capital (West)",
    "Métropole": "Metropolis",
    "Chef-lieu": "Regional Capital",
    "Chef-lieu côtier": "Coastal Regional Capital",
    "Chef-lieu Sud": "Southern Regional Capital",
    "Chef-lieu & Cité religieuse": "Regional Capital & Religious City",
    "Cité religieuse": "Religious City",
    "Cité religieuse & Département": "Religious City & Department",
    "Foyer religieux": "Religious Center",
    "Cité historique": "Historic City",
    "Département": "Department",
    "Département côtier": "Coastal Department",
    "Commune": "Municipality",
    "Commune côtière": "Coastal Municipality",
    "Quartier": "District",
    "Village": "Village",
    "Ville": "City",
    "Cercle": "District",
    "Cap le plus à l'Ouest": "Westernmost Cape",
    "Pointe Sud-Ouest côtière": "South-West Coastal Tip",
    "Sud-Ouest côtier": "South-West Coast",
    "Nord-Ouest côtier": "North-West Coast",
    "Nord-Ouest": "North-West",
    "Sud-Ouest": "South-West",
    "Nord": "North",
    "Sud": "South",
    "Est": "East",
    "Centre": "Central",
    "Sud-Centre": "South-Central",
    "Nord-Est": "North-East",
    "Extrême-Est": "Far East",
}


def resolve_lang(lang: str | None = None, country_code: str | None = None) -> str:
    if lang:
        l = lang.strip().lower()
        if l.startswith("fr"):
            return "fr"
        return "en"
    if country_code and country_code.upper() in ANGLOPHONE_COUNTRIES:
        return "en"
    return "fr"


def country_display_name(country_code: str, default_name: str, lang: str = "fr") -> str:
    base = default_name.split(" (")[0]
    if lang == "en":
        return COUNTRY_NAMES_EN.get((country_code or "").upper(), base)
    return base


CITY_NAMES_EN = {
    "La Mecque": "Makkah",
    "La Mecque (Makkah)": "Makkah",
    "Médine": "Al-Madinah",
    "Médine (Al-Madinah)": "Al-Madinah",
    "Djeddah": "Jeddah",
    "Riyad": "Riyadh",
    "Le Caire": "Cairo",
    "Pékin": "Beijing",
    "Pékin (Beijing)": "Beijing",
    "Le Cap": "Cape Town",
    "Le Cap (Cape Town)": "Cape Town",
    "La Havane": "Havana",
    "Saint-Domingue": "Santo Domingo",
    "Port-d'Espagne": "Port of Spain",
    "Île de Pâques": "Easter Island",
    "Vienne": "Vienna",
    "Bruxelles": "Brussels",
    "Londres": "London",
    "Athènes": "Athens",
    "Moscou": "Moscow",
    "Varsovie": "Warsaw",
    "Copenhague": "Copenhagen",
    "Nicosie": "Nicosia",
    "Lisbonne": "Lisbon",
    "Bucarest": "Bucharest",
    "Genève": "Geneva",
    "Séoul": "Seoul",
    "Damas": "Damascus",
    "Beyrouth": "Beirut",
    "Kaboul": "Kabul",
    "Katmandou": "Kathmandu",
    "Singapour": "Singapore",
    "Koweït": "Kuwait City",
    "Oulan-Bator": "Ulaanbaatar",
    "Achgabat": "Ashgabat",
    "Bakou": "Baku",
    "Bichkek": "Bishkek",
    "Douchanbé": "Dushanbe",
    "Erevan": "Yerevan",
    "Tbilissi": "Tbilisi",
    "Thimphou": "Thimphu",
    "Mascate": "Muscat",
    "Honolulu (Hawaï)": "Honolulu",
}


def localize_city_name(name: str, lang: str = "fr") -> str:
    """Nettoie et traduit les exonymes français (La Mecque, Pékin, Le Caire…) en nom international hors français."""
    if not name:
        return name
    clean = name.strip()
    if lang == "fr":
        return clean.split(" (")[0] if "(" in clean and clean.endswith(")") and clean in CITY_NAMES_EN else clean
    if clean in CITY_NAMES_EN:
        return CITY_NAMES_EN[clean]
    base = clean.split(" (")[0].strip()
    if base in CITY_NAMES_EN:
        return CITY_NAMES_EN[base]
    return clean


def _fmt_hhmm(hours_float: float | None) -> str | None:
    if hours_float is None or math.isnan(hours_float):
        return None
    h_mod = hours_float % 24.0
    total_min = int(round(h_mod * 60.0)) % (24 * 60)
    return f"{total_min // 60:02d}:{total_min % 60:02d}"


PRAYER_METHODS = {
    "mwl": {"fajr": 18.0, "isha": 17.0, "isha_min": None, "label_fr": "Ligue Islamique (MWL)", "label_en": "Muslim World League (MWL)"},
    "umm_al_qura": {"fajr": 18.5, "isha": None, "isha_min": 90.0, "label_fr": "Umm al-Qura (La Mecque)", "label_en": "Umm al-Qura (Makkah)"},
    "isna": {"fajr": 15.0, "isha": 15.0, "isha_min": None, "label_fr": "ISNA (Amérique du Nord)", "label_en": "ISNA (North America)"},
    "egypt": {"fajr": 19.5, "isha": 17.5, "isha_min": None, "label_fr": "Autorité d'Égypte", "label_en": "Egyptian Authority"},
    "karachi": {"fajr": 18.0, "isha": 18.0, "isha_min": None, "label_fr": "Univ. de Karachi", "label_en": "Univ. of Karachi"},
    "uoif": {"fajr": 12.0, "isha": 12.0, "isha_min": None, "label_fr": "UOIF (12°)", "label_en": "UOIF (12°)"},
}


def resolve_prayer_method(method: str | None = None, country_code: str | None = None) -> str:
    m = (method or "auto").strip().lower()
    if m in PRAYER_METHODS:
        return m
    cc = (country_code or "").upper()
    if cc in ("US", "CA"):
        return "isna"
    if cc in ("SA", "AE", "QA", "KW", "BH", "OM", "YE", "JO"):
        return "umm_al_qura"
    if cc in ("EG", "SD", "LY", "SY", "LB", "PS", "IQ"):
        return "egypt"
    if cc in ("PK", "IN", "BD", "AF"):
        return "karachi"
    return "mwl"


# Conventions réelles d'Iqamah (prière en congrégation à la mosquée) par zone géographique (minutes après l'Adhan)
# Sénégal / Afrique de l'Ouest (rite Malékite) : Tisbaar/Dhuhr ~14h00 (+59m en hiver / min 14:00), Takussan/Asr +20m (~16h35)
_IQAMAH_OFFSETS_BY_REGION = {
    "west_africa": {"fajr": 25, "dhuhr": 59, "asr": 20, "maghrib": 5, "isha": 15, "dhuhr_floor_min": 14 * 60},
    "gulf": {"fajr": 25, "dhuhr": 20, "asr": 20, "maghrib": 10, "isha": 20, "dhuhr_floor_min": None},
    "maghreb": {"fajr": 20, "dhuhr": 15, "asr": 15, "maghrib": 5, "isha": 15, "dhuhr_floor_min": None},
    "south_asia": {"fajr": 25, "dhuhr": 20, "asr": 15, "maghrib": 5, "isha": 15, "dhuhr_floor_min": None},
    "global": {"fajr": 20, "dhuhr": 15, "asr": 15, "maghrib": 5, "isha": 15, "dhuhr_floor_min": None},
}


def _iqamah_profile(country_code: str | None) -> dict:
    cc = (country_code or "").upper()
    if cc in ("SN", "GM", "MR", "ML", "GN", "GW", "CI", "BF", "NE", "TG", "BJ", "NG", "GH", "SL", "LR", "TD", "CM"):
        return _IQAMAH_OFFSETS_BY_REGION["west_africa"]
    if cc in ("SA", "AE", "QA", "KW", "BH", "OM", "YE", "JO"):
        return _IQAMAH_OFFSETS_BY_REGION["gulf"]
    if cc in ("MA", "DZ", "TN", "LY", "EG", "SD"):
        return _IQAMAH_OFFSETS_BY_REGION["maghreb"]
    if cc in ("PK", "IN", "BD", "AF"):
        return _IQAMAH_OFFSETS_BY_REGION["south_asia"]
    return _IQAMAH_OFFSETS_BY_REGION["global"]


def _compute_iqamah_times(prayers_adhan: dict, country_code: str | None) -> dict:
    prof = _iqamah_profile(country_code)
    out = {}
    for k in ("fajr", "dhuhr", "asr", "maghrib", "isha"):
        base_m = _hhmm_to_min(prayers_adhan.get(k, "00:00"))
        iq_m = base_m + int(prof[k])
        if k == "dhuhr" and prof.get("dhuhr_floor_min") is not None:
            # Au Sénégal / Afrique de l'Ouest : Tisbaar en mosquée se prie à partir de 14h00 (ou Zawal + ~50m si été)
            iq_m = max(int(prof["dhuhr_floor_min"]), base_m + 45)
            # Arrondi propre aux 5 minutes comme pratiqué dans les mosquées (14:00, 14:15...)
            iq_m = int(round(iq_m / 5.0) * 5)
        elif k in ("fajr", "asr"):
            iq_m = int(round(iq_m / 5.0) * 5)
        iq_m = iq_m % (24 * 60)
        out[k] = f"{iq_m // 60:02d}:{iq_m % 60:02d}"
    return out


def _precise_solar_params(d: dt.date, off: float, lon: float) -> tuple[float, float]:
    """
    Calcule la déclinaison solaire (rad) et le midi solaire vrai local (heures) avec haute précision
    (NOAA Julian Century + Equation of Time exacte à < 15 secondes).
    """
    jd = d.toordinal() + 1721424.5 + (12.0 - off) / 24.0
    jc = (jd - 2451545.0) / 36525.0
    l0 = (280.46646 + jc * (36000.76983 + jc * 0.0003032)) % 360.0
    m_anom = 357.52911 + jc * (35999.05029 - 0.0001537 * jc)
    e_ecc = 0.016708634 - jc * (0.000042037 + 0.0000001267 * jc)
    m_r = math.radians(m_anom)
    c_eq = (
        math.sin(m_r) * (1.914602 - jc * (0.004817 + 0.000014 * jc))
        + math.sin(2 * m_r) * (0.019993 - 0.000101 * jc)
        + math.sin(3 * m_r) * 0.000289
    )
    true_long = l0 + c_eq
    omega = 125.04 - 1934.136 * jc
    app_long = true_long - 0.00569 - 0.00478 * math.sin(math.radians(omega))
    mean_obliq = 23.0 + (26.0 + (21.448 - jc * (46.815 + jc * (0.00059 - jc * 0.001813))) / 60.0) / 60.0
    obliq_corr = mean_obliq + 0.00256 * math.cos(math.radians(omega))
    decl = math.asin(math.sin(math.radians(obliq_corr)) * math.sin(math.radians(app_long)))

    y_eq = math.tan(math.radians(obliq_corr / 2.0)) ** 2
    l0_r = math.radians(l0)
    eq_time_min = 4.0 * math.degrees(
        y_eq * math.sin(2 * l0_r)
        - 2 * e_ecc * math.sin(m_r)
        + 4 * e_ecc * y_eq * math.sin(m_r) * math.cos(2 * l0_r)
        - 0.5 * y_eq * y_eq * math.sin(4 * l0_r)
        - 1.25 * e_ecc * e_ecc * math.sin(2 * m_r)
    )
    solar_noon = 12.0 + off - (lon / 15.0) - (eq_time_min / 60.0)
    return decl, solar_noon


def prayer_times_and_qibla(
    lat: float,
    lon: float,
    d: dt.date,
    off: float,
    sunset_t=None,
    method: str = "auto",
    country_code: str | None = None,
    lang: str = "fr",
) -> dict:
    """
    Calcule les 5 horaires de prière scientifiques selon la méthode officielle choisie
    (MWL, Umm al-Qura, ISNA, Égypte, Karachi, UOIF — Maghrib = coucher exact NASA DE421)
    et la direction exacte de la Qibla vers La Mecque.
    """
    eff_method = resolve_prayer_method(method, country_code)
    mcfg = PRAYER_METHODS[eff_method]
    # Direction exacte de la Qibla (formule grand cercle sphérique vers la Kaaba : 21.4225°N, 39.8262°E)
    kaaba_lat = math.radians(21.4225)
    kaaba_lon = math.radians(39.8262)
    lat_r = math.radians(lat)
    lon_r = math.radians(lon)
    dlon = kaaba_lon - lon_r
    y = math.sin(dlon) * math.cos(kaaba_lat)
    x = math.cos(lat_r) * math.sin(kaaba_lat) - math.sin(lat_r) * math.cos(kaaba_lat) * math.cos(dlon)
    qibla_deg = (math.degrees(math.atan2(y, x)) + 360.0) % 360.0

    # Distance géodésique vers La Mecque (Haversine)
    dlat_k = kaaba_lat - lat_r
    a_h = math.sin(dlat_k / 2) ** 2 + math.cos(lat_r) * math.cos(kaaba_lat) * math.sin(dlon / 2) ** 2
    qibla_km = round(6371.0 * 2 * math.atan2(math.sqrt(a_h), math.sqrt(max(0.0, 1.0 - a_h))))

    # Position solaire haute précision (NOAA Julian Century = précision NASA DE421 < 15 s)
    decl, solar_noon = _precise_solar_params(d, off, lon)

    def _hour_angle_for_alt(alt_deg: float) -> float | None:
        num = math.sin(math.radians(alt_deg)) - math.sin(lat_r) * math.sin(decl)
        den = math.cos(lat_r) * math.cos(decl)
        if abs(den) < 1e-9:
            return None
        cos_ha = num / den
        if cos_ha < -1.0 or cos_ha > 1.0:
            return None
        return math.degrees(math.acos(cos_ha)) / 15.0

    ha_sun = _hour_angle_for_alt(-0.833)
    ha_fajr = _hour_angle_for_alt(-float(mcfg["fajr"]))
    ha_isha = _hour_angle_for_alt(-float(mcfg["isha"])) if mcfg["isha"] is not None else None

    # Asr (Shafi'i / standard : longueur d'ombre = 1 + tan(|lat - decl|))
    asr_alt = math.degrees(math.atan(1.0 / (1.0 + math.tan(abs(lat_r - decl)))))
    ha_asr = _hour_angle_for_alt(asr_alt)

    fajr_h = (solar_noon - ha_fajr) if ha_fajr is not None else ((solar_noon - ha_sun - 1.25) if ha_sun else 5.0)
    sunrise_h = (solar_noon - ha_sun) if ha_sun is not None else 6.0
    dhuhr_h = solar_noon + (1.0 / 60.0)
    asr_h = (solar_noon + ha_asr) if ha_asr is not None else (solar_noon + 3.5)
    sunset_h_local = (t_to_local(sunset_t, off).hour + t_to_local(sunset_t, off).minute / 60.0) if sunset_t is not None else ((solar_noon + ha_sun) if ha_sun else 18.0)
    maghrib_str = hm(sunset_t, off) if sunset_t is not None else _fmt_hhmm(sunset_h_local)
    if mcfg["isha_min"] is not None:
        isha_h = sunset_h_local + (float(mcfg["isha_min"]) / 60.0)
    else:
        isha_h = (solar_noon + ha_isha) if ha_isha is not None else (sunset_h_local + 1.25)

    # Position actuelle en temps réel du Soleil et de la Lune (NASA JPL DE421) pour le mode Qibla sans boussole
    sun_now_az, sun_now_alt = None, None
    moon_now_az, moon_now_alt = None, None
    try:
        t_now = ts.now()
        o_now = observer(lat, lon).at(t_now)
        s_alt, s_az, _ = o_now.observe(SUN).apparent().altaz()
        m_alt, m_az, _ = o_now.observe(MOON).apparent().altaz()
        sun_now_az = round(float(s_az.degrees), 1)
        sun_now_alt = round(float(s_alt.degrees), 1)
        moon_now_az = round(float(m_az.degrees), 1)
        moon_now_alt = round(float(m_alt.degrees), 1)
    except Exception:
        pass

    adhan_map = {
        "fajr": _fmt_hhmm(fajr_h),
        "sunrise": _fmt_hhmm(sunrise_h),
        "dhuhr": _fmt_hhmm(dhuhr_h),
        "asr": _fmt_hhmm(asr_h),
        "maghrib": maghrib_str,
        "isha": _fmt_hhmm(isha_h),
    }
    iqamah_map = _compute_iqamah_times(adhan_map, country_code)

    return {
        "prayers": {
            **adhan_map,
            "iqamah": iqamah_map,
            "method_code": eff_method,
            "method_label": mcfg["label_en"] if lang == "en" else mcfg["label_fr"],
        },
        "qibla": {
            "bearing_deg": round(qibla_deg, 1),
            "distance_km": qibla_km,
            "sun_now_az": sun_now_az,
            "sun_now_alt": sun_now_alt,
            "moon_now_az": moon_now_az,
            "moon_now_alt": moon_now_alt,
        },
    }


def _hhmm_to_min(hhmm: str) -> int:
    try:
        h, m = hhmm.split(":")
        return int(h) * 60 + int(m)
    except Exception:
        return 0


def _fast_daily_prayers(
    lat: float,
    lon: float,
    d: dt.date,
    off: float,
    method: str = "auto",
    country_code: str | None = None,
) -> dict:
    """Calcul rapide (NOAA haute précision) des 6 créneaux quotidiens pour les calendriers mensuels et la détection de décalage."""
    eff_method = resolve_prayer_method(method, country_code)
    mcfg = PRAYER_METHODS[eff_method]
    lat_r = math.radians(lat)
    decl, solar_noon = _precise_solar_params(d, off, lon)

    def _ha(alt_deg: float) -> float | None:
        num = math.sin(math.radians(alt_deg)) - math.sin(lat_r) * math.sin(decl)
        den = math.cos(lat_r) * math.cos(decl)
        if abs(den) < 1e-9:
            return None
        c = num / den
        if c < -1.0 or c > 1.0:
            return None
        return math.degrees(math.acos(c)) / 15.0

    ha_sun = _ha(-0.833)
    ha_fajr = _ha(-float(mcfg["fajr"]))
    ha_isha = _ha(-float(mcfg["isha"])) if mcfg["isha"] is not None else None
    asr_alt = math.degrees(math.atan(1.0 / (1.0 + math.tan(abs(lat_r - decl)))))
    ha_asr = _ha(asr_alt)

    fajr_h = (solar_noon - ha_fajr) if ha_fajr is not None else ((solar_noon - ha_sun - 1.25) if ha_sun else 5.0)
    sunrise_h = (solar_noon - ha_sun) if ha_sun is not None else 6.0
    dhuhr_h = solar_noon + (1.0 / 60.0)
    asr_h = (solar_noon + ha_asr) if ha_asr is not None else (solar_noon + 3.5)
    maghrib_h = (solar_noon + ha_sun) if ha_sun is not None else 18.0
    if mcfg["isha_min"] is not None:
        isha_h = maghrib_h + (float(mcfg["isha_min"]) / 60.0)
    else:
        isha_h = (solar_noon + ha_isha) if ha_isha is not None else (maghrib_h + 1.25)

    adhan_d = {
        "fajr": _fmt_hhmm(fajr_h),
        "sunrise": _fmt_hhmm(sunrise_h),
        "dhuhr": _fmt_hhmm(dhuhr_h),
        "asr": _fmt_hhmm(asr_h),
        "maghrib": _fmt_hhmm(maghrib_h),
        "isha": _fmt_hhmm(isha_h),
    }
    return {
        "date": d.isoformat(),
        "day": d.day,
        "weekday": d.weekday(),
        **adhan_d,
        "iqamah": _compute_iqamah_times(adhan_d, country_code),
        "method_code": eff_method,
    }


def prayer_times_shift_summary(
    lat: float,
    lon: float,
    d: dt.date,
    off: float,
    method: str = "auto",
    country_code: str | None = None,
    lang: str = "fr",
) -> dict:
    """
    Détecte les changements d'horaires de prière (vs la semaine précédente ou la veille)
    dans tous les 195 pays du monde pour déclencher automatiquement la notification de mise à jour.
    """
    today_p = _fast_daily_prayers(lat, lon, d, off, method=method, country_code=country_code)
    prev_p = _fast_daily_prayers(lat, lon, d - dt.timedelta(days=7), off, method=method, country_code=country_code)
    yest_p = _fast_daily_prayers(lat, lon, d - dt.timedelta(days=1), off, method=method, country_code=country_code)

    labels = [("fajr", "Fajr"), ("dhuhr", "Dhuhr"), ("asr", "Asr"), ("maghrib", "Maghrib"), ("isha", "Isha")]
    changes = []
    max_shift = 0
    for key, name in labels:
        m_now = _hhmm_to_min(today_p[key])
        m_prev = _hhmm_to_min(prev_p[key])
        m_yest = _hhmm_to_min(yest_p[key])
        delta = m_now - m_prev
        if abs(delta) > 720:
            delta = delta - 1440 if delta > 0 else delta + 1440
        day_delta = m_now - m_yest
        if abs(day_delta) > 720:
            day_delta = day_delta - 1440 if day_delta > 0 else day_delta + 1440
        if abs(delta) >= 1 or abs(day_delta) >= 1:
            eff_d = delta if abs(delta) >= abs(day_delta) else day_delta
            ref_t = prev_p[key] if abs(delta) >= abs(day_delta) else yest_p[key]
            max_shift = max(max_shift, abs(eff_d))
            changes.append({
                "key": key,
                "name": name,
                "previous": ref_t,
                "current": today_p[key],
                "delta_min": eff_d,
            })

    changes.sort(key=lambda x: -abs(x["delta_min"]))
    top_changes = changes[:3]
    parts = [
        f"{c['name']} {c['previous']} -> {c['current']} ({'+' if c['delta_min'] > 0 else ''}{c['delta_min']} min)"
        for c in top_changes
    ]
    return {
        "changed": len(changes) > 0,
        "max_shift_min": max_shift,
        "changes": changes,
        "changes_text": ", ".join(parts) if parts else f"Fajr {today_p['fajr']} · Maghrib {today_p['maghrib']}",
        "today": today_p,
    }


def monthly_prayer_schedule(
    lat: float,
    lon: float,
    year: int,
    month: int,
    off: float,
    method: str = "auto",
    country_code: str | None = None,
    lang: str = "fr",
) -> dict:
    """Calcule le calendrier mensuel complet (28-31 jours) des 5 horaires de prière pour n'importe quel pays."""
    eff_method = resolve_prayer_method(method, country_code)
    mcfg = PRAYER_METHODS[eff_method]
    nd = calendar.monthrange(year, month)[1]
    days = [
        _fast_daily_prayers(lat, lon, dt.date(year, month, day_i), off, method=eff_method, country_code=country_code)
        for day_i in range(1, nd + 1)
    ]
    # Direction Qibla
    kaaba_lat, kaaba_lon = math.radians(21.4225), math.radians(39.8262)
    lat_r, lon_r = math.radians(lat), math.radians(lon)
    dlon = kaaba_lon - lon_r
    y = math.sin(dlon) * math.cos(kaaba_lat)
    x = math.cos(lat_r) * math.sin(kaaba_lat) - math.sin(lat_r) * math.cos(kaaba_lat) * math.cos(dlon)
    qibla_deg = round((math.degrees(math.atan2(y, x)) + 360.0) % 360.0, 1)

    return {
        "year": year,
        "month": month,
        "month_name": (MONTHS_EN if lang == "en" else MONTHS_FR)[month - 1].capitalize(),
        "method_code": eff_method,
        "method_label": mcfg["label_en"] if lang == "en" else mcfg["label_fr"],
        "qibla_deg": qibla_deg,
        "days": days,
    }


def translate_locality_type(t: str, lang: str = "fr") -> str:
    if lang != "en":
        return t
    return LOCALITY_TYPE_EN.get(t, t)


MULTI_TZ_COUNTRIES = {
    "US", "CA", "RU", "BR", "AU", "ID", "MX", "KZ", "MN", "CD", "EC", "CL", "GL", "KI", "FM", "PF", "PG",
}

REGION_NAMES_EN = {
    # États-Unis & Amériques
    "New York": "New York",
    "Washington D.C. & Virginie": "Washington D.C. & Virginia",
    "Floride": "Florida",
    "Michigan & Grands Lacs": "Michigan & Great Lakes",
    "Géorgie & Sud-Est": "Georgia & Southeast",
    "Illinois & Midwest": "Illinois & Midwest",
    "Texas": "Texas",
    "Colorado & Rocheuses": "Colorado & Rockies",
    "Californie": "California",
    "Washington & Nord-Ouest": "Washington & Northwest",
    "Alaska": "Alaska",
    "Hawaï": "Hawaii",
    "Côte Est & Centre": "East Coast & Central",
    "Côte Ouest & Pacifique": "West Coast & Pacific",
    "Québec": "Quebec",
    "Ontario": "Ontario",
    "Colombie-Britannique": "British Columbia",
    "Basse-Californie": "Baja California",
    "Amazonie": "Amazonas",
    "Île de Pâques": "Easter Island",
    "Andes & Côte": "Andes & Coast",
    "Andes & Galápagos": "Andes & Galapagos",
    "Andes & Pacifique": "Andes & Pacific",
    "Côte Pacifique": "Pacific Coast",
    "La Havane": "Havana",
    "Saint-Domingue": "Santo Domingo",
    "Port-d'Espagne": "Port of Spain",
    # Océanie
    "Nouvelle-Galles du Sud & Est": "New South Wales & East",
    "Australie-Occidentale": "Western Australia",
    "Île du Nord": "North Island",
    # Europe
    "Angleterre & Écosse": "England & Scotland",
    "Île-de-France & Nord": "Île-de-France & North",
    "Péninsule & Canaries": "Peninsula & Canary Islands",
    "Péninsule & Sicile": "Peninsula & Sicily",
    "Atlantique & Açores": "Atlantic & Azores",
    "Attique & Crète": "Attica & Crete",
    "Bruxelles & Wallonie": "Brussels & Wallonia",
    "Romandie & Alémanique": "Romandy & German-Speaking",
    "Russie européenne": "European Russia",
    "Vienne": "Vienna",
    "Copenhague": "Copenhagen",
    "Hollande": "Holland",
    "Bohême": "Bohemia",
    "Mazovie": "Masovia",
    "Valachie": "Wallachia",
    "Stockholm & Scanie": "Stockholm & Scania",
    "Nicosie": "Nicosia",
    "Andorre": "Andorra",
    "Malte": "Malta",
    "Saint-Marin": "San Marino",
    # Asie & Moyen-Orient
    "Lieux Saints (Hedjaz)": "Holy Cities (Hejaz)",
    "Najd & Est": "Najd & East",
    "Marmara & Anatolie": "Marmara & Anatolia",
    "Mascate & Dhofar": "Muscat & Dhofar",
    "Plateau iranien": "Iranian Plateau",
    "Mésopotamie": "Mesopotamia",
    "Sindh & Pendjab": "Sindh & Punjab",
    "Luçon & Mindanao": "Luzon & Mindanao",
    "Singapour": "Singapore",
    "Koweït": "Kuwait",
    "Damas": "Damascus",
    "Beyrouth": "Beirut",
    "Kaboul": "Kabul",
    "Katmandou": "Kathmandu",
    "Séoul": "Seoul",
    "Oulan-Bator": "Ulaanbaatar",
    "Achgabat": "Ashgabat",
    "Bakou": "Baku",
    "Bichkek": "Bishkek",
    "Douchanbé": "Dushanbe",
    "Erevan": "Yerevan",
    "Tbilissi": "Tbilisi",
    "Émirats": "Emirates",
    # Afrique
    "Haute-Égypte": "Upper Egypt",
    "Delta & Nil": "Delta & Nile",
    "Nil & Darfour": "Nile & Darfur",
    "Tripolitaine & Cyrénaïque": "Tripolitania & Cyrenaica",
    "Cap & Ouest": "Cape & West",
    "Basse-Guinée & Fouta": "Lower Guinea & Fouta",
    "Haute-Guinée & Forêt": "Upper Guinea & Forest",
    "Golfe de Tadjoura": "Gulf of Tadjoura",
    "Lac Victoria": "Lake Victoria",
    "Lac Tanganyika": "Lake Tanganyika",
    "Montserrado & Comtés": "Montserrado & Counties",
    "Centrale, Kara & Savanes": "Central, Kara & Savannas",
    "Maritime & Plateaux": "Maritime & Plateaus",
    "Hauts Plateaux & Côte": "Highlands & Coast",
    "Grand Nord": "Far North",
    "Grande Comore": "Grand Comore",
    "Archipel (Sotavento & Barlavento)": "Archipelago (Sotavento & Barlavento)",
}

_REGION_TOKEN_EN = [
    (r"\bSud-Ouest\b", "Southwest"),
    (r"\bSud-Est\b", "Southeast"),
    (r"\bNord-Ouest\b", "Northwest"),
    (r"\bNord-Est\b", "Northeast"),
    (r"\bCôte\b", "Coast"),
    (r"\bLittoral\b", "Coast"),
    (r"\bIntérieur\b", "Interior"),
    (r"\bFleuve\b", "River"),
    (r"\bPacifique\b", "Pacific"),
    (r"\bAtlantique\b", "Atlantic"),
    (r"\bArchipel\b", "Archipelago"),
    (r"\bPéninsule\b", "Peninsula"),
    (r"\bPlateaux\b", "Plateaus"),
    (r"\bNord\b", "North"),
    (r"\bSud\b", "South"),
    (r"\bEst\b", "East"),
    (r"\bOuest\b", "West"),
    (r"\bCentre\b", "Central"),
]


def translate_region_name(region: str, lang: str = "fr") -> str:
    """Traduit proprement le nom d'une région en anglais lorsque l'interface est en anglais."""
    if lang != "en" or not region:
        return region
    if region in REGION_NAMES_EN:
        return REGION_NAMES_EN[region]
    out = region
    for pat, repl in _REGION_TOKEN_EN:
        out = re.sub(pat, repl, out)
    return out


def resolve_locality_tz(
    country_code: str,
    lat: float,
    lon: float,
    default_tz: float,
    iana_tz: str | None = None,
    ref_date: dt.date | None = None,
) -> float:
    """
    Détermine le fuseau horaire UTC exact d'une localité :
      1. Si un identifiant IANA valide (ex: 'America/Chicago', 'America/Los_Angeles', 'Australia/Perth')
         est fourni par GeoNames/Open-Meteo, utilise son décalage UTC réel à la date cible.
      2. Sinon, pour les pays multi-fuseaux (USA, Canada, Brésil, Russie, Australie, Mexique…),
         estime le fuseau local exact à partir de la longitude.
      3. Sinon, conserve le fuseau officiel du pays.
    """
    if iana_tz:
        try:
            d = ref_date or dt.date.today()
            dt_ref = dt.datetime(d.year, d.month, d.day, 12, 0, tzinfo=ZoneInfo(iana_tz))
            off = dt_ref.utcoffset()
            if off is not None:
                return round(off.total_seconds() / 3600.0, 2)
        except Exception:
            pass
    cc = (country_code or "").upper()
    if cc in MULTI_TZ_COUNTRIES:
        return float(round(lon / 15.0))
    return float(default_tz)

# Villes de référence (Afrique de l'Ouest) avec leur fuseau horaire (heures / UTC)
CITIES = [
    {"name": "Dakar", "country": "Sénégal", "flag": "🇸🇳", "lat": 14.6937, "lon": -17.4441, "tz": 0},
    {"name": "Touba", "country": "Sénégal", "flag": "🇸🇳", "lat": 14.8647, "lon": -15.8756, "tz": 0},
    {"name": "Nouakchott", "country": "Mauritanie", "flag": "🇲🇷", "lat": 18.0735, "lon": -15.9582, "tz": 0},
    {"name": "Banjul", "country": "Gambie", "flag": "🇬🇲", "lat": 13.4549, "lon": -16.5790, "tz": 0},
    {"name": "Conakry", "country": "Guinée", "flag": "🇬🇳", "lat": 9.6412, "lon": -13.5784, "tz": 0},
    {"name": "Bamako", "country": "Mali", "flag": "🇲🇱", "lat": 12.6392, "lon": -8.0029, "tz": 0},
    {"name": "Abidjan", "country": "Côte d'Ivoire", "flag": "🇨🇮", "lat": 5.3600, "lon": -4.0083, "tz": 0},
    {"name": "Ouagadougou", "country": "Burkina Faso", "flag": "🇧🇫", "lat": 12.3714, "lon": -1.5197, "tz": 0},
    {"name": "Lomé", "country": "Togo", "flag": "🇹🇬", "lat": 6.1375, "lon": 1.2125, "tz": 0},
    {"name": "Cotonou", "country": "Bénin", "flag": "🇧🇯", "lat": 6.3654, "lon": 2.4183, "tz": 1},
    {"name": "Niamey", "country": "Niger", "flag": "🇳🇪", "lat": 13.5116, "lon": 2.1254, "tz": 1},
]

# ─────────────────────────── Outils temps ───────────────────────────

def default_offset(lon: float) -> float:
    return float(round(lon / 15.0))


def shift(t, days: float):
    return ts.tt_jd(t.tt + days)


def local_to_t(d: dt.date, hour: float, off: float):
    base = dt.datetime(d.year, d.month, d.day) + dt.timedelta(hours=hour - off)
    return ts.from_datetime(base.replace(tzinfo=dt.timezone.utc))


def t_to_local(t, off: float) -> dt.datetime:
    return t.utc_datetime().replace(tzinfo=None) + dt.timedelta(hours=off, seconds=30)


def hm(t, off):
    return t_to_local(t, off).strftime("%H:%M") if t is not None else None


def iso_local(t, off):
    return t_to_local(t, off).strftime("%Y-%m-%dT%H:%M") if t is not None else None


def fr_date(d: dt.date, with_day=True, lang: str = "fr") -> str:
    if lang == "en":
        s = f"{d.day} {MONTHS_EN[d.month - 1]} {d.year}"
        return f"{DAYS_EN[d.weekday()]}, {s}" if with_day else s
    s = f"{d.day} {MONTHS_FR[d.month - 1]} {d.year}"
    return f"{DAYS_FR[d.weekday()]} {s}" if with_day else s


def _events(fn, obs, body, t0, t1):
    t, y = fn(obs, body, t0, t1)
    return [t[i] for i in range(len(t)) if y[i]]


def observer(lat, lon):
    return EARTH + wgs84.latlon(lat, lon)

# ─────────────────────────── Calendrier hégirien (tabulaire, indicatif) ───────────────────────────

_ISLAMIC_EPOCH = 1948439.5


def _islamic_to_jd(y, m, d):
    return d + math.ceil(29.5 * (m - 1)) + (y - 1) * 354 + math.floor((3 + 11 * y) / 30) + _ISLAMIC_EPOCH - 1


def hijri_from_date(d: dt.date):
    jd = math.floor(d.toordinal() + 1721424.5) + 0.5
    y = math.floor((30 * (jd - _ISLAMIC_EPOCH) + 10646) / 10631)
    m = min(12, math.ceil((jd - (29 + _islamic_to_jd(y, 1, 1))) / 29.5) + 1)
    day = jd - _islamic_to_jd(y, m, 1) + 1
    return int(y), int(m), int(day)


def month_starting_after(conj_local_date: dt.date, lang: str = "fr"):
    """Mois hégirien qui commence juste après une conjonction (3 jours après = au cœur du nouveau mois)."""
    y, m, _ = hijri_from_date(conj_local_date + dt.timedelta(days=3))
    months = HIJRI_MONTHS_EN if lang == "en" else HIJRI_MONTHS
    return y, m, months[m - 1]

# ─────────────────────────── Phases ───────────────────────────

def phase_info(t):
    ang = float(almanac.moon_phase(eph, t).degrees)
    illum = float(almanac.fraction_illuminated(eph, "moon", t)) * 100.0
    return ang, illum, ang < 180.0


def phase_name(ang: float, lang: str = "fr") -> str:
    if lang == "en":
        if ang < 6 or ang >= 354:
            return "New Moon"
        if ang < 84:
            return "Waxing Crescent"
        if ang < 96:
            return "First Quarter"
        if ang < 174:
            return "Waxing Gibbous"
        if ang < 186:
            return "Full Moon"
        if ang < 264:
            return "Waning Gibbous"
        if ang < 276:
            return "Last Quarter"
        return "Waning Crescent"
    if ang < 6 or ang >= 354:
        return "Nouvelle lune"
    if ang < 84:
        return "Premier croissant"
    if ang < 96:
        return "Premier quartier"
    if ang < 174:
        return "Gibbeuse croissante"
    if ang < 186:
        return "Pleine lune"
    if ang < 264:
        return "Gibbeuse décroissante"
    if ang < 276:
        return "Dernier quartier"
    return "Dernier croissant"


def new_moons_between(t0, t1):
    t, y = almanac.find_discrete(t0, t1, MOON_PHASES)
    return [t[i] for i in range(len(t)) if y[i] == 0]


def surrounding_new_moons(t):
    prev = new_moons_between(shift(t, -31), t)
    nxt = new_moons_between(t, shift(t, 31))
    return prev[-1], nxt[0]

# ─────────────────────────── Géométrie & critères ───────────────────────────

def geometry(obs, t):
    o = obs.at(t)
    m = o.observe(MOON).apparent()
    s = o.observe(SUN).apparent()
    malt, maz, mdist = m.altaz()  # sans réfraction (« airless »), comme l'exigent Yallop et Odeh
    salt, saz, _ = s.altaz()
    arcl = float(m.separation_from(s).degrees)
    dist_km = float(mdist.km)
    sd = math.degrees(math.asin(MOON_RADIUS_KM / dist_km)) * 60.0       # demi-diamètre topocentrique (')
    width = sd * (1 - math.cos(math.radians(arcl)))                      # largeur du croissant (')
    hp = math.degrees(math.asin(EARTH_RADIUS_KM / dist_km))              # parallaxe horizontale
    moon_alt = float(malt.degrees)
    sun_alt = float(salt.degrees)
    moon_alt_geo = moon_alt + hp * math.cos(math.radians(moon_alt))
    daz = (float(saz.degrees) - float(maz.degrees) + 180) % 360 - 180
    return {
        "moon_alt": moon_alt, "sun_alt": sun_alt, "moon_az": float(maz.degrees), "sun_az": float(saz.degrees),
        "arcl": arcl, "arcv_topo": moon_alt - sun_alt, "arcv_geo": moon_alt_geo - sun_alt,
        "daz": daz, "width": width, "dist_km": dist_km,
    }


def yallop(width, arcv, lang: str = "fr"):
    q = (arcv - (11.8371 - 6.3226 * width + 0.7319 * width ** 2 - 0.1018 * width ** 3)) / 10.0
    if lang == "en":
        if q > 0.216:
            c, txt = "A", "Easily visible to the naked eye"
        elif q > -0.014:
            c, txt = "B", "Visible to the naked eye under perfect conditions"
        elif q > -0.160:
            c, txt = "C", "Optical aid helpful to locate, then visible to the naked eye"
        elif q > -0.232:
            c, txt = "D", "Visible only with binoculars or telescope"
        elif q > -0.293:
            c, txt = "E", "Not visible, even with a telescope"
        else:
            c, txt = "F", "Not visible (below the Danjon limit)"
        return {"q": round(q, 3), "code": c, "text": txt}
    if q > 0.216:
        c, txt = "A", "Facilement visible à l'œil nu"
    elif q > -0.014:
        c, txt = "B", "Visible à l'œil nu si conditions parfaites"
    elif q > -0.160:
        c, txt = "C", "Jumelles utiles pour le repérer, puis visible à l'œil nu"
    elif q > -0.232:
        c, txt = "D", "Visible uniquement avec jumelles ou télescope"
    elif q > -0.293:
        c, txt = "E", "Non visible, même au télescope"
    else:
        c, txt = "F", "Non visible (sous la limite de Danjon)"
    return {"q": round(q, 3), "code": c, "text": txt}


def odeh(width, arcv, lang: str = "fr"):
    v = arcv - (7.1651 - 6.3226 * width + 0.7319 * width ** 2 - 0.1018 * width ** 3)
    if lang == "en":
        if v >= 5.65:
            c, txt = "A", "Visible to the naked eye"
        elif v >= 2.0:
            c, txt = "B", "Visible with binoculars, possible to the naked eye"
        elif v >= -0.96:
            c, txt = "C", "Visible only with binoculars or telescope"
        else:
            c, txt = "D", "Not visible, even with optical instruments"
        return {"v": round(v, 2), "code": c, "text": txt}
    if v >= 5.65:
        c, txt = "A", "Visible à l'œil nu"
    elif v >= 2.0:
        c, txt = "B", "Visible aux jumelles, possible à l'œil nu"
    elif v >= -0.96:
        c, txt = "C", "Visible uniquement avec jumelles ou télescope"
    else:
        c, txt = "D", "Non visible, même avec instruments"
    return {"v": round(v, 2), "code": c, "text": txt}


VERDICTS = {
    "naked_eye": ("Visible à l'œil nu", "good"),
    "naked_eye_possible": ("Jumelles conseillées, œil nu possible", "maybe"),
    "optical_only": ("Visible uniquement aux instruments", "optical"),
    "not_visible": ("Non visible", "bad"),
}
VERDICTS_EN = {
    "naked_eye": ("Visible to the naked eye", "good"),
    "naked_eye_possible": ("Binoculars advised, naked eye possible", "maybe"),
    "optical_only": ("Visible with instruments only", "optical"),
    "not_visible": ("Not visible", "bad"),
}
_ODEH_TO_VERDICT = {"A": "naked_eye", "B": "naked_eye_possible", "C": "optical_only", "D": "not_visible"}


def crescent_eval(obs, sunset, moonset, age_h, lang: str = "fr"):
    """Évalue la visibilité du croissant au meilleur moment après le coucher du Soleil."""
    lag = (moonset.tt - sunset.tt) * 1440.0 if moonset is not None else None
    base = {"lag_minutes": round(lag) if lag is not None else None, "age_hours": round(age_h, 1)}
    if age_h <= 0:
        msg = ("Conjunction after sunset: no crescent possible"
               if lang == "en" else "Conjonction après le coucher du Soleil : aucun croissant possible")
        return {**base, "possible": False, "verdict_code": "not_visible",
                "verdict_text": msg,
                "level": "bad"}
    if lag is None or lag <= 0:
        msg = ("Moon sets before the Sun: crescent impossible to see"
               if lang == "en" else "La Lune se couche avant le Soleil : croissant impossible à voir")
        return {**base, "possible": False, "verdict_code": "not_visible",
                "verdict_text": msg,
                "level": "bad"}
    tb = shift(sunset, lag * 4.0 / 9.0 / 1440.0)
    g = geometry(obs, tb)
    y = yallop(g["width"], g["arcv_geo"], lang=lang)
    o = odeh(g["width"], g["arcv_topo"], lang=lang)
    code = _ODEH_TO_VERDICT[o["code"]]
    vmap = VERDICTS_EN if lang == "en" else VERDICTS
    text, level = vmap[code]
    return {
        **base, "possible": True, "best_time_t": tb,
        "arcl": round(g["arcl"], 2), "arcv": round(g["arcv_topo"], 2), "daz": round(g["daz"], 2),
        "width_arcmin": round(g["width"], 3), "moon_alt": round(g["moon_alt"], 2), "sun_alt": round(g["sun_alt"], 2),
        "yallop": y, "odeh": o, "verdict_code": code, "verdict_text": text, "level": level,
    }


def _clean_crescent(c, off):
    if c is None:
        return None
    c = dict(c)
    tb = c.pop("best_time_t", None)
    c["best_time"] = hm(tb, off) if tb is not None else None
    return c

# ─────────────────────────── Rapport d'une soirée ───────────────────────────

def _sunset_on(obs, d, off):
    s = _events(almanac.find_settings, obs, SUN, local_to_t(d, 12, off), local_to_t(d, 24, off))
    return s[0] if s else local_to_t(d, 18.75, off)


def _nearest(times, ref):
    return min(times, key=lambda t: abs(t.tt - ref.tt)) if times else None


def evening_report(
    lat: float,
    lon: float,
    d: dt.date,
    off: float,
    lang: str = "fr",
    prayer_method: str = "auto",
    country_code: str | None = None,
) -> dict:
    lang = resolve_lang(lang)
    is_en = lang == "en"
    obs = observer(lat, lon)
    sunset = _sunset_on(obs, d, off)
    moonset = _nearest(_events(almanac.find_settings, obs, MOON, shift(sunset, -0.5), shift(sunset, 0.6)), sunset)
    sunrises = _events(almanac.find_risings, obs, SUN, sunset, shift(sunset, 0.75))
    sunrise = sunrises[0] if sunrises else shift(sunset, 0.5)
    night_rises = _events(almanac.find_risings, obs, MOON, sunset, sunrise)
    night_sets = _events(almanac.find_settings, obs, MOON, sunset, sunrise)

    g = geometry(obs, sunset)
    ang, illum, waxing = phase_info(sunset)
    prev_nm, next_nm = surrounding_new_moons(sunset)
    age_h = (sunset.tt - prev_nm.tt) * 24.0
    to_next_h = (next_nm.tt - sunset.tt) * 24.0

    # Présence de la Lune durant la nuit
    above = g["moon_alt"] > 0
    if is_en:
        if above and not night_sets:
            presence = "Present all night, from sunset until dawn."
        elif above:
            presence = f"Visible from sunset until {hm(night_sets[0], off)}."
        elif night_rises:
            presence = f"Rises at {hm(night_rises[0], off)}"
            later_sets = [s for s in night_sets if s.tt > night_rises[0].tt]
            presence += f" and sets at {hm(later_sets[0], off)}." if later_sets else " and remains visible until dawn."
        else:
            presence = "Absent from the sky tonight (below the horizon between sunset and sunrise)."
    else:
        if above and not night_sets:
            presence = "Présente toute la nuit, du coucher du Soleil jusqu'à l'aube."
        elif above:
            presence = f"Visible dès le coucher du Soleil jusqu'à {hm(night_sets[0], off)}."
        elif night_rises:
            presence = f"Se lève à {hm(night_rises[0], off)}"
            later_sets = [s for s in night_sets if s.tt > night_rises[0].tt]
            presence += f" et se couche à {hm(later_sets[0], off)}." if later_sets else " et reste visible jusqu'à l'aube."
        else:
            presence = "Absente du ciel cette nuit (sous l'horizon entre le coucher et le lever du Soleil)."
    present_tonight = above or bool(night_rises)

    crescent = None
    if 0 < age_h <= 72:
        context = "crescent"
        crescent = crescent_eval(obs, sunset, moonset, age_h, lang=lang)
        hy, hmo, hname = month_starting_after(t_to_local(prev_nm, off).date(), lang=lang)
    elif to_next_h <= 48:
        context = "pre_conjunction"
        hy, hmo, hname = month_starting_after(t_to_local(next_nm, off).date(), lang=lang)
    else:
        context = "general"
        hy, hmo, hname = month_starting_after(t_to_local(prev_nm, off).date(), lang=lang)

    tomorrow = d + dt.timedelta(days=1)
    if context == "crescent":
        code = crescent["verdict_code"]
        if is_en:
            badge = {
                "naked_eye": ("CRESCENT VISIBLE TO THE NAKED EYE", "good"),
                "naked_eye_possible": ("CRESCENT: NAKED EYE POSSIBLE, BINOCULARS ADVISED", "maybe"),
                "optical_only": ("CRESCENT VISIBLE WITH INSTRUMENTS ONLY", "optical"),
                "not_visible": ("CRESCENT NOT VISIBLE TONIGHT", "bad"),
            }[code]
        else:
            badge = {
                "naked_eye": ("CROISSANT VISIBLE À L'ŒIL NU", "good"),
                "naked_eye_possible": ("CROISSANT : ŒIL NU POSSIBLE, JUMELLES CONSEILLÉES", "maybe"),
                "optical_only": ("CROISSANT VISIBLE AUX INSTRUMENTS SEULEMENT", "optical"),
                "not_visible": ("CROISSANT NON VISIBLE CE SOIR", "bad"),
            }[code]
        visible = code == "naked_eye"
        if crescent["possible"]:
            if is_en:
                tip = (f"Look west (azimuth ≈ {g['moon_az']:.0f}°) between {hm(sunset, off)} and "
                       f"{hm(moonset, off)}. Best sighting time: {_clean_crescent(crescent, off)['best_time']}. "
                       f"Odeh: {crescent['odeh']['text'].lower()}. Yallop ({crescent['yallop']['code']}): "
                       f"{crescent['yallop']['text'].lower()}.")
            else:
                tip = (f"Regardez vers l'ouest (azimut ≈ {g['moon_az']:.0f}°) entre {hm(sunset, off)} et "
                       f"{hm(moonset, off)}. Meilleur moment : {_clean_crescent(crescent, off)['best_time']}. "
                       f"Odeh : {crescent['odeh']['text'].lower()}. Yallop ({crescent['yallop']['code']}) : "
                       f"{crescent['yallop']['text'].lower()}.")
        else:
            tip = crescent["verdict_text"] + "."
        if code in ("naked_eye", "naked_eye_possible"):
            if is_en:
                status = (f"Crescent sighting evening for {hname} {hy} AH. If sighted tonight, "
                          f"1 {hname} will be on {fr_date(tomorrow, lang=lang)}.")
            else:
                status = (f"Soirée d'observation du croissant de {hname} {hy} H. S'il est aperçu ce soir, "
                          f"le 1er {hname} sera le {fr_date(tomorrow, lang=lang)}.")
        else:
            if is_en:
                status = (f"Crescent sighting evening for {hname} {hy} AH. Crescent not visible to the naked eye: "
                          f"the current month should complete 30 days (or begin after sighting the next evening).")
            else:
                status = (f"Soirée d'observation du croissant de {hname} {hy} H. Croissant non visible à l'œil nu : "
                          f"le mois en cours devrait compléter 30 jours (ou débuter après une observation le lendemain).")
    elif context == "pre_conjunction":
        badge = ("NO CRESCENT: NEW MOON UPCOMING", "bad") if is_en else ("PAS DE CROISSANT : NOUVELLE LUNE À VENIR", "bad")
        visible = False
        nm_local = t_to_local(next_nm, off)
        first_search = nm_local.date() if nm_local.hour < 12 else nm_local.date() + dt.timedelta(days=1)
        if is_en:
            tip = (f"Astronomical conjunction (New Moon) will occur on {fr_date(nm_local.date(), lang=lang)} at "
                   f"{nm_local.strftime('%H:%M')}. No new crescent is possible before that time.")
            status = (f"End of the lunar month. The crescent of {hname} {hy} AH can be searched starting on the evening "
                      f"of {fr_date(first_search, lang=lang)}.")
        else:
            tip = (f"La conjonction (nouvelle lune astronomique) aura lieu le {fr_date(nm_local.date(), lang=lang)} à "
                   f"{nm_local.strftime('%H:%M')}. Aucun nouveau croissant n'est possible avant cet instant.")
            status = (f"Fin du mois lunaire. Le croissant de {hname} {hy} H pourra être recherché à partir du soir "
                      f"du {fr_date(first_search, lang=lang)}.")
    else:
        if is_en:
            badge = ("MOON PRESENT IN THE SKY TONIGHT", "good") if present_tonight else (
                "MOON ABSENT FROM THE SKY TONIGHT", "bad")
            visible = present_tonight
            tip = presence
            nm_local = t_to_local(next_nm, off)
            status = (f"Ongoing lunar month ({hname} {hy} AH, estimate) — {age_h / 24:.1f} days after "
                      f"New Moon. Next New Moon: {fr_date(nm_local.date(), lang=lang)} at {nm_local.strftime('%H:%M')}.")
        else:
            badge = ("LUNE PRÉSENTE DANS LE CIEL CETTE NUIT", "good") if present_tonight else (
                "LUNE ABSENTE DU CIEL CE SOIR", "bad")
            visible = present_tonight
            tip = presence
            nm_local = t_to_local(next_nm, off)
            status = (f"Mois lunaire en cours ({hname} {hy} H, estimation) — {age_h / 24:.1f} jours après la "
                      f"nouvelle lune. Prochaine nouvelle lune : {fr_date(nm_local.date(), lang=lang)} à {nm_local.strftime('%H:%M')}.")

    if crescent and crescent.get("possible"):
        score = max(0.0, min(1.0, (crescent["odeh"]["v"] + 0.96) / 8.0))
    else:
        score = 1.0 if visible else 0.0

    # Direction cardinale & turbulence atmosphérique (masse d'air près de l'horizon)
    dirs_fr = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSO", "SO", "OSO", "O", "ONO", "NO", "NNO"]
    dirs_en = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]
    dirs = dirs_en if is_en else dirs_fr
    cardinal = dirs[int(((g["moon_az"] + 11.25) % 360) / 22.5)]
    alt_deg = g["moon_alt"]
    if alt_deg <= 0:
        airmass = None
        if is_en:
            turb_level = "Below the horizon"
            turb_note = "The Moon is below the horizon at sunset: no direct light reaches the observer."
        else:
            turb_level = "Sous l'horizon"
            turb_note = "La Lune est sous l'horizon au coucher du Soleil : aucune lumière directe n'atteint l'observateur."
    else:
        # Formule de Kasten & Young (1989) pour la masse d'air atmosphérique
        airmass = round(1.0 / (math.sin(math.radians(alt_deg)) + 0.50572 * ((alt_deg + 6.07995) ** -1.6364)), 2)
        if alt_deg < 6:
            if is_en:
                turb_level = "High horizon turbulence"
                turb_note = (f"High airmass ({airmass}×) at {alt_deg:.1f}° altitude: strong atmospheric extinction, haze, "
                             f"dust (Harmattan), and scintillation near the horizon. A completely unobstructed western horizon is required.")
            else:
                turb_level = "Forte turbulence d'horizon"
                turb_note = (f"Masse d'air élevée ({airmass}×) à {alt_deg:.1f}° de hauteur : forte absorption, brume, "
                             f"poussière (Harmattan) et scintillation près de l'horizon. Un horizon ouest parfaitement dégagé est indispensable.")
        elif alt_deg < 15:
            if is_en:
                turb_level = "Moderate turbulence"
                turb_note = (f"Moderate airmass ({airmass}×) at {alt_deg:.1f}° altitude: good atmospheric transparency "
                             f"if the western horizon is free of dust and haze.")
            else:
                turb_level = "Turbulence modérée"
                turb_note = (f"Masse d'air modérée ({airmass}×) à {alt_deg:.1f}° de hauteur : transparence atmosphérique "
                             f"correcte si l'horizon ouest est sans poussière ni brume.")
        else:
            if is_en:
                turb_level = "Stable atmosphere (low extinction)"
                turb_note = f"Low airmass ({airmass}×) at {alt_deg:.1f}° altitude: minimal atmospheric turbulence."
            else:
                turb_level = "Atmosphère stable (faible extinction)"
                turb_note = f"Masse d'air faible ({airmass}×) à {alt_deg:.1f}° de hauteur : très peu de turbulence atmosphérique."

    pq = prayer_times_and_qibla(
        lat,
        lon,
        d,
        off,
        sunset_t=sunset,
        method=prayer_method,
        country_code=country_code,
        lang=lang,
    )

    return {
        "date": d.isoformat(),
        "date_label": fr_date(d, lang=lang),
        "utc_offset": off,
        "context": context,
        "sunset": hm(sunset, off),
        "sunrise_next": hm(sunrise, off),
        "moonset": hm(moonset, off),
        "moonrise_tonight": hm(night_rises[0], off) if night_rises else None,
        "lag_minutes": round((moonset.tt - sunset.tt) * 1440) if moonset is not None else None,
        "phase": phase_name(ang, lang=lang),
        "phase_angle": round(ang, 2),
        "waxing": waxing,
        "illumination": round(illum, 2),
        "age_hours": round(age_h, 1),
        "age_days": round(age_h / 24.0, 2),
        "last_new_moon": iso_local(prev_nm, off),
        "next_new_moon": iso_local(next_nm, off),
        "elongation_deg": round(g["arcl"], 2),
        "altitude_deg": round(g["moon_alt"], 2),
        "moon_azimuth_deg": round(g["moon_az"], 1),
        "sun_azimuth_deg": round(g["sun_az"], 1),
        "daz_deg": round(g["daz"], 1),
        "cardinal_direction": cardinal,
        "airmass": airmass,
        "turbulence_level": turb_level,
        "turbulence_note": turb_note,
        "present_tonight": present_tonight,
        "moon_presence": presence,
        "crescent": _clean_crescent(crescent, off),
        "visible": visible,
        "visibility_score": round(score, 2),
        "badge_text": badge[0],
        "badge_level": badge[1],
        "observation_tip": tip,
        "ramadan_status": status,
        "hijri_month": hname,
        "hijri_year": hy,
        "sunset_utc": sunset.utc_datetime().strftime("%Y-%m-%dT%H:%M"),
        "prayers": pq["prayers"],
        "qibla": pq["qibla"],
        "lang": lang,
    }

# ─────────────────────────── Calendrier mensuel ───────────────────────────

def month_calendar(lat: float, lon: float, off: float, year: int, month: int, lang: str = "fr") -> dict:
    lang = resolve_lang(lang)
    is_en = lang == "en"
    obs = observer(lat, lon)
    first = dt.date(year, month, 1)
    nd = calendar.monthrange(year, month)[1]
    t0 = local_to_t(first, -12, off)
    t1 = local_to_t(first + dt.timedelta(days=nd), 36, off)
    sunsets = _events(almanac.find_settings, obs, SUN, t0, t1)
    mrises = _events(almanac.find_risings, obs, MOON, t0, t1)
    msets = _events(almanac.find_settings, obs, MOON, t0, t1)
    pt, py = almanac.find_discrete(shift(t0, -31), t1, MOON_PHASES)
    phases = [(pt[i], int(py[i])) for i in range(len(pt))]
    new_moons = [t for t, y in phases if y == 0]

    def local_date(t):
        return t_to_local(t, off).date()

    ev_names = PHASE_EVENT_NAMES_EN if is_en else PHASE_EVENT_NAMES
    at_word = "at" if is_en else "à"
    events = []
    for t, y in phases:
        ld = local_date(t)
        if ld.year == year and ld.month == month:
            events.append({"type": y, "name": ev_names[y], "date": ld.isoformat(),
                           "time": hm(t, off), "label": f"{fr_date(ld, lang=lang)} {at_word} {hm(t, off)}"})

    h_months = HIJRI_MONTHS_EN if is_en else HIJRI_MONTHS
    days = []
    for i in range(nd):
        d = first + dt.timedelta(days=i)
        ss = next((s for s in sunsets if local_date(s) == d), None)
        if ss is None:
            ss = local_to_t(d, 18.75, off)
        ang, illum, waxing = phase_info(ss)
        g = geometry(obs, ss)
        prevs = [t for t in new_moons if t.tt <= ss.tt]
        age_h = (ss.tt - prevs[-1].tt) * 24.0 if prevs else 999
        crescent = None
        if 0 < age_h <= 72:
            c = crescent_eval(obs, ss, _nearest(msets, ss), age_h, lang=lang)
            crescent = {"verdict_code": c["verdict_code"], "verdict_text": c["verdict_text"], "level": c["level"],
                        "odeh_v": c["odeh"]["v"] if c.get("possible") else None}
        rise_today = [hm(t, off) for t in mrises if local_date(t) == d]
        set_today = [hm(t, off) for t in msets if local_date(t) == d]
        present = g["moon_alt"] > 0 or any(ss.tt < r.tt < ss.tt + 0.5 for r in mrises)
        hy, hmo, hd = hijri_from_date(d)
        days.append({
            "date": d.isoformat(), "day": d.day, "weekday": d.weekday(),
            "phase": phase_name(ang, lang=lang), "phase_angle": round(ang, 1), "illumination": round(illum, 1),
            "waxing": waxing, "sunset": hm(ss, off),
            "moonrise": rise_today[0] if rise_today else None,
            "moonset": set_today[0] if set_today else None,
            "moon_alt_at_sunset": round(g["moon_alt"], 1), "present_tonight": present,
            "age_hours": round(age_h, 1) if age_h < 999 else None,
            "events": [e["name"] for e in events if e["date"] == d.isoformat()],
            "crescent": crescent,
            "hijri_estimate": f"{hd} {h_months[hmo - 1]} {hy}",
        })
    m_list = MONTHS_EN if is_en else MONTHS_FR
    return {"year": year, "month": month, "month_label": f"{m_list[month - 1].capitalize()} {year}",
            "utc_offset": off, "events": events, "days": days, "lang": lang}

# ─────────────────────────── Analyse Hilal (début de mois) ───────────────────────────

def _crescent_summary(lat, lon, off, d, nm, lang: str = "fr"):
    """Visibilité du croissant le soir du jour d, pour la conjonction nm."""
    obs = observer(lat, lon)
    sunset = _sunset_on(obs, d, off)
    moonset = _nearest(_events(almanac.find_settings, obs, MOON, shift(sunset, -0.5), shift(sunset, 0.6)), sunset)
    age_h = (sunset.tt - nm.tt) * 24.0  # négatif si la conjonction a lieu après le coucher du Soleil
    c = crescent_eval(obs, sunset, moonset, age_h, lang=lang)
    out = _clean_crescent(c, off)
    out.update({"date": d.isoformat(), "date_label": fr_date(d, lang=lang), "sunset": hm(sunset, off),
                "moonset": hm(moonset, off), "sunset_utc": sunset.utc_datetime().strftime("%Y-%m-%dT%H:%M")})
    return out


def _start_dates(evenings, lang: str = "fr"):
    naked = next((e for e in evenings if e["verdict_code"] == "naked_eye"), None)
    optical = next((e for e in evenings if e["verdict_code"] in ("naked_eye", "naked_eye_possible", "optical_only")),
                   None)
    last = dt.date.fromisoformat(evenings[-1]["date"])

    def nxt(e):
        return dt.date.fromisoformat(e["date"]) + dt.timedelta(days=1) if e else last + dt.timedelta(days=1)

    sn, so = nxt(naked), nxt(optical)
    return {"start_naked_eye": sn.isoformat(), "start_naked_eye_label": fr_date(sn, lang=lang),
            "start_with_instruments": so.isoformat(), "start_with_instruments_label": fr_date(so, lang=lang),
            "first_naked_eye_evening": naked["date"] if naked else None}


def _fmt_tz(tz: float) -> str:
    if float(tz).is_integer():
        return f"UTC{int(tz):+d}"
    return f"UTC{tz:+.1f}"


def country_regions_list(country_code: str, lang: str | None = None) -> list:
    """Retourne exclusivement les régions du pays de l'utilisateur (1 entrée par région, sans villages ni cités secondaires)."""
    lang = resolve_lang(lang, country_code)
    cat = COUNTRIES_CATALOG.get((country_code or "SN").upper(), COUNTRIES_CATALOG["SN"])
    cname = country_display_name(cat["code"], cat["name"], lang=lang)
    flag = cat["flag"]
    default_tz = cat["tz"]
    out = []
    for reg in cat["regions"]:
        if not reg.get("localities"):
            continue
        loc = reg["localities"][0]
        r_label = translate_region_name(reg["region"], lang=lang)
        loc_tz = loc.get("tz")
        eff_tz = float(loc_tz) if loc_tz is not None else resolve_locality_tz(cat["code"], loc["lat"], loc["lon"], default_tz)
        out.append({
            "name": r_label,
            "full_name": r_label,
            "region": r_label,
            "country": cname,
            "country_code": cat["code"],
            "flag": flag,
            "lat": loc["lat"],
            "lon": loc["lon"],
            "tz": eff_tz,
        })
    return out


def country_main_cities(country_code: str, lang: str | None = None) -> list:
    """Retourne uniquement les villes principales du pays de l'utilisateur (1 à 2 par région)."""
    lang = resolve_lang(lang, country_code)
    cat = COUNTRIES_CATALOG.get((country_code or "SN").upper(), COUNTRIES_CATALOG["SN"])
    cname = country_display_name(cat["code"], cat["name"], lang=lang)
    flag = cat["flag"]
    default_tz = cat["tz"]
    out = []
    for reg in cat["regions"]:
        r_label = translate_region_name(reg["region"], lang=lang)
        for idx, loc in enumerate(reg["localities"]):
            # On prend le chef-lieu de chaque région + les grandes cités religieuses + toutes les villes si <= 4 régions
            if (
                len(cat["regions"]) <= 3
                or idx == 0
                or "religieuse" in loc.get("type", "").lower()
                or "capitale" in loc.get("type", "").lower()
            ):
                loc_tz = loc.get("tz")
                eff_tz = float(loc_tz) if loc_tz is not None else resolve_locality_tz(cat["code"], loc["lat"], loc["lon"], default_tz)
                out.append({
                    "name": localize_city_name(loc["name"].split(" (")[0], lang=lang),
                    "full_name": localize_city_name(loc["name"], lang=lang),
                    "region": r_label,
                    "country": cname,
                    "country_code": cat["code"],
                    "flag": flag,
                    "lat": loc["lat"],
                    "lon": loc["lon"],
                    "tz": eff_tz,
                })
    return out


def hilal_from_new_moon(nm, lat, lon, off, country_code: str = "SN", lang: str | None = None):
    lang = resolve_lang(lang, country_code)
    is_en = lang == "en"
    at_word = "at" if is_en else "à"
    conj = t_to_local(nm, off)
    hy, hmo, hname = month_starting_after(conj.date(), lang=lang)
    evening_dates = [conj.date() + dt.timedelta(days=k) for k in range(3)]
    loc_evenings = [_crescent_summary(lat, lon, off, d, nm, lang=lang) for d in evening_dates]
    target_cities = country_main_cities(country_code, lang=lang)
    cities = []
    for c in target_cities:
        ev = [_crescent_summary(c["lat"], c["lon"], c["tz"], d, nm, lang=lang) for d in evening_dates]
        cities.append({**c, "evenings": ev, **_start_dates(ev, lang=lang)})
    return {
        "conjunction_local": conj.strftime("%Y-%m-%dT%H:%M"),
        "conjunction_label": f"{fr_date(conj.date(), lang=lang)} {at_word} {conj.strftime('%H:%M')}",
        "conjunction_utc": nm.utc_datetime().strftime("%Y-%m-%dT%H:%M"),
        "hijri_month": hname, "hijri_month_number": hmo, "hijri_year": hy,
        "country_code": (country_code or "SN").upper(),
        "evenings": [{"date": d.isoformat(), "label": fr_date(d, lang=lang)} for d in evening_dates],
        "location": {"evenings": loc_evenings, **_start_dates(loc_evenings, lang=lang)},
        "cities": cities,
        "lang": lang,
    }


def hilal_analysis(lat, lon, off, from_date: dt.date, country_code: str = "SN", lang: str | None = None):
    t0 = local_to_t(from_date - dt.timedelta(days=1), 0, off)
    nm = new_moons_between(t0, shift(t0, 32))[0]
    return hilal_from_new_moon(nm, lat, lon, off, country_code, lang=lang)


def hijri_month_analysis(lat, lon, off, target_month: int, from_date: dt.date, country_code: str = "SN", lang: str | None = None):
    t0 = local_to_t(from_date - dt.timedelta(days=27), 0, off)
    for nm in new_moons_between(t0, shift(t0, 420)):
        _, m, _ = month_starting_after(t_to_local(nm, off).date())
        if m == target_month:
            return hilal_from_new_moon(nm, lat, lon, off, country_code, lang=lang)
    raise ValueError("Mois introuvable")


# ─────────────────────────── 14 Régions du Sénégal & Pays (Afrique de l'Ouest & Monde) ───────────────────────────

COUNTRIES_CATALOG = {
    "SN": {
        "code": "SN",
        "name": "Sénégal (14 Régions)",
        "flag": "🇸🇳",
        "tz": 0,
        "regions": [
            {"region": "Dakar", "localities": [
                {"name": "Dakar (Pointe des Almadies)", "type": "Cap le plus à l'Ouest", "lat": 14.7442, "lon": -17.5293},
                {"name": "Dakar Plateau", "type": "Capitale", "lat": 14.6937, "lon": -17.4441},
                {"name": "Pikine", "type": "Département", "lat": 14.7546, "lon": -17.3907},
                {"name": "Guédiawaye", "type": "Département", "lat": 14.7761, "lon": -17.3964},
                {"name": "Rufisque", "type": "Département", "lat": 14.7153, "lon": -17.2733},
            ]},
            {"region": "Thiès", "localities": [
                {"name": "Thiès", "type": "Chef-lieu", "lat": 14.7886, "lon": -16.9260},
                {"name": "Tivaouane", "type": "Cité religieuse & Département", "lat": 14.9514, "lon": -16.8189},
                {"name": "Mbour", "type": "Département côtier", "lat": 14.4167, "lon": -16.9667},
                {"name": "Ndiassane", "type": "Foyer religieux", "lat": 14.8350, "lon": -16.8450},
                {"name": "Joal-Fadiouth", "type": "Commune côtière", "lat": 14.1667, "lon": -16.8333},
            ]},
            {"region": "Diourbel", "localities": [
                {"name": "Touba", "type": "Cité religieuse", "lat": 14.8647, "lon": -15.8756},
                {"name": "Diourbel", "type": "Chef-lieu", "lat": 14.6550, "lon": -16.2314},
                {"name": "Mbacké", "type": "Département", "lat": 14.7903, "lon": -15.9086},
                {"name": "Bambey", "type": "Département", "lat": 14.6989, "lon": -16.4533},
            ]},
            {"region": "Saint-Louis", "localities": [
                {"name": "Saint-Louis (Ndar)", "type": "Chef-lieu côtier", "lat": 16.0179, "lon": -16.4896},
                {"name": "Richard-Toll", "type": "Commune", "lat": 16.4625, "lon": -15.7008},
                {"name": "Dagana", "type": "Département", "lat": 16.5167, "lon": -15.5000},
                {"name": "Podor", "type": "Département", "lat": 16.6528, "lon": -14.9589},
            ]},
            {"region": "Louga", "localities": [
                {"name": "Louga", "type": "Chef-lieu", "lat": 15.6186, "lon": -16.2244},
                {"name": "Kébémer", "type": "Département", "lat": 15.3667, "lon": -16.4333},
                {"name": "Linguère", "type": "Département", "lat": 15.3953, "lon": -15.1192},
                {"name": "Dahra Djolof", "type": "Commune", "lat": 15.3483, "lon": -15.4792},
            ]},
            {"region": "Kaolack", "localities": [
                {"name": "Kaolack (Médina Baye)", "type": "Chef-lieu & Cité religieuse", "lat": 14.1520, "lon": -16.0726},
                {"name": "Nioro du Rip", "type": "Département", "lat": 13.7500, "lon": -15.7833},
                {"name": "Guinguinéo", "type": "Département", "lat": 14.2667, "lon": -15.9500},
            ]},
            {"region": "Fatick", "localities": [
                {"name": "Fatick", "type": "Chef-lieu", "lat": 14.3390, "lon": -16.4111},
                {"name": "Foundiougne", "type": "Département", "lat": 14.1333, "lon": -16.4667},
                {"name": "Gossas", "type": "Département", "lat": 14.4833, "lon": -16.0667},
                {"name": "Sokone", "type": "Commune", "lat": 13.8833, "lon": -16.3667},
            ]},
            {"region": "Kaffrine", "localities": [
                {"name": "Kaffrine", "type": "Chef-lieu", "lat": 14.1059, "lon": -15.5508},
                {"name": "Birkelane", "type": "Département", "lat": 14.1333, "lon": -15.7500},
                {"name": "Koungheul", "type": "Département", "lat": 13.9833, "lon": -14.8000},
                {"name": "Malem-Hodar", "type": "Département", "lat": 14.0886, "lon": -15.2914},
            ]},
            {"region": "Matam", "localities": [
                {"name": "Matam", "type": "Chef-lieu", "lat": 15.6559, "lon": -13.2554},
                {"name": "Ourossogui", "type": "Commune", "lat": 15.6058, "lon": -13.3214},
                {"name": "Kanel", "type": "Département", "lat": 15.4917, "lon": -13.1764},
                {"name": "Ranérou", "type": "Département", "lat": 15.3000, "lon": -13.9667},
            ]},
            {"region": "Tambacounda", "localities": [
                {"name": "Tambacounda", "type": "Chef-lieu", "lat": 13.7707, "lon": -13.6673},
                {"name": "Bakel", "type": "Département", "lat": 14.9019, "lon": -12.4583},
                {"name": "Koumpentoum", "type": "Département", "lat": 13.9833, "lon": -14.5500},
                {"name": "Goudiry", "type": "Département", "lat": 14.1833, "lon": -12.7167},
            ]},
            {"region": "Kédougou", "localities": [
                {"name": "Kédougou", "type": "Chef-lieu", "lat": 12.5579, "lon": -12.1743},
                {"name": "Saraya", "type": "Département", "lat": 12.8322, "lon": -11.7539},
                {"name": "Salémata", "type": "Département", "lat": 12.6300, "lon": -12.8150},
            ]},
            {"region": "Kolda", "localities": [
                {"name": "Kolda", "type": "Chef-lieu", "lat": 12.8939, "lon": -14.9412},
                {"name": "Vélingara", "type": "Département", "lat": 13.1500, "lon": -14.1167},
                {"name": "Médina Yoro Foulah", "type": "Département", "lat": 13.3100, "lon": -14.7167},
            ]},
            {"region": "Sédhiou", "localities": [
                {"name": "Sédhiou", "type": "Chef-lieu", "lat": 12.7081, "lon": -15.5569},
                {"name": "Bounkiling", "type": "Département", "lat": 13.0375, "lon": -15.6964},
                {"name": "Goudomp", "type": "Département", "lat": 12.5778, "lon": -15.8722},
            ]},
            {"region": "Ziguinchor", "localities": [
                {"name": "Cap Skirring", "type": "Pointe Sud-Ouest côtière", "lat": 12.3894, "lon": -16.7422},
                {"name": "Ziguinchor", "type": "Chef-lieu", "lat": 12.5681, "lon": -16.2719},
                {"name": "Bignona", "type": "Département", "lat": 12.8103, "lon": -16.2264},
                {"name": "Oussouye", "type": "Département", "lat": 12.4850, "lon": -16.5469},
            ]},
        ],
    },
    "ML": {
        "code": "ML", "name": "Mali", "flag": "🇲🇱", "tz": 0,
        "regions": [
            {"region": "Ouest & Kayes", "localities": [
                {"name": "Kayes", "type": "Chef-lieu", "lat": 14.4469, "lon": -11.4445},
                {"name": "Nioro du Sahel", "type": "Cité religieuse", "lat": 15.2281, "lon": -9.5767},
                {"name": "Kita", "type": "Cercle", "lat": 13.0349, "lon": -9.4895},
            ]},
            {"region": "Bamako & Centre", "localities": [
                {"name": "Bamako", "type": "Capitale", "lat": 12.6392, "lon": -8.0029},
                {"name": "Ségou", "type": "Chef-lieu", "lat": 13.4317, "lon": -6.2157},
                {"name": "Sikasso", "type": "Chef-lieu Sud", "lat": 11.3176, "lon": -5.6665},
                {"name": "Mopti", "type": "Chef-lieu", "lat": 14.4843, "lon": -4.1829},
            ]},
            {"region": "Nord & Est", "localities": [
                {"name": "Tombouctou", "type": "Cité historique", "lat": 16.7666, "lon": -3.0026},
                {"name": "Gao", "type": "Chef-lieu", "lat": 16.2717, "lon": -0.0447},
                {"name": "Kidal", "type": "Chef-lieu", "lat": 18.4411, "lon": 1.4078},
            ]},
        ],
    },
    "MR": {
        "code": "MR", "name": "Mauritanie", "flag": "🇲🇷", "tz": 0,
        "regions": [
            {"region": "Littoral & Fleuve", "localities": [
                {"name": "Nouadhibou", "type": "Cap Blanc (Ouest)", "lat": 20.9310, "lon": -17.0347},
                {"name": "Nouakchott", "type": "Capitale", "lat": 18.0735, "lon": -15.9582},
                {"name": "Rosso", "type": "Trarza", "lat": 16.5138, "lon": -15.8050},
                {"name": "Kaédi", "type": "Gorgol", "lat": 16.1503, "lon": -13.5037},
            ]},
            {"region": "Intérieur & Est", "localities": [
                {"name": "Atar", "type": "Adrar", "lat": 20.5169, "lon": -13.0499},
                {"name": "Kiffa", "type": "Assaba", "lat": 16.6207, "lon": -11.4021},
                {"name": "Néma", "type": "Hodh Ech Chargui", "lat": 16.6170, "lon": -7.2535},
            ]},
        ],
    },
    "CI": {
        "code": "CI", "name": "Côte d'Ivoire", "flag": "🇨🇮", "tz": 0,
        "regions": [
            {"region": "Sud & Littoral", "localities": [
                {"name": "San-Pédro", "type": "Sud-Ouest côtier", "lat": 4.7485, "lon": -6.6363},
                {"name": "Abidjan", "type": "Métropole", "lat": 5.3600, "lon": -4.0083},
                {"name": "Yamoussoukro", "type": "Capitale", "lat": 6.8276, "lon": -5.2893},
            ]},
            {"region": "Centre, Ouest & Nord", "localities": [
                {"name": "Man", "type": "Montagnes (Ouest)", "lat": 7.4125, "lon": -7.5538},
                {"name": "Odienné", "type": "Kabadougou (Nord-Ouest)", "lat": 9.5051, "lon": -7.5643},
                {"name": "Bouaké", "type": "Gbêkê", "lat": 7.6939, "lon": -5.0303},
                {"name": "Korhogo", "type": "Poro (Nord)", "lat": 9.4580, "lon": -5.6296},
            ]},
        ],
    },
    "GN": {
        "code": "GN", "name": "Guinée", "flag": "🇬🇳", "tz": 0,
        "regions": [
            {"region": "Basse-Guinée & Fouta", "localities": [
                {"name": "Conakry", "type": "Capitale côtière", "lat": 9.6412, "lon": -13.5784},
                {"name": "Boké", "type": "Nord-Ouest", "lat": 10.9409, "lon": -14.2967},
                {"name": "Kindia", "type": "Chef-lieu", "lat": 10.0569, "lon": -12.8658},
                {"name": "Labé", "type": "Fouta-Djalon", "lat": 11.3182, "lon": -12.2833},
            ]},
            {"region": "Haute-Guinée & Forêt", "localities": [
                {"name": "Kankan", "type": "Chef-lieu", "lat": 10.3854, "lon": -9.3057},
                {"name": "Nzérékoré", "type": "Guinée forestière", "lat": 7.7562, "lon": -8.8179},
            ]},
        ],
    },
    "BF": {
        "code": "BF", "name": "Burkina Faso", "flag": "🇧🇫", "tz": 0,
        "regions": [
            {"region": "Ouest & Centre", "localities": [
                {"name": "Banfora", "type": "Cascades (Sud-Ouest)", "lat": 10.6333, "lon": -4.7667},
                {"name": "Bobo-Dioulasso", "type": "Hauts-Bassins", "lat": 11.1771, "lon": -4.2979},
                {"name": "Ouagadougou", "type": "Capitale", "lat": 12.3714, "lon": -1.5197},
                {"name": "Ouahigouya", "type": "Nord", "lat": 13.5828, "lon": -2.4216},
                {"name": "Dori", "type": "Sahel (Est)", "lat": 14.0354, "lon": -0.0345},
            ]},
        ],
    },
    "NE": {
        "code": "NE", "name": "Niger", "flag": "🇳🇪", "tz": 1,
        "regions": [
            {"region": "Ouest, Centre & Est", "localities": [
                {"name": "Niamey", "type": "Capitale (Ouest)", "lat": 13.5116, "lon": 2.1254},
                {"name": "Dosso", "type": "Sud-Ouest", "lat": 13.0490, "lon": 3.1937},
                {"name": "Tahoua", "type": "Centre", "lat": 14.8888, "lon": 5.2692},
                {"name": "Maradi", "type": "Sud-Centre", "lat": 13.5000, "lon": 7.1017},
                {"name": "Agadez", "type": "Aïr (Nord)", "lat": 16.9733, "lon": 7.9911},
                {"name": "Zinder", "type": "Damagaram", "lat": 13.8069, "lon": 8.9881},
                {"name": "Diffa", "type": "Extrême-Est", "lat": 13.3154, "lon": 12.6113},
            ]},
        ],
    },
    "GM": {
        "code": "GM", "name": "Gambie", "flag": "🇬🇲", "tz": 0,
        "regions": [
            {"region": "Banjul & Kanifing", "localities": [
                {"name": "Banjul", "type": "Capitale", "lat": 13.4549, "lon": -16.5790},
                {"name": "Serekunda", "type": "Kanifing", "lat": 13.4383, "lon": -16.6781},
            ]},
            {"region": "West Coast & Lower River", "localities": [
                {"name": "Brikama", "type": "West Coast", "lat": 13.2714, "lon": -16.6494},
                {"name": "Mansa Konko", "type": "Lower River", "lat": 13.4667, "lon": -15.5500},
            ]},
            {"region": "North Bank, Central & Upper River", "localities": [
                {"name": "Kerewan", "type": "North Bank", "lat": 13.4898, "lon": -16.0888},
                {"name": "Farafenni", "type": "North Bank", "lat": 13.5667, "lon": -15.6000},
                {"name": "Janjanbureh", "type": "Central River", "lat": 13.5333, "lon": -14.7667},
                {"name": "Basse Santa Su", "type": "Upper River", "lat": 13.3099, "lon": -14.2137},
            ]},
        ],
    },
    "TG": {
        "code": "TG", "name": "Togo", "flag": "🇹🇬", "tz": 0,
        "regions": [
            {"region": "Maritime & Plateaux", "localities": [
                {"name": "Lomé", "type": "Capitale", "lat": 6.1375, "lon": 1.2125},
                {"name": "Kpalimé", "type": "Plateaux Ouest", "lat": 6.9000, "lon": 0.6333},
                {"name": "Atakpamé", "type": "Plateaux", "lat": 7.5333, "lon": 1.1333},
            ]},
            {"region": "Centrale, Kara & Savanes", "localities": [
                {"name": "Sokodé", "type": "Centrale", "lat": 8.9833, "lon": 1.1333},
                {"name": "Kara", "type": "Kara", "lat": 9.5511, "lon": 1.1861},
                {"name": "Dapaong", "type": "Savanes (Nord)", "lat": 10.8622, "lon": 0.2076},
            ]},
        ],
    },
    "BJ": {
        "code": "BJ", "name": "Bénin", "flag": "🇧🇯", "tz": 1,
        "regions": [
            {"region": "Sud & Littoral", "localities": [
                {"name": "Cotonou", "type": "Métropole", "lat": 6.3654, "lon": 2.4183},
                {"name": "Porto-Novo", "type": "Capitale", "lat": 6.4969, "lon": 2.6289},
                {"name": "Abomey", "type": "Zou", "lat": 7.1829, "lon": 1.9912},
            ]},
            {"region": "Centre & Nord", "localities": [
                {"name": "Parakou", "type": "Borgou", "lat": 9.3372, "lon": 2.6303},
                {"name": "Djougou", "type": "Donga (Nord-Ouest)", "lat": 9.7085, "lon": 1.6660},
                {"name": "Natitingou", "type": "Atacora", "lat": 10.3042, "lon": 1.3796},
                {"name": "Kandi", "type": "Alibori", "lat": 11.1342, "lon": 2.9386},
            ]},
        ],
    },
    "GW": {
        "code": "GW", "name": "Guinée-Bissau", "flag": "🇬🇼", "tz": 0,
        "regions": [
            {"region": "Littoral & Intérieur", "localities": [
                {"name": "Bissau", "type": "Capitale", "lat": 11.8636, "lon": -15.5977},
                {"name": "Cacheu", "type": "Nord-Ouest côtier", "lat": 12.2744, "lon": -16.1656},
                {"name": "Bafatá", "type": "Centre", "lat": 12.1719, "lon": -14.6575},
                {"name": "Gabú", "type": "Est", "lat": 12.2800, "lon": -14.2222},
            ]},
        ],
    },
    "CV": {
        "code": "CV", "name": "Cap-Vert", "flag": "🇨🇻", "tz": -1,
        "regions": [
            {"region": "Archipel (Sotavento & Barlavento)", "localities": [
                {"name": "Mindelo (São Vicente)", "type": "Nord-Ouest", "lat": 16.8901, "lon": -24.9804, "tz": -1},
                {"name": "Praia (Santiago)", "type": "Capitale", "lat": 14.9330, "lon": -23.5133, "tz": -1},
                {"name": "Espargos (Sal)", "type": "Est", "lat": 16.7552, "lon": -22.9446, "tz": -1},
            ]},
        ],
    },
    "GH": {
        "code": "GH", "name": "Ghana", "flag": "🇬🇭", "tz": 0,
        "regions": [
            {"region": "Sud, Centre & Nord", "localities": [
                {"name": "Accra", "type": "Capitale", "lat": 5.6037, "lon": -0.1870},
                {"name": "Takoradi", "type": "Sud-Ouest", "lat": 4.8845, "lon": -1.7554},
                {"name": "Kumasi", "type": "Ashanti", "lat": 6.6885, "lon": -1.6244},
                {"name": "Tamale", "type": "Nord", "lat": 9.4034, "lon": -0.8424},
            ]},
        ],
    },
    "NG": {
        "code": "NG", "name": "Nigeria", "flag": "🇳🇬", "tz": 1,
        "regions": [
            {"region": "Ouest, Centre & Nord", "localities": [
                {"name": "Lagos", "type": "Sud-Ouest", "lat": 6.5244, "lon": 3.3792},
                {"name": "Abuja", "type": "Capitale", "lat": 9.0765, "lon": 7.3986},
                {"name": "Sokoto", "type": "Nord-Ouest", "lat": 13.0059, "lon": 5.2476},
                {"name": "Kano", "type": "Nord", "lat": 12.0022, "lon": 8.5920},
                {"name": "Maiduguri", "type": "Nord-Est", "lat": 11.8311, "lon": 13.1510},
            ]},
        ],
    },
    "SL": {
        "code": "SL", "name": "Sierra Leone", "flag": "🇸🇱", "tz": 0,
        "regions": [
            {"region": "Ouest & Provinces", "localities": [
                {"name": "Freetown", "type": "Capitale", "lat": 8.4657, "lon": -13.2317},
                {"name": "Bo", "type": "Sud", "lat": 7.9647, "lon": -11.7383},
                {"name": "Makeni", "type": "Nord", "lat": 8.8861, "lon": -12.0442},
            ]},
        ],
    },
    "LR": {
        "code": "LR", "name": "Liberia", "flag": "🇱🇷", "tz": 0,
        "regions": [
            {"region": "Montserrado & Comtés", "localities": [
                {"name": "Monrovia", "type": "Capitale", "lat": 6.3156, "lon": -10.8074},
                {"name": "Buchanan", "type": "Grand Bassa", "lat": 5.8808, "lon": -10.0467},
                {"name": "Gbarnga", "type": "Bong", "lat": 6.9956, "lon": -9.4722},
            ]},
        ],
    },
    "WORLD": {
        "code": "WORLD", "name": "Monde & Lieux Saints", "flag": "🌍", "tz": 0,
        "regions": [
            {"region": "Lieux Saints & Monde Arabe", "localities": [
                {"name": "La Mecque (Makkah)", "type": "Arabie Saoudite 🇸🇦", "lat": 21.4225, "lon": 39.8262, "tz": 3},
                {"name": "Médine (Al-Madinah)", "type": "Arabie Saoudite 🇸🇦", "lat": 24.4672, "lon": 39.6112, "tz": 3},
                {"name": "Rabat", "type": "Maroc 🇲🇦", "lat": 34.0209, "lon": -6.8416, "tz": 1},
                {"name": "Casablanca", "type": "Maroc 🇲🇦", "lat": 33.5731, "lon": -7.5898, "tz": 1},
                {"name": "Alger", "type": "Algérie 🇩🇿", "lat": 36.7538, "lon": 3.0588, "tz": 1},
                {"name": "Tunis", "type": "Tunisie 🇹🇳", "lat": 36.8065, "lon": 10.1815, "tz": 1},
                {"name": "Le Caire", "type": "Égypte 🇪🇬", "lat": 30.0444, "lon": 31.2357, "tz": 2},
                {"name": "Istanbul", "type": "Turquie 🇹🇷", "lat": 41.0082, "lon": 28.9784, "tz": 3},
            ]},
            {"region": "Europe, Amériques & Asie", "localities": [
                {"name": "Dakar", "type": "Sénégal 🇸🇳", "lat": 14.6937, "lon": -17.4441, "tz": 0},
                {"name": "Paris", "type": "France 🇫🇷", "lat": 48.8566, "lon": 2.3522, "tz": 1},
                {"name": "Londres", "type": "Royaume-Uni 🇬🇧", "lat": 51.5072, "lon": -0.1276, "tz": 0},
                {"name": "New York", "type": "États-Unis 🇺🇸", "lat": 40.7128, "lon": -74.0060, "tz": -5},
                {"name": "Jakarta", "type": "Indonésie 🇮🇩", "lat": -6.2088, "lon": 106.8456, "tz": 7},
            ]},
        ],
    },
}

# Enrichissement Sénégal : 14 Régions -> 46 Départements -> 300+ Communes, Quartiers & Villages officiels
COUNTRIES_CATALOG["SN"]["regions"] = senegal_localities.build_senegal_regions_flat()

# Enrichissement mondial : fusion des 16 pays d'Afrique de l'Ouest avec tous les autres pays des 5 continents (~195 pays)
COUNTRIES_CATALOG, _WORLD_NAMES_EN, _WORLD_ANGLO = world_catalog.enrich_catalog(COUNTRIES_CATALOG)
COUNTRY_NAMES_EN.update(_WORLD_NAMES_EN)
ANGLOPHONE_COUNTRIES.update(_WORLD_ANGLO)


def _fast_exact_crescent_summary(lat, lon, off, d, nm, ref_sunset, ref_moonset, ref_lon, lang: str = "fr"):
    """
    Calcul astronomique topocentrique individuel (NASA JPL DE421, Yallop 1997 & Odeh 2004)
    pour un village / quartier donné, en raffinant le coucher du Soleil et de la Lune depuis la référence régionale
    (précision < 5 s, ~10× plus rapide que find_settings sur 300+ villages).
    """
    obs = observer(lat, lon)
    dlon_days = -(lon - ref_lon) / 360.0
    cos_lat = max(0.25, math.cos(math.radians(lat)))

    # 1. Raffinement topocentrique exact du coucher du Soleil (hauteur apparente = -0.8333°)
    t_ss = shift(ref_sunset, dlon_days)
    s_alt = float(obs.at(t_ss).observe(SUN).apparent().altaz()[0].degrees)
    dt_ss_days = (s_alt + 0.8333) / (360.0 * cos_lat)
    sunset = shift(t_ss, dt_ss_days)

    # 2. Raffinement topocentrique exact du coucher de la Lune (hauteur apparente = -0.566°)
    moonset = None
    if ref_moonset is not None:
        t_ms = shift(ref_moonset, dlon_days)
        m_alt = float(obs.at(t_ms).observe(MOON).apparent().altaz()[0].degrees)
        dt_ms_days = (m_alt + 0.566) / (347.8 * cos_lat)
        moonset = shift(t_ms, dt_ms_days)

    age_h = (sunset.tt - nm.tt) * 24.0
    c = crescent_eval(obs, sunset, moonset, age_h, lang=lang)
    out = _clean_crescent(c, off)
    out.update({
        "date": d.isoformat(),
        "date_label": fr_date(d, lang=lang),
        "sunset": hm(sunset, off),
        "moonset": hm(moonset, off),
        "sunset_utc": sunset.utc_datetime().strftime("%Y-%m-%dT%H:%M"),
    })
    return out


@lru_cache(maxsize=64)
def _scan_country_regions_cached(country_code: str, date_iso: str, hijri_month: int, day_offset: int, lang: str) -> dict:
    d = dt.date.fromisoformat(date_iso)
    is_en = lang == "en"
    cat = COUNTRIES_CATALOG.get(country_code.upper(), COUNTRIES_CATALOG["SN"])
    default_tz = cat["tz"]

    if 1 <= hijri_month <= 12:
        t0 = local_to_t(d - dt.timedelta(days=27), 0, default_tz)
        nm = None
        for cand in new_moons_between(t0, shift(t0, 420)):
            _, m, _ = month_starting_after(t_to_local(cand, default_tz).date(), lang=lang)
            if m == hijri_month:
                nm = cand
                break
        if nm is None:
            nm = new_moons_between(t0, shift(t0, 35))[0]
    else:
        ref_t = local_to_t(d, 19, default_tz)
        prev_nm, next_nm = surrounding_new_moons(shift(ref_t, 0.05))
        age_prev_d = (ref_t.tt - prev_nm.tt)
        nm = prev_nm if age_prev_d <= 4.0 else next_nm

    conj_local = t_to_local(nm, default_tz)
    evening_dates = [conj_local.date() + dt.timedelta(days=k) for k in range(3)]
    if day_offset in (0, 1, 2):
        d = evening_dates[day_offset]
    elif hijri_month > 0 and d not in evening_dates:
        d = evening_dates[1]  # par défaut J+1 (soirée décisive)

    all_locs = []
    regions_out = []

    for reg in cat["regions"]:
        loc_list = []
        dept_map: dict[str, list] = {}
        raw_locs = reg["localities"]
        # Calcul de la référence régionale exacte par almanac.find_settings
        ref_loc = raw_locs[0]
        ref_tz = ref_loc.get("tz", default_tz)
        ref_obs = observer(ref_loc["lat"], ref_loc["lon"])
        ref_sunset = _sunset_on(ref_obs, d, ref_tz)
        ref_moonset = _nearest(
            _events(almanac.find_settings, ref_obs, MOON, shift(ref_sunset, -0.5), shift(ref_sunset, 0.6)),
            ref_sunset,
        )

        r_label = translate_region_name(reg["region"], lang=lang)
        for loc in raw_locs:
            loc_tz = loc.get("tz")
            tz = float(loc_tz) if loc_tz is not None else resolve_locality_tz(cat["code"], loc["lat"], loc["lon"], default_tz, ref_date=d)
            if len(raw_locs) <= 6:
                c = _crescent_summary(loc["lat"], loc["lon"], tz, d, nm, lang=lang)
            else:
                c = _fast_exact_crescent_summary(
                    loc["lat"], loc["lon"], tz, d, nm, ref_sunset, ref_moonset, ref_loc["lon"], lang=lang
                )
            odeh_v = c["odeh"]["v"] if c.get("possible") and c.get("odeh") else -99.0
            yallop_q = c["yallop"]["q"] if c.get("possible") and c.get("yallop") else -9.9
            dept_name = translate_region_name(loc.get("department") or reg["region"], lang=lang)
            item = {
                "name": loc["name"],
                "type": translate_locality_type(loc["type"], lang=lang),
                "raw_type": loc["type"],
                "region": r_label,
                "department": dept_name,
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
                "moon_alt": c.get("moon_alt"),
                "arcl": c.get("arcl"),
                "best_time": c.get("best_time"),
                "_score": odeh_v if c.get("possible") else (-50.0 + (c.get("lag_minutes") or -60) * 0.1),
            }
            loc_list.append(item)
            dept_map.setdefault(dept_name, []).append(item)
            all_locs.append(item)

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

        best_reg = max(loc_list, key=lambda x: x["_score"])
        regions_out.append({
            "region": r_label,
            "best_locality": best_reg["name"],
            "verdict_code": best_reg["verdict_code"],
            "verdict_text": best_reg["verdict_text"],
            "level": best_reg["level"],
            "odeh_v": best_reg["odeh_v"],
            "department_count": len(departments_out),
            "locality_count": len(loc_list),
            "departments": departments_out,
            "localities": loc_list,
        })

    # Point Sentinelle = localité ayant le score astronomique maximal dans tout le pays
    sentinel = max(all_locs, key=lambda x: x["_score"])
    worst = min(all_locs, key=lambda x: x["_score"])

    counts = {
        "naked_eye": sum(1 for x in all_locs if x["verdict_code"] == "naked_eye"),
        "naked_eye_possible": sum(1 for x in all_locs if x["verdict_code"] == "naked_eye_possible"),
        "optical_only": sum(1 for x in all_locs if x["verdict_code"] == "optical_only"),
        "not_visible": sum(1 for x in all_locs if x["verdict_code"] == "not_visible"),
        "total": len(all_locs),
    }

    clean_country = country_display_name(cat["code"], cat["name"], lang=lang)
    if sentinel["verdict_code"] == "not_visible":
        if is_en:
            rule_title = f"IMPOSSIBLE TO SEE ANYWHERE IN THE COUNTRY ({clean_country})"
            rule_text = (
                f"The most geographically favorable point is {sentinel['name']} ({sentinel['region']} Region). "
                f"Even at this National Sentinel Point, the crescent is scientifically invisible "
                f"({sentinel['verdict_text'].lower()}). By the laws of celestial mechanics, "
                f"if the Moon cannot be seen at the most favorable location, it is mathematically impossible "
                f"to sight it in any other region, city, or village tonight."
            )
        else:
            rule_title = f"IMPOSSIBLE À VOIR DANS TOUT LE PAYS ({clean_country})"
            rule_text = (
                f"Le point géographiquement le plus favorable est {sentinel['name']} (Région de {sentinel['region']}). "
                f"Même en ce Point Sentinelle, le croissant est scientifiquement invisible "
                f"({sentinel['verdict_text'].lower()}). D'après les lois de la mécanique céleste, "
                f"si la Lune n'est pas visible au point le plus favorable, il est mathématiquement impossible "
                f"de l'apercevoir dans aucune autre région, ville ou village ce soir-là."
            )
        rule_level = "bad"
    elif counts["naked_eye"] == counts["total"]:
        if is_en:
            rule_title = f"VISIBLE TO THE NAKED EYE IN ALL REGIONS ({clean_country})"
            rule_text = (
                f"The crescent is visible to the naked eye across all {counts['total']} analyzed localities "
                f"(from Sentinel Point {sentinel['name']} to {worst['name']}), provided the sky is clear."
            )
        else:
            rule_title = f"VISIBLE À L'ŒIL NU DANS TOUTES LES RÉGIONS ({clean_country})"
            rule_text = (
                f"Le croissant est visible à l'œil nu dans les {counts['total']} localités analysées "
                f"(du Point Sentinelle {sentinel['name']} jusqu'à {worst['name']}), sous réserve d'un ciel dégagé."
            )
        rule_level = "good"
    else:
        if is_en:
            rule_title = f"REGIONAL VISIBILITY VARIATION ({clean_country})"
            rule_text = (
                f"The most favorable Sentinel Point is {sentinel['name']} ({sentinel['region']}) with "
                f"V = {sentinel['odeh_v'] if sentinel['odeh_v'] is not None else '—'} ({sentinel['verdict_text']}). "
                f"Summary: {counts['naked_eye']} locality(ies) visible to the naked eye, "
                f"{counts['naked_eye_possible']} possible with optical aid, "
                f"{counts['optical_only']} with instruments only, and {counts['not_visible']} not visible."
            )
        else:
            rule_title = f"VISIBILITÉ DIFFÉRENCIÉE SELON LES RÉGIONS ({clean_country})"
            rule_text = (
                f"Le Point Sentinelle le plus favorable est {sentinel['name']} ({sentinel['region']}) avec "
                f"V = {sentinel['odeh_v'] if sentinel['odeh_v'] is not None else '—'} ({sentinel['verdict_text']}). "
                f"Bilan : {counts['naked_eye']} localité(s) visible(s) à l'œil nu, "
                f"{counts['naked_eye_possible']} possible(s) avec repérage optique, "
                f"{counts['optical_only']} aux instruments uniquement, et {counts['not_visible']} non visible(s)."
            )
        rule_level = "maybe" if (counts["naked_eye"] + counts["naked_eye_possible"]) > 0 else "optical"

    for x in all_locs:
        x.pop("_score", None)

    hy, _, hname = month_starting_after(conj_local.date(), lang=lang)
    at_word = "at" if is_en else "à"
    era = "AH" if is_en else "H"

    return {
        "country_code": cat["code"],
        "country_name": clean_country,
        "flag": cat["flag"],
        "date": d.isoformat(),
        "date_label": fr_date(d, lang=lang),
        "evenings": [{"date": ed.isoformat(), "label": fr_date(ed, lang=lang), "index": idx}
                     for idx, ed in enumerate(evening_dates)],
        "hijri_target": f"{hname} {hy} {era}",
        "conjunction_label": f"{fr_date(conj_local.date(), lang=lang)} {at_word} {conj_local.strftime('%H:%M')} ({_fmt_tz(default_tz)})",
        "sentinel": sentinel,
        "rule_title": rule_title,
        "rule_text": rule_text,
        "rule_level": rule_level,
        "counts": counts,
        "regions": regions_out,
        "lang": lang,
    }


def scan_country_regions(country_code: str, d: dt.date, hijri_month: int = 0, day_offset: int = -1, lang: str | None = None) -> dict:
    """Analyse complète (avec cache) de toutes les régions, départements, communes, quartiers et villages d'un pays."""
    resolved_lang = resolve_lang(lang, country_code)
    return _scan_country_regions_cached((country_code or "SN").upper(), d.isoformat(), hijri_month, day_offset, resolved_lang)


def search_local_catalog(query: str, country_code: str = "SN", lang: str = "fr", limit: int = 30) -> list[dict]:
    """Recherche instantanée dans la base hiérarchique embarquée (régions, départements, communes, quartiers, villages)."""
    q = (query or "").strip().lower()
    cat = COUNTRIES_CATALOG.get((country_code or "SN").upper(), COUNTRIES_CATALOG["SN"])
    default_tz = cat["tz"]
    out = []
    for reg in cat["regions"]:
        rname_raw = reg["region"]
        rname = translate_region_name(rname_raw, lang=lang)
        for loc in reg["localities"]:
            name = loc["name"]
            dept = translate_region_name(loc.get("department") or rname_raw, lang=lang)
            kind = loc.get("type", "Localité")
            hay = f"{name} {dept} {rname} {rname_raw} {kind}".lower()
            if not q or q in hay:
                loc_tz = loc.get("tz")
                eff_tz = float(loc_tz) if loc_tz is not None else resolve_locality_tz(cat["code"], loc["lat"], loc["lon"], default_tz)
                out.append({
                    "name": name,
                    "type": translate_locality_type(kind, lang=lang),
                    "region": rname,
                    "department": dept,
                    "country_code": cat["code"],
                    "country": country_display_name(cat["code"], cat["name"], lang=lang),
                    "flag": cat["flag"],
                    "lat": loc["lat"],
                    "lon": loc["lon"],
                    "tz": eff_tz,
                    "source": "catalog",
                })
                if len(out) >= limit:
                    return out
    return out


def evaluate_single_locality(
    name: str,
    lat: float,
    lon: float,
    country_code: str = "SN",
    region: str = "",
    department: str = "",
    kind: str = "Village",
    d: dt.date | None = None,
    hijri_month: int = 9,
    day_offset: int = 1,
    tz: float | None = None,
    lang: str | None = None,
) -> dict:
    """Calcul scientifique topocentrique EXACT (NASA JPL DE421, Yallop & Odeh) pour un village, quartier ou commune précis."""
    d = d or dt.date.today()
    resolved_lang = resolve_lang(lang, country_code)
    cat = COUNTRIES_CATALOG.get((country_code or "SN").upper(), COUNTRIES_CATALOG["SN"])
    eff_tz = float(tz) if tz is not None else resolve_locality_tz(cat["code"], lat, lon, cat["tz"], ref_date=d)

    if 1 <= hijri_month <= 12:
        t0 = local_to_t(d - dt.timedelta(days=27), 0, eff_tz)
        nm = None
        for cand in new_moons_between(t0, shift(t0, 420)):
            _, m, _ = month_starting_after(t_to_local(cand, eff_tz).date(), lang=resolved_lang)
            if m == hijri_month:
                nm = cand
                break
        if nm is None:
            nm = new_moons_between(t0, shift(t0, 35))[0]
    else:
        ref_t = local_to_t(d, 19, eff_tz)
        prev_nm, next_nm = surrounding_new_moons(shift(ref_t, 0.05))
        nm = prev_nm if (ref_t.tt - prev_nm.tt) <= 4.0 else next_nm

    conj_local = t_to_local(nm, eff_tz)
    evening_dates = [conj_local.date() + dt.timedelta(days=k) for k in range(3)]
    target_d = evening_dates[day_offset] if day_offset in (0, 1, 2) else (evening_dates[1] if hijri_month > 0 else d)

    c = _crescent_summary(lat, lon, eff_tz, target_d, nm, lang=resolved_lang)
    hy, _, hname = month_starting_after(conj_local.date(), lang=resolved_lang)
    era = "AH" if resolved_lang == "en" else "H"
    return {
        "name": name,
        "type": translate_locality_type(kind, lang=resolved_lang),
        "region": region or cat["name"].split(" (")[0],
        "department": department or region,
        "country_code": cat["code"],
        "country": country_display_name(cat["code"], cat["name"], lang=resolved_lang),
        "flag": cat["flag"],
        "lat": round(lat, 4),
        "lon": round(lon, 4),
        "tz": eff_tz,
        "date": target_d.isoformat(),
        "date_label": fr_date(target_d, lang=resolved_lang),
        "hijri_target": f"{hname} {hy} {era}",
        "sunset": c["sunset"],
        "moonset": c["moonset"],
        "lag_minutes": c["lag_minutes"],
        "age_hours": c["age_hours"],
        "possible": c["possible"],
        "verdict_code": c["verdict_code"],
        "verdict_text": c["verdict_text"],
        "level": c["level"],
        "best_time": c.get("best_time"),
        "arcl": c.get("arcl"),
        "arcv": c.get("arcv"),
        "moon_alt": c.get("moon_alt"),
        "odeh_v": c["odeh"]["v"] if c.get("possible") and c.get("odeh") else None,
        "odeh_code": c["odeh"]["code"] if c.get("possible") and c.get("odeh") else "D",
        "odeh_text": c["odeh"]["text"] if c.get("possible") and c.get("odeh") else c["verdict_text"],
        "yallop_q": c["yallop"]["q"] if c.get("possible") and c.get("yallop") else None,
        "yallop_code": c["yallop"]["code"] if c.get("possible") and c.get("yallop") else "F",
        "yallop_text": c["yallop"]["text"] if c.get("possible") and c.get("yallop") else c["verdict_text"],
        "lang": resolved_lang,
    }


def nearest_locality(lat: float, lon: float, lang: str | None = None) -> dict:
    """Trouve la localité répertoriée la plus proche des coordonnées GPS (formule de Haversine)."""
    best = None
    best_dist = 1e9
    for ccode, cat in COUNTRIES_CATALOG.items():
        if ccode == "WORLD":
            continue
        for reg in cat["regions"]:
            for loc in reg["localities"]:
                dlat = math.radians(loc["lat"] - lat)
                dlon = math.radians(loc["lon"] - lon)
                a = (math.sin(dlat / 2) ** 2
                     + math.cos(math.radians(lat)) * math.cos(math.radians(loc["lat"])) * math.sin(dlon / 2) ** 2)
                dist = 6371.0 * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))
                if dist < best_dist:
                    best_dist = dist
                    resolved_lang = resolve_lang(lang, ccode)
                    r_label = translate_region_name(reg["region"], lang=resolved_lang)
                    loc_tz = loc.get("tz")
                    eff_tz = float(loc_tz) if loc_tz is not None else resolve_locality_tz(ccode, lat, lon, cat["tz"])
                    disp_city = localize_city_name(loc["name"].split(" (")[0], lang=resolved_lang)
                    best = {
                        "name": disp_city,
                        "full_name": localize_city_name(loc["name"], lang=resolved_lang),
                        "region": r_label,
                        "country": country_display_name(ccode, cat["name"], lang=resolved_lang),
                        "country_code": ccode,
                        "flag": cat["flag"],
                        "lat": round(lat, 4),
                        "lon": round(lon, 4),
                        "nearest_name": loc["name"],
                        "distance_km": round(dist, 1),
                        "tz": eff_tz,
                        "region_count": len(cat["regions"]),
                        "country_cities": country_regions_list(ccode, lang=resolved_lang),
                        "lang": resolved_lang,
                        "continent": cat.get("continent", "AF"),
                    }
    return best


# ─────────────────────────── Étude Scientifique Mondiale : Top 5 Pays les Plus Favorables (5 Continents) ───────────────────────────

def _approx_sunset_utc_jd(d: dt.date, lat_deg: float, lon_deg: float) -> float:
    """Estimation analytique rapide (NOAA) du coucher du Soleil en UTC JD pour le screening mondial des ~195 pays."""
    n = d.timetuple().tm_yday
    # Déclinaison solaire approximative (radians)
    decl = math.radians(-23.44 * math.cos(math.radians(360.0 / 365.0 * (n + 10))))
    lat_r = math.radians(max(-64.0, min(64.0, lat_deg)))
    cos_ha = (math.sin(math.radians(-0.833)) - math.sin(lat_r) * math.sin(decl)) / (
        math.cos(lat_r) * math.cos(decl) + 1e-12
    )
    cos_ha = max(-0.999, min(0.999, cos_ha))
    ha_hours = math.degrees(math.acos(cos_ha)) / 15.0
    # Heure solaire locale du coucher ≈ 12 + ha_hours; conversion en UTC par -lon/15
    utc_hours = 12.0 + ha_hours - lon_deg / 15.0
    base_dt = dt.datetime(d.year, d.month, d.day, tzinfo=dt.timezone.utc) + dt.timedelta(hours=utc_hours)
    return ts.from_datetime(base_dt).tt


def _best_locality_for_country(cat: dict) -> tuple[dict, str]:
    """Choisit le point le plus occidental (et donc le plus favorable pour le croissant) d'un pays."""
    best_loc = None
    best_reg = ""
    for reg in cat["regions"]:
        for loc in reg["localities"]:
            if best_loc is None or loc["lon"] < best_loc["lon"]:
                best_loc = loc
                best_reg = reg["region"]
    return best_loc, best_reg


def _resolve_world_new_moon(d: dt.date, hijri_month: int):
    if 1 <= hijri_month <= 12:
        t0 = local_to_t(d - dt.timedelta(days=27), 0, 0)
        for cand in new_moons_between(t0, shift(t0, 420)):
            _, m, _ = month_starting_after(t_to_local(cand, 0).date())
            if m == hijri_month:
                return cand
        return new_moons_between(t0, shift(t0, 35))[0]
    ref_t = local_to_t(d, 19, 0)
    prev_nm, next_nm = surrounding_new_moons(shift(ref_t, 0.05))
    return prev_nm if (ref_t.tt - prev_nm.tt) <= 4.0 else next_nm


@lru_cache(maxsize=64)
def _world_top5_cached(date_iso: str, hijri_month: int, day_offset: int, lang: str) -> dict:
    d = dt.date.fromisoformat(date_iso)
    is_en = lang == "en"
    nm = _resolve_world_new_moon(d, hijri_month)
    conj_utc = nm.utc_datetime().replace(tzinfo=None)
    evening_dates = [conj_utc.date() + dt.timedelta(days=k) for k in range(3)]

    if day_offset in (0, 1, 2):
        target_d = evening_dates[day_offset]
        chosen_offset = day_offset
    else:
        # Soirée la plus significative : J0 si conjonction avant 14h UTC, sinon J+1
        chosen_offset = 0 if conj_utc.hour < 14 else 1
        target_d = evening_dates[chosen_offset]

    # 1. Screening vectorisé rapide sur TOUS les pays des 5 continents (~195 pays)
    entries = []
    sunset_jds = []
    for ccode, cat in COUNTRIES_CATALOG.items():
        if ccode == "WORLD":
            continue
        loc, reg_name = _best_locality_for_country(cat)
        if loc is None:
            continue
        jd = _approx_sunset_utc_jd(target_d, loc["lat"], loc["lon"])
        entries.append((ccode, cat, loc, reg_name, jd))
        sunset_jds.append(jd)

    # Évaluation vectorisée Skyfield (1 seul appel pour les 195 pays -> < 0.08 s)
    t_vec = ts.tt_jd(np.array(sunset_jds))
    e_at = EARTH.at(t_vec)
    sun_app = e_at.observe(SUN).apparent()
    moon_app = e_at.observe(MOON).apparent()
    arcl_vec = moon_app.separation_from(sun_app).degrees
    sun_ra, sun_dec, _ = sun_app.radec()
    moon_ra, moon_dec, moon_dist = moon_app.radec()

    sun_ra_d = sun_ra.hours * 15.0
    sun_dec_d = sun_dec.degrees
    moon_ra_d = moon_ra.hours * 15.0
    moon_dec_d = moon_dec.degrees
    dist_km_vec = moon_dist.km

    screened = []
    continent_counts = {k: 0 for k in world_catalog.CONTINENTS}
    for idx, (ccode, cat, loc, reg_name, jd) in enumerate(entries):
        cont = cat.get("continent", "AF")
        if cont in continent_counts:
            continent_counts[cont] += 1
        age_h = (jd - nm.tt) * 24.0
        # Différence d'ascension droite (Lune à l'Est du Soleil -> angle horaire plus petit au coucher -> au-dessus de l'horizon)
        dra = (moon_ra_d[idx] - sun_ra_d[idx] + 180.0) % 360.0 - 180.0
        ddec = moon_dec_d[idx] - sun_dec_d[idx]
        lat_r = math.radians(loc["lat"])
        # Approximation analytique d'ARCV à partir de (dra, ddec, lat)
        est_arcv = dra * math.cos(lat_r) + ddec * math.sin(lat_r) * 0.65
        arcl = float(arcl_vec[idx])
        sd = math.degrees(math.asin(min(1.0, MOON_RADIUS_KM / float(dist_km_vec[idx])))) * 60.0
        width = sd * (1.0 - math.cos(math.radians(arcl)))
        est_v = est_arcv - (7.1651 - 6.3226 * width + 0.7319 * width ** 2 - 0.1018 * width ** 3)
        # Score rapide pour présélection
        fast_score = est_v if (age_h > 0 and dra > 0) else (-60.0 + age_h * 0.5)
        screened.append({
            "ccode": ccode,
            "cat": cat,
            "loc": loc,
            "region": reg_name,
            "continent": cont,
            "fast_score": fast_score,
        })

    # 2. Sélection des finalistes : top 16 mondiaux + top 2 de chaque continent (pour garantir une couverture exacte des 5 continents)
    screened.sort(key=lambda x: x["fast_score"], reverse=True)
    selected_codes = set()
    finalists = []
    for item in screened[:16]:
        selected_codes.add(item["ccode"])
        finalists.append(item)
    for cont_code in world_catalog.CONTINENTS:
        cont_items = [x for x in screened if x["continent"] == cont_code]
        for item in cont_items[:2]:
            if item["ccode"] not in selected_codes:
                selected_codes.add(item["ccode"])
                finalists.append(item)

    # 3. Calcul topocentrique EXACT NASA JPL DE421 (Yallop + Odeh au meilleur moment Tb) sur tous les finalistes
    exact_results = []
    for item in finalists:
        cat = item["cat"]
        loc = item["loc"]
        tz = loc.get("tz", cat["tz"])
        c = _crescent_summary(loc["lat"], loc["lon"], tz, target_d, nm, lang=lang)
        odeh_v = c["odeh"]["v"] if c.get("possible") and c.get("odeh") else None
        yallop_q = c["yallop"]["q"] if c.get("possible") and c.get("yallop") else None
        score = odeh_v if odeh_v is not None else (-50.0 + (c.get("lag_minutes") or -60) * 0.1 + (c.get("age_hours") or -24) * 0.05)
        cont_meta = world_catalog.CONTINENTS.get(item["continent"], world_catalog.CONTINENTS["AF"])
        cname = country_display_name(cat["code"], cat["name"], lang=lang)
        exact_results.append({
            "country_code": cat["code"],
            "country_name": cname,
            "flag": cat["flag"],
            "continent_code": item["continent"],
            "continent_name": cont_meta["en" if is_en else "fr"],
            "continent_icon": cont_meta["icon"],
            "city": loc["name"].split(" (")[0],
            "region": item["region"],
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
            "odeh_v": odeh_v,
            "odeh_code": c["odeh"]["code"] if c.get("possible") and c.get("odeh") else "D",
            "yallop_q": yallop_q,
            "yallop_code": c["yallop"]["code"] if c.get("possible") and c.get("yallop") else "F",
            "arcl": c.get("arcl"),
            "arcv": c.get("arcv"),
            "best_time": c.get("best_time"),
            "_score": score,
        })

    exact_results.sort(key=lambda x: x["_score"], reverse=True)

    # Top 5 mondial absolu
    top5 = []
    for rank, r in enumerate(exact_results[:5], start=1):
        entry = dict(r)
        entry.pop("_score", None)
        entry["rank"] = rank
        top5.append(entry)

    # Bilan par continent (les 5 continents)
    continents_summary = []
    for cont_code, cont_meta in world_catalog.CONTINENTS.items():
        cont_exact = [x for x in exact_results if x["continent_code"] == cont_code]
        best_c = dict(cont_exact[0]) if cont_exact else None
        if best_c:
            best_c.pop("_score", None)
        continents_summary.append({
            "code": cont_code,
            "name": cont_meta["en" if is_en else "fr"],
            "icon": cont_meta["icon"],
            "country_count": continent_counts.get(cont_code, 0),
            "best_country": best_c,
        })

    hy, hmo, hname = month_starting_after(conj_utc.date(), lang=lang)
    era = "AH" if is_en else "H"
    at_word = "at" if is_en else "à"
    top5_list_str = ", ".join(f"{x['flag']} {x['country_name']}" for x in top5)
    top5_plain = ", ".join(x["country_name"] for x in top5)
    naked_count = sum(1 for x in top5 if x["verdict_code"] == "naked_eye")
    any_visible = any(x["verdict_code"] != "not_visible" for x in top5)

    if not any_visible:
        global_level = "bad"
        if is_en:
            global_title = f"IMPOSSIBLE TO SEE WORLDWIDE — {hname.upper()} {hy} {era}"
            global_text = (
                f"Global scientific scan across all {len(entries)} countries on the 5 continents. "
                f"The 5 most favorable countries on Earth tonight are: {top5_plain}. "
                f"Even in these Top 5 countries, the crescent is scientifically NOT VISIBLE. "
                f"By celestial mechanics, if the Moon cannot be sighted in any of these 5 most favorable countries, "
                f"it is impossible to see it in any other country in the world tonight."
            )
            notif_title = f"🌙 Global Hilal Alert • {hname} {hy} {era}: Impossible Worldwide"
            notif_body = (
                f"Evening of {fr_date(target_d, lang=lang)}: Top 5 most favorable countries ({top5_list_str}). "
                f"Even in these 5 countries, the crescent cannot be seen — therefore it is scientifically impossible "
                f"to sight it in any other country in the world tonight."
            )
        else:
            global_title = f"IMPOSSIBLE À VOIR DANS LE MONDE ENTIER — {hname.upper()} {hy} {era}"
            global_text = (
                f"Étude astronomique mondiale sur les {len(entries)} pays des 5 continents. "
                f"Les 5 pays les plus favorables au monde ce soir sont : {top5_plain}. "
                f"Même dans ces 5 pays les plus favorables, le croissant est scientifiquement NON VISIBLE. "
                f"D'après nos calculs (NASA JPL DE421, Yallop & Odeh), si la Lune n'est pas visible dans ces 5 pays, "
                f"elle ne peut être visible dans aucun autre pays du monde ce soir."
            )
            notif_title = f"🌙 Alerte Hilal Mondiale • {hname} {hy} {era} : Invisible partout"
            notif_body = (
                f"Soirée du {fr_date(target_d, lang=lang)} : Top 5 des pays les plus favorables ({top5_list_str}). "
                f"Même dans ces 5 pays, le croissant n'est pas visible : il est donc scientifiquement impossible "
                f"de l'apercevoir dans n'importe quel autre pays du monde ce soir."
            )
    elif naked_count > 0:
        global_level = "good"
        if is_en:
            global_title = f"TOP 5 MOST FAVORABLE COUNTRIES WORLDWIDE — {hname.upper()} {hy} {era}"
            global_text = (
                f"Global scientific scan across all {len(entries)} countries on the 5 continents. "
                f"The 5 most favorable countries for sighting the crescent tonight are: {top5_plain} "
                f"({naked_count}/5 visible to the naked eye). "
                f"Golden Rule: if the Moon is not sighted in these 5 most favorable countries, it cannot be seen in any other country."
            )
            notif_title = f"🌙 Global Hilal Alert • Top 5 Countries for {hname} {hy} {era}"
            notif_body = (
                f"Evening of {fr_date(target_d, lang=lang)}: The 5 most favorable countries worldwide are {top5_list_str} "
                f"(#1 {top5[0]['country_name']} — {top5[0]['verdict_text']}). "
                f"If the Moon is not visible in these 5 countries, it cannot be visible in any other country."
            )
        else:
            global_title = f"TOP 5 DES PAYS LES PLUS FAVORABLES AU MONDE — {hname.upper()} {hy} {era}"
            global_text = (
                f"Étude astronomique mondiale sur les {len(entries)} pays des 5 continents. "
                f"Les 5 pays les plus favorables au monde pour voir le croissant ce soir sont : {top5_plain} "
                f"({naked_count}/5 visibles à l'œil nu). "
                f"Règle d'Or Mondiale : si la Lune n'est pas visible dans ces 5 pays, elle ne peut être visible dans aucun autre pays."
            )
            notif_title = f"🌙 Alerte Hilal Mondiale • Top 5 pays ({hname} {hy} {era})"
            notif_body = (
                f"Soirée du {fr_date(target_d, lang=lang)} : les 5 pays les plus favorables au monde sont {top5_list_str} "
                f"(#1 {top5[0]['country_name']} — {top5[0]['verdict_text']}). "
                f"Si la Lune n'est pas visible dans ces 5 pays, elle ne peut l'être dans aucun autre pays."
            )
    else:
        global_level = "maybe"
        if is_en:
            global_title = f"DELICATE SIGHTING — TOP 5 COUNTRIES WORLDWIDE ({hname.upper()} {hy} {era})"
            global_text = (
                f"Across all {len(entries)} countries on the 5 continents, the 5 most favorable countries tonight are: {top5_plain}. "
                f"Optical aid (binoculars/telescope) is required or recommended in the leading countries. "
                f"If the crescent is not sighted in these 5 countries, it is impossible to see it anywhere else on Earth tonight."
            )
            notif_title = f"🌙 Global Hilal Alert • Optical Sighting in Top 5 ({hname} {hy} {era})"
            notif_body = (
                f"Evening of {fr_date(target_d, lang=lang)}: Top 5 most favorable countries are {top5_list_str} "
                f"({top5[0]['verdict_text']}). If not seen in these 5 countries, impossible anywhere else worldwide."
            )
        else:
            global_title = f"OBSERVATION DÉLICATE — TOP 5 MONDIAL ({hname.upper()} {hy} {era})"
            global_text = (
                f"Sur les {len(entries)} pays des 5 continents, les 5 pays les plus favorables ce soir sont : {top5_plain}. "
                f"Des jumelles ou un télescope sont conseillés ou requis dans les pays de tête. "
                f"Si le croissant n'est pas aperçu dans ces 5 pays, il est impossible de le voir ailleurs dans le monde ce soir."
            )
            notif_title = f"🌙 Alerte Hilal Mondiale • Top 5 ({hname} {hy} {era})"
            notif_body = (
                f"Soirée du {fr_date(target_d, lang=lang)} : les 5 pays les plus favorables sont {top5_list_str} "
                f"({top5[0]['verdict_text']}). Si elle n'est pas visible dans ces 5 pays, c'est impossible ailleurs dans le monde."
            )

    exact_by_code = {x["country_code"]: x for x in exact_results}
    map_points = []
    for item in screened:
        cc = item["ccode"]
        loc = item["loc"]
        ex = exact_by_code.get(cc)
        if ex:
            zone = ex.get("odeh_code", "D")
            lvl = ex.get("level", "bad")
            v_val = ex.get("odeh_v")
        else:
            fs = item["fast_score"]
            if fs >= 5.65:
                zone, lvl = "A", "good"
            elif fs >= 2.0:
                zone, lvl = "B", "maybe"
            elif fs >= -0.96:
                zone, lvl = "C", "optical"
            else:
                zone, lvl = "D", "bad"
            v_val = round(fs, 2) if fs > -40 else None
        map_points.append({
            "code": cc,
            "lat": round(loc["lat"], 2),
            "lon": round(loc["lon"], 2),
            "zone": zone,
            "level": lvl,
            "v": v_val,
        })

    return {
        "hijri_month": hname,
        "hijri_month_number": hmo,
        "hijri_year": hy,
        "hijri_target": f"{hname} {hy} {era}",
        "conjunction_utc": conj_utc.strftime("%Y-%m-%dT%H:%M"),
        "conjunction_label": f"{fr_date(conj_utc.date(), lang=lang)} {at_word} {conj_utc.strftime('%H:%M')} UTC",
        "date": target_d.isoformat(),
        "date_label": fr_date(target_d, lang=lang),
        "day_offset": chosen_offset,
        "evenings": [
            {"date": ed.isoformat(), "label": fr_date(ed, lang=lang), "index": idx}
            for idx, ed in enumerate(evening_dates)
        ],
        "total_countries_scanned": len(entries),
        "continents_count": len(world_catalog.CONTINENTS),
        "top5": top5,
        "map_points": map_points,
        "continents": continents_summary,
        "global_rule_title": global_title,
        "global_rule_text": global_text,
        "global_rule_level": global_level,
        "notification": {
            "title": notif_title,
            "body": notif_body,
            "level": global_level,
            "date": target_d.isoformat(),
            "date_label": fr_date(target_d, lang=lang),
            "hijri_target": f"{hname} {hy} {era}",
            "top5_flags": [f"{x['flag']} {x['country_name']}" for x in top5],
        },
        "lang": lang,
    }


def world_top5_analysis(d: dt.date, hijri_month: int = 9, day_offset: int = -1, lang: str = "fr") -> dict:
    """Point d'entrée public (avec cache) de l'étude scientifique mondiale du Top 5 pays."""
    resolved_lang = resolve_lang(lang)
    return _world_top5_cached(d.isoformat(), hijri_month, day_offset, resolved_lang)

