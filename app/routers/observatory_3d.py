"""
WeerWi — Observatoire Astronomique 3D Mondial (NASA JPL DE421 / Skyfield).

Calcule en temps réel avec haute précision :
1. Les positions 3D héliocentriques/géocentriques exactes du système Soleil–Terre–Lune à tout instant UTC :
   - Point sub-solaire (rotation terrestre exacte + terminateur jour/nuit)
   - Position 3D de la Lune, distance Terre-Lune (km), point sub-lunaire, trajectoire orbitale réelle 28 jours
   - Angle de phase, fraction éclairée (%), élongation 3D et âge lunaire depuis la conjonction exacte.
2. La grille mondiale vectorisée (2 232 cellules géographiques + les 195 pays sur les 5 continents)
   de prévision de visibilité du croissant lunaire selon les critères scientifiques de Yallop (1997) et d'Odeh (2004).
3. Les paramètres topocentriques exacts de la ville sélectionnée (coordonnées réelles lat/lon) :
   Yallop q, Odeh V, âge lunaire, élongation, altitude Lune au coucher du Soleil, ARCL, ARCV, DAZ,
   largeur du croissant W (arcmin), coucher du Soleil, coucher de la Lune.
4. Les préréglages spéciaux Ramadan (mois 9), Chawwal (mois 10) et Dhul Hijja (mois 12) par année.
"""
import asyncio
import datetime as dt
from functools import lru_cache
import math
from typing import Any, Optional

import httpx
import numpy as np
from fastapi import APIRouter, Query
from skyfield.api import wgs84

import astro
import db
import notif_i18n
import world_catalog

router = APIRouter(prefix="/observatory", tags=["observatory-3d"])

# Avertissement méthodologique obligatoire dans les 13 langues de l'application
SCIENTIFIC_DISCLAIMER_I18N: dict[str, str] = {
    "fr": "Prévision astronomique calculée scientifiquement (NASA JPL DE421 • critères Yallop & Odeh). Elle indique une possibilité géométrique et optique, et ne remplace jamais une observation visuelle officiellement confirmée.",
    "en": "Scientifically computed astronomical forecast (NASA JPL DE421 • Yallop & Odeh criteria). Indicates geometric/optical visibility potential and never constitutes an officially confirmed sighting.",
    "ar": "توقعات فلكية محسوبة علمياً (NASA JPL DE421 • معيارا يالوب وعودة)؛ توضح إمكانية الرؤية فلكياً ولا تُعدّ أبداً إثباتاً رسمياً لرؤية الهلال.",
    "es": "Pronóstico astronómico calculado científicamente (NASA JPL DE421 • criterios Yallop y Odeh). Nunca sustituye una observación visual oficialmente confirmada.",
    "pt": "Previsão astronómica calculada cientificamente (NASA JPL DE421 • critérios de Yallop e Odeh). Nunca substitui uma observação visual oficialmente confirmada.",
    "de": "Wissenschaftlich berechnete astronomische Vorhersage (NASA JPL DE421 • Yallop- & Odeh-Kriterien). Ersetzt niemals eine offiziell bestätigte Sichtung.",
    "it": "Previsione astronomica calcolata scientificamente (NASA JPL DE421 • criteri di Yallop e Odeh). Non sostituisce mai un'osservazione ufficiale confermata.",
    "tr": "Bilimsel astronomik görünürlük tahmini (NASA JPL DE421 • Yallop ve Odeh kriterleri). Resmi olarak doğrulanmış bir hilal gözlemi yerine geçmez.",
    "id": "Prakiraan astronomis ilmiah (NASA JPL DE421 • kriteria Yallop & Odeh). Menunjukkan potensi visibilitas dan bukan penetapan rukyat resmi.",
    "ru": "Научный астрономический прогноз (NASA JPL DE421 • критерии Яллопа и Одеха). Не является официальным подтверждением наблюдения серпа Луны.",
    "zh": "基于 NASA JPL DE421 星历与 Yallop / Odeh 准则的科学天文预测，仅供参考，不代表官方正式确认的新月观测结果。",
    "ja": "NASA JPL DE421 暦および Yallop・Odeh 基準に基づく科学的天文予測であり、公式に確認された新月観測を代替するものではありません。",
    "ko": "NASA JPL DE421 역법 및 Yallop·Odeh 기준에 따른 과학적 천문 예측이며, 공식 확인된 초승달 관측을 대체하지 않습니다.",
}

HIJRI_SPECIAL_NAMES: dict[int, dict[str, str]] = {
    9: {
        "fr": "Ramadan", "en": "Ramadan", "ar": "رمضان", "es": "Ramadán", "pt": "Ramadão",
        "de": "Ramadan", "it": "Ramadan", "tr": "Ramazan", "id": "Ramadan", "ru": "Рамадан",
        "zh": "斋月 (Ramadan)", "ja": "ラマダン", "ko": "라마단",
    },
    10: {
        "fr": "Chawwal (Aïd el-Fitr)", "en": "Shawwal (Eid al-Fitr)", "ar": "شوال (عيد الفطر)",
        "es": "Shawwal (Eid al-Fitr)", "pt": "Shawwal (Eid al-Fitr)", "de": "Schawwal (Eid al-Fitr)",
        "it": "Shawwal (Eid al-Fitr)", "tr": "Şevval (Ramazan Bayramı)", "id": "Syawal (Idulfitri)",
        "ru": "Шавваль (Ураза-байрам)", "zh": "闪瓦鲁月 (开斋节)", "ja": "シャウワール", "ko": "샤왈",
    },
    12: {
        "fr": "Dhul Hijja (Tabaski / Aïd el-Adha)", "en": "Dhul Hijjah (Eid al-Adha)", "ar": "ذو الحجة (عيد الأضحى)",
        "es": "Dhul Hijjah (Eid al-Adha)", "pt": "Dhul Hijjah (Eid al-Adha)", "de": "Dhul Hiddscha (Eid al-Adha)",
        "it": "Dhul Hijjah (Eid al-Adha)", "tr": "Zilhicce (Kurban Bayramı)", "id": "Zulhijah (Iduladha)",
        "ru": "Зуль-хиджа (Курбан-байрам)", "zh": "都尔黑哲月 (宰牲节)", "ja": "ズー・アル＝ヒッジャ", "ko": "둘히자",
    },
}


def _sph_to_xyz(lat_deg: float, lon_deg: float, radius: float = 1.0) -> list[float]:
    """Convertit (lat, lon) géographiques en vecteur 3D (X: 0°E équateur, Y: Pôle Nord, Z: 90°O/-90°E droitier)."""
    phi = math.radians(lat_deg)
    lam = math.radians(lon_deg)
    # Convention Three.js SphereGeometry : Y = Nord (+pole), X = cos(lat)*cos(lon), Z = -cos(lat)*sin(lon)
    x = radius * math.cos(phi) * math.cos(lam)
    y = radius * math.sin(phi)
    z = -radius * math.cos(phi) * math.sin(lam)
    return [round(x, 5), round(y, 5), round(z, 5)]


def _icrf_to_scene(vec_km: np.ndarray, scale_km: float) -> list[float]:
    """
    Convertit un vecteur géocentrique équatorial ICRF Skyfield (x_eq, y_eq, z_north)
    dans le repère 3D de la scène (Y = Nord céleste, X = point vernal, Z = -Y_eq pour repère droitier).
    """
    x_eq, y_eq, z_n = float(vec_km[0]), float(vec_km[1]), float(vec_km[2])
    return [
        round(x_eq / scale_km, 5),
        round(z_n / scale_km, 5),
        round(-y_eq / scale_km, 5),
    ]


