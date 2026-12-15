"""Suite de tests automatisés WeerWi (NASA JPL DE421, 195 pays, 13 langues, SQLite, Push, Météo, Signalements)."""
import os
import tempfile

# Utilise une base SQLite temporaire isolée pour les tests
os.environ["WEERWI_DB_PATH"] = os.path.join(tempfile.gettempdir(), "weerwi_pytest.db")

from fastapi.testclient import TestClient  # noqa: E402
import db  # noqa: E402
import main  # noqa: E402

db.init_db()
client = TestClient(main.app)


def test_health_and_legal_pages():
    r = client.get("/health")
    assert r.status_code == 200
    assert r.json()["status"] == "ok"

    for path in ("/privacy?lang=fr", "/privacy?lang=en", "/terms?lang=fr", "/terms?lang=en"):
        res = client.get(path)
        assert res.status_code == 200
        assert "WeerWi" in res.text


def test_195_countries_and_us_timezones():
    r = client.get("/countries")
    assert r.status_code == 200
    countries = r.json()
    assert len(countries) >= 190
    continents = {c["continent"] for c in countries}
    assert {"AF", "EU", "AS", "AM", "OC"}.issubset(continents)

    us = client.get("/gps-locate?country_code=US&lang=en").json()
    assert us["country_code"] == "US"
    assert us["region_count"] == 12
    reg_tz = {c["name"]: c["tz"] for c in us["country_cities"]}
    assert reg_tz["New York"] == -5.0
    assert reg_tz["Texas"] == -6.0
    assert reg_tz["California"] == -8.0
    assert reg_tz["Hawaii"] == -10.0


def test_evening_report_multilang_diagnostics():
    for lang, marker in [("ar", "ال"), ("es", "el"), ("pt", "o")]:
        r = client.post("/moon", json={
            "latitude": 14.6937,
            "longitude": -17.4441,
            "date": "2027-02-07",
            "utc_offset": 0,
            "lang": lang,
            "country_code": "SN",
        })
        assert r.status_code == 200
        data = r.json()
        assert data["sunset"]
        assert data["observation_tip"]
        assert data["turbulence_level"]


def test_persistent_auth_otp_and_account_deletion():
    contact = "test.user@weerwi.app"
    r1 = client.post("/auth/send-code", json={
        "first_name": "Amadou",
        "last_name": "Diop",
        "contact": contact,
        "channel": "email",
    })
    assert r1.status_code == 200
    code = r1.json()["code_preview"]

    r2 = client.post("/auth/verify-code", json={"contact": contact, "code": code})
    assert r2.status_code == 200
    assert r2.json()["verified"] is True
    otp_tok = r2.json()["access_token"]

    r3 = client.post("/notifications/register-token", json={
        "subscriber_id": contact,
        "fcm_token": "demo_fcm_token_123",
        "platform": "android",
        "country_code": "SN",
        "lang": "fr",
        "lat": 14.6937,
        "lon": -17.4441,
        "city": "Dakar",
    })
    assert r3.status_code == 200
    assert r3.json()["registered"] is True

    # Suppression sans jeton Bearer refusée (401)
    r_no_jwt = client.request("DELETE", "/auth/account", json={"contact": contact})
    assert r_no_jwt.status_code == 401

    r_del = client.request(
        "DELETE",
        "/auth/account",
        headers={"Authorization": f"Bearer {otp_tok}"},
        json={"contact": contact},
    )
    assert r_del.status_code == 200
    assert r_del.json()["deleted"] is True
    assert r_del.json()["users_removed"] >= 1


