"""
WeerWi — Moteur d'Alertes Intelligentes Automatiques (NASA JPL DE421 • 195 Pays • 13 Langues).

Génère automatiquement :
  1. Rappel du Vendredi (Joumou'a) : Sourate Al-Kahf, Salat 'ala an-Nabi ﷺ & heure d'exaucement avant Maghrib.
  2. Alerte « Ciel Ouest ouvert dans 15 min » les soirs décisifs de recherche du croissant (Hilal).
  3. Rappels spéciaux Ramadan : Suhoor (Fajr - 30 min) & Iftar (Maghrib + Doua authentique de rupture).
  4. Alertes Éclipses Solaires & Lunaires calculées par NASA JPL DE421 (visibilité locale + Salat al-Kousouf / Khousouf).
"""
import datetime as dt
import math
from typing import Any

from skyfield import eclipselib

import astro
import lunar_months_guide


# Prochaines éclipses solaires majeures 2026-2030 (coordonnées centrales & zones de visibilité géographique)
_SOLAR_ECLIPSES_CATALOG = [
    ("2026-08-12", "17:47", "totale", "Total Solar Eclipse", "Éclipse Solaire Totale", 65.2, -25.2, ["EU", "AF", "AM"]),
    ("2027-02-06", "16:00", "annulaire", "Annular Solar Eclipse", "Éclipse Solaire Annulaire", -31.3, -48.5, ["AM", "AF"]),
    ("2027-08-02", "10:07", "totale", "Total Solar Eclipse", "Éclipse Solaire Totale", 25.5, 33.2, ["AF", "EU", "AS"]),
    ("2028-01-26", "15:08", "annulaire", "Annular Solar Eclipse", "Éclipse Solaire Annulaire", -3.0, -51.5, ["AM", "EU", "AF"]),
    ("2028-07-22", "02:56", "totale", "Total Solar Eclipse", "Éclipse Solaire Totale", -15.6, 126.7, ["OC", "AS"]),
    ("2029-01-14", "17:13", "partielle", "Partial Solar Eclipse", "Éclipse Solaire Partielle", 63.7, -114.2, ["AM"]),
    ("2030-06-01", "06:29", "annulaire", "Annular Solar Eclipse", "Éclipse Solaire Annulaire", 56.5, 80.1, ["EU", "AF", "AS"]),
    ("2030-11-25", "06:51", "totale", "Total Solar Eclipse", "Éclipse Solaire Totale", -43.6, 71.2, ["AF", "OC"]),
]