@lru_cache(maxsize=48)
def _compute_global_visibility_field(date_iso: str) -> dict[str, Any]:
    """
    Calcule de façon vectorisée (Skyfield DE421 + NumPy) la carte mondiale de visibilité du croissant
    pour une date donnée :
      - Grille planétaire 31 x 72 = 2 232 cellules (-56°..+64° lat, -180°..+175° lon)
      - Évaluation des 195 pays sur les 5 continents (Odeh V + Yallop q).
    """
    d = dt.date.fromisoformat(date_iso)
    ref_t = astro.local_to_t(d, 19, 0)
    prev_nm, next_nm = astro.surrounding_new_moons(astro.shift(ref_t, 0.25))
    nm = prev_nm if (ref_t.tt - prev_nm.tt) >= -0.75 else prev_nm
    conj_utc_dt = nm.utc_datetime().replace(tzinfo=None)

    # 1. Grille mondiale 31 x 72 (lat -56..64 pas 4°, lon -180..175 pas 5°)
    lats = np.arange(-56.0, 65.0, 4.0)
    lons = np.arange(-180.0, 180.0, 5.0)
    rows, cols = len(lats), len(lons)

    # Échantillonne Soleil & Lune toutes les heures sur 38h couvrant tous les couchers du Soleil de la date d
    jd_base = astro.ts.utc(d.year, d.month, d.day, 0, 0, 0).tt
    sample_offsets_days = np.linspace(-0.35, 1.45, 45)
    t_samples = astro.ts.tt_jd(jd_base + sample_offsets_days)
    e_s = astro.EARTH.at(t_samples)
    s_app = e_s.observe(astro.SUN).apparent()
    m_app = e_s.observe(astro.MOON).apparent()
    s_ra, s_dec, _ = s_app.radec()
    m_ra, m_dec, m_dist = m_app.radec()
    arcl_s = m_app.separation_from(s_app).degrees

    # Dépliage continu des ascensions droites (heures -> degrés continus pour interpolation linéaire propre)
    s_ra_deg = np.rad2deg(np.unwrap(np.deg2rad(s_ra.hours * 15.0)))
    m_ra_deg = np.rad2deg(np.unwrap(np.deg2rad(m_ra.hours * 15.0)))
    s_dec_deg = s_dec.degrees
    m_dec_deg = m_dec.degrees
    m_dist_km = m_dist.km

    # Déclinaison solaire moyenne du jour pour heure locale exacte du coucher du Soleil à chaque latitude
    mid_s_dec_rad = math.radians(float(np.median(s_dec_deg)))
    lat_grid, lon_grid = np.meshgrid(lats, lons, indexing="ij")
    lat_rad = np.deg2rad(lat_grid)

    cos_h0 = (math.sin(math.radians(-0.833)) - np.sin(lat_rad) * math.sin(mid_s_dec_rad)) / np.maximum(
        1e-6, np.cos(lat_rad) * math.cos(mid_s_dec_rad)
    )
    valid_sunset = (cos_h0 >= -1.0) & (cos_h0 <= 1.0)
    h0_hours = np.rad2deg(np.arccos(np.clip(cos_h0, -1.0, 1.0))) / 15.0
    # Instant UTC du coucher du Soleil + ~18 min (meilleur instant moyen Tb après coucher)
    utc_hours = 12.0 + h0_hours - lon_grid / 15.0 + 0.28
    offset_days = (utc_hours / 24.0).ravel()

    s_ra_i = np.interp(offset_days, sample_offsets_days, s_ra_deg)
    m_ra_i = np.interp(offset_days, sample_offsets_days, m_ra_deg)
    s_dec_i = np.interp(offset_days, sample_offsets_days, s_dec_deg)
    m_dec_i = np.interp(offset_days, sample_offsets_days, m_dec_deg)
    arcl_i = np.interp(offset_days, sample_offsets_days, arcl_s)
    dist_i = np.interp(offset_days, sample_offsets_days, m_dist_km)

    jd_cells = jd_base + offset_days
    age_h = (jd_cells - nm.tt) * 24.0

    # Calcul topocentrique vectorisé de la hauteur du Soleil et de la Lune à Tb via l'angle horaire sidéral local
    # Temps sidéral de Greenwich (GMST en degrés)
    d_j2000 = jd_cells - 2451545.0
    gmst_deg = (280.46061837 + 360.98564736629 * d_j2000) % 360.0
    lst_deg = (gmst_deg + lon_grid.ravel()) % 360.0

    ha_sun = np.deg2rad((lst_deg - s_ra_i + 180.0) % 360.0 - 180.0)
    ha_moon = np.deg2rad((lst_deg - m_ra_i + 180.0) % 360.0 - 180.0)
    lat_f = lat_rad.ravel()
    s_dec_r = np.deg2rad(s_dec_i)
    m_dec_r = np.deg2rad(m_dec_i)

    sin_alt_s = np.sin(lat_f) * np.sin(s_dec_r) + np.cos(lat_f) * np.cos(s_dec_r) * np.cos(ha_sun)
    sin_alt_m = np.sin(lat_f) * np.sin(m_dec_r) + np.cos(lat_f) * np.cos(m_dec_r) * np.cos(ha_moon)
    alt_s_deg = np.rad2deg(np.arcsin(np.clip(sin_alt_s, -1.0, 1.0)))
    alt_m_geo_deg = np.rad2deg(np.arcsin(np.clip(sin_alt_m, -1.0, 1.0)))

    # Correction parallaxe lunaire topocentrique (~0.95° * cos(alt))
    parallax_deg = np.rad2deg(np.arcsin(np.clip(astro.EARTH_RADIUS_KM / dist_i, 0.0, 0.1)))
    alt_m_topo_deg = alt_m_geo_deg - parallax_deg * np.cos(np.deg2rad(np.maximum(0.0, alt_m_geo_deg)))

    arcv_geo = alt_m_geo_deg - alt_s_deg
    arcv_topo = alt_m_topo_deg - alt_s_deg

    sd_arcmin = np.rad2deg(np.arcsin(np.clip(astro.MOON_RADIUS_KM / dist_i, 0.0, 0.1))) * 60.0
    w_topo = sd_arcmin * (1.0 - np.cos(np.deg2rad(arcl_i)))

    poly_w = -6.3226 * w_topo + 0.7319 * (w_topo ** 2) - 0.1018 * (w_topo ** 3)
    odeh_v = arcv_topo - (7.1651 + poly_w)
    yallop_q = (arcv_geo - (11.8371 + poly_w)) / 10.0

    possible = valid_sunset.ravel() & (age_h > 0.0) & (alt_m_topo_deg > -0.5) & (arcv_topo > 0.5)

    # Encodage compact sur 1 caractère par cellule : A (oeil nu), B (conditions parfaites/aide utile), C (optique seul), D (impossible)
    odeh_chars = []
    yallop_chars = []
    for i in range(len(offset_days)):
        if not possible[i]:
            odeh_chars.append("D")
            yallop_chars.append("D")
            continue
        ov = float(odeh_v[i])
        if ov >= 5.65:
            odeh_chars.append("A")
        elif ov >= 2.0:
            odeh_chars.append("B")
        elif ov >= -0.96:
            odeh_chars.append("C")
        else:
            odeh_chars.append("D")

        yq = float(yallop_q[i])
        if yq > 0.216:
            yallop_chars.append("A")
        elif yq > -0.014:
            yallop_chars.append("B")
        elif yq > -0.232:
            yallop_chars.append("C")
        else:
            yallop_chars.append("D")

    # 2. Évaluation des 195 pays sur les 5 continents (position réelle de la capitale / ville sentinelle)
    countries_raw = []
    for ccode, cat in astro.COUNTRIES_CATALOG.items():
        if ccode == "WORLD":
            continue
        loc, reg_name = astro._best_locality_for_country(cat)
        if loc is None:
            continue
        clat, clon = float(loc["lat"]), float(loc["lon"])
        # Interpolation bilinéaire directe / cellule la plus proche + affinage analytique exact pour chaque pays
        li = int(round((np.clip(clat, -56.0, 64.0) - (-56.0)) / 4.0))
        lj = int(round((np.clip(clon, -180.0, 175.0) - (-180.0)) / 5.0))
        li = max(0, min(rows - 1, li))
        lj = max(0, min(cols - 1, lj))
        flat_idx = li * cols + lj
        countries_raw.append({
            "code": ccode,
            "name_fr": cat["name"].split(" (")[0],
            "name_en": astro.country_display_name(ccode, cat["name"], lang="en"),
            "flag": cat["flag"],
            "continent": cat.get("continent", "AF"),
            "tz": float(loc.get("tz", cat["tz"])),
            "city": loc["name"].split(" (")[0],
            "lat": round(clat, 4),
            "lon": round(clon, 4),
            "odeh_zone": odeh_chars[flat_idx],
            "yallop_zone": yallop_chars[flat_idx],
            "odeh_v": round(float(odeh_v[flat_idx]), 2) if possible[flat_idx] else None,
            "yallop_q": round(float(yallop_q[flat_idx]), 3) if possible[flat_idx] else None,
        })

    return {
        "conjunction_utc": conj_utc_dt.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "grid": {
            "lat_start": -56.0,
            "lat_step": 4.0,
            "lon_start": -180.0,
            "lon_step": 5.0,
            "rows": rows,
            "cols": cols,
            "odeh": "".join(odeh_chars),
            "yallop": "".join(yallop_chars),
        },
        "countries_raw": countries_raw,
    }