def test_community_sightings_nasa_de421_verification():
    # Soirée du 7 février 2027 à Dakar : croissant clairement visible à l'œil nu (Odeh Zone A)
    r_ok = client.post("/sightings/report", json={
        "reporter": "Observateur Dakar",
        "country_code": "SN",
        "city": "Dakar",
        "region": "Dakar",
        "lat": 14.6937,
        "lon": -17.4441,
        "date": "2027-02-07",
        "utc_offset": 0,
        "method": "naked_eye",
        "notes": "Croissant très fin visible à l'ouest",
        "lang": "fr",
    })
    assert r_ok.status_code == 200
    assert r_ok.json()["scientifically_plausible"] is True

    # Soirée du 6 février 2027 à Dakar (jour de conjonction) : croissant impossible
    r_bad = client.post("/sightings/report", json={
        "reporter": "Test Conjonction",
        "country_code": "SN",
        "city": "Dakar",
        "region": "Dakar",
        "lat": 14.6937,
        "lon": -17.4441,
        "date": "2027-02-06",
        "utc_offset": 0,
        "method": "naked_eye",
        "notes": "Test faux signalement",
        "lang": "fr",
    })
    assert r_bad.status_code == 200
    assert r_bad.json()["scientifically_plausible"] is False

    r_list = client.get("/sightings?country_code=SN")
    assert r_list.status_code == 200
    assert r_list.json()["verified_count"] >= 1
    assert r_list.json()["flagged_count"] >= 1


def test_native_language_weather_alerts_detection():
    for cc, expected_lang in [("SN", "fr"), ("US", "en"), ("SA", "ar"), ("ES", "es"), ("BR", "pt"), ("JP", "ja")]:
        r = client.get(f"/weather/alerts?country_code={cc}&city=Test&lat=14.69&lon=-17.44")
        assert r.status_code == 200
        assert r.json()["lang"] == expected_lang


def test_prayer_times_qibla_world_map_and_city_localization():
    r = client.post("/moon", json={
        "latitude": 14.6937,
        "longitude": -17.4441,
        "date": "2027-02-07",
        "utc_offset": 0,
        "lang": "fr",
        "country_code": "SN",
    })
    assert r.status_code == 200
    d = r.json()
    for k in ("fajr", "sunrise", "dhuhr", "asr", "maghrib", "isha"):
        assert d["prayers"][k] and ":" in d["prayers"][k]
    # Qibla depuis Dakar vers La Mecque : ~74° ENE, ~6050 km
    assert 68.0 <= d["qibla"]["bearing_deg"] <= 80.0
    assert 5800 <= d["qibla"]["distance_km"] <= 6300

    # Carte mondiale Odeh : >= 190 points pays
    w = client.get("/world-top5?hijri_month=9&day_offset=1&lang=fr").json()
    assert len(w["map_points"]) >= 190
    assert all(p["zone"] in ("A", "B", "C", "D") for p in w["map_points"])

    # Nettoyage des noms de villes hors français (La Mecque -> Makkah)
    sa = client.get("/gps-locate?country_code=SA&lang=en").json()
    assert sa["name"] == "Makkah"


def test_jwt_security_headers_and_prayer_methods():
    # En-têtes HTTP de sécurité présents sur /health
    r_h = client.get("/health")
    assert r_h.headers.get("x-content-type-options") == "nosniff"
    assert r_h.headers.get("x-frame-options") == "SAMEORIGIN"

    # Méthodes de calcul officielles (MWL vs ISNA vs Umm al-Qura)
    r_mwl = client.post("/moon", json={
        "latitude": 40.7128, "longitude": -74.0060, "date": "2027-02-07",
        "utc_offset": -5, "lang": "en", "country_code": "US", "prayer_method": "auto",
    }).json()
    assert r_mwl["prayers"]["method_code"] == "isna"

    r_uaq = client.post("/moon", json={
        "latitude": 21.4225, "longitude": 39.8262, "date": "2027-02-07",
        "utc_offset": 3, "lang": "en", "country_code": "SA", "prayer_method": "umm_al_qura",
    }).json()
    assert r_uaq["prayers"]["method_code"] == "umm_al_qura"

    # Émission JWT HS256 au login & rejet d'un jeton falsifié sur DELETE /auth/account
    r_log = client.post("/auth/login", json={
        "contact": "jwt.test@weerwi.app", "password": "StrongPassword!2027",
        "first_name": "Jwt", "country_code": "SN",
    })
    assert r_log.status_code == 200
    tok = r_log.json()["access_token"]
    assert tok.count(".") == 2

    # Un mauvais mot de passe sur un compte existant doit être rejeté (401) sans jamais écraser le compte
    r_wrong_pw = client.post("/auth/login", json={
        "contact": "jwt.test@weerwi.app", "password": "WrongPassword999",
        "first_name": "Attacker", "country_code": "SN",
    })
    assert r_wrong_pw.status_code == 401

    r_forged = client.request(
        "DELETE", "/auth/account",
        headers={"Authorization": "Bearer forged.invalid.token"},
        json={"contact": "jwt.test@weerwi.app"},
    )
    assert r_forged.status_code == 401

    r_valid = client.request(
        "DELETE", "/auth/account",
        headers={"Authorization": f"Bearer {tok}"},
        json={"contact": "jwt.test@weerwi.app"},
    )
    assert r_valid.status_code == 200
    assert r_valid.json()["deleted"] is True


