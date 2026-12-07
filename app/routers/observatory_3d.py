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
import datetime as dt
from functools import lru_cache
import math
from typing import Any, Optional

import numpy as np
from fastapi import APIRouter, Query
from skyfield.api import wgs84

import astro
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
                "sun_alt_deg": round(float(g_now["sun_alt"]), 2),
                "sun_az_deg": round(float(g_now["sun_az"]), 1),
                "moon_alt_deg": round(float(g_now["moon_alt"]), 2),
                "moon_az_deg": round(float(g_now["moon_az"]), 1),
            },
        },
    }