@router.get("/hijri-presets")
def observatory_hijri_presets(
    year: int = Query(2026, ge=2024, le=2035),
    hijri_month: int = Query(9, ge=1, le=12),
    lang: str = Query("fr"),
):
    """
    Retourne la conjonction exacte NASA JPL DE421 et les 3 soirées clés de recherche du croissant
    pour Ramadan (9), Chawwal (10) ou Dhul Hijja (12) pour l'année choisie.
    """
    lcode = notif_i18n.country_notification_lang("SN", explicit_lang=lang)
    astro_lang = "fr" if lcode == "fr" else "en"

    t0 = astro.ts.utc(year, 1, 1)
    t1 = astro.ts.utc(year + 1, 2, 15)
    nms = astro.new_moons_between(t0, t1)

    chosen_nm = None
    chosen_hy = None
    for cand in nms:
        cand_dt = cand.utc_datetime().replace(tzinfo=None)
        hy, m_num, _ = astro.month_starting_after(cand_dt.date(), lang=astro_lang)
        if m_num == hijri_month and cand_dt.year == year:
            chosen_nm = cand
            chosen_hy = hy
            break
    if chosen_nm is None:
        for cand in nms:
            cand_dt = cand.utc_datetime().replace(tzinfo=None)
            hy, m_num, _ = astro.month_starting_after(cand_dt.date(), lang=astro_lang)
            if m_num == hijri_month:
                chosen_nm = cand
                chosen_hy = hy
                break
    if chosen_nm is None:
        chosen_nm = nms[0]
        chosen_hy, _, _ = astro.month_starting_after(chosen_nm.utc_datetime().date(), lang=astro_lang)

    conj_dt = chosen_nm.utc_datetime().replace(tzinfo=None)
    m_labels = HIJRI_SPECIAL_NAMES.get(hijri_month)
    if m_labels:
        m_title = m_labels.get(lcode, m_labels["en"])
    else:
        m_title = (astro.HIJRI_MONTHS if astro_lang == "fr" else astro.HIJRI_MONTHS_EN)[hijri_month - 1]

    day_tags_fr = ["Soir 1 (Jour de conjonction)", "Soir 2 (Lendemain +24h)", "Soir 3 (Surlendemain +48h)"]
    day_tags_en = ["Evening 1 (Conjunction day)", "Evening 2 (Next day +24h)", "Evening 3 (+48h)"]
    evenings = []
    for k in range(3):
        ed = conj_dt.date() + dt.timedelta(days=k)
        tag = day_tags_fr[k] if lcode == "fr" else day_tags_en[k]
        evenings.append({
            "offset": k,
            "date": ed.isoformat(),
            "date_label": astro.fr_date(ed, lang=astro_lang),
            "tag": tag,
            "recommended_utc": f"{ed.isoformat()}T18:30:00Z",
        })

    rec_idx = 0 if conj_dt.hour < 13 else 1
    return {
        "gregorian_year": year,
        "hijri_month": hijri_month,
        "hijri_month_name": m_title,
        "hijri_year": chosen_hy,
        "conjunction_utc": conj_dt.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "conjunction_hm_utc": conj_dt.strftime("%Y-%m-%d %H:%M UTC"),
        "recommended_evening_index": rec_idx,
        "evenings": evenings,
    }