def test_prayer_shift_notification_and_colorful_pdf_worldwide():
    # 1. PDF binaire coloré valide pour plusieurs pays/langues (Sénégal FR, USA EN, Japon JA)
    for params in [
        {"lat": 14.6937, "lon": -17.4441, "city": "Dakar", "country": "Sénégal", "country_code": "SN", "lang": "fr", "utc_offset": 0},
        {"lat": 40.7128, "lon": -74.0060, "city": "New York", "country": "United States", "country_code": "US", "lang": "en", "utc_offset": -5},
        {"lat": 35.6762, "lon": 139.6503, "city": "Tokyo", "country": "Japan", "country_code": "JP", "lang": "ja", "utc_offset": 9},
    ]:
        r_pdf = client.get("/prayers/pdf", params=params)
        assert r_pdf.status_code == 200
        assert r_pdf.headers.get("content-type") == "application/pdf"
        assert r_pdf.content.startswith(b"%PDF-")
        assert len(r_pdf.content) > 2500

    # 2. Détection de changement d'horaires de prière dans /moon et /notifications/feed (multi-pays)
    r_m = client.post("/moon", json={
        "latitude": 14.6937, "longitude": -17.4441, "date": "2026-12-05",
        "utc_offset": 0, "lang": "fr", "country_code": "SN",
    })
    assert r_m.status_code == 200
    assert r_m.json()["prayer_shift"]["changed"] is True

    r_nf = client.get("/notifications/feed?country_code=US&city=New+York&lat=40.7128&lon=-74.0060&utc_offset=-5&lang=en")
    assert r_nf.status_code == 200
    cats = [a["category"] for a in r_nf.json()["alerts"]]
    assert "prayer_times_change" in cats


def test_v8_detailed_health_config_ads_cache_and_telemetry():
    # Santé détaillée (moteur DB SQLite/PostgreSQL, version 8.0.0)
    rh = client.get("/health/detailed")
    assert rh.status_code == 200
    body = rh.json()
    assert body["version"] == "8.1.0"
    assert body["database"]["engine"] in ("sqlite", "postgresql")

    # Configuration dynamique des tuiles & cadence publicitaire
    rc = client.get("/config/client")
    assert rc.status_code == 200
    cfg = rc.json()
    assert "{z}" in cfg["tiles"]["plan"]
    assert "{z}" in cfg["tiles"]["satellite"]
    assert cfg["ads"]["search_interstitial_cooldown_sec"] >= 30

    # app-ads.txt (obligatoire Google AdMob)
    ra = client.get("/app-ads.txt")
    assert ra.status_code == 200
    assert "app-ads.txt" in ra.text or "google.com" in ra.text

    # Politique de confidentialité mentionne AdMob + UMP RGPD + suppression de compte
    rp = client.get("/privacy?lang=fr")
    assert "AdMob" in rp.text and "UMP" in rp.text

    # Cache persistant DB kv_cache
    db.cache_set("pytest_sample_key", {"hello": "world", "n": 42}, ttl_seconds=300)
    got = db.cache_get("pytest_sample_key")
    assert got == {"hello": "world", "n": 42}

    # Télémétrie crashs open-source (/telemetry/error)
    rt = client.post("/telemetry/error", json={
        "platform": "android",
        "app_version": "8.0.0",
        "error_type": "NetworkTimeout",
        "message": "Simulated timeout test",
        "stack_trace": "line 1\nline 2",
        "context": {"screen": "tonight"},
    })
    assert rt.status_code == 200
    assert rt.json()["recorded"] is True
    errs = db.list_client_errors(limit=5)
    assert any(e["error_type"] == "NetworkTimeout" for e in errs)