def _next_eclipse_for_location(
    lat: float,
    lon: float,
    d: dt.date,
    off: float,
    country_code: str,
    lang: str,
) -> dict[str, Any]:
    """
    Calcule la prochaine éclipse (lunaire via Skyfield NASA DE421 ou solaire) et vérifie si elle est
    géométriquement visible depuis `(lat, lon)`.
    """
    is_en = lang != "fr"
    cat = astro.COUNTRIES_CATALOG.get((country_code or "SN").upper(), astro.COUNTRIES_CATALOG["SN"])
    cont = cat.get("continent", "AF")

    candidates: list[dict[str, Any]] = []

    # 1. Éclipses lunaires exactes via Skyfield eclipselib (NASA JPL DE421) sur les 400 prochains jours
    try:
        t0 = astro.ts.utc(d.year, d.month, d.day, 0, 0, 0)
        t1 = astro.ts.utc((d + dt.timedelta(days=400)).year, (d + dt.timedelta(days=400)).month, (d + dt.timedelta(days=400)).day, 0, 0, 0)
        t_ecl, y_ecl, _ = eclipselib.lunar_eclipses(t0, t1, astro.eph)
        obs = astro.observer(lat, lon)
        for te, ye in zip(t_ecl, y_ecl):
            etype_int = int(ye)
            if etype_int == 0:
                continue  # ignore pénombre imperceptible
            local_dt = astro.t_to_local(te, off)
            edate = local_dt.date()
            if edate < d:
                continue
            m_alt = float(obs.at(te).observe(astro.MOON).apparent().altaz()[0].degrees)
            vis_here = m_alt > -1.0
            kind_fr = "Éclipse Lunaire Totale" if etype_int == 2 else "Éclipse Lunaire Partielle"
            kind_en = "Total Lunar Eclipse" if etype_int == 2 else "Partial Lunar Eclipse"
            candidates.append({
                "kind": "lunar",
                "title": kind_en if is_en else kind_fr,
                "date": edate.isoformat(),
                "date_label": astro.fr_date(edate, lang=lang),
                "local_time": local_dt.strftime("%H:%M"),
                "days_until": (edate - d).days,
                "visible_locally": vis_here,
                "moon_alt_deg": round(m_alt, 1),
                "prayer_name": "Salat al-Khusuf (Eclipse Prayer)" if is_en else "Salat al-Khousouf (Prière de l'Éclipse Lunaire)",
            })
            break
    except Exception:
        pass

    # 2. Prochaine éclipse solaire dans le catalogue 2026-2030
    for s_date, s_utc, _, title_en, title_fr, slat, slon, conts in _SOLAR_ECLIPSES_CATALOG:
        ed = dt.date.fromisoformat(s_date)
        if ed < d:
            continue
        vis_here = cont in conts or (abs(lat - slat) < 42 and abs(((lon - slon + 540) % 360) - 180) < 55)
        h_u, m_u = map(int, s_utc.split(":"))
        loc_dt = dt.datetime(ed.year, ed.month, ed.day, h_u, m_u) + dt.timedelta(hours=off)
        candidates.append({
            "kind": "solar",
            "title": title_en if is_en else title_fr,
            "date": ed.isoformat(),
            "date_label": astro.fr_date(ed, lang=lang),
            "local_time": loc_dt.strftime("%H:%M"),
            "days_until": (ed - d).days,
            "visible_locally": bool(vis_here),
            "moon_alt_deg": None,
            "prayer_name": "Salat al-Kusuf (Solar Eclipse Prayer)" if is_en else "Salat al-Kousouf (Prière de l'Éclipse Solaire)",
        })
        break

    candidates.sort(key=lambda x: x["days_until"])
    nxt = candidates[0] if candidates else None
    if nxt is None:
        return {"available": False}

    hadith = (
        "“The Sun and the Moon are two signs of Allah; they do not eclipse for the death or birth of anyone. When you see them, supplicate to Allah, declare His greatness, pray, and give charity.” — Sahih al-Bukhari (1044)"
        if is_en else
        "« Le Soleil et la Lune sont deux signes parmi les signes d'Allah ; ils ne s'éclipsent ni pour la mort ni pour la naissance de personne. Lorsque vous les voyez, invoquez Allah, glorifiez-Le, accomplissez la prière (Salat al-Kousouf) et faites l'aumône. » — Sahih al-Bukhari (1044)"
    )
    return {
        "available": True,
        **nxt,
        "hadith": hadith,
        "short_title": (
            f"🌘 {nxt['title']} • {nxt['date_label']} ({nxt['local_time']})"
        ),
        "short_body": (
            f"In {nxt['days_until']} day(s) • {nxt['prayer_name']}. Tap to read the Sunnah of Eclipse Prayer."
            if is_en else
            f"Dans {nxt['days_until']} jour(s) • {nxt['prayer_name']}. Touchez pour lire la Sunna de la prière de l'éclipse."
        ),
    }


def _parse_hhmm(hhmm: str | None) -> tuple[int, int] | None:
    if not hhmm or ":" not in hhmm:
        return None
    parts = hhmm.strip().split(":")
    try:
        return int(parts[0]), int(parts[1])
    except Exception:
        return None