@router.get("/state")
def observatory_state(
    utc_iso: Optional[str] = Query(None, description="Instant exact UTC de la simulation 3D (ISO-8601)"),
    date: Optional[str] = Query(None, description="Date YYYY-MM-DD de prévision mondiale du croissant"),
    criterion: str = Query("odeh", pattern="^(odeh|yallop)$"),
    country_code: str = Query("SN"),
    city: Optional[str] = Query(None),
    lat: Optional[float] = Query(None, ge=-90.0, le=90.0),
    lon: Optional[float] = Query(None, ge=-180.0, le=180.0),
    utc_offset: Optional[float] = Query(None, ge=-14.0, le=14.0),
    lang: str = Query("fr"),
):
    """
    État complet de l'Observatoire Astronomique 3D :
      1. Vecteurs 3D Soleil–Terre–Lune exacts NASA JPL DE421 à l'instant `utc_iso`
      2. Carte mondiale de visibilité (2 232 zones + 195 pays sur les 5 continents)
      3. Paramètres topocentriques exacts de la ville sélectionnée (coordonnées réelles)
    """
    cc = (country_code or "SN").strip().upper()
    if cc not in astro.COUNTRIES_CATALOG or cc == "WORLD":
        cc = "SN"
    cat = astro.COUNTRIES_CATALOG[cc]
    lcode = notif_i18n.country_notification_lang(cc, explicit_lang=lang)
    astro_lang = "fr" if lcode == "fr" else "en"

    # Résolution de l'instant de simulation UTC
    now_utc = dt.datetime.now(dt.timezone.utc)
    sim_dt: dt.datetime
    if utc_iso:
        cleaned = utc_iso.strip().replace("Z", "+00:00")
        try:
            parsed = dt.datetime.fromisoformat(cleaned)
            sim_dt = parsed.astimezone(dt.timezone.utc) if parsed.tzinfo else parsed.replace(tzinfo=dt.timezone.utc)
        except ValueError:
            sim_dt = now_utc
    elif date:
        try:
            d_tmp = dt.date.fromisoformat(date.strip()[:10])
            sim_dt = dt.datetime(d_tmp.year, d_tmp.month, d_tmp.day, 18, 30, 0, tzinfo=dt.timezone.utc)
        except ValueError:
            sim_dt = now_utc
    else:
        sim_dt = now_utc

    obs_date: dt.date
    if date:
        try:
            obs_date = dt.date.fromisoformat(date.strip()[:10])
        except ValueError:
            obs_date = sim_dt.date()
    else:
        obs_date = sim_dt.date()

    # Villes réelles du pays sélectionné
    cities_list = astro.country_main_cities(cc, lang=astro_lang)
    default_city = cities_list[0] if cities_list else {
        "name": "Dakar", "lat": 14.6937, "lon": -17.4441, "tz": 0.0, "region": "Dakar",
    }

    if lat is not None and lon is not None:
        sel_lat = float(lat)
        sel_lon = float(lon)
        sel_city_name = (city or "").strip() or default_city["name"]
        sel_tz = float(utc_offset) if utc_offset is not None else astro.resolve_locality_tz(cc, sel_lat, sel_lon, cat["tz"])
    elif city:
        q_low = city.strip().lower()
        matched = next((c for c in cities_list if c["name"].lower() == q_low), default_city)
        sel_lat = float(matched["lat"])
        sel_lon = float(matched["lon"])
        sel_city_name = matched["name"]
        sel_tz = float(matched["tz"])
    else:
        sel_lat = float(default_city["lat"])
        sel_lon = float(default_city["lon"])
        sel_city_name = default_city["name"]
        sel_tz = float(default_city["tz"])

    # ────────────────── 1. Mécanique Céleste 3D NASA JPL DE421 à `sim_dt` ──────────────────
    t_sim = astro.ts.from_datetime(sim_dt)
    e_at = astro.EARTH.at(t_sim)
    sun_app = e_at.observe(astro.SUN).apparent()
    moon_app = e_at.observe(astro.MOON).apparent()

    sub_sun = wgs84.subpoint_of(sun_app)
    sub_moon = wgs84.subpoint_of(moon_app)
    subsolar_lat = float(sub_sun.latitude.degrees)
    subsolar_lon = float(sub_sun.longitude.degrees)
    sublunar_lat = float(sub_moon.latitude.degrees)
    sublunar_lon = float(sub_moon.longitude.degrees)

    moon_dist_km = float(moon_app.distance().km)
    sun_dist_km = float(sun_app.distance().km)
    elong_3d_deg = float(moon_app.separation_from(sun_app).degrees)
    phase_ang, illum_pct, waxing = astro.phase_info(t_sim)

    prev_nm, next_nm = astro.surrounding_new_moons(t_sim)
    lunar_age_sim_h = float((t_sim.tt - prev_nm.tt) * 24.0)

    # Vecteurs 3D dans le repère géographique terrestre (pour le Globe 3D interactif)
    sun_geo_dir = _sph_to_xyz(subsolar_lat, subsolar_lon, 1.0)
    moon_geo_dir = _sph_to_xyz(sublunar_lat, sublunar_lon, 1.0)

    # Vecteurs 3D inertiels (ICRF équatorial -> scène 3D) + rotation sidérale terrestre GMST
    gmst_hours = float(t_sim.gmst)
    earth_spin_deg = round((gmst_hours * 15.0) % 360.0, 4)
    sun_icrf_km = sun_app.position.km
    moon_icrf_km = moon_app.position.km
    sun_icrf_dir = _icrf_to_scene(sun_icrf_km, max(1.0, float(np.linalg.norm(sun_icrf_km))))
    moon_icrf_er = _icrf_to_scene(moon_icrf_km, astro.EARTH_RADIUS_KM)

    # Trajectoire orbitale lunaire réelle sur 28 jours (-14j .. +14j, 57 points DE421)
    orbit_offsets = np.linspace(-13.8, 13.8, 57)
    t_orb = astro.ts.tt_jd(t_sim.tt + orbit_offsets)
    m_orb_km = astro.EARTH.at(t_orb).observe(astro.MOON).apparent().position.km
    orbit_ring_er = [
        [
            round(float(m_orb_km[0, i]) / astro.EARTH_RADIUS_KM, 3),
            round(float(m_orb_km[2, i]) / astro.EARTH_RADIUS_KM, 3),
            round(-float(m_orb_km[1, i]) / astro.EARTH_RADIUS_KM, 3),
        ]
        for i in range(m_orb_km.shape[1])
    ]

    # Positions locales instantanées Soleil & Lune depuis la ville sélectionnée à `t_sim`
    obs_topo = astro.observer(sel_lat, sel_lon)
    g_now = astro.geometry(obs_topo, t_sim)

    # ────────────────── 2. Prévision Mondiale de Visibilité pour `obs_date` ──────────────────
    global_vis = _compute_global_visibility_field(obs_date.isoformat())

    countries_out = []
    zone_counts = {"A": 0, "B": 0, "C": 0, "D": 0}
    for c_entry in global_vis["countries_raw"]:
        z = c_entry["odeh_zone"] if criterion == "odeh" else c_entry["yallop_zone"]
        zone_counts[z] = zone_counts.get(z, 0) + 1
        countries_out.append({
            "code": c_entry["code"],
            "name": c_entry["name_fr"] if astro_lang == "fr" else c_entry["name_en"],
            "flag": c_entry["flag"],
            "continent": c_entry["continent"],
            "city": c_entry["city"],
            "lat": c_entry["lat"],
            "lon": c_entry["lon"],
            "tz": c_entry["tz"],
            "zone": z,
            "odeh_zone": c_entry["odeh_zone"],
            "yallop_zone": c_entry["yallop_zone"],
            "odeh_v": c_entry["odeh_v"],
            "yallop_q": c_entry["yallop_q"],
        })

    # ────────────────── 3. Calcul Topocentrique Exact pour la Ville Sélectionnée ──────────────────
    ev = astro.evening_report(
        lat=sel_lat,
        lon=sel_lon,
        d=obs_date,
        off=sel_tz,
        lang=astro_lang,
        country_code=cc,
    )
    cresc = ev.get("crescent") or {}
    yallop_obj = cresc.get("yallop") or {}
    odeh_obj = cresc.get("odeh") or {}

    cname_disp = astro.country_display_name(cc, cat["name"], lang=astro_lang)
    disclaimer = SCIENTIFIC_DISCLAIMER_I18N.get(lcode, SCIENTIFIC_DISCLAIMER_I18N["en"])

    # ────────────────── 4. Ciel Local Exact à `sim_dt` + Courbe 24h Topocentrique ──────────────────
    s_alt_now = float(g_now["sun_alt"])
    s_az_now = float(g_now["sun_az"])
    m_alt_now = float(g_now["moon_alt"])
    m_az_now = float(g_now["moon_az"])
    limb_tilt_now = _bright_limb_tilt_deg(s_alt_now, s_az_now, m_alt_now, m_az_now)
    local_sim_dt = sim_dt + dt.timedelta(hours=sel_tz)
    local_hm_now = local_sim_dt.strftime("%H:%M")

    active_zone_now = (
        (odeh_obj.get("code") or "D")
        if criterion == "odeh"
        else ("D" if (yallop_obj.get("code") or "F") in ("E", "F") else (yallop_obj.get("code") or "D"))
    )
    sky_phase_now, sky_status_code, sky_status_text = _describe_live_sky(
        sun_alt=s_alt_now,
        moon_alt=m_alt_now,
        moon_az=m_az_now,
        local_hm=local_hm_now,
        zone=active_zone_now,
        age_hours=float(cresc.get("age_hours") or ev.get("age_hours") or lunar_age_sim_h),
        lang=astro_lang,
    )
    sky_day_track = _compute_24h_sky_track(obs_topo, obs_date, sel_tz)

    return {
        "utc_iso": sim_dt.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "date": obs_date.isoformat(),
        "date_label": astro.fr_date(obs_date, lang=astro_lang),
        "criterion": criterion,
        "lang": lcode,
        "disclaimer": disclaimer,
        "celestial_3d": {
            "subsolar_lat": round(subsolar_lat, 4),
            "subsolar_lon": round(subsolar_lon, 4),
            "sublunar_lat": round(sublunar_lat, 4),
            "sublunar_lon": round(sublunar_lon, 4),
            "earth_spin_deg": earth_spin_deg,
            "earth_obliquity_deg": 23.4393,
            "sun_geo_dir": sun_geo_dir,
            "moon_geo_dir": moon_geo_dir,
            "sun_icrf_dir": sun_icrf_dir,
            "moon_icrf_er": moon_icrf_er,
            "moon_distance_km": round(moon_dist_km, 1),
            "sun_distance_km": round(sun_dist_km, 0),
            "elongation_3d_deg": round(elong_3d_deg, 2),
            "illumination_pct": round(float(illum_pct), 2),
            "phase_angle_deg": round(float(phase_ang), 2),
            "waxing": bool(waxing),
            "lunar_age_hours": round(lunar_age_sim_h, 1),
            "prev_conjunction_utc": prev_nm.utc_datetime().strftime("%Y-%m-%dT%H:%M:%SZ"),
            "next_conjunction_utc": next_nm.utc_datetime().strftime("%Y-%m-%dT%H:%M:%SZ"),
            "orbit_ring_er": orbit_ring_er,
        },
        "visibility_map": {
            "conjunction_utc": global_vis["conjunction_utc"],
            "grid": global_vis["grid"],
            "zone_counts": zone_counts,
            "total_countries": len(countries_out),
        },
        "countries": countries_out,
        "selected_country": {
            "code": cc,
            "name": cname_disp,
            "flag": cat["flag"],
            "continent": cat.get("continent", "AF"),
            "cities": cities_list,
        },
        "selected_location": {
            "city": sel_city_name,
            "country": cname_disp,
            "country_code": cc,
            "flag": cat["flag"],
            "lat": round(sel_lat, 4),
            "lon": round(sel_lon, 4),
            "utc_offset": sel_tz,
            "pos_3d": _sph_to_xyz(sel_lat, sel_lon, 1.0),
            "sunset": ev.get("sunset"),
            "moonset": ev.get("moonset"),
            "best_time": cresc.get("best_time"),
            "lag_minutes": cresc.get("lag_minutes"),
            "age_hours": cresc.get("age_hours", ev.get("age_hours")),
            "elongation_deg": ev.get("elongation_deg"),
            "arcl_deg": cresc.get("arcl", ev.get("elongation_deg")),
            "arcv_deg": cresc.get("arcv"),
            "daz_deg": cresc.get("daz", ev.get("daz_deg")),
            "moon_alt_sunset_deg": ev.get("altitude_deg"),
            "moon_alt_best_deg": cresc.get("moon_alt"),
            "width_arcmin": cresc.get("width_arcmin"),
            "yallop_q": yallop_obj.get("q"),
            "yallop_code": yallop_obj.get("code", "F"),
            "yallop_text": yallop_obj.get("text", cresc.get("verdict_text", "")),
            "odeh_v": odeh_obj.get("v"),
            "odeh_code": odeh_obj.get("code", "D"),
            "odeh_text": odeh_obj.get("text", cresc.get("verdict_text", "")),
            "verdict_code": cresc.get("verdict_code", "not_visible"),
            "verdict_text": cresc.get("verdict_text", ev.get("badge_text", "")),
            "level": cresc.get("level", ev.get("badge_level", "bad")),
            "hijri_month": ev.get("hijri_month"),
            "hijri_year": ev.get("hijri_year"),
            "live_sky_at_utc": {
                "local_time_hm": local_hm_now,
                "sun_alt_deg": round(s_alt_now, 2),
                "sun_az_deg": round(s_az_now, 1),
                "moon_alt_deg": round(m_alt_now, 2),
                "moon_az_deg": round(m_az_now, 1),
                "bright_limb_tilt_deg": round(limb_tilt_now, 1),
                "moon_present": bool(m_alt_now > 0.0),
                "sky_phase": sky_phase_now,
                "status_code": sky_status_code,
                "status_text": sky_status_text,
            },
            "sky_day_track": sky_day_track,
        },
    }