def test_observatory_3d_nasa_de421_and_13lang_notifications():
    # 1. Préréglages spéciaux Ramadan (9), Chawwal (10) et Dhul Hijja (12)
    for hm in (9, 10, 12):
        rp = client.get(f"/observatory/hijri-presets?year=2027&hijri_month={hm}&lang=fr")
        assert rp.status_code == 200
        pdata = rp.json()
        assert pdata["hijri_month"] == hm
        assert "T" in pdata["conjunction_utc"]
        assert len(pdata["evenings"]) == 3

    # 2. État 3D Soleil-Terre-Lune + 195 pays + villes réelles (Sénégal, Arabie saoudite, Maroc, Indonésie)
    for cc, city_q, crit, lg in [
        ("SN", "Dakar", "odeh", "fr"),
        ("SA", "Makkah", "yallop", "ar"),
        ("MA", "Rabat", "odeh", "fr"),
        ("ID", "Jakarta", "yallop", "id"),
    ]:
        rs = client.get(
            f"/observatory/state?date=2027-02-07&country_code={cc}&city={city_q}&criterion={crit}&lang={lg}"
        )
        assert rs.status_code == 200
        st = rs.json()
        assert len(st["countries"]) >= 190
        assert len(st["celestial_3d"]["orbit_ring_er"]) >= 50
        assert len(st["celestial_3d"]["sun_geo_dir"]) == 3
        assert st["disclaimer"]
        loc = st["selected_location"]
        assert loc["country_code"] == cc
        assert loc["sunset"] and ":" in loc["sunset"]
        assert loc["odeh_code"] in ("A", "B", "C", "D")
        assert loc["yallop_code"] in ("A", "B", "C", "D", "E", "F")

    # 3. Notification interactive Observatoire 3D présente dans /notifications/feed (action_tab = 4)
    r_nf = client.get("/notifications/feed?country_code=SA&city=Makkah&lat=21.4225&lon=39.8262&utc_offset=3&lang=ar")
    assert r_nf.status_code == 200
    obs_alerts = [a for a in r_nf.json()["alerts"] if a["category"] == "observatory_3d_invite"]
    assert len(obs_alerts) == 1
    assert obs_alerts[0]["action_tab"] == 4
    assert "3D" in obs_alerts[0]["title"] or "ثلاثي" in obs_alerts[0]["title"]


