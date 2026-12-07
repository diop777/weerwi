"""
WeerWi — Module mondial Qibla & Repères du Quartier (195 pays, 13 langues).

Architecture résiliente pour la production :
- Cache 2 niveaux : mémoire RAM (30 min) + base persistante `kv_cache` (6 heures) pour éviter
  tout dépassement de quota (rate-limit) sur Photon / OpenStreetMap.
- Fallback multi-fournisseurs automatique : Photon (primaire rapide) -> Nominatim reverse (secours)
  si Photon est temporairement saturé ou indisponible.
"""
import asyncio
import math
import time

import httpx
from fastapi import APIRouter, Query

import db

router = APIRouter()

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


@router.get("/qibla/landmarks")
async def qibla_landmarks(
    lat: float = Query(..., ge=-90, le=90),
    lon: float = Query(..., ge=-180, le=180),
    lang: str = Query("fr"),
):
    """
    Récupère les vrais lieux proches du quartier autour de la position GPS (195 pays, 13 langues)
    avec cache persistant 2 niveaux (RAM + DB 6h) et fallback multi-fournisseurs (Photon -> Nominatim).
    """
    lcode = (lang or "fr").lower()[:2]
    ckey = (round(lat, 4), round(lon, 4), lcode)
    db_cache_key = f"qibla_poi:{ckey[0]}:{ckey[1]}:{lcode}"
    now_ts = time.time()

    cached = _QIBLA_LANDMARKS_CACHE.get(ckey)
    if cached and (now_ts - cached[0]) < 1800:
        return cached[1]

    persisted = db.cache_get(db_cache_key)
    if isinstance(persisted, dict) and persisted.get("qibla_deg") is not None:
        _QIBLA_LANDMARKS_CACHE[ckey] = (now_ts, persisted)
        return persisted

    qibla_deg, qibla_m = _geo_bearing_and_dist_m(lat, lon, 21.422487, 39.826206)
    bbox = f"{lon - 0.011:.5f},{lat - 0.011:.5f},{lon + 0.011:.5f},{lat + 0.011:.5f}"
    headers = {"User-Agent": "WeerWi/8.0 (https://weerwi.app)"}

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

    async def _nominatim_reverse_fallback(client: httpx.AsyncClient) -> str:
        try:
            r = await client.get(
                "https://nominatim.openstreetmap.org/reverse",
                params={"lat": f"{lat:.6f}", "lon": f"{lon:.6f}", "format": "jsonv2", "accept-language": lcode},
                headers=headers,
                timeout=4.0,
            )
            if r.status_code == 200:
                addr = r.json().get("address") or {}
                road = addr.get("road") or addr.get("pedestrian") or ""
                sub = addr.get("suburb") or addr.get("neighbourhood") or addr.get("city") or addr.get("town") or ""
                if road and sub:
                    return f"{road}, {sub}"
                return road or sub
        except Exception:
            pass
        return ""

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
        if not street_name:
            street_name = await _nominatim_reverse_fallback(client)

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

    landmarks.sort(key=lambda x: (0 if x["on_qibla_line"] else 1, x["distance_m"]))
    landmarks = landmarks[:24]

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
    if len(_QIBLA_LANDMARKS_CACHE) > 500:
        _QIBLA_LANDMARKS_CACHE.clear()
    _QIBLA_LANDMARKS_CACHE[ckey] = (now_ts, res)
    if landmarks or street_name:
        db.cache_set(db_cache_key, res, ttl_seconds=21600)
    return res