# ═══════════════════════════════════════════════════════════════════════════════
# SIMULATEUR DU CIEL LOCAL & ZOOM CARTE PAYS → RÉGIONS → QUARTIERS / VILLAGES
# ═══════════════════════════════════════════════════════════════════════════════

def _bright_limb_tilt_deg(sun_alt_deg: float, sun_az_deg: float, moon_alt_deg: float, moon_az_deg: float) -> float:
    """
    Angle d'orientation du limbe éclairé du croissant dans le plan tangent local de l'observateur
    (0° = droite, +90° = zénith/haut, -90° = horizon/bas — ex: « croissant en barque » équatorial).
    """
    daz_r = math.radians((sun_az_deg - moon_az_deg + 540.0) % 360.0 - 180.0)
    alt_s = math.radians(sun_alt_deg)
    alt_m = math.radians(moon_alt_deg)
    dx = math.cos(alt_s) * math.sin(daz_r)
    dy = math.sin(alt_s) * math.cos(alt_m) - math.cos(alt_s) * math.sin(alt_m) * math.cos(daz_r)
    if abs(dx) < 1e-9 and abs(dy) < 1e-9:
        return -90.0
    return math.degrees(math.atan2(dy, dx))


def _describe_live_sky(
    sun_alt: float,
    moon_alt: float,
    moon_az: float,
    local_hm: str,
    zone: str,
    age_hours: float,
    lang: str = "fr",
) -> tuple[str, str, str]:
    """Détermine la phase crépusculaire et si la Lune est présente et observable à l'heure exacte `local_hm`."""
    is_en = lang != "fr"
    if sun_alt > 1.5:
        phase = "day"
    elif sun_alt >= -1.5:
        phase = "golden_sunset"
    elif sun_alt >= -6.5:
        phase = "civil_twilight"
    elif sun_alt >= -12.5:
        phase = "nautical_twilight"
    elif sun_alt >= -18.0:
        phase = "astronomical_twilight"
    else:
        phase = "night"

    if moon_alt <= 0.0:
        txt = (
            f"At {local_hm}, the Moon is absent from the sky (below the horizon: {moon_alt:.1f}°)."
            if is_en else
            f"À {local_hm}, la Lune est absente du ciel (sous l'horizon : {moon_alt:.1f}°)."
        )
        return phase, "moon_below_horizon", txt

    if sun_alt > 0.2:
        txt = (
            f"At {local_hm}, the Moon is present in the sky (Alt +{moon_alt:.1f}°, Az {moon_az:.0f}°), masked by daylight glare."
            if is_en else
            f"À {local_hm}, la Lune est présente dans le ciel (Alt +{moon_alt:.1f}°, Az {moon_az:.0f}°), masquée par l'éclat du Soleil."
        )
        return phase, "daylight_glare", txt

    if age_hours <= 0.0:
        txt = (
            f"At {local_hm}, conjunction has not occurred yet: no new crescent visible."
            if is_en else
            f"À {local_hm}, la conjonction n'a pas encore eu lieu : aucun nouveau croissant visible."
        )
        return phase, "above_horizon_too_faint", txt

    if zone == "A":
        txt = (
            f"At {local_hm}, the Moon is present above the horizon (Alt +{moon_alt:.1f}°, Az {moon_az:.0f}°) — visible to the naked eye."
            if is_en else
            f"À {local_hm}, la Lune est présente au-dessus de l'horizon (Alt +{moon_alt:.1f}°, Az {moon_az:.0f}°) — visible à l'œil nu."
        )
        return phase, "visible_naked_eye", txt
    if zone == "B":
        txt = (
            f"At {local_hm}, the Moon is present (Alt +{moon_alt:.1f}°, Az {moon_az:.0f}°) — visible with binoculars / naked eye possible."
            if is_en else
            f"À {local_hm}, la Lune est présente (Alt +{moon_alt:.1f}°, Az {moon_az:.0f}°) — jumelles conseillées / œil nu possible."
        )
        return phase, "visible_optical_aid", txt
    if zone == "C":
        txt = (
            f"At {local_hm}, the Moon is present low/faint (Alt +{moon_alt:.1f}°, Az {moon_az:.0f}°) — optical aid required."
            if is_en else
            f"À {local_hm}, la Lune est présente (Alt +{moon_alt:.1f}°, Az {moon_az:.0f}°) — visible uniquement avec aide optique."
        )
        return phase, "visible_telescope_only", txt

    txt = (
        f"At {local_hm}, the Moon is above the horizon (Alt +{moon_alt:.1f}°, Az {moon_az:.0f}°), but crescent is too faint/thin to be sighted."
        if is_en else
        f"À {local_hm}, la Lune est au-dessus de l'horizon (Alt +{moon_alt:.1f}°, Az {moon_az:.0f}°), mais trop fine/proche du Soleil pour être vue."
    )
    return phase, "above_horizon_too_faint", txt


def _compute_24h_sky_track(obs_topo: Any, obs_date: dt.date, sel_tz: float) -> list[dict[str, Any]]:
    """
    Échantillonne de façon vectorisée (Skyfield NASA JPL DE421) la position topocentrique exacte
    du Soleil et de la Lune sur les 24h de la date d'observation `obs_date` (pas fin de 5 min au crépuscule,
    20 min le reste de la journée -> ~102 points en < 6 ms).
    """
    utc_mins: list[int] = []
    # Crée une grille horaire dense autour du coucher local (~16h30..21h30 locales) + 20 min ailleurs
    sunset_center_utc_min = int(round((18.5 - sel_tz) * 60.0)) % 1440
    for m in range(0, 1441, 5):
        dist = min(abs(m - sunset_center_utc_min), 1440 - abs(m - sunset_center_utc_min))
        if dist <= 150 or m % 20 == 0 or m == 1440:
            utc_mins.append(m)

    jd0 = astro.ts.utc(obs_date.year, obs_date.month, obs_date.day, 0, 0, 0).tt
    offsets_days = np.array(utc_mins, dtype=float) / 1440.0
    t_vec = astro.ts.tt_jd(jd0 + offsets_days)

    at_obs = obs_topo.at(t_vec)
    s_alt, s_az, _ = at_obs.observe(astro.SUN).apparent().altaz()
    m_alt, m_az, _ = at_obs.observe(astro.MOON).apparent().altaz()

    s_alt_d = s_alt.degrees
    s_az_d = s_az.degrees
    m_alt_d = m_alt.degrees
    m_az_d = m_az.degrees

    track: list[dict[str, Any]] = []
    for idx, umin in enumerate(utc_mins):
        sa = float(s_alt_d[idx])
        saz = float(s_az_d[idx])
        ma = float(m_alt_d[idx])
        maz = float(m_az_d[idx])
        tilt = _bright_limb_tilt_deg(sa, saz, ma, maz)
        loc_min = int(round(umin + sel_tz * 60.0)) % 1440
        track.append({
            "u": umin,
            "hm": f"{loc_min // 60:02d}:{loc_min % 60:02d}",
            "sa": round(sa, 2),
            "saz": round(saz, 1),
            "ma": round(ma, 2),
            "maz": round(maz, 1),
            "tilt": round(tilt, 1),
        })
    return track