def test_observatory_country_region_zoom_and_live_24h_sky_track():
    # 1. Piste topocentrique 24h du ciel local (sky_day_track) + présence/absence Lune à l'heure exacte
    rs = client.get("/observatory/state?utc_iso=2027-02-07T19:15:00Z&date=2027-02-07&country_code=SN&city=Dakar&lang=fr")
    assert rs.status_code == 200
    loc = rs.json()["selected_location"]
    assert len(loc["sky_day_track"]) >= 80
    assert loc["live_sky_at_utc"]["local_time_hm"] == "19:15"
    assert isinstance(loc["live_sky_at_utc"]["moon_present"], bool)
    assert loc["live_sky_at_utc"]["status_text"]

    # 2. Zoom Pays -> Régions (Sénégal 14 régions + autres pays sur différents continents)
    rc_sn = client.get("/observatory/country-zoom?country_code=SN&date=2027-02-07&criterion=odeh&lang=fr")
    assert rc_sn.status_code == 200
    cz_sn = rc_sn.json()
    assert cz_sn["country_code"] == "SN"
    assert cz_sn["region_count"] == 14
    assert all(r["zone"] in ("A", "B", "C", "D") for r in cz_sn["regions"])

    # 3. Zoom Région -> Quartiers, Communes & Villages (Dakar / Thiès)
    rr_dk = client.get("/observatory/region-zoom?country_code=SN&region=Dakar&date=2027-02-07&criterion=odeh&lang=fr")
    assert rr_dk.status_code == 200
    rz_dk = rr_dk.json()
    assert rz_dk["locality_count"] >= 20
    names = {x["name"] for x in rz_dk["localities"]}
    assert "Pointe des Almadies" in names or "Médina" in names
    assert all(x["zone"] in ("A", "B", "C", "D") for x in rz_dk["localities"])


def test_lunar_months_spiritual_guide_and_notifications():
    import lunar_months_guide
    # Vérifie que les 12 mois lunaires sont tous renseignés avec un hadith authentique et leur rang
    assert len(lunar_months_guide.MONTHS_RELIGIOUS_CATALOG) == 12
    for m_num in range(1, 13):
        entry = lunar_months_guide.MONTHS_RELIGIOUS_CATALOG[m_num]
        assert entry["hadith_fr"] and entry["hadith_en"] and entry["hadith_source"]
        assert entry["rank_fr"] and entry["fasting_rule_fr"]

    # Endpoint /lunar-month/guide + intégration dans POST /moon
    rg = client.get("/lunar-month/guide?date=2026-12-15&country_code=SN&lang=fr")
    assert rg.status_code == 200
    g = rg.json()
    assert 1 <= g["hijri_month"] <= 12
    assert len(g["white_days"]) == 3
    assert g["notification"]["short_title"] and g["notification"]["short_body"]
    assert len(g["scheduled_notifications"]) >= 2

    rm = client.post("/moon", json={
        "latitude": 14.6937, "longitude": -17.4441, "date": "2026-12-15",
        "utc_offset": 0, "lang": "fr", "country_code": "SN",
    })
    assert rm.status_code == 200
    assert rm.json()["lunar_month_guide"]["hijri_month"] == g["hijri_month"]