def compute_smart_alerts_bundle(
    *,
    lat: float,
    lon: float,
    d: dt.date,
    off: float,
    country_code: str,
    city: str,
    evening_report: dict[str, Any],
    lunar_guide: dict[str, Any] | None = None,
    lang: str = "fr",
) -> dict[str, Any]:
    """
    Assemble les 4 alertes intelligentes automatiques + leur calendrier natif programmable Android/iOS :
      1. Vendredi (Joumou'a)
      2. Ciel Ouest ouvert dans 15 min (Hilal)
      3. Ramadan Suhoor (Fajr - 30m) & Iftar (Maghrib)
      4. Éclipse Solaire / Lunaire + Salat al-Kousouf
    """
    astro_lang = "fr" if (lang or "fr").lower().startswith("fr") else "en"
    is_en = astro_lang == "en"
    lguide = lunar_guide or lunar_months_guide.compute_lunar_month_guide(d, off, astro_lang)
    prayers = evening_report.get("prayers") or {}

    # ── 1. Vendredi (Joumou'a) ──
    days_to_fri = (4 - d.weekday()) % 7  # 4 = Vendredi
    next_fri = d + dt.timedelta(days=days_to_fri)
    is_friday_or_eve = d.weekday() in (3, 4)
    friday_card = {
        "kind": "friday_jumuah",
        "is_active_today": is_friday_or_eve,
        "next_date": next_fri.isoformat(),
        "next_date_label": astro.fr_date(next_fri, lang=astro_lang),
        "days_until": days_to_fri,
        "short_title": (
            f"🕌 Blessed Friday (Jumu'ah) • Surah Al-Kahf & Salawat ﷺ"
            if is_en else
            f"🕌 Vendredi Béni (Joumou'a) • Sourate Al-Kahf & Prière sur le Prophète ﷺ"
        ),
        "short_body": (
            "Read Surah Al-Kahf, send abundant blessings upon the Prophet ﷺ, and make Dua before Maghrib. Tap to read."
            if is_en else
            "Lisez Sourate Al-Kahf, multipliez la prière sur le Prophète ﷺ et invoquez avant Maghrib. Touchez pour tout lire."
        ),
        "hadith_text": (
            "“The best day on which the sun has risen is Friday.” (Sahih Muslim 854) • “Whoever recites Surah Al-Kahf on Friday will have a light shining for him between the two Fridays.” (Al-Hakim, Sahih)"
            if is_en else
            "« Le meilleur jour sur lequel le Soleil s'est levé est le vendredi. » (Sahih Muslim 854) • « Quiconque récite la sourate Al-Kahf le vendredi sera illuminé d'une lumière entre les deux vendredis. » (Al-Hakim, authentifié)"
        ),
        "hadith_source": "Sahih Muslim (854) & Sahih al-Bukhari (935)",
        "checklist": (
            [
                "Recite Surah Al-Kahf (Chapter 18) between Thursday sunset and Friday sunset.",
                "Send abundant blessings upon Prophet Muhammad ﷺ.",
                "Perform Ghusl (ritual bath), wear clean clothes, and go early to Jumu'ah prayer.",
                "Seek the Hour of Acceptance of Dua during the final hour before Maghrib.",
            ]
            if is_en else
            [
                "Réciter la Sourate Al-Kahf (Chapitre 18) entre jeudi soir et vendredi avant Maghrib.",
                "Multiplier les prières et salutations sur le Prophète Muhammad ﷺ.",
                "Faire le Ghousl (grandes ablutions), porter ses plus beaux vêtements et arriver tôt à la mosquée.",
                "Invoquer Allah durant la dernière heure avant le Maghrib (heure d'exaucement des douas).",
            ]
        ),
    }

    # ── 2. Alerte « Ciel Ouest ouvert dans 15 min » les soirs de recherche du Hilal ──
    sunset_str = evening_report.get("sunset") or "18:30"
    moon_az = evening_report.get("moon_azimuth_deg")
    moon_alt = evening_report.get("altitude_deg")
    is_hilal_evening = (evening_report.get("context") == "crescent") or (int(lguide.get("hijri_day") or 15) in (1, 2, 29, 30))
    hilal_window_card = {
        "kind": "hilal_window_open",
        "is_active_today": bool(is_hilal_evening),
        "sunset": sunset_str,
        "moon_az_deg": moon_az,
        "moon_alt_deg": moon_alt,
        "short_title": (
            f"🔭 Western Sky Opens at {sunset_str} in {city}!"
            if is_en else
            f"🔭 Ciel Ouest ouvert à {sunset_str} à {city} !"
        ),
        "short_body": (
            f"Look West (Az {moon_az or 265}°, Alt {moon_alt or 0}°) 15 min before sunset — or open the Hilal Telescope Camera."
            if is_en else
            f"Regardez vers l'Ouest (Az {moon_az or 265}°, Alt {moon_alt or 0}°) dès le coucher du Soleil ou ouvrez la Caméra Télescope."
        ),
    }

    # ── 3. Rappels Spéciaux Ramadan : Suhoor & Iftar ──
    is_ramadan_now = int(lguide.get("hijri_month") or 0) == 9
    fajr_str = prayers.get("fajr") or "05:30"
    maghrib_str = prayers.get("maghrib") or sunset_str
    ramadan_suhoor_iftar = {
        "kind": "ramadan_suhoor_iftar",
        "is_ramadan_now": is_ramadan_now,
        "fajr": fajr_str,
        "maghrib": maghrib_str,
        "suhoor_lead_min": 30,
        "iftar_dua_ar": "ذَهَبَ الظَّمَأُ وَابْتَلَّتِ الْعُرُوقُ، وَثَبَتَ الأَجْرُ إِنْ شَاءَ اللَّهُ",
        "iftar_dua_translit": "Dhahaba adh-dhama'u wabtallatil-'uruqu wa thabatal-ajru in sha Allah.",
        "iftar_dua_meaning": (
            "“Thirst has gone, the veins are moistened, and the reward is assured, if Allah wills.” — Sunan Abi Dawud (2357)"
            if is_en else
            "« La soif est dissipée, les veines sont abreuvées et la récompense est confirmée, si Allah le veut. » — Sunan Abi Dawud (2357)"
        ),
        "short_title": (
            f"🌙 Ramadan in {city} • Suhoor before {fajr_str} & Iftar at {maghrib_str}"
            if is_en else
            f"🌙 Ramadan à {city} • Suhoor avant {fajr_str} & Iftar à {maghrib_str}"
        ),
        "short_body": (
            "Automatic Suhoor reminder (30 min before Fajr) and Iftar alert with authentic Dua at Maghrib."
            if is_en else
            "Rappel automatique du Suhoor (30 min avant Fajr) et alerte Iftar avec la Doua authentique au Maghrib."
        ),
    }

    # ── 4. Prochaine Éclipse Solaire / Lunaire + Salat al-Kousouf ──
    eclipse_card = _next_eclipse_for_location(lat, lon, d, off, country_code, astro_lang)

    # ── 5. Calendrier des notifications natives automatiques (IDs 2101..2120) ──
    scheduled: list[dict[str, Any]] = [
        {
            "id": 2101,
            "payload": "friday_guide",
            "date": next_fri.isoformat(),
            "hour": 8,
            "minute": 30,
            "title": friday_card["short_title"],
            "body": friday_card["short_body"],
        }
    ]

    ss_hm = _parse_hhmm(sunset_str)
    if ss_hm is not None and is_hilal_evening:
        ss_dt = dt.datetime(d.year, d.month, d.day, ss_hm[0], ss_hm[1]) - dt.timedelta(minutes=15)
        scheduled.append({
            "id": 2102,
            "payload": "hilal_window_open",
            "date": ss_dt.date().isoformat(),
            "hour": ss_dt.hour,
            "minute": ss_dt.minute,
            "title": hilal_window_card["short_title"],
            "body": hilal_window_card["short_body"],
        })

    if is_ramadan_now:
        fj_hm = _parse_hhmm(fajr_str)
        mg_hm = _parse_hhmm(maghrib_str)
        if fj_hm is not None:
            suh_dt = dt.datetime(d.year, d.month, d.day, fj_hm[0], fj_hm[1]) - dt.timedelta(minutes=30)
            scheduled.append({
                "id": 2103,
                "payload": "ramadan_suhoor_iftar",
                "date": suh_dt.date().isoformat(),
                "hour": suh_dt.hour,
                "minute": suh_dt.minute,
                "title": f"🍽️ Suhoor • 30 min avant Fajr ({fajr_str})" if not is_en else f"🍽️ Suhoor • 30 min before Fajr ({fajr_str})",
                "body": ramadan_suhoor_iftar["short_body"],
            })
        if mg_hm is not None:
            scheduled.append({
                "id": 2104,
                "payload": "ramadan_suhoor_iftar",
                "date": d.isoformat(),
                "hour": mg_hm[0],
                "minute": mg_hm[1],
                "title": f"🌙 Iftar à {maghrib_str} ({city}) • Saha Ftourek !" if not is_en else f"🌙 Iftar Time {maghrib_str} ({city})!",
                "body": ramadan_suhoor_iftar["iftar_dua_meaning"],
            })

    if eclipse_card.get("available") and int(eclipse_card.get("days_until", 999)) <= 30:
        ed = dt.date.fromisoformat(eclipse_card["date"])
        eve_e = ed - dt.timedelta(days=1)
        if eve_e >= d:
            scheduled.append({
                "id": 2105,
                "payload": "eclipse_guide",
                "date": eve_e.isoformat(),
                "hour": 18,
                "minute": 0,
                "title": eclipse_card["short_title"],
                "body": eclipse_card["short_body"],
            })

    # Alerte prioritaire à mettre en avant sur l'accueil
    if is_ramadan_now:
        priority_kind = "ramadan_suhoor_iftar"
    elif is_friday_or_eve:
        priority_kind = "friday_jumuah"
    elif eclipse_card.get("available") and int(eclipse_card.get("days_until", 999)) <= 14:
        priority_kind = "eclipse"
    elif is_hilal_evening:
        priority_kind = "hilal_window_open"
    else:
        priority_kind = "friday_jumuah"

    return {
        "priority_kind": priority_kind,
        "friday": friday_card,
        "hilal_window": hilal_window_card,
        "ramadan_suhoor_iftar": ramadan_suhoor_iftar,
        "eclipse": eclipse_card,
        "scheduled_notifications": scheduled,
    }