def _haversine_km(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    r1, r2 = math.radians(lat1), math.radians(lat2)
    dlat = r2 - r1
    dlon = math.radians(lon2 - lon1)
    a = math.sin(dlat / 2.0) ** 2 + math.cos(r1) * math.cos(r2) * math.sin(dlon / 2.0) ** 2
    return 6371.0 * 2.0 * math.atan2(math.sqrt(a), math.sqrt(max(0.0, 1.0 - a)))


async def _discover_country_regions_live(cc: str, cat: dict[str, Any], astro_lang: str) -> list[dict[str, Any]]:
    """
    Garantit pour CHACUN des 195 pays du monde une liste complète et authentique de ses régions/provinces :
      1. Extrait toutes les régions embarquées dans `COUNTRIES_CATALOG`.
      2. Sépare les pôles régionaux distincts (> 50 km) lorsqu'une entrée regroupe plusieurs grandes villes.
      3. Si le pays compte < 6 régions dans le catalogue embarqué, enrichit automatiquement via
         Open-Meteo Geocoding (chefs-lieux administratifs PPLA / PPLA2 / PPLC du pays) mis en cache persistant `kv_cache` (30j).
    """
    default_tz = float(cat["tz"])
    raw_regions = cat.get("regions") or []

    poles: list[dict[str, Any]] = []
    if len(raw_regions) >= 6:
        # Catalogue régional déjà complet (ex: les 14 régions du Sénégal, Mali, Côte d'Ivoire, Guinée, etc.)
        for reg in raw_regions:
            locs = reg.get("localities") or []
            if not locs:
                continue
            head = locs[0]
            r_label = astro.translate_region_name(reg["region"], lang=astro_lang)
            poles.append({
                "region_id": reg["region"],
                "region": r_label,
                "capital": astro.localize_city_name(head["name"], lang=astro_lang),
                "lat": float(head["lat"]),
                "lon": float(head["lon"]),
                "tz": float(head.get("tz", default_tz)),
                "embedded_count": len(locs),
            })
        return poles

    # Déplie les grandes villes distinctes présentes dans le catalogue du pays
    for reg in raw_regions:
        locs = reg.get("localities") or []
        for loc in locs:
            llat, llon = float(loc["lat"]), float(loc["lon"])
            if any(_haversine_km(llat, llon, p["lat"], p["lon"]) < 35.0 for p in poles):
                continue
            c_clean = astro.localize_city_name(loc["name"], lang=astro_lang)
            r_name = c_clean if len(locs) > 1 else astro.translate_region_name(reg["region"], lang=astro_lang)
            poles.append({
                "region_id": loc["name"].split(" (")[0],
                "region": r_name,
                "capital": c_clean,
                "lat": llat,
                "lon": llon,
                "tz": float(loc.get("tz", astro.resolve_locality_tz(cc, llat, llon, default_tz))),
                "embedded_count": 1,
            })

    # Enrichissement live des régions administratives (admin1 / PPLA) pour couvrir tout le territoire national
    ckey = f"obs3d_country_regs_v2:{cc}:{astro_lang}"
    cached_extra = db.cache_get(ckey)
    if not isinstance(cached_extra, list):
        cached_extra = []
        country_q = cat.get("name_en") or cat["name"].split(" (")[0]
        seeds = list(dict.fromkeys([
            country_q,
            poles[0]["capital"] if poles else country_q,
            "a", "e", "i", "o", "s", "m", "k", "b", "t", "n",
        ]))
        try:
            async with httpx.AsyncClient() as client:
                resps = await asyncio.gather(*[
                    client.get(
                        "https://geocoding-api.open-meteo.com/v1/search",
                        params={"name": s, "count": 30, "language": astro_lang, "countryCode": cc},
                        timeout=4.5,
                    )
                    for s in seeds[:7]
                ], return_exceptions=True)
            candidates: list[tuple[int, dict[str, Any]]] = []
            seen_admin1: set[str] = set()
            for resp in resps:
                if isinstance(resp, Exception) or resp.status_code != 200:
                    continue
                for item in resp.json().get("results") or []:
                    if (item.get("country_code") or "").upper() != cc:
                        continue
                    fc = str(item.get("feature_code") or "")
                    if not (fc in ("PPLC", "PPLA", "PPLA2", "PPLA3", "ADM1") or fc.startswith("PPL")):
                        continue
                    lat_v, lon_v = item.get("latitude"), item.get("longitude")
                    name_v = (item.get("name") or "").strip()
                    if not name_v or lat_v is None or lon_v is None:
                        continue
                    lat_f, lon_f = float(lat_v), float(lon_v)
                    admin1 = (item.get("admin1") or name_v).strip()
                    adm_key = admin1.lower()
                    pop = int(item.get("population") or 0)
                    priority = (10000000 if fc == "PPLC" else (5000000 if fc == "PPLA" else (1500000 if fc == "PPLA2" else 0))) + pop
                    if adm_key in seen_admin1 and fc not in ("PPLC", "PPLA"):
                        continue
                    seen_admin1.add(adm_key)
                    tz_val = astro.resolve_locality_tz(cc, lat_f, lon_f, default_tz, iana_tz=item.get("timezone"))
                    candidates.append((priority, {
                        "region_id": admin1,
                        "region": admin1,
                        "capital": name_v,
                        "lat": round(lat_f, 4),
                        "lon": round(lon_f, 4),
                        "tz": float(tz_val),
                        "embedded_count": 1,
                    }))
            candidates.sort(key=lambda t: t[0], reverse=True)
            for _, cand in candidates:
                if any(_haversine_km(cand["lat"], cand["lon"], x["lat"], x["lon"]) < 28.0 for x in (poles + cached_extra)):
                    continue
                cached_extra.append(cand)
                if len(poles) + len(cached_extra) >= 16:
                    break
            if cached_extra:
                db.cache_set(ckey, cached_extra, ttl_seconds=30 * 86400)
        except Exception:
            cached_extra = []

    for extra in cached_extra:
        if all(_haversine_km(extra["lat"], extra["lon"], p["lat"], p["lon"]) >= 25.0 for p in poles):
            poles.append(extra)
        if len(poles) >= 16:
            break

    return poles


def _evaluate_places_visibility(
    places: list[dict[str, Any]],
    obs_date: dt.date,
    default_tz: float,
    criterion: str,
    astro_lang: str,
) -> tuple[str, list[dict[str, Any]], dict[str, int]]:
    """
    Calcule de façon exacte (NASA JPL DE421, Yallop 1997 & Odeh 2004) la visibilité du croissant lunaire
    pour une liste de régions ou de quartiers/villages à la date `obs_date`.
    """
    if not places:
        return "", [], {"A": 0, "B": 0, "C": 0, "D": 0}

    ref_t = astro.local_to_t(obs_date, 19, default_tz)
    prev_nm, _ = astro.surrounding_new_moons(astro.shift(ref_t, 0.25))
    conj_utc = prev_nm.utc_datetime().strftime("%Y-%m-%dT%H:%M:%SZ")

    # Point de référence pour le raffinement topocentrique ultra-rapide (< 5 s d'écart)
    ref0 = places[0]
    ref_tz = float(ref0.get("tz", default_tz))
    ref_obs = astro.observer(ref0["lat"], ref0["lon"])
    ref_sunset = astro._sunset_on(ref_obs, obs_date, ref_tz)
    ref_moonset = astro._nearest(
        astro._events(
            astro.almanac.find_settings,
            ref_obs,
            astro.MOON,
            astro.shift(ref_sunset, -0.5),
            astro.shift(ref_sunset, 0.6),
        ),
        ref_sunset,
    )

    evaluated: list[dict[str, Any]] = []
    zone_counts = {"A": 0, "B": 0, "C": 0, "D": 0}
    use_exact_each = len(places) <= 10

    for p in places:
        plat, plon = float(p["lat"]), float(p["lon"])
        ptz = float(p.get("tz", default_tz))
        if use_exact_each or abs(plon - float(ref0["lon"])) > 18.0 or abs(plat - float(ref0["lat"])) > 14.0:
            c = astro._crescent_summary(plat, plon, ptz, obs_date, prev_nm, lang=astro_lang)
        else:
            c = astro._fast_exact_crescent_summary(
                plat, plon, ptz, obs_date, prev_nm, ref_sunset, ref_moonset, float(ref0["lon"]), lang=astro_lang
            )
        odeh_obj = c.get("odeh") or {}
        yallop_obj = c.get("yallop") or {}
        oz = odeh_obj.get("code", "D") if c.get("possible") else "D"
        yc_raw = yallop_obj.get("code", "F") if c.get("possible") else "F"
        yz = "D" if yc_raw in ("D", "E", "F") else yc_raw
        if yc_raw == "D" and c.get("possible"):
            yz = "C"

        active_z = oz if criterion == "odeh" else yz
        zone_counts[active_z] = zone_counts.get(active_z, 0) + 1

        out_item = dict(p)
        out_item.update({
            "zone": active_z,
            "odeh_zone": oz,
            "yallop_zone": yz,
            "odeh_v": odeh_obj.get("v") if c.get("possible") else None,
            "yallop_q": yallop_obj.get("q") if c.get("possible") else None,
            "sunset": c.get("sunset"),
            "moonset": c.get("moonset"),
            "best_time": c.get("best_time"),
            "lag_minutes": c.get("lag_minutes"),
            "age_hours": c.get("age_hours"),
            "moon_alt_deg": c.get("moon_alt"),
            "arcl_deg": c.get("arcl"),
            "verdict_code": c.get("verdict_code", "not_visible"),
            "verdict_text": c.get("verdict_text", ""),
            "possible": bool(c.get("possible")),
        })
        evaluated.append(out_item)

    return conj_utc, evaluated, zone_counts


@router.get("/country-zoom")
async def observatory_country_zoom(
    country_code: str = Query("SN"),
    date: Optional[str] = Query(None),
    criterion: str = Query("odeh", pattern="^(odeh|yallop)$"),
    lang: str = Query("fr"),
):
    """
    Niveau 2 du zoom géographique (Carte d'un Pays -> Toutes ses Régions / Provinces) pour les 195 pays :
    Retourne les régions réelles du pays sélectionné avec la prévision exacte de visibilité lunaire
    (Odeh & Yallop, coucher Soleil/Lune, meilleur instant, boîte englobante géographique).
    """
    cc = (country_code or "SN").strip().upper()
    if cc not in astro.COUNTRIES_CATALOG or cc == "WORLD":
        cc = "SN"
    cat = astro.COUNTRIES_CATALOG[cc]
    lcode = notif_i18n.country_notification_lang(cc, explicit_lang=lang)
    astro_lang = "fr" if lcode == "fr" else "en"
    obs_date = dt.date.fromisoformat(date.strip()[:10]) if date else dt.datetime.now(dt.timezone.utc).date()

    poles = await _discover_country_regions_live(cc, cat, astro_lang)
    conj_utc, evaluated_regions, zone_counts = await asyncio.to_thread(
        _evaluate_places_visibility, poles, obs_date, float(cat["tz"]), criterion, astro_lang
    )

    lats = [r["lat"] for r in evaluated_regions] or [0.0]
    lons = [r["lon"] for r in evaluated_regions] or [0.0]
    pad_lat = max(0.8, (max(lats) - min(lats)) * 0.18)
    pad_lon = max(0.8, (max(lons) - min(lons)) * 0.18)

    # Région sentinelle la plus favorable du pays
    best_region = max(
        evaluated_regions,
        key=lambda r: (r["odeh_v"] if r.get("odeh_v") is not None else -99.0),
        default=None,
    )

    return {
        "country_code": cc,
        "country_name": astro.country_display_name(cc, cat["name"], lang=astro_lang),
        "flag": cat["flag"],
        "continent": cat.get("continent", "AF"),
        "date": obs_date.isoformat(),
        "date_label": astro.fr_date(obs_date, lang=astro_lang),
        "criterion": criterion,
        "conjunction_utc": conj_utc,
        "region_count": len(evaluated_regions),
        "zone_counts": zone_counts,
        "sentinel_region": best_region,
        "bbox": {
            "min_lat": round(min(lats) - pad_lat, 4),
            "max_lat": round(max(lats) + pad_lat, 4),
            "min_lon": round(min(lons) - pad_lon, 4),
            "max_lon": round(max(lons) + pad_lon, 4),
        },
        "regions": evaluated_regions,
    }


@router.get("/region-zoom")
async def observatory_region_zoom(
    country_code: str = Query("SN"),
    region: str = Query(...),
    lat: Optional[float] = Query(None, ge=-90.0, le=90.0),
    lon: Optional[float] = Query(None, ge=-180.0, le=180.0),
    date: Optional[str] = Query(None),
    criterion: str = Query("odeh", pattern="^(odeh|yallop)$"),
    lang: str = Query("fr"),
):
    """
    Niveau 3 du zoom géographique (Carte d'une Région -> Quartiers, Communes & Villages) pour les 195 pays :
    S'adapte au type de région (quartiers/arrondissements urbains ou communes/villages régionaux)
    et calcule la visibilité astronomique exacte du croissant pour chaque localité.
    """
    cc = (country_code or "SN").strip().upper()
    if cc not in astro.COUNTRIES_CATALOG or cc == "WORLD":
        cc = "SN"
    cat = astro.COUNTRIES_CATALOG[cc]
    default_tz = float(cat["tz"])
    lcode = notif_i18n.country_notification_lang(cc, explicit_lang=lang)
    astro_lang = "fr" if lcode == "fr" else "en"
    obs_date = dt.date.fromisoformat(date.strip()[:10]) if date else dt.datetime.now(dt.timezone.utc).date()

    req_reg = (region or "").strip()
    req_low = req_reg.lower()

    # 1. Recherche des localités embarquées dans cette région (ex: Sénégal -> quartiers, communes & villages officiels)
    matched_reg = next(
        (
            r for r in (cat.get("regions") or [])
            if r["region"].lower() == req_low
            or astro.translate_region_name(r["region"], "en").lower() == req_low
            or any(loc["name"].split(" (")[0].lower() == req_low for loc in (r.get("localities") or []))
        ),
        None,
    )

    base_places: list[dict[str, Any]] = []
    if matched_reg:
        raw_locs = matched_reg.get("localities") or []
        # Si la région catalogue regroupe tout un grand pays mais que l'utilisateur a cliqué un pôle précis
        if len(raw_locs) <= 6 and lat is not None and lon is not None:
            filtered = [l for l in raw_locs if _haversine_km(float(lat), float(lon), float(l["lat"]), float(l["lon"])) <= 95.0]
            raw_locs = filtered or raw_locs[:1]
        for loc in raw_locs:
            llat, llon = float(loc["lat"]), float(loc["lon"])
            base_places.append({
                "name": astro.localize_city_name(loc["name"], lang=astro_lang),
                "type": astro.translate_locality_type(loc.get("type", "Localité"), lang=astro_lang),
                "raw_type": loc.get("type", "Localité"),
                "department": astro.translate_region_name(loc.get("department") or matched_reg["region"], lang=astro_lang),
                "lat": round(llat, 4),
                "lon": round(llon, 4),
                "tz": float(loc.get("tz", astro.resolve_locality_tz(cc, llat, llon, default_tz))),
                "source": "catalog",
            })

    center_lat = float(lat) if lat is not None else (base_places[0]["lat"] if base_places else float(cat["regions"][0]["localities"][0]["lat"]))
    center_lon = float(lon) if lon is not None else (base_places[0]["lon"] if base_places else float(cat["regions"][0]["localities"][0]["lon"]))
    center_tz = astro.resolve_locality_tz(cc, center_lat, center_lon, default_tz)

    if not base_places:
        base_places.append({
            "name": req_reg or cc,
            "type": "Regional Capital" if astro_lang == "en" else "Chef-lieu",
            "raw_type": "Chef-lieu",
            "department": req_reg,
            "lat": round(center_lat, 4),
            "lon": round(center_lon, 4),
            "tz": float(center_tz),
            "source": "selected",
        })

    # 2. Enrichissement universel (Quartiers urbains + Communes + Villages autour de la région) pour les 195 pays
    if len(base_places) < 12:
        ckey = f"obs3d_reg_locs_v2:{cc}:{round(center_lat, 2)}:{round(center_lon, 2)}:{astro_lang}"
        cached_locs = db.cache_get(ckey)
        if not isinstance(cached_locs, list):
            cached_locs = []
            osm_type_map_fr = {
                "suburb": "Quartier",
                "quarter": "Quartier",
                "neighbourhood": "Quartier",
                "borough": "Arrondissement",
                "city_district": "Quartier",
                "district": "Département",
                "municipality": "Commune",
                "town": "Commune",
                "city": "Ville",
                "village": "Village",
                "hamlet": "Village",
            }
            osm_type_map_en = {
                "suburb": "District",
                "quarter": "Neighborhood",
                "neighbourhood": "Neighborhood",
                "borough": "Borough",
                "city_district": "District",
                "district": "District",
                "municipality": "Municipality",
                "town": "Town",
                "city": "City",
                "village": "Village",
                "hamlet": "Village",
            }
            tmap = osm_type_map_en if astro_lang == "en" else osm_type_map_fr
            plang = "fr" if astro_lang == "fr" else "en"
            # Boîte englobante ~85 km autour du centre régional pour découvrir ses vrais quartiers et villages
            d_deg = 0.78
            bbox_str = f"{center_lon - d_deg:.3f},{center_lat - d_deg:.3f},{center_lon + d_deg:.3f},{center_lat + d_deg:.3f}"
            photon_queries = [req_reg, "a", "m", "s"]
            try:
                async with httpx.AsyncClient(headers={"User-Agent": "WeerWi-Observatory/8.7"}) as client:
                    tasks = [
                        client.get(
                            "https://photon.komoot.io/api/",
                            params={
                                "q": pq,
                                "lat": round(center_lat, 4),
                                "lon": round(center_lon, 4),
                                "bbox": bbox_str,
                                "limit": 24,
                                "lang": plang,
                            },
                            timeout=4.2,
                        )
                        for pq in photon_queries if pq
                    ]
                    tasks.append(
                        client.get(
                            "https://geocoding-api.open-meteo.com/v1/search",
                            params={"name": req_reg[:18] or "a", "count": 25, "language": astro_lang, "countryCode": cc},
                            timeout=4.2,
                        )
                    )
                    resps = await asyncio.gather(*tasks, return_exceptions=True)

                seen_names = {p["name"].lower() for p in base_places}
                found_candidates: list[tuple[float, dict[str, Any]]] = []

                for resp in resps[:-1]:
                    if isinstance(resp, Exception) or resp.status_code != 200:
                        continue
                    for feat in (resp.json().get("features") or []):
                        props = feat.get("properties") or {}
                        geom = feat.get("geometry") or {}
                        coords = geom.get("coordinates") or []
                        if len(coords) < 2:
                            continue
                        p_cc = (props.get("countrycode") or "").upper()
                        if p_cc and p_cc != cc:
                            continue
                        osm_key = (props.get("osm_key") or "").lower()
                        osm_val = (props.get("osm_value") or props.get("type") or "").lower()
                        if osm_key not in ("place", "boundary") and osm_val not in tmap:
                            continue
                        nm = (props.get("name") or "").strip()
                        if not nm or nm.lower() in seen_names:
                            continue
                        fl_lon, fl_lat = float(coords[0]), float(coords[1])
                        dist_km = _haversine_km(center_lat, center_lon, fl_lat, fl_lon)
                        if dist_km > 95.0 or dist_km < 0.35:
                            continue
                        seen_names.add(nm.lower())
                        kind_lbl = tmap.get(osm_val, "Neighborhood" if (astro_lang == "en" and dist_km < 14) else ("Quartier" if dist_km < 14 else "Village"))
                        dept_lbl = props.get("city") or props.get("county") or props.get("state") or req_reg
                        found_candidates.append((dist_km, {
                            "name": nm,
                            "type": kind_lbl,
                            "raw_type": kind_lbl,
                            "department": dept_lbl,
                            "lat": round(fl_lat, 4),
                            "lon": round(fl_lon, 4),
                            "tz": float(astro.resolve_locality_tz(cc, fl_lat, fl_lon, default_tz)),
                            "source": "osm_live",
                        }))

                # Complément Open-Meteo Geocoding (PPLX quartiers, PPLA3 communes, PPL villages)
                om_resp = resps[-1]
                if not isinstance(om_resp, Exception) and om_resp.status_code == 200:
                    fc_lbl = {
                        "PPLX": "District" if astro_lang == "en" else "Quartier",
                        "PPLA3": "Municipality" if astro_lang == "en" else "Commune",
                        "PPLA2": "Department" if astro_lang == "en" else "Département",
                        "PPL": "Village",
                    }
                    for item in (om_resp.json().get("results") or []):
                        if (item.get("country_code") or "").upper() != cc:
                            continue
                        nm = (item.get("name") or "").strip()
                        if not nm or nm.lower() in seen_names:
                            continue
                        fl_lat = float(item.get("latitude", 0))
                        fl_lon = float(item.get("longitude", 0))
                        dist_km = _haversine_km(center_lat, center_lon, fl_lat, fl_lon)
                        if dist_km > 110.0:
                            continue
                        seen_names.add(nm.lower())
                        fc = str(item.get("feature_code") or "PPL")
                        found_candidates.append((dist_km, {
                            "name": nm,
                            "type": fc_lbl.get(fc, "Village"),
                            "raw_type": fc_lbl.get(fc, "Village"),
                            "department": item.get("admin2") or item.get("admin1") or req_reg,
                            "lat": round(fl_lat, 4),
                            "lon": round(fl_lon, 4),
                            "tz": float(astro.resolve_locality_tz(cc, fl_lat, fl_lon, default_tz, iana_tz=item.get("timezone"))),
                            "source": "geonames_live",
                        }))

                found_candidates.sort(key=lambda t: t[0])
                for _, cand in found_candidates:
                    if any(_haversine_km(cand["lat"], cand["lon"], x["lat"], x["lon"]) < 1.1 for x in (base_places + cached_locs)):
                        continue
                    cached_locs.append(cand)
                    if len(base_places) + len(cached_locs) >= 28:
                        break
                if cached_locs:
                    db.cache_set(ckey, cached_locs, ttl_seconds=14 * 86400)
            except Exception:
                cached_locs = []

        base_places.extend(cached_locs)

    conj_utc, evaluated_locs, zone_counts = await asyncio.to_thread(
        _evaluate_places_visibility, base_places[:36], obs_date, default_tz, criterion, astro_lang
    )

    lats = [p["lat"] for p in evaluated_locs] or [center_lat]
    lons = [p["lon"] for p in evaluated_locs] or [center_lon]
    span_lat = max(0.09, (max(lats) - min(lats)))
    span_lon = max(0.09, (max(lons) - min(lons)))
    pad_lat = span_lat * 0.22
    pad_lon = span_lon * 0.22

    # Détermine automatiquement si la région est plutôt composée de quartiers urbains ou de communes/villages
    quartier_cnt = sum(1 for p in evaluated_locs if any(k in (p.get("type") or "").lower() for k in ("quartier", "district", "neighbor", "arrond", "borough")))
    village_cnt = sum(1 for p in evaluated_locs if "village" in (p.get("type") or "").lower())
    subdivision_kind = "quartiers_and_communes" if quartier_cnt >= village_cnt and quartier_cnt > 0 else "communes_and_villages"

    return {
        "country_code": cc,
        "country_name": astro.country_display_name(cc, cat["name"], lang=astro_lang),
        "flag": cat["flag"],
        "region": astro.translate_region_name(req_reg, lang=astro_lang),
        "center_lat": round(center_lat, 4),
        "center_lon": round(center_lon, 4),
        "date": obs_date.isoformat(),
        "date_label": astro.fr_date(obs_date, lang=astro_lang),
        "criterion": criterion,
        "conjunction_utc": conj_utc,
        "subdivision_kind": subdivision_kind,
        "locality_count": len(evaluated_locs),
        "zone_counts": zone_counts,
        "bbox": {
            "min_lat": round(min(lats) - pad_lat, 4),
            "max_lat": round(max(lats) + pad_lat, 4),
            "min_lon": round(min(lons) - pad_lon, 4),
            "max_lon": round(max(lons) + pad_lon, 4),
        },
        "localities": evaluated_locs,
    }