def test_hilal_telescope_camera_anti_fraud_detection_and_country_broadcast():
    import base64
    import io
    import numpy as np
    from PIL import Image, ImageDraw

    # 1. Fenêtre Ramadan : hors fenêtre (15 déc 2026) refusé si non-Pro, accepté pendant la fenêtre (7 fév 2027)
    st_out = client.get("/hilal-camera/status?country_code=SN&date=2026-12-15").json()
    assert st_out["window"]["in_window"] is False
    st_in = client.get("/hilal-camera/status?country_code=SN&date=2027-02-07").json()
    assert st_in["window"]["in_window"] is True

    # 2. Image synthétique de ciel crépusculaire réel avec fin croissant lunaire (doit être validée & diffusée au pays)
    rng = np.random.default_rng(42)
    arr = np.zeros((240, 320, 3), dtype=np.uint8)
    for y in range(240):
        arr[y, :, 0] = int(12 + (y / 240.0) * 55)
        arr[y, :, 1] = int(18 + (y / 240.0) * 32)
        arr[y, :, 2] = int(42 + (y / 240.0) * 45)
    noise = rng.integers(0, 6, size=(240, 320, 3), dtype=np.uint8)
    im = Image.fromarray(np.clip(arr.astype(np.int16) + noise, 0, 255).astype(np.uint8))
    draw = ImageDraw.Draw(im)
    draw.ellipse([142, 82, 174, 114], fill=(255, 246, 200))
    draw.ellipse([148, 78, 180, 110], fill=(24, 30, 56))
    buf = io.BytesIO()
    im.save(buf, format="JPEG", quality=90)
    b64_sky = base64.b64encode(buf.getvalue()).decode("ascii")

    # Hors fenêtre sans Pro -> bloqué
    r_locked = client.post("/hilal-camera/capture", json={
        "image_base64": b64_sky, "country_code": "SN", "city": "Dakar",
        "lat": 14.6937, "lon": -17.4441, "date": "2026-12-15", "is_pro": False,
    })
    assert r_locked.status_code == 200
    assert r_locked.json()["status"] == "outside_ramadan_window"

    # Pendant la fenêtre Ramadan (2027-02-07) -> validée, filigranée et diffusée au pays SN !
    r_ok = client.post("/hilal-camera/capture", json={
        "image_base64": b64_sky, "reporter": "Amadou", "country_code": "SN", "city": "Dakar",
        "lat": 14.6937, "lon": -17.4441, "date": "2027-02-07", "zoom_level": 20.0, "pitch_deg": 24.0,
    })
    assert r_ok.status_code == 200
    ok_d = r_ok.json()
    assert ok_d["accepted"] is True
    assert ok_d["crescent_detected"] is True
    assert ok_d["anti_fraud_passed"] is True
    assert ok_d["photo_url"].startswith("/hilal-photos/")

    # Vérifie que la photo est servie et visible dans le flux national du Sénégal
    r_img = client.get(ok_d["photo_url"])
    assert r_img.status_code == 200
    assert r_img.headers.get("content-type") == "image/jpeg"
    feed = client.get("/hilal-camera/country-feed?country_code=SN").json()
    assert feed["count"] >= 1
    assert any(p["photo_id"] == ok_d["photo_id"] for p in feed["photos"])

    # 3. Test anti-triche : téléphone pointé vers le bas ou écran avec bordures rectangulaires -> rejeté !
    r_fraud = client.post("/hilal-camera/capture", json={
        "image_base64": b64_sky, "country_code": "SN", "city": "Dakar",
        "lat": 14.6937, "lon": -17.4441, "date": "2027-02-07", "pitch_deg": -25.0,
    })
    assert r_fraud.status_code == 200
    assert r_fraud.json()["accepted"] is False
    assert r_fraud.json()["status"] == "rejected_screen_fraud"


def test_smart_alerts_friday_hilal_ramadan_and_eclipses():
    # 1. Endpoint /smart-alerts complet (Joumou'a, Hilal, Ramadan Suhoor/Iftar, Éclipse NASA DE421)
    r = client.get("/smart-alerts?lat=14.6937&lon=-17.4441&date=2026-12-15&utc_offset=0&country_code=SN&city=Dakar&lang=fr")
    assert r.status_code == 200
    sa = r.json()
    assert sa["friday"]["hadith_source"]
    assert len(sa["friday"]["checklist"]) >= 4
    assert sa["hilal_window"]["sunset"]
    assert sa["ramadan_suhoor_iftar"]["iftar_dua_ar"]
    assert sa["eclipse"]["available"] is True
    assert sa["eclipse"]["date"]
    assert len(sa["scheduled_notifications"]) >= 1

    # 2. Pendant Ramadan (ex: 15 février 2027) -> Suhoor & Iftar activés et programmés automatiquement
    r_ram = client.get("/smart-alerts?lat=14.6937&lon=-17.4441&date=2027-02-15&utc_offset=0&country_code=SN&city=Dakar&lang=fr")
    assert r_ram.status_code == 200
    sram = r_ram.json()
    assert sram["ramadan_suhoor_iftar"]["is_ramadan_now"] is True
    assert sram["priority_kind"] == "ramadan_suhoor_iftar"
    payloads = {n["payload"] for n in sram["scheduled_notifications"]}
    assert "ramadan_suhoor_iftar" in payloads
