"""
WeerWi — Internationalisation des notifications automatiques (Météo & Hilal) par pays.

Chaque pays parmi les 195 pays du monde reçoit automatiquement ses notifications
météorologiques et astronomiques dans sa langue officielle/principale :
  fr (Français), en (English), ar (العربية), es (Español), pt (Português),
  de (Deutsch), it (Italiano), tr (Türkçe), id (Bahasa Indonesia / Melayu),
  ru (Русский), zh (中文), ja (日本語), ko (한국어).
"""

LANG_DISPLAY_NAMES = {
    "fr": "Français",
    "en": "English",
    "ar": "العربية",
    "es": "Español",
    "pt": "Português",
    "de": "Deutsch",
    "it": "Italiano",
    "tr": "Türkçe",
    "id": "Bahasa Indonesia",
    "ru": "Русский",
    "zh": "中文",
    "ja": "日本語",
    "ko": "한국어",
}

RTL_LANGS = {"ar"}

# Attribution de la langue officielle / principale de notification pour les 195 pays
COUNTRY_NATIVE_LANG: dict[str, str] = {
    # Français (Afrique francophone, Europe francophone, Caraïbes, Pacifique)
    **{c: "fr" for c in (
        "SN", "ML", "GN", "CI", "BF", "NE", "TG", "BJ",
        "TD", "CM", "CF", "GA", "CG", "CD", "MG", "KM", "DJ", "BI", "RW", "SC",
        "FR", "BE", "LU", "CH", "MC", "HT", "VU",
    )},
    # Arabe (Monde arabe & Maghreb / Moyen-Orient / Corne)
    **{c: "ar" for c in (
        "SA", "AE", "QA", "KW", "BH", "OM", "YE", "JO", "IQ", "SY", "LB", "PS",
        "EG", "SD", "LY", "TN", "DZ", "MA", "MR", "SO",
    )},
    # Espagnol (Espagne & Amérique latine + Guinée équatoriale)
    **{c: "es" for c in (
        "ES", "MX", "GT", "HN", "SV", "NI", "CR", "PA", "CU", "DO",
        "CO", "VE", "EC", "PE", "BO", "PY", "UY", "AR", "CL", "GQ", "AD",
    )},
    # Portugais (Brésil, Portugal, Afrique lusophone, Timor)
    **{c: "pt" for c in (
        "BR", "PT", "AO", "MZ", "CV", "GW", "ST", "TL",
    )},
    # Allemand
    **{c: "de" for c in ("DE", "AT", "LI")},
    # Italien
    **{c: "it" for c in ("IT", "SM")},
    # Turc
    **{c: "tr" for c in ("TR", "AZ")},
    # Indonésien / Malais
    **{c: "id" for c in ("ID", "MY", "BN")},
    # Russe (espace russophone)
    **{c: "ru" for c in ("RU", "BY", "KZ", "KG", "TJ", "TM", "UZ")},
    # Chinois
    **{c: "zh" for c in ("CN", "TW")},
    # Japonais
    "JP": "ja",
    # Coréen
    **{c: "ko" for c in ("KR", "KP")},
}


def country_notification_lang(country_code: str, explicit_lang: str | None = None) -> str:
    """
    Résout la langue des notifications pour un pays :
      - Si l'utilisateur a explicitement forcé une langue supportée, on la respecte.
      - Sinon, on retourne automatiquement la langue officielle du pays (13 langues mondiales,
        avec repli international en anglais 'en' pour les pays anglophones / autres).
    """
    if explicit_lang:
        el = explicit_lang.strip().lower()[:2]
        if el in LANG_DISPLAY_NAMES:
            return el
    cc = (country_code or "SN").strip().upper()
    return COUNTRY_NATIVE_LANG.get(cc, "en")


# Conditions météo WMO (9 états) dans les 13 langues
_WMO_LABELS: dict[str, dict[str, str]] = {
    "clear": {
        "fr": "Ciel dégagé", "en": "Clear sky", "ar": "سماء صافية",
        "es": "Cielo despejado", "pt": "Céu limpo", "de": "Klarer Himmel",
        "it": "Cielo sereno", "tr": "Açık gökyüzü", "id": "Cerah",
        "ru": "Ясное небо", "zh": "晴朗", "ja": "快晴", "ko": "맑음",
    },
    "partly_cloudy": {
        "fr": "Partiellement nuageux", "en": "Partly cloudy", "ar": "غائم جزئياً",
        "es": "Parcialmente nublado", "pt": "Parcialmente nublado", "de": "Teilweise bewölkt",
        "it": "Parzialmente nuvoloso", "tr": "Parçalı bulutlu", "id": "Cerah berawan",
        "ru": "Переменная облачность", "zh": "多云", "ja": "晴れ時々曇り", "ko": "구름 조금",
    },
    "overcast": {
        "fr": "Ciel couvert", "en": "Overcast", "ar": "غائم كلياً",
        "es": "Cielo cubierto", "pt": "Céu encoberto", "de": "Bedeckt",
        "it": "Cielo coperto", "tr": "Kapalı", "id": "Mendung",
        "ru": "Пасмурно", "zh": "阴天", "ja": "曇り", "ko": "흐림",
    },
    "fog": {
        "fr": "Brouillard / brume", "en": "Fog / mist", "ar": "ضباب",
        "es": "Niebla / bruma", "pt": "Nevoeiro", "de": "Nebel",
        "it": "Nebbia", "tr": "Sisli", "id": "Berkabut",
        "ru": "Туман", "zh": "大雾", "ja": "霧", "ko": "안개",
    },
    "drizzle": {
        "fr": "Bruine", "en": "Drizzle", "ar": "رذاذ",
        "es": "Llovizna", "pt": "Chuvisco", "de": "Nieselregen",
        "it": "Pioviggine", "tr": "Çiseleyen yağmur", "id": "Gerimis",
        "ru": "Морось", "zh": "毛毛雨", "ja": "霧雨", "ko": "이슬비",
    },
    "rain": {
        "fr": "Pluies / averses", "en": "Rain showers", "ar": "أمطار",
        "es": "Lluvias", "pt": "Chuvas", "de": "Regenschauer",
        "it": "Pioggia", "tr": "Yağmurlu", "id": "Hujan",
        "ru": "Дождь", "zh": "降雨", "ja": "雨", "ko": "비",
    },
    "heavy_rain": {
        "fr": "Fortes pluies", "en": "Heavy rain", "ar": "أمطار غزيرة",
        "es": "Lluvias intensas", "pt": "Chuvas fortes", "de": "Starkregen",
        "it": "Pioggia intensa", "tr": "Şiddetli yağmur", "id": "Hujan lebat",
        "ru": "Сильный дождь", "zh": "暴雨", "ja": "大雨", "ko": "폭우",
    },
    "snow": {
        "fr": "Chutes de neige", "en": "Snowfall", "ar": "تساقط ثلوج",
        "es": "Nevadas", "pt": "Neve", "de": "Schneefall",
        "it": "Nevicate", "tr": "Kar yağışı", "id": "Salju",
        "ru": "Снегопад", "zh": "降雪", "ja": "雪", "ko": "눈",
    },
    "storm": {
        "fr": "Orage violent", "en": "Thunderstorm", "ar": "عاصفة رعدية",
        "es": "Tormenta eléctrica", "pt": "Tempestade", "de": "Gewitter",
        "it": "Temporale", "tr": "Gök gürültülü fırtına", "id": "Badai petir",
        "ru": "Гроза", "zh": "雷暴", "ja": "雷雨", "ko": "뇌우",
    },
    "variable": {
        "fr": "Ciel variable", "en": "Variable sky", "ar": "طقس متقلب",
        "es": "Cielo variable", "pt": "Céu variável", "de": "Wechselhaft",
        "it": "Cielo variabile", "tr": "Değişken hava", "id": "Cuaca berubah-ubah",
        "ru": "Переменная погода", "zh": "多变", "ja": "変わりやすい天気", "ko": "변덕스러운 날씨",
    },
}


def wmo_condition_i18n(code: int | None, lang: str = "fr") -> tuple[str, str]:
    c = int(code) if code is not None else 0
    if c == 0:
        icon, key = "☀️", "clear"
    elif c in (1, 2):
        icon, key = "⛅", "partly_cloudy"
    elif c == 3:
        icon, key = "☁️", "overcast"
    elif c in (45, 48):
        icon, key = "🌫️", "fog"
    elif c in (51, 53, 55, 56, 57):
        icon, key = "🌦️", "drizzle"
    elif c in (61, 63, 80, 81):
        icon, key = "🌧️", "rain"
    elif c in (65, 66, 67, 82):
        icon, key = "🌧️", "heavy_rain"
    elif c in (71, 73, 75, 77, 85, 86):
        icon, key = "❄️", "snow"
    elif c in (95, 96, 99):
        icon, key = "⛈️", "storm"
    else:
        icon, key = "🌤️", "variable"
    table = _WMO_LABELS[key]
    return icon, table.get(lang, table["en"])


# Modèles de phrases pour les notifications météo & astronomiques (13 langues)
_T: dict[str, dict[str, str]] = {
    "fr": {
        "wx_title": "{icon} Météo {flag} {country} • {city} : {temp} ({cond})",
        "wx_body": "Aujourd'hui à {city} : {minmax}, pluie {pprob} %, vent {wind}, humidité {hum}, nuages {clouds}{extra}.",
        "other_regs": " · Autres régions : ",
        "wx_fallback_title": "🌤️ Bulletin Météo • {flag} {country} ({city})",
        "wx_fallback_body": "La veille météorologique automatique est active pour {city} ({country}).",
        "haz_storm_tag": "⛈️ Alerte Orage",
        "haz_storm_det": "{city} : orages prévus ({pprob} % pluie, rafales {gusts} km/h).",
        "haz_rain_tag": "🌧️ Alerte Fortes Pluies",
        "haz_rain_det": "{city} : pluies attendues ({psum} mm, {pprob} % prob.).",
        "haz_heat_tag": "🌡️ Alerte Forte Chaleur",
        "haz_heat_det": "{city} : chaleur jusqu'à {tmax} °C aujourd'hui — hydratez-vous.",
        "haz_freeze_tag": "❄️ Alerte Gel / Neige",
        "haz_freeze_det": "{city} : températures hivernales jusqu'à {tmin} °C.",
        "haz_wind_tag": "💨 Alerte Vents Violents",
        "haz_wind_det": "{city} : fortes rafales jusqu'à {gusts} km/h.",
        "haz_uv_tag": "☀️ Indice UV Très Élevé",
        "haz_uv_det": "{city} : indice UV à {uv} — évitez le soleil aux heures chaudes.",
        "sunset_title": "🌅 Rappel d'observation • {city} (Coucher Soleil {sunset})",
        "sunset_body": "Coucher du Soleil à {city} à {sunset}. Regardez vers {card} (azimut {az}°). {badge}.",
        "conj_title": "🌑 Prochaine Conjonction Astronomique (Nouvelle Lune)",
        "conj_body": "La conjonction exacte aura lieu le {dt}. L'observation du croissant débutera au coucher du Soleil suivant.",
        "sent_title": "🏆 Point Sentinelle ({country}) • {hijri}",
        "sent_body": "Lieu le plus favorable : {loc} ({reg}) — Odeh V={v}.",
        "white_title": "🌕 Rappel Jours Blancs (Ayyam al-Bid) & Pleine Lune",
        "white_body": "Les 3 Jours Blancs (13e, 14e, 15e jours lunaires) auront lieu du {start} au {end}.",
        "top5_prefix": "🌍 Alerte Hilal Mondiale (Top 5)",
    },
    "en": {
        "wx_title": "{icon} Weather {flag} {country} • {city}: {temp} ({cond})",
        "wx_body": "Today in {city}: {minmax}, rain prob. {pprob}%, wind {wind}, humidity {hum}, clouds {clouds}{extra}.",
        "other_regs": " · Other regions: ",
        "wx_fallback_title": "🌤️ Weather Update • {flag} {country} ({city})",
        "wx_fallback_body": "Automatic country weather monitoring is active for {city} ({country}).",
        "haz_storm_tag": "⛈️ Thunderstorm Alert",
        "haz_storm_det": "{city}: thunderstorms forecast ({pprob}% rain, gusts {gusts} km/h).",
        "haz_rain_tag": "🌧️ Heavy Rain Alert",
        "haz_rain_det": "{city}: rain expected ({psum} mm, {pprob}% prob.).",
        "haz_heat_tag": "🌡️ Heatwave Alert",
        "haz_heat_det": "{city}: peak temperature up to {tmax}°C today — stay hydrated.",
        "haz_freeze_tag": "❄️ Freeze / Snow Alert",
        "haz_freeze_det": "{city}: freezing temperatures down to {tmin}°C.",
        "haz_wind_tag": "💨 Strong Wind Alert",
        "haz_wind_det": "{city}: strong gusts up to {gusts} km/h.",
        "haz_uv_tag": "☀️ Extreme UV Alert",
        "haz_uv_det": "{city}: UV index reaching {uv} — avoid midday sun exposure.",
        "sunset_title": "🌅 Observation Reminder • {city} (Sunset {sunset})",
        "sunset_body": "Sunset in {city} at {sunset}. Look toward {card} (azimuth {az}°). {badge}.",
        "conj_title": "🌑 Upcoming Astronomical Conjunction (New Moon)",
        "conj_body": "Exact New Moon conjunction occurs on {dt}. Crescent sighting opens after the following sunset.",
        "sent_title": "🏆 National Sentinel ({country}) • {hijri}",
        "sent_body": "Most favorable point: {loc} ({reg}) — Odeh V={v}.",
        "white_title": "🌕 White Days (Ayyam al-Bid) & Full Moon Reminder",
        "white_body": "The 3 White Days (13th, 14th, 15th of the lunar month) run from {start} to {end}.",
        "top5_prefix": "🌍 Global Hilal Alert (Top 5)",
    },
    "ar": {
        "wx_title": "{icon} طقس {flag} {country} • {city}: {temp} ({cond})",
        "wx_body": "اليوم في {city}: {minmax}، احتمال المطر {pprob}%، الرياح {wind}، الرطوبة {hum}، الغيوم {clouds}{extra}.",
        "other_regs": " · مناطق أخرى: ",
        "wx_fallback_title": "🌤️ نشرة الطقس • {flag} {country} ({city})",
        "wx_fallback_body": "التنبيهات الجوية التلقائية مفعّلة لمدينة {city} ({country}).",
        "haz_storm_tag": "⛈️ تنبيه عاصفة رعدية",
        "haz_storm_det": "{city}: عواصف رعدية متوقعة (احتمال المطر {pprob}%، هبّات رياح {gusts} كم/س).",
        "haz_rain_tag": "🌧️ تنبيه أمطار غزيرة",
        "haz_rain_det": "{city}: أمطار متوقعة ({psum} مم، احتمال {pprob}%).",
        "haz_heat_tag": "🌡️ تنبيه موجة حر شديدة",
        "haz_heat_det": "{city}: درجات حرارة تصل إلى {tmax}°م اليوم — يُنصح بالإكثار من شرب الماء.",
        "haz_freeze_tag": "❄️ تنبيه صقيع / ثلوج",
        "haz_freeze_det": "{city}: انخفاض الحرارة حتى {tmin}°م.",
        "haz_wind_tag": "💨 تنبيه رياح قوية",
        "haz_wind_det": "{city}: هبّات رياح قوية تصل إلى {gusts} كم/س.",
        "haz_uv_tag": "☀️ تنبيه أشعة فوق بنفسجية عالية",
        "haz_uv_det": "{city}: مؤشر الأشعة فوق البنفسجية {uv} — تجنّب التعرض المباشر للشمس ظهراً.",
        "sunset_title": "🌅 تذكير برصد الهلال • {city} (الغروب {sunset})",
        "sunset_body": "غروب الشمس في {city} الساعة {sunset}. انظر نحو الأفق الغربي (السمت {az}°).",
        "conj_title": "🌑 الاقتران الفلكي القادم (ولادة الهلال)",
        "conj_body": "يحدث الاقتران الفلكي الدقيق في {dt}. يبدأ تحري الهلال بعد غروب الشمس التالي.",
        "sent_title": "🏆 أفضل موقع رصد في {country} • {hijri}",
        "sent_body": "أفضل نقطة جغرافية للرصد: {loc} ({reg}) — معيار عودة V={v}.",
        "white_title": "🌕 تذكير بالأيام البيض واكتمال البدر",
        "white_body": "الأيام البيض (13 و14 و15 من الشهر الهجري) من {start} إلى {end}.",
        "top5_prefix": "🌍 تنبيه الهلال العالمي (أفضل 5 دول)",
    },
    "es": {
        "wx_title": "{icon} Clima {flag} {country} • {city}: {temp} ({cond})",
        "wx_body": "Hoy en {city}: {minmax}, lluvia {pprob}%, viento {wind}, humedad {hum}, nubes {clouds}{extra}.",
        "other_regs": " · Otras regiones: ",
        "wx_fallback_title": "🌤️ Boletín Meteorológico • {flag} {country} ({city})",
        "wx_fallback_body": "Las alertas meteorológicas automáticas están activas para {city} ({country}).",
        "haz_storm_tag": "⛈️ Alerta de Tormenta",
        "haz_storm_det": "{city}: tormentas previstas ({pprob}% lluvia, ráfagas {gusts} km/h).",
        "haz_rain_tag": "🌧️ Alerta de Lluvias Intensas",
        "haz_rain_det": "{city}: lluvias esperadas ({psum} mm, {pprob}% prob.).",
        "haz_heat_tag": "🌡️ Alerta de Ola de Calor",
        "haz_heat_det": "{city}: máximas de hasta {tmax}°C hoy — manténgase hidratado.",
        "haz_freeze_tag": "❄️ Alerta de Heladas / Nieve",
        "haz_freeze_det": "{city}: temperaturas bajo cero hasta {tmin}°C.",
        "haz_wind_tag": "💨 Alerta de Vientos Fuertes",
        "haz_wind_det": "{city}: ráfagas fuertes de hasta {gusts} km/h.",
        "haz_uv_tag": "☀️ Alerta de Índice UV Extremo",
        "haz_uv_det": "{city}: índice UV de {uv} — evite la exposición solar al mediodía.",
        "sunset_title": "🌅 Recordatorio de observación • {city} (Atardecer {sunset})",
        "sunset_body": "Puesta de sol en {city} a las {sunset}. Mire hacia el horizonte oeste (azimut {az}°).",
        "conj_title": "🌑 Próxima Conjunción Astronómica (Luna Nueva)",
        "conj_body": "La conjunción exacta será el {dt}. La observación del creciente comienza al siguiente atardecer.",
        "sent_title": "🏆 Punto Centinela ({country}) • {hijri}",
        "sent_body": "Lugar más favorable: {loc} ({reg}) — Odeh V={v}.",
        "white_title": "🌕 Días Blancos (Ayyam al-Bid) y Luna Llena",
        "white_body": "Los 3 Días Blancos (días 13, 14 y 15 lunares) serán del {start} al {end}.",
        "top5_prefix": "🌍 Alerta Hilal Mundial (Top 5)",
    },
    "pt": {
        "wx_title": "{icon} Clima {flag} {country} • {city}: {temp} ({cond})",
        "wx_body": "Hoje em {city}: {minmax}, chuva {pprob}%, vento {wind}, umidade {hum}, nuvens {clouds}{extra}.",
        "other_regs": " · Outras regiões: ",
        "wx_fallback_title": "🌤️ Boletim Meteorológico • {flag} {country} ({city})",
        "wx_fallback_body": "Os alertas meteorológicos automáticos estão ativos para {city} ({country}).",
        "haz_storm_tag": "⛈️ Alerta de Tempestade",
        "haz_storm_det": "{city}: tempestades previstas ({pprob}% chuva, rajadas {gusts} km/h).",
        "haz_rain_tag": "🌧️ Alerta de Chuva Forte",
        "haz_rain_det": "{city}: chuva esperada ({psum} mm, {pprob}% prob.).",
        "haz_heat_tag": "🌡️ Alerta de Calor Intenso",
        "haz_heat_det": "{city}: máxima de até {tmax}°C hoje — mantenha-se hidratado.",
        "haz_freeze_tag": "❄️ Alerta de Geada / Neve",
        "haz_freeze_det": "{city}: temperaturas mínimas até {tmin}°C.",
        "haz_wind_tag": "💨 Alerta de Ventos Fortes",
        "haz_wind_det": "{city}: rajadas fortes de até {gusts} km/h.",
        "haz_uv_tag": "☀️ Alerta de Índice UV Extremo",
        "haz_uv_det": "{city}: índice UV em {uv} — evite exposição solar ao meio-dia.",
        "sunset_title": "🌅 Lembrete de observação • {city} (Pôr do sol {sunset})",
        "sunset_body": "Pôr do sol em {city} às {sunset}. Olhe para o horizonte oeste (azimute {az}°).",
        "conj_title": "🌑 Próxima Conjunção Astronômica (Lua Nova)",
        "conj_body": "A conjunção exata ocorre em {dt}. A observação do crescente abre no pôr do sol seguinte.",
        "sent_title": "🏆 Ponto Sentinela ({country}) • {hijri}",
        "sent_body": "Local mais favorável: {loc} ({reg}) — Odeh V={v}.",
        "white_title": "🌕 Dias Brancos (Ayyam al-Bid) e Lua Cheia",
        "white_body": "Os 3 Dias Brancos (13º, 14º e 15º dias lunares) vão de {start} a {end}.",
        "top5_prefix": "🌍 Alerta Hilal Mundial (Top 5)",
    },
    "de": {
        "wx_title": "{icon} Wetter {flag} {country} • {city}: {temp} ({cond})",
        "wx_body": "Heute in {city}: {minmax}, Regen {pprob}%, Wind {wind}, Luftfeuchte {hum}, Wolken {clouds}{extra}.",
        "other_regs": " · Weitere Regionen: ",
        "wx_fallback_title": "🌤️ Wetterbericht • {flag} {country} ({city})",
        "wx_fallback_body": "Automatische Wetterwarnungen sind für {city} ({country}) aktiv.",
        "haz_storm_tag": "⛈️ Gewitterwarnung",
        "haz_storm_det": "{city}: Gewitter erwartet ({pprob}% Regen, Böen {gusts} km/h).",
        "haz_rain_tag": "🌧️ Starkregenwarnung",
        "haz_rain_det": "{city}: Regen erwartet ({psum} mm, {pprob}% Wahrsch.).",
        "haz_heat_tag": "🌡️ Hitzewarnung",
        "haz_heat_det": "{city}: Höchstwerte bis {tmax}°C heute — ausreichend trinken.",
        "haz_freeze_tag": "❄️ Frost- / Schneewarnung",
        "haz_freeze_det": "{city}: Temperaturen bis {tmin}°C.",
        "haz_wind_tag": "💨 Sturmwarnung",
        "haz_wind_det": "{city}: starke Windböen bis {gusts} km/h.",
        "haz_uv_tag": "☀️ Hoher UV-Index",
        "haz_uv_det": "{city}: UV-Index erreicht {uv} — Mittagssonne meiden.",
        "sunset_title": "🌅 Beobachtungserinnerung • {city} (Sonnenuntergang {sunset})",
        "sunset_body": "Sonnenuntergang in {city} um {sunset}. Blick nach Westen (Azimut {az}°).",
        "conj_title": "🌑 Nächste astronomische Konjunktion (Neumond)",
        "conj_body": "Die exakte Neumond-Konjunktion erfolgt am {dt}.",
        "sent_title": "🏆 Bester Beobachtungspunkt ({country}) • {hijri}",
        "sent_body": "Günstigster Ort: {loc} ({reg}) — Odeh V={v}.",
        "white_title": "🌕 Weiße Tage (Ayyam al-Bid) & Vollmond",
        "white_body": "Die 3 Weißen Tage dauern vom {start} bis {end}.",
        "top5_prefix": "🌍 Globale Hilal-Warnung (Top 5)",
    },
    "it": {
        "wx_title": "{icon} Meteo {flag} {country} • {city}: {temp} ({cond})",
        "wx_body": "Oggi a {city}: {minmax}, pioggia {pprob}%, vento {wind}, umidità {hum}, nuvole {clouds}{extra}.",
        "other_regs": " · Altre regioni: ",
        "wx_fallback_title": "🌤️ Bollettino Meteo • {flag} {country} ({city})",
        "wx_fallback_body": "Gli avvisi meteo automatici sono attivi per {city} ({country}).",
        "haz_storm_tag": "⛈️ Allerta Temporali",
        "haz_storm_det": "{city}: temporali previsti ({pprob}% pioggia, raffiche {gusts} km/h).",
        "haz_rain_tag": "🌧️ Allerta Pioggia Intensa",
        "haz_rain_det": "{city}: pioggia attesa ({psum} mm, {pprob}% prob.).",
        "haz_heat_tag": "🌡️ Allerta Caldo Intenso",
        "haz_heat_det": "{city}: massime fino a {tmax}°C oggi — restare idratati.",
        "haz_freeze_tag": "❄️ Allerta Gelo / Neve",
        "haz_freeze_det": "{city}: temperature fino a {tmin}°C.",
        "haz_wind_tag": "💨 Allerta Vento Forte",
        "haz_wind_det": "{city}: forti raffiche fino a {gusts} km/h.",
        "haz_uv_tag": "☀️ Allerta Indice UV Alto",
        "haz_uv_det": "{city}: indice UV a {uv} — evitare il sole nelle ore centrali.",
        "sunset_title": "🌅 Promemoria osservazione • {city} (Tramonto {sunset})",
        "sunset_body": "Tramonto a {city} alle {sunset}. Guardare verso ovest (azimut {az}°).",
        "conj_title": "🌑 Prossima Congiunzione Astronomica (Luna Nuova)",
        "conj_body": "La congiunzione esatta avviene il {dt}.",
        "sent_title": "🏆 Punto Sentinella ({country}) • {hijri}",
        "sent_body": "Località più favorevole: {loc} ({reg}) — Odeh V={v}.",
        "white_title": "🌕 Giorni Bianchi (Ayyam al-Bid) e Luna Piena",
        "white_body": "I 3 Giorni Bianchi vanno dal {start} al {end}.",
        "top5_prefix": "🌍 Allerta Hilal Globale (Top 5)",
    },
    "tr": {
        "wx_title": "{icon} Hava Durumu {flag} {country} • {city}: {temp} ({cond})",
        "wx_body": "Bugün {city}: {minmax}, yağış %{pprob}, rüzgar {wind}, nem {hum}, bulut {clouds}{extra}.",
        "other_regs": " · Diğer bölgeler: ",
        "wx_fallback_title": "🌤️ Hava Durumu • {flag} {country} ({city})",
        "wx_fallback_body": "{city} ({country}) için otomatik hava durumu bildirimleri aktif.",
        "haz_storm_tag": "⛈️ Fırtına Uyarısı",
        "haz_storm_det": "{city}: gök gürültülü fırtına bekleniyor (yağış %{pprob}, rüzgar {gusts} km/s).",
        "haz_rain_tag": "🌧️ Kuvvetli Yağış Uyarısı",
        "haz_rain_det": "{city}: yağış bekleniyor ({psum} mm, %{pprob} olasılık).",
        "haz_heat_tag": "🌡️ Aşırı Sıcaklık Uyarısı",
        "haz_heat_det": "{city}: bugün sıcaklık {tmax}°C'ye kadar çıkacak — bol su tüketin.",
        "haz_freeze_tag": "❄️ Don / Kar Uyarısı",
        "haz_freeze_det": "{city}: sıcaklık {tmin}°C'ye kadar düşebilir.",
        "haz_wind_tag": "💨 Kuvvetli Rüzgar Uyarısı",
        "haz_wind_det": "{city}: {gusts} km/s hızında kuvvetli rüzgar.",
        "haz_uv_tag": "☀️ Yüksek UV Uyarısı",
        "haz_uv_det": "{city}: UV indeksi {uv} — öğle saatlerinde güneşten korunun.",
        "sunset_title": "🌅 Hilal Gözlem Hatırlatması • {city} (Gün Batımı {sunset})",
        "sunset_body": "{city} için gün batımı {sunset}. Batı ufkuna bakın (azimut {az}°).",
        "conj_title": "🌑 Yaklaşan Astronomik Kavuşum (Yeni Ay)",
        "conj_body": "Kesin kavuşum tarihi: {dt}. Hilal gözlemi sonraki gün batımında başlar.",
        "sent_title": "🏆 En Uygun Gözlem Noktası ({country}) • {hijri}",
        "sent_body": "En uygun nokta: {loc} ({reg}) — Odeh V={v}.",
        "white_title": "🌕 Eyyam-ı Biyd (Beyaz Günler) & Dolunay",
        "white_body": "3 Beyaz Gün (hicri 13, 14, 15. günler): {start} – {end}.",
        "top5_prefix": "🌍 Küresel Hilal Bildirimi (İlk 5)",
    },
    "id": {
        "wx_title": "{icon} Cuaca {flag} {country} • {city}: {temp} ({cond})",
        "wx_body": "Hari ini di {city}: {minmax}, peluang hujan {pprob}%, angin {wind}, kelembapan {hum}, awan {clouds}{extra}.",
        "other_regs": " · Wilayah lain: ",
        "wx_fallback_title": "🌤️ Info Cuaca • {flag} {country} ({city})",
        "wx_fallback_body": "Peringatan cuaca otomatis aktif untuk {city} ({country}).",
        "haz_storm_tag": "⛈️ Peringatan Badai Petir",
        "haz_storm_det": "{city}: diperkirakan badai petir (hujan {pprob}%, angin {gusts} km/j).",
        "haz_rain_tag": "🌧️ Peringatan Hujan Lebat",
        "haz_rain_det": "{city}: hujan diperkirakan turun ({psum} mm, peluang {pprob}%).",
        "haz_heat_tag": "🌡️ Peringatan Suhu Panas",
        "haz_heat_det": "{city}: suhu maksimum hingga {tmax}°C hari ini — perbanyak minum air.",
        "haz_freeze_tag": "❄️ Peringatan Suhu Dingin",
        "haz_freeze_det": "{city}: suhu turun hingga {tmin}°C.",
        "haz_wind_tag": "💨 Peringatan Angin Kencang",
        "haz_wind_det": "{city}: hembusan angin kencang hingga {gusts} km/j.",
        "haz_uv_tag": "☀️ Peringatan Indeks UV Ekstrem",
        "haz_uv_det": "{city}: indeks UV mencapai {uv} — hindari paparan matahari siang hari.",
        "sunset_title": "🌅 Pengingat Rukyatul Hilal • {city} (Maghrib {sunset})",
        "sunset_body": "Matahari terbenam di {city} pukul {sunset}. Amati ufuk barat (azimut {az}°).",
        "conj_title": "🌑 Ijtimak / Konjungsi Astronomis Berikutnya",
        "conj_body": "Konjungsi tepat terjadi pada {dt}. Pengamatan hilal dimulai saat matahari terbenam berikutnya.",
        "sent_title": "🏆 Titik Pantau Terbaik ({country}) • {hijri}",
        "sent_body": "Lokasi paling optimal: {loc} ({reg}) — Odeh V={v}.",
        "white_title": "🌕 Pengingat Puasa Ayyamul Bidh & Purnama",
        "white_body": "Ayyamul Bidh (tanggal 13, 14, 15 Hijriah): {start} s.d. {end}.",
        "top5_prefix": "🌍 Peringatan Hilal Global (5 Negara Terbaik)",
    },
    "ru": {
        "wx_title": "{icon} Погода {flag} {country} • {city}: {temp} ({cond})",
        "wx_body": "Сегодня в {city}: {minmax}, осадки {pprob}%, ветер {wind}, влажность {hum}, облачность {clouds}{extra}.",
        "other_regs": " · Другие регионы: ",
        "wx_fallback_title": "🌤️ Прогноз погоды • {flag} {country} ({city})",
        "wx_fallback_body": "Автоматические погодные уведомления активны для {city} ({country}).",
        "haz_storm_tag": "⛈️ Штормовое предупреждение",
        "haz_storm_det": "{city}: ожидается гроза (осадки {pprob}%, порывы {gusts} км/ч).",
        "haz_rain_tag": "🌧️ Предупреждение о сильном дожде",
        "haz_rain_det": "{city}: ожидаются осадки ({psum} мм, вер. {pprob}%).",
        "haz_heat_tag": "🌡️ Предупреждение о жаре",
        "haz_heat_det": "{city}: температура до {tmax}°C сегодня — пейте больше воды.",
        "haz_freeze_tag": "❄️ Предупреждение о заморозках / снеге",
        "haz_freeze_det": "{city}: температура опустится до {tmin}°C.",
        "haz_wind_tag": "💨 Предупреждение о сильном ветре",
        "haz_wind_det": "{city}: порывы ветра до {gusts} км/ч.",
        "haz_uv_tag": "☀️ Высокий УФ-индекс",
        "haz_uv_det": "{city}: УФ-индекс {uv} — избегайте прямого солнца днём.",
        "sunset_title": "🌅 Напоминание о наблюдении • {city} (Закат {sunset})",
        "sunset_body": "Закат в {city} в {sunset}. Смотрите на западный горизонт (азимут {az}°).",
        "conj_title": "🌑 Ближайшее астрономическое новолуние",
        "conj_body": "Точное соединение произойдёт {dt}.",
        "sent_title": "🏆 Лучшая точка наблюдения ({country}) • {hijri}",
        "sent_body": "Наиболее благоприятное место: {loc} ({reg}) — Odeh V={v}.",
        "white_title": "🌕 Белые дни (Айям аль-Бид) и Полнолуние",
        "white_body": "3 Белых дня пройдут с {start} по {end}.",
        "top5_prefix": "🌍 Глобальное оповещение Хиляль (Топ-5)",
    },
    "zh": {
        "wx_title": "{icon} {flag} {country}天气 • {city}：{temp}（{cond}）",
        "wx_body": "{city}今日：{minmax}，降雨概率 {pprob}%，风速 {wind}，湿度 {hum}，云量 {clouds}{extra}。",
        "other_regs": " · 其他地区：",
        "wx_fallback_title": "🌤️ 天气通知 • {flag} {country}（{city}）",
        "wx_fallback_body": "{city}（{country}）自动天气预警已开启。",
        "haz_storm_tag": "⛈️ 雷暴预警",
        "haz_storm_det": "{city}：预计有雷暴（降雨概率 {pprob}%，阵风 {gusts} km/h）。",
        "haz_rain_tag": "🌧️ 暴雨预警",
        "haz_rain_det": "{city}：预计降雨（{psum} mm，概率 {pprob}%）。",
        "haz_heat_tag": "🌡️ 高温预警",
        "haz_heat_det": "{city}：今日最高气温达 {tmax}°C，请注意防暑补水。",
        "haz_freeze_tag": "❄️ 低温/降雪预警",
        "haz_freeze_det": "{city}：气温将降至 {tmin}°C。",
        "haz_wind_tag": "💨 大风预警",
        "haz_wind_det": "{city}：预计强阵风达 {gusts} km/h。",
        "haz_uv_tag": "☀️ 强紫外线预警",
        "haz_uv_det": "{city}：紫外线指数达 {uv}，请避免正午暴晒。",
        "sunset_title": "🌅 观月提醒 • {city}（日落 {sunset}）",
        "sunset_body": "{city}今日日落时间为 {sunset}，请面向西方地平线观测（方位角 {az}°）。",
        "conj_title": "🌑 下一次天文朔月（合朔）",
        "conj_body": "精确合朔时间为 {dt}，新月观测将于次日日落后开始。",
        "sent_title": "🏆 最佳观测点（{country}）• {hijri}",
        "sent_body": "最有利位置：{loc}（{reg}）— Odeh V={v}。",
        "white_title": "🌕 白日斋（满月日）提醒",
        "white_body": "本月三个白日（农历/回历13-15日）：{start} 至 {end}。",
        "top5_prefix": "🌍 全球新月观测前五国家预警",
    },
    "ja": {
        "wx_title": "{icon} {flag} {country}の天気 • {city}：{temp}（{cond}）",
        "wx_body": "本日の{city}：{minmax}、降水確率{pprob}%、風速{wind}、湿度{hum}、雲量{clouds}{extra}。",
        "other_regs": " · 他地域：",
        "wx_fallback_title": "🌤️ 天気速報 • {flag} {country}（{city}）",
        "wx_fallback_body": "{city}（{country}）の自動気象通知が有効です。",
        "haz_storm_tag": "⛈️ 雷雨警報",
        "haz_storm_det": "{city}：雷雨予報（降水確率{pprob}%、突風{gusts} km/h）。",
        "haz_rain_tag": "🌧️ 大雨警報",
        "haz_rain_det": "{city}：降雨予想（{psum} mm、確率{pprob}%）。",
        "haz_heat_tag": "🌡️ 猛暑警報",
        "haz_heat_det": "{city}：最高気温{tmax}°C予想 — こまめな水分補給を。",
        "haz_freeze_tag": "❄️ 凍結・降雪警報",
        "haz_freeze_det": "{city}：最低気温{tmin}°Cまで冷え込む予想です。",
        "haz_wind_tag": "💨 強風警報",
        "haz_wind_det": "{city}：最大瞬間風速{gusts} km/hの強風予想。",
        "haz_uv_tag": "☀️ 紫外線警報",
        "haz_uv_det": "{city}：UV指数{uv} — 日中の直射日光に注意してください。",
        "sunset_title": "🌅 三日月観測リマインダー • {city}（日没 {sunset}）",
        "sunset_body": "{city}の日没は{sunset}です。西の地平線（方位角{az}°）をご覧ください。",
        "conj_title": "🌑 次回の天文新月（合）",
        "conj_body": "正確な新月時刻は{dt}です。",
        "sent_title": "🏆 国内最良観測地（{country}）• {hijri}",
        "sent_body": "最良地点：{loc}（{reg}）— Odeh V={v}。",
        "white_title": "🌕 満月・白の日リマインダー",
        "white_body": "今月の白の日（13〜15日）：{start}〜{end}。",
        "top5_prefix": "🌍 世界ヒラール観測トップ5速報",
    },
    "ko": {
        "wx_title": "{icon} {flag} {country} 날씨 • {city}: {temp} ({cond})",
        "wx_body": "오늘 {city}: {minmax}, 강수확률 {pprob}%, 바람 {wind}, 습도 {hum}, 구름 {clouds}{extra}.",
        "other_regs": " · 기타 지역: ",
        "wx_fallback_title": "🌤️ 날씨 알림 • {flag} {country} ({city})",
        "wx_fallback_body": "{city} ({country}) 자동 기상 알림이 활성화되어 있습니다.",
        "haz_storm_tag": "⛈️ 뇌우 경보",
        "haz_storm_det": "{city}: 뇌우 예보 (강수확률 {pprob}%, 돌풍 {gusts} km/h).",
        "haz_rain_tag": "🌧️ 호우 경보",
        "haz_rain_det": "{city}: 강수 예상 ({psum} mm, 확률 {pprob}%).",
        "haz_heat_tag": "🌡️ 폭염 경보",
        "haz_heat_det": "{city}: 최고 기온 {tmax}°C 예상 — 수분을 충분히 섭취하세요.",
        "haz_freeze_tag": "❄️ 한파/대설 경보",
        "haz_freeze_det": "{city}: 최저 기온 {tmin}°C 예상.",
        "haz_wind_tag": "💨 강풍 경보",
        "haz_wind_det": "{city}: 최대 돌풍 {gusts} km/h 예상.",
        "haz_uv_tag": "☀️ 자외선 매우 높음 경보",
        "haz_uv_det": "{city}: 자외선 지수 {uv} — 한낮 야외 활동을 주의하세요.",
        "sunset_title": "🌅 초승달 관측 알림 • {city} (일몰 {sunset})",
        "sunset_body": "{city} 일몰 시각 {sunset}. 서쪽 지평선(방위각 {az}°)을 확인하세요.",
        "conj_title": "🌑 다음 천문 합삭 (신월)",
        "conj_body": "정확한 합삭 시각: {dt}.",
        "sent_title": "🏆 최적 관측 지점 ({country}) • {hijri}",
        "sent_body": "가장 유리한 지점: {loc} ({reg}) — Odeh V={v}.",
        "white_title": "🌕 보름달 및 백일(Ayyam al-Bid) 알림",
        "white_body": "이달의 백일(13~15일): {start} ~ {end}.",
        "top5_prefix": "🌍 전 세계 초승달 관측 상위 5개국 알림",
    },
}


def t_notif(lang: str, key: str, **kwargs) -> str:
    table = _T.get(lang, _T["en"])
    tpl = table.get(key, _T["en"].get(key, ""))
    try:
        return tpl.format(**kwargs)
    except Exception:
        return tpl


# ─────────────────────────── Traduction des diagnostics scientifiques longs (13 langues) ───────────────────────────

_DIAG_T: dict[str, dict[str, str]] = {
    "ar": {
        "turb_low": "منخفضة (أفق صافٍ)",
        "turb_mod": "متوسطة",
        "turb_high": "مرتفعة (انكسار جوي)",
        "turb_note_low": "ارتفاع القمر يسمح برصد مستقر ومريح فوق الأفق الغربي.",
        "turb_note_high": "قرب القمر من الأفق يسبب اضطراباً جوياً؛ يُنصح بموقع مرتفع وأفق مفتوح تماماً.",
        "wx_clear": "سماء صافية عند الغروب ({c}% غيوم) — ظروف ممتازة للرصد.",
        "wx_part": "غائم جزئياً عند الغروب ({c}%) — الأفق الغربي قابل للرصد غالباً.",
        "wx_cloudy": "سماء غائمة عند الغروب ({c}%) — قد تعيق الغيوم الرؤية.",
        "wx_overcast": "سماء ملبدة بالغيوم عند الغروب ({c}%) — الرصد المباشر صعب جداً.",
        "tip_naked": "ظروف فلكية ممتازة! الهلال قابل للرؤية بالعين المجردة بعد غروب الشمس مباشرة باتجاه الأفق الغربي.",
        "tip_maybe": "الهلال دقيق وقريب من الأفق؛ يُنصح باستخدام المنظار أولاً لتحديد موقعه ثم محاولة رؤيته بالعين المجردة.",
        "tip_optical": "الهلال رقيق جداً ولا يمكن رصده إلا باستخدام التلسكوب أو المنظار الفلكي.",
        "tip_bad": "الهلال غير مرئي الليلة فلكياً (غروب القمر مبكر جداً أو استطالة غير كافية).",
        "tip_present": "القمر حاضر ومضيء في سماء الليل بنسبة إضاءة {illum}%.",
        "rule_imp_title": "استحالة رؤية الهلال في كامل البلد ({country})",
        "rule_imp_text": "أفضل نقطة جغرافية هي {sen} ({reg}). وحتى في هذه النقطة المثلى، الهلال غير مرئي فلكياً، مما يعني استحالة رؤيته رياضياً في أي منطقة أو مدينة أو قرية أخرى الليلة.",
        "rule_all_title": "الهلال مرئي بالعين المجردة في جميع المناطق ({country})",
        "rule_all_text": "الهلال مرئي بالعين المجردة في جميع النقاط المحللة ({total} نقطة، من {sen} إلى {worst}) بشرط صفاء السماء.",
        "rule_var_title": "تفاوت إمكانية الرؤية حسب المناطق ({country})",
        "rule_var_text": "أفضل نقطة رصد وطنية هي {sen} ({reg}) بمعيار عودة V={v}. النتيجة: {ne} بالعين المجردة، {nep} ممكن بالمنظار، {opt} بالتلسكوب فقط، {nv} غير مرئي.",
    },
    "es": {
        "turb_low": "Baja (horizonte estable)",
        "turb_mod": "Moderada",
        "turb_high": "Alta (refracción atmosférica)",
        "turb_note_low": "La altura lunar permite una observación nítida y estable sobre el horizonte oeste.",
        "turb_note_high": "La baja altura cerca del horizonte aumenta la turbulencia; elija un lugar elevado y despejado.",
        "wx_clear": "Cielo despejado al atardecer ({c}% nubes): condiciones excelentes.",
        "wx_part": "Parcialmente nublado al atardecer ({c}%): horizonte oeste probablemente utilizable.",
        "wx_cloudy": "Cielo nublado al atardecer ({c}%): la observación puede verse dificultada.",
        "wx_overcast": "Cielo cubierto al atardecer ({c}%): observación visual muy comprometida.",
        "tip_naked": "¡Excelentes condiciones! El creciente es visible a simple vista tras el atardecer hacia el oeste.",
        "tip_maybe": "El creciente es fino; use binoculares para localizarlo antes de observarlo a simple vista.",
        "tip_optical": "Creciente muy fino: visible únicamente con telescopio o binoculares astronómicos.",
        "tip_bad": "Creciente astronómicamente imposible esta noche (puesta lunar demasiado temprana o elongación insuficiente).",
        "tip_present": "La Luna es visible en el cielo nocturno con un {illum}% de iluminación.",
        "rule_imp_title": "IMPOSIBLE VER EL CRECIENTE EN TODO EL PAÍS ({country})",
        "rule_imp_text": "El punto más favorable es {sen} ({reg}). Incluso allí, el creciente es invisible; por mecánica celeste, es imposible verlo en cualquier otra región o pueblo esta noche.",
        "rule_all_title": "VISIBLE A SIMPLE VISTA EN TODAS LAS REGIONES ({country})",
        "rule_all_text": "El creciente es visible a simple vista en las {total} localidades analizadas (de {sen} a {worst}), con cielo despejado.",
        "rule_var_title": "VISIBILIDAD DIFERENCIADA POR REGIONES ({country})",
        "rule_var_text": "Punto centinela más favorable: {sen} ({reg}), Odeh V={v}. Resumen: {ne} a simple vista, {nep} con binoculares, {opt} solo óptica, {nv} no visible.",
    },
    "pt": {
        "turb_low": "Baixa (horizonte estável)",
        "turb_mod": "Moderada",
        "turb_high": "Alta (refração atmosférica)",
        "turb_note_low": "A altitude lunar oferece observação nítida e estável no horizonte oeste.",
        "turb_note_high": "Próximo ao horizonte a turbulência é maior; prefira um local alto e aberto.",
        "wx_clear": "Céu limpo ao pôr do sol ({c}% nuvens): condições excelentes.",
        "wx_part": "Parcialmente nublado ao pôr do sol ({c}%): horizonte oeste provavelmente visível.",
        "wx_cloudy": "Nublado ao pôr do sol ({c}%): a observação pode ser prejudicada.",
        "wx_overcast": "Céu encoberto ao pôr do sol ({c}%): observação visual comprometida.",
        "tip_naked": "Ótimas condições! O crescente é visível a olho nu logo após o pôr do sol no horizonte oeste.",
        "tip_maybe": "Crescente fino; use binóculos primeiro para localizá-lo antes de tentar a olho nu.",
        "tip_optical": "Crescente muito fino: visível apenas com telescópio ou binóculos.",
        "tip_bad": "Crescente astronomicamente impossível esta noite.",
        "tip_present": "A Lua está visível no céu noturno com {illum}% de iluminação.",
        "rule_imp_title": "IMPOSSÍVEL VER EM TODO O PAÍS ({country})",
        "rule_imp_text": "O ponto mais favorável é {sen} ({reg}). Mesmo lá o crescente é invisível; matematicamente impossível ver em qualquer outra região ou vila hoje.",
        "rule_all_title": "VISÍVEL A OLHO NU EM TODAS AS REGIÕES ({country})",
        "rule_all_text": "O crescente é visível a olho nu em todas as {total} localidades analisadas (de {sen} a {worst}), com céu limpo.",
        "rule_var_title": "VISIBILIDADE VARIÁVEL POR REGIÃO ({country})",
        "rule_var_text": "Ponto sentinela: {sen} ({reg}), Odeh V={v}. Resumo: {ne} a olho nu, {nep} com binóculos, {opt} só instrumentos, {nv} não visível.",
    },
    "de": {
        "turb_low": "Gering (klarer Horizont)",
        "turb_mod": "Mäßig",
        "turb_high": "Hoch (Horizontturbulenz)",
        "turb_note_low": "Die Mondhöhe ermöglicht eine klare, stabile Beobachtung am Westhorizont.",
        "turb_note_high": "Nahe am Horizont ist die Luftunruhe erhöht; wählen Sie einen freien, erhöhten Standort.",
        "wx_clear": "Klarer Himmel bei Sonnenuntergang ({c}% Wolken) — optimale Bedingungen.",
        "wx_part": "Teilweise bewölkt bei Sonnenuntergang ({c}%) — Westhorizont meist nutzbar.",
        "wx_cloudy": "Bewölkt bei Sonnenuntergang ({c}%) — Sicht möglicherweise eingeschränkt.",
        "wx_overcast": "Bedeckter Himmel bei Sonnenuntergang ({c}%) — Sichtung stark erschwert.",
        "tip_naked": "Hervorragende Bedingungen! Die Mondsichel ist nach Sonnenuntergang mit bloßem Auge sichtbar.",
        "tip_maybe": "Schmale Sichel: Fernglas zum Auffinden empfohlen, danach mit bloßem Auge möglich.",
        "tip_optical": "Sehr dünne Sichel: nur mit Fernglas oder Teleskop sichtbar.",
        "tip_bad": "Mondsichel heute astronomisch nicht sichtbar.",
        "tip_present": "Der Mond ist heute Nacht mit {illum}% Beleuchtung am Himmel sichtbar.",
        "rule_imp_title": "LANDESWEIT NICHT SICHTBAR ({country})",
        "rule_imp_text": "Selbst am günstigsten Punkt {sen} ({reg}) ist die Sichel unsichtbar — daher heute landesweit unmöglich.",
        "rule_all_title": "IN ALLEN REGIONEN MIT BLOSSEM AUGE SICHTBAR ({country})",
        "rule_all_text": "Die Mondsichel ist an allen {total} berechneten Orten ({sen} bis {worst}) bei klarem Himmel sichtbar.",
        "rule_var_title": "REGIONALE SICHTBARKEITSUNTERSCHIEDE ({country})",
        "rule_var_text": "Günstigster Punkt: {sen} ({reg}), Odeh V={v}. Ergebnis: {ne} bloßes Auge, {nep} Fernglas, {opt} nur Optik, {nv} unsichtbar.",
    },
    "it": {
        "turb_low": "Bassa (orizzonte limpido)",
        "turb_mod": "Moderata",
        "turb_high": "Alta (turbolenza atmosferica)",
        "turb_note_low": "L'altezza lunare consente un'osservazione stabile sull'orizzonte ovest.",
        "turb_note_high": "Vicino all'orizzonte la turbolenza aumenta; scegliere un punto elevato e libero.",
        "wx_clear": "Cielo sereno al tramonto ({c}% nuvole): condizioni ottimali.",
        "wx_part": "Parzialmente nuvoloso al tramonto ({c}%): orizzonte ovest probabilmente visibile.",
        "wx_cloudy": "Nuvoloso al tramonto ({c}%): osservazione potenzialmente ostacolata.",
        "wx_overcast": "Cielo coperto al tramonto ({c}%): osservazione visiva compromessa.",
        "tip_naked": "Condizioni eccellenti! La falce è visibile a occhio nudo dopo il tramonto verso ovest.",
        "tip_maybe": "Falce sottile: consigliato il binocolo per individuarla prima dell'occhio nudo.",
        "tip_optical": "Falce molto sottile: visibile solo con telescopio o binocolo.",
        "tip_bad": "Falce astronomicamente invisibile questa sera.",
        "tip_present": "La Luna è visibile nel cielo notturno con il {illum}% di illuminazione.",
        "rule_imp_title": "IMPOSSIBILE VEDERLA IN TUTTO IL PAESE ({country})",
        "rule_imp_text": "Anche nel punto più favorevole {sen} ({reg}) la falce è invisibile: impossibile osservarla altrove stasera.",
        "rule_all_title": "VISIBILE A OCCHIO NUDO IN TUTTE LE REGIONI ({country})",
        "rule_all_text": "Visibile a occhio nudo in tutte le {total} località analizzate (da {sen} a {worst}), con cielo sereno.",
        "rule_var_title": "VISIBILITÀ DIFFERENZIATA PER REGIONE ({country})",
        "rule_var_text": "Punto migliore: {sen} ({reg}), Odeh V={v}. Riepilogo: {ne} a occhio nudo, {nep} con binocolo, {opt} solo ottica, {nv} invisibile.",
    },
    "tr": {
        "turb_low": "Düşük (açık ufuk)",
        "turb_mod": "Orta",
        "turb_high": "Yüksek (atmosferik kırılma)",
        "turb_note_low": "Ay yüksekliği batı ufkunda net ve kararlı gözlem sağlar.",
        "turb_note_high": "Ufka yakınlık nedeniyle türbülans yüksektir; yüksek ve açık bir nokta seçin.",
        "wx_clear": "Gün batımında açık gökyüzü (%{c} bulut) — gözlem için mükemmel.",
        "wx_part": "Gün batımında parçalı bulutlu (%{c}) — batı ufku büyük olasılıkla uygun.",
        "wx_cloudy": "Gün batımında bulutlu (%{c}) — gözlem zorlaşabilir.",
        "wx_overcast": "Gün batımında kapalı gökyüzü (%{c}) — gözlem çok zor.",
        "tip_naked": "Mükemmel koşullar! Hilal gün batımından hemen sonra batı ufkunda çıplak gözle görülebilir.",
        "tip_maybe": "İnce hilal; çıplak gözden önce dürbünle yerini tespit etmeniz önerilir.",
        "tip_optical": "Çok ince hilal: yalnızca teleskop veya dürbünle görülebilir.",
        "tip_bad": "Bu akşam hilal astronomik olarak görülemez.",
        "tip_present": "Ay bu gece gökyüzünde %{illum} aydınlanma ile görünür durumda.",
        "rule_imp_title": "ÜLKE GENELİNDE GÖRÜLEMEZ ({country})",
        "rule_imp_text": "En uygun nokta olan {sen} ({reg}) bölgesinde bile hilal görünmez; bu akşam diğer bölgelerde görülmesi imkansızdır.",
        "rule_all_title": "TÜM BÖLGELERDE ÇIPLAK GÖZLE GÖRÜLEBİLİR ({country})",
        "rule_all_text": "Açık havada analiz edilen {total} noktanın tamamında ({sen} – {worst}) çıplak gözle görülebilir.",
        "rule_var_title": "BÖLGELERE GÖRE DEĞİŞKEN GÖRÜNÜRLÜK ({country})",
        "rule_var_text": "En iyi nokta: {sen} ({reg}), Odeh V={v}. Özet: {ne} çıplak göz, {nep} dürbünle olası, {opt} sadece optik, {nv} görünmez.",
    },
    "id": {
        "turb_low": "Rendah (ufuk jernih)",
        "turb_mod": "Sedang",
        "turb_high": "Tinggi (refraksi atmosfer)",
        "turb_note_low": "Ketinggian bulan memungkinkan pengamatan yang stabil di ufuk barat.",
        "turb_note_high": "Posisi rendah dekat ufuk meningkatkan turbulensi; pilih tempat tinggi dengan ufuk terbuka.",
        "wx_clear": "Langit cerah saat Maghrib (awan {c}%) — kondisi sangat ideal.",
        "wx_part": "Cerah berawan saat Maghrib (awan {c}%) — ufuk barat kemungkinan masih terlihat.",
        "wx_cloudy": "Berawan saat Maghrib (awan {c}%) — pengamatan mungkin terganggu.",
        "wx_overcast": "Mendung tebal saat Maghrib (awan {c}%) — rukyatul hilal sangat sulit.",
        "tip_naked": "Kondisi sangat baik! Hilal dapat dilihat dengan mata telanjang setelah Maghrib di ufuk barat.",
        "tip_maybe": "Hilal cukup tipis; disarankan memakai teropong dulu untuk menemukannya sebelum mata telanjang.",
        "tip_optical": "Hilal sangat tipis: hanya dapat diamati dengan teleskop atau binokuler.",
        "tip_bad": "Hilal secara astronomis tidak mungkin terlihat malam ini.",
        "tip_present": "Bulan tampak di langit malam dengan iluminasi {illum}%.",
        "rule_imp_title": "TIDAK MUNGKIN TERLIHAT DI SELURUH NEGERI ({country})",
        "rule_imp_text": "Bahkan di titik terbaik {sen} ({reg}), hilal tidak terlihat secara astronomis; mustahil terlihat di wilayah lain malam ini.",
        "rule_all_title": "TERLIHAT MATA TELANJANG DI SEMUA WILAYAH ({country})",
        "rule_all_text": "Hilal terlihat mata telanjang di seluruh {total} lokasi yang dianalisis ({sen} hingga {worst}) jika langit cerah.",
        "rule_var_title": "VISIBILITAS BERBEDA ANTAR WILAYAH ({country})",
        "rule_var_text": "Titik terbaik: {sen} ({reg}), Odeh V={v}. Ringkasan: {ne} mata telanjang, {nep} teropong, {opt} optik saja, {nv} tidak terlihat.",
    },
    "ru": {
        "turb_low": "Низкая (чистый горизонт)",
        "turb_mod": "Умеренная",
        "turb_high": "Высокая (атмосферная рефракция)",
        "turb_note_low": "Высота Луны обеспечивает стабильное наблюдение над западным горизонтом.",
        "turb_note_high": "Низкое положение у горизонта усиливает турбулентность; выберите открытую возвышенность.",
        "wx_clear": "Ясное небо на закате ({c}% облаков) — отличные условия.",
        "wx_part": "Переменная облачность на закате ({c}%) — западный горизонт вероятен.",
        "wx_cloudy": "Облачно на закате ({c}%) — наблюдение может быть затруднено.",
        "wx_overcast": "Сплошная облачность на закате ({c}%) — наблюдение крайне затруднено.",
        "tip_naked": "Отличные условия! Серп виден невооружённым глазом сразу после заката на западе.",
        "tip_maybe": "Тонкий серп: сначала найдите его в бинокль, затем попробуйте невооружённым глазом.",
        "tip_optical": "Очень тонкий серп: виден только в телескоп или бинокль.",
        "tip_bad": "Сегодня серп астрономически не виден.",
        "tip_present": "Луна видна в ночном небе (освещённость {illum}%).",
        "rule_imp_title": "НЕВОЗМОЖНО УВИДЕТЬ ПО ВСЕЙ СТРАНЕ ({country})",
        "rule_imp_text": "Даже в лучшей точке {sen} ({reg}) серп невидим — сегодня наблюдение невозможно ни в одном регионе.",
        "rule_all_title": "ВИДЕН НЕВООРУЖЁННЫМ ГЛАЗОМ ВО ВСЕХ РЕГИОНАХ ({country})",
        "rule_all_text": "Серп виден во всех {total} проанализированных точках (от {sen} до {worst}) при ясном небе.",
        "rule_var_title": "РАЗЛИЧНАЯ ВИДИМОСТЬ ПО РЕГИОНАМ ({country})",
        "rule_var_text": "Лучшая точка: {sen} ({reg}), Odeh V={v}. Итог: {ne} глазом, {nep} бинокль, {opt} оптика, {nv} не виден.",
    },
    "zh": {
        "turb_low": "低（地平线清晰）",
        "turb_mod": "中等",
        "turb_high": "高（大气折射明显）",
        "turb_note_low": "月亮高度适中，西方地平线观测条件稳定。",
        "turb_note_high": "靠近地平线大气扰动较强，建议选择地势高且无遮挡处观测。",
        "wx_clear": "日落时晴朗（云量 {c}%）— 观测条件极佳。",
        "wx_part": "日落时多云（云量 {c}%）— 西方地平线大概率可观测。",
        "wx_cloudy": "日落时阴云较多（云量 {c}%）— 观测可能受阻。",
        "wx_overcast": "日落时阴天（云量 {c}%）— 难以直接观测。",
        "tip_naked": "极佳条件！日落后朝西方地平线可直接肉眼观测到新月。",
        "tip_maybe": "新月较细，建议先用双筒望远镜定位后再尝试肉眼观测。",
        "tip_optical": "新月极细，仅可通过望远镜或光学仪器观测。",
        "tip_bad": "今晚从天文学角度无法观测到新月。",
        "tip_present": "今晚天空可见月亮，照亮比例 {illum}%。",
        "rule_imp_title": "全国均无法观测到新月（{country}）",
        "rule_imp_text": "即使在最有利观测点 {sen}（{reg}）也无法观测，依据天体力学全国其余地区今晚均不可能看见。",
        "rule_all_title": "全国所有地区肉眼可见（{country}）",
        "rule_all_text": "在晴朗天气下，全部 {total} 个测算点（从 {sen} 至 {worst}）均肉眼可见新月。",
        "rule_var_title": "各地区可见度存在差异（{country}）",
        "rule_var_text": "最佳观测点：{sen}（{reg}），Odeh V={v}。汇总：{ne} 肉眼可见，{nep} 望远镜辅助，{opt} 仅光学仪器，{nv} 不可见。",
    },
    "ja": {
        "turb_low": "低い（視界良好）",
        "turb_mod": "中程度",
        "turb_high": "高い（大気屈折あり）",
        "turb_note_low": "月の高度が十分あり、西の地平線で安定した観測が可能です。",
        "turb_note_high": "地平線に近いため大気の揺らぎが強くなります。開けた高台での観測を推奨します。",
        "wx_clear": "日没時は快晴（雲量 {c}%）— 観測に最適な条件です。",
        "wx_part": "日没時は晴れ時々曇り（雲量 {c}%）— 西の空は観測できる見込みです。",
        "wx_cloudy": "日没時は曇り（雲量 {c}%）— 雲が観測を妨げる可能性があります。",
        "wx_overcast": "日没時は厚い雲（雲量 {c}%）— 肉眼観測は困難です。",
        "tip_naked": "絶好の条件です！日没直後に西の空で三日月を肉眼で観測できます。",
        "tip_maybe": "細い三日月です。まず双眼鏡で位置を確認してから肉眼で探すことをおすすめします。",
        "tip_optical": "非常に細い新月のため、望遠鏡または双眼鏡でのみ観測可能です。",
        "tip_bad": "今夜は天文学的に新月の観測はできません。",
        "tip_present": "今夜の夜空に月が見えます（輝面比 {illum}%）。",
        "rule_imp_title": "国内全域で観測不可（{country}）",
        "rule_imp_text": "最良地点の{sen}（{reg}）でも観測不可能なため、今夜は国内のどの地域でも見ることができません。",
        "rule_all_title": "全地域で肉眼観測可能（{country}）",
        "rule_all_text": "晴天であれば解析した全{total}地点（{sen}〜{worst}）で肉眼観測が可能です。",
        "rule_var_title": "地域により観測条件が異なります（{country}）",
        "rule_var_text": "最良観測点：{sen}（{reg}）、Odeh V={v}。内訳：肉眼{ne}、双眼鏡推奨{nep}、望遠鏡のみ{opt}、不可{nv}。",
    },
    "ko": {
        "turb_low": "낮음 (맑은 지평선)",
        "turb_mod": "보통",
        "turb_high": "높음 (대기 굴절 주의)",
        "turb_note_low": "달의 고도가 충분하여 서쪽 지평선에서 안정적인 관측이 가능합니다.",
        "turb_note_high": "지평선에 가까워 대기 흔들림이 큽니다. 시야가 트인 높은 곳을 권장합니다.",
        "wx_clear": "일몰 시 맑음 (구름 {c}%) — 관측에 매우 좋은 조건입니다.",
        "wx_part": "일몰 시 구름 조금 (구름 {c}%) — 서쪽 지평선 관측 가능성이 높습니다.",
        "wx_cloudy": "일몰 시 흐림 (구름 {c}%) — 관측에 방해가 될 수 있습니다.",
        "wx_overcast": "일몰 시 매우 흐림 (구름 {c}%) — 육안 관측이 어렵습니다.",
        "tip_naked": "매우 좋은 조건입니다! 일몰 직후 서쪽 지평선에서 육안으로 초승달을 볼 수 있습니다.",
        "tip_maybe": "가느다란 초승달입니다. 쌍안경으로 먼저 위치를 찾은 뒤 육안 관측을 권장합니다.",
        "tip_optical": "매우 얇은 초승달로 망원경이나 쌍안경으로만 관측할 수 있습니다.",
        "tip_bad": "오늘 밤은 천문학적으로 초승달 관측이 불가능합니다.",
        "tip_present": "오늘 밤 하늘에 달이 떠 있습니다 (밝기 {illum}%).",
        "rule_imp_title": "전국 관측 불가 ({country})",
        "rule_imp_text": "최적 지점인 {sen}({reg})에서도 관측이 불가하므로 오늘 밤 다른 지역에서도 볼 수 없습니다.",
        "rule_all_title": "전 지역 육안 관측 가능 ({country})",
        "rule_all_text": "맑은 날씨 기준 분석된 전체 {total}개 지점({sen}~{worst})에서 육안 관측이 가능합니다.",
        "rule_var_title": "지역별 관측 가능 여부 상이 ({country})",
        "rule_var_text": "최적 지점: {sen}({reg}), Odeh V={v}. 요약: 육안 {ne}, 쌍안경 {nep}, 광학 전용 {opt}, 불가 {nv}.",
    },
}


def localize_evening_report(rep: dict, lang: str, cloud: dict | None = None) -> dict:
    """Traduit les longs paragraphes du diagnostic du soir dans les 11 langues additionnelles (AR, ES, PT, DE, IT, TR, ID, RU, ZH, JA, KO)."""
    if lang in ("fr", "en") or lang not in _DIAG_T:
        return rep
    t = _DIAG_T[lang]
    alt = rep.get("altitude_deg") or 0
    if alt >= 12:
        rep["turbulence_level"] = t["turb_low"]
        rep["turbulence_note"] = t["turb_note_low"]
    elif alt >= 5:
        rep["turbulence_level"] = t["turb_mod"]
        rep["turbulence_note"] = t["turb_note_low"]
    else:
        rep["turbulence_level"] = t["turb_high"]
        rep["turbulence_note"] = t["turb_note_high"]

    if cloud is not None:
        c = float(cloud.get("total", 0))
        if c < 20:
            rep["weather_note"] = t["wx_clear"].format(c=f"{c:.0f}")
        elif c < 50:
            rep["weather_note"] = t["wx_part"].format(c=f"{c:.0f}")
        elif c < 80:
            rep["weather_note"] = t["wx_cloudy"].format(c=f"{c:.0f}")
        else:
            rep["weather_note"] = t["wx_overcast"].format(c=f"{c:.0f}")

    cresc = rep.get("crescent")
    if cresc:
        vc = cresc.get("verdict_code")
        if vc == "naked_eye":
            rep["observation_tip"] = t["tip_naked"]
        elif vc == "naked_eye_possible":
            rep["observation_tip"] = t["tip_maybe"]
        elif vc == "optical_only":
            rep["observation_tip"] = t["tip_optical"]
        else:
            rep["observation_tip"] = t["tip_bad"]
    elif rep.get("present_tonight"):
        rep["observation_tip"] = t["tip_present"].format(illum=rep.get("illumination", 0))
    else:
        rep["observation_tip"] = t["tip_bad"]
    return rep


def localize_regions_rule(res: dict, lang: str) -> dict:
    """Traduit la Règle d'Or astronomique régionale dans les 11 langues additionnelles."""
    if lang in ("fr", "en") or lang not in _DIAG_T:
        return res


    t = _DIAG_T[lang]
    alt = rep.get("altitude_deg") or 0
    if alt >= 12:
        rep["turbulence_level"] = t["turb_low"]
        rep["turbulence_note"] = t["turb_note_low"]
    elif alt >= 5:
        rep["turbulence_level"] = t["turb_mod"]
        rep["turbulence_note"] = t["turb_note_low"]
    else:
        rep["turbulence_level"] = t["turb_high"]
        rep["turbulence_note"] = t["turb_note_high"]

    if cloud is not None:
        c = float(cloud.get("total", 0))
        if c < 20:
            rep["weather_note"] = t["wx_clear"].format(c=f"{c:.0f}")
        elif c < 50:
            rep["weather_note"] = t["wx_part"].format(c=f"{c:.0f}")
        elif c < 80:
            rep["weather_note"] = t["wx_cloudy"].format(c=f"{c:.0f}")
        else:
            rep["weather_note"] = t["wx_overcast"].format(c=f"{c:.0f}")

    cresc = rep.get("crescent")
    if cresc:
        vc = cresc.get("verdict_code")
        if vc == "naked_eye":
            rep["observation_tip"] = t["tip_naked"]
        elif vc == "naked_eye_possible":
            rep["observation_tip"] = t["tip_maybe"]
        elif vc == "optical_only":
            rep["observation_tip"] = t["tip_optical"]
        else:
            rep["observation_tip"] = t["tip_bad"]
    elif rep.get("present_tonight"):
        rep["observation_tip"] = t["tip_present"].format(illum=rep.get("illumination", 0))
    else:
        rep["observation_tip"] = t["tip_bad"]
    return rep


def localize_regions_rule(res: dict, lang: str) -> dict:
    """Traduit la Règle d'Or astronomique régionale dans les 11 langues additionnelles."""
    if lang in ("fr", "en") or lang not in _DIAG_T:
        return res


_PRAYER_SHIFT_I18N: dict[str, tuple[str, str]] = {
    "fr": (
        "🕌 Horaires de prière modifiés • {flag} {city}",
        "Les heures de prière ont changé à {city} ({changes}). Entrez dans l'application pour voir les nouveaux horaires et télécharger votre PDF.",
    ),
    "en": (
        "🕌 Prayer Times Updated • {flag} {city}",
        "Prayer times have shifted in {city} ({changes}). Open WeerWi for full details and download your colorful PDF schedule.",
    ),
    "ar": (
        "🕌 تحديث مواقيت الصلاة • {flag} {city}",
        "تغيرت مواقيت الصلاة في {city} ({changes}). افتح تطبيق WeerWi لعرض التفاصيل الكاملة وتحميل جدول الصلاة PDF.",
    ),
    "es": (
        "🕌 Horarios de oración actualizados • {flag} {city}",
        "Los horarios de oración han cambiado en {city} ({changes}). Entra en WeerWi para ver los detalles y descargar tu PDF.",
    ),
    "pt": (
        "🕌 Horários de oração atualizados • {flag} {city}",
        "Os horários de oração mudaram em {city} ({changes}). Abra o WeerWi para ver os detalhes e baixar seu PDF colorido.",
    ),
    "de": (
        "🕌 Gebetszeiten geändert • {flag} {city}",
        "Die Gebetszeiten in {city} haben sich geändert ({changes}). Öffnen Sie WeerWi für Details und den PDF-Download.",
    ),
    "it": (
        "🕌 Orari di preghiera aggiornati • {flag} {city}",
        "Gli orari di preghiera sono cambiati a {city} ({changes}). Apri WeerWi per i dettagli e scarica il PDF colorato.",
    ),
    "tr": (
        "🕌 Namaz Vakitleri Değişti • {flag} {city}",
        "{city} için namaz vakitleri güncellendi ({changes}). Detaylar ve renkli PDF takvim için WeerWi’yi açın.",
    ),
    "id": (
        "🕌 Jadwal Salat Berubah • {flag} {city}",
        "Waktu salat telah berubah di {city} ({changes}). Buka WeerWi untuk detail lengkap dan unduh jadwal PDF berwarna.",
    ),
    "ru": (
        "🕌 Время намаза изменилось • {flag} {city}",
        "Время молитв в {city} обновилось ({changes}). Откройте WeerWi для подробностей и скачайте цветной PDF.",
    ),
    "zh": (
        "🕌 礼拜时间已更新 • {flag} {city}",
        "{city} 的礼拜时间已发生变化（{changes}）。打开 WeerWi 查看详情并下载彩色 PDF 时刻表。",
    ),
    "ja": (
        "🕌 礼拝時刻が変更されました • {flag} {city}",
        "{city} の礼拝時刻が変化しました（{changes}）。WeerWiを開いて詳細の確認とPDFダウンロードを行ってください。",
    ),
    "ko": (
        "🕌 예배 시간이 변경되었습니다 • {flag} {city}",
        "{city}의 예배 시간이 변경되었습니다({changes}). WeerWi에서 자세히 확인하고 컬러 PDF를 다운로드하세요.",
    ),
}


def prayer_shift_notification(lang: str, flag: str, city: str, changes: str) -> tuple[str, str]:
    l = (lang or "fr").lower()[:2]
    tpl_t, tpl_b = _PRAYER_SHIFT_I18N.get(l, _PRAYER_SHIFT_I18N["en"])
    return tpl_t.format(flag=flag, city=city), tpl_b.format(city=city, changes=changes)


_OBSERVATORY_3D_I18N: dict[str, tuple[str, str]] = {
    "fr": (
        "🌍 Observatoire Astronomique 3D • {flag} {city}",
        "Explorez en 3D le système Soleil–Terre–Lune en direct ({illum}% éclairée) et les zones mondiales de visibilité du croissant (Ramadan, Chawwal, Dhul Hijja). Appuyez pour ouvrir l'Observatoire 3D.",
    ),
    "en": (
        "🌍 3D Astronomical Observatory • {flag} {city}",
        "Explore the live 3D Sun–Earth–Moon system ({illum}% illuminated) and global crescent visibility zones (Ramadan, Shawwal, Dhul Hijjah). Tap to launch the 3D Observatory.",
    ),
    "ar": (
        "🌍 المرصد الفلكي ثلاثي الأبعاد • {flag} {city}",
        "استكشف نظام الشمس والأرض والقمر ثلاثي الأبعاد مباشرة ({illum}% مضاء) وخرائط رؤية الهلال عالمياً (رمضان، شوال، ذو الحجة). اضغط لفتح المرصد 3D.",
    ),
    "es": (
        "🌍 Observatorio Astronómico 3D • {flag} {city}",
        "Explora en 3D el sistema Sol–Tierra–Luna ({illum}% iluminada) y las zonas mundiales de visibilidad del creciente. Toca para abrir el Observatorio 3D.",
    ),
    "pt": (
        "🌍 Observatório Astronómico 3D • {flag} {city}",
        "Explore em 3D o sistema Sol–Terra–Lua ({illum}% iluminada) e as zonas mundiais de visibilidade do crescente. Toque para abrir o Observatório 3D.",
    ),
    "de": (
        "🌍 Astronomisches 3D-Observatorium • {flag} {city}",
        "Erkunden Sie das Sonne–Erde–Mond-System in 3D ({illum}% beleuchtet) sowie weltweite Mondsichel-Sichtbarkeitszonen. Tippen zum Öffnen.",
    ),
    "it": (
        "🌍 Osservatorio Astronomico 3D • {flag} {city}",
        "Esplora in 3D il sistema Sole–Terra–Luna ({illum}% illuminata) e le zone mondiali di visibilità della falce lunare. Tocca per aprire.",
    ),
    "tr": (
        "🌍 3B Astronomi Gözlemevi • {flag} {city}",
        "Güneş–Dünya–Ay sistemini ({illum}% aydınlık) ve dünya genelinde hilal görünürlük bölgelerini 3 boyutlu keşfedin. Açmak için dokunun.",
    ),
    "id": (
        "🌍 Observatorium Astronomi 3D • {flag} {city}",
        "Jelajahi sistem Matahari–Bumi–Bulan secara 3D ({illum}% bercahaya) dan peta visibilitas hilal dunia. Ketuk untuk membuka Observatorium 3D.",
    ),
    "ru": (
        "🌍 Астрономическая 3D-обсерватория • {flag} {city}",
        "Исследуйте систему Солнце–Земля–Луна в 3D ({illum}% освещено) и мировые зоны видимости серпа Луны. Нажмите, чтобы открыть.",
    ),
    "zh": (
        "🌍 3D 天文观测台 • {flag} {city}",
        "实时探索日–地–月 3D 系统（月面照明 {illum}%）及全球新月可见度预测图。点击立即进入 3D 观测台。",
    ),
    "ja": (
        "🌍 3D 天文観測所 • {flag} {city}",
        "太陽・地球・月のリアルタイム3D軌道（輝面比 {illum}%）と世界の新月可視マップを探索できます。タップして3D観測所を開く。",
    ),
    "ko": (
        "🌍 3D 천문 관측소 • {flag} {city}",
        "태양–지구–달 실시간 3D 시스템(조명률 {illum}%)과 전 세계 초승달 가시성 지도를 탐색하세요. 탭하여 3D 관측소 열기.",
    ),
}


def observatory_3d_notification(lang: str, flag: str, city: str, illum: float | str) -> tuple[str, str]:
    l = (lang or "fr").lower()[:2]
    tpl_t, tpl_b = _OBSERVATORY_3D_I18N.get(l, _OBSERVATORY_3D_I18N["en"])
    return tpl_t.format(flag=flag, city=city), tpl_b.format(city=city, illum=illum)
    t = _DIAG_T[lang]
    sen = res.get("sentinel") or {}
    counts = res.get("counts") or {}
    cname = res.get("country_name") or ""
    regs = res.get("regions") or []
    worst_name = regs[-1].get("best_locality", "") if regs else sen.get("name", "")
    rl = res.get("rule_level")
    if rl == "bad":
        res["rule_title"] = t["rule_imp_title"].format(country=cname)
        res["rule_text"] = t["rule_imp_text"].format(sen=sen.get("name", ""), reg=sen.get("region", ""))
    elif counts.get("naked_eye", 0) == counts.get("total", -1) and counts.get("total", 0) > 0:
        res["rule_title"] = t["rule_all_title"].format(country=cname)
        res["rule_text"] = t["rule_all_text"].format(total=counts.get("total", 0), sen=sen.get("name", ""), worst=worst_name)
    else:
        res["rule_title"] = t["rule_var_title"].format(country=cname)
        res["rule_text"] = t["rule_var_text"].format(
            sen=sen.get("name", ""),
            reg=sen.get("region", ""),
            v=sen.get("odeh_v") if sen.get("odeh_v") is not None else "—",
            ne=counts.get("naked_eye", 0),
            nep=counts.get("naked_eye_possible", 0),
            opt=counts.get("optical_only", 0),
            nv=counts.get("not_visible", 0),
        )
    return res


_PRAYER_SHIFT_I18N: dict[str, tuple[str, str]] = {
    "fr": (
        "🕌 Horaires de prière modifiés • {flag} {city}",
        "Les heures de prière ont changé à {city} ({changes}). Entrez dans l'application pour voir les nouveaux horaires et télécharger votre PDF.",
    ),
    "en": (
        "🕌 Prayer Times Updated • {flag} {city}",
        "Prayer times have shifted in {city} ({changes}). Open WeerWi for full details and download your colorful PDF schedule.",
    ),
    "ar": (
        "🕌 تحديث مواقيت الصلاة • {flag} {city}",
        "تغيرت مواقيت الصلاة في {city} ({changes}). افتح تطبيق WeerWi لعرض التفاصيل الكاملة وتحميل جدول الصلاة PDF.",
    ),
    "es": (
        "🕌 Horarios de oración actualizados • {flag} {city}",
        "Los horarios de oración han cambiado en {city} ({changes}). Entra en WeerWi para ver los detalles y descargar tu PDF.",
    ),
    "pt": (
        "🕌 Horários de oração atualizados • {flag} {city}",
        "Os horários de oração mudaram em {city} ({changes}). Abra o WeerWi para ver os detalhes e baixar seu PDF colorido.",
    ),
    "de": (
        "🕌 Gebetszeiten geändert • {flag} {city}",
        "Die Gebetszeiten in {city} haben sich geändert ({changes}). Öffnen Sie WeerWi für Details und den PDF-Download.",
    ),
    "it": (
        "🕌 Orari di preghiera aggiornati • {flag} {city}",
        "Gli orari di preghiera sono cambiati a {city} ({changes}). Apri WeerWi per i dettagli e scarica il PDF colorato.",
    ),
    "tr": (
        "🕌 Namaz Vakitleri Değişti • {flag} {city}",
        "{city} için namaz vakitleri güncellendi ({changes}). Detaylar ve renkli PDF takvim için WeerWi’yi açın.",
    ),
    "id": (
        "🕌 Jadwal Salat Berubah • {flag} {city}",
        "Waktu salat telah berubah di {city} ({changes}). Buka WeerWi untuk detail lengkap dan unduh jadwal PDF berwarna.",
    ),
    "ru": (
        "🕌 Время намаза изменилось • {flag} {city}",
        "Время молитв в {city} обновилось ({changes}). Откройте WeerWi для подробностей и скачайте цветной PDF.",
    ),
    "zh": (
        "🕌 礼拜时间已更新 • {flag} {city}",
        "{city} 的礼拜时间已发生变化（{changes}）。打开 WeerWi 查看详情并下载彩色 PDF 时刻表。",
    ),
    "ja": (
        "🕌 礼拝時刻が変更されました • {flag} {city}",
        "{city} の礼拝時刻が変化しました（{changes}）。WeerWiを開いて詳細の確認とPDFダウンロードを行ってください。",
    ),
    "ko": (
        "🕌 예배 시간이 변경되었습니다 • {flag} {city}",
        "{city}의 예배 시간이 변경되었습니다({changes}). WeerWi에서 자세히 확인하고 컬러 PDF를 다운로드하세요.",
    ),
}


def prayer_shift_notification(lang: str, flag: str, city: str, changes: str) -> tuple[str, str]:
    l = (lang or "fr").lower()[:2]
    tpl_t, tpl_b = _PRAYER_SHIFT_I18N.get(l, _PRAYER_SHIFT_I18N["en"])
    return tpl_t.format(flag=flag, city=city), tpl_b.format(city=city, changes=changes)


_OBSERVATORY_3D_I18N: dict[str, tuple[str, str]] = {
    "fr": (
        "🌍 Observatoire Astronomique 3D • {flag} {city}",
        "Explorez en 3D le système Soleil–Terre–Lune en direct ({illum}% éclairée) et les zones mondiales de visibilité du croissant (Ramadan, Chawwal, Dhul Hijja). Appuyez pour ouvrir l'Observatoire 3D.",
    ),
    "en": (
        "🌍 3D Astronomical Observatory • {flag} {city}",
        "Explore the live 3D Sun–Earth–Moon system ({illum}% illuminated) and global crescent visibility zones (Ramadan, Shawwal, Dhul Hijjah). Tap to launch the 3D Observatory.",
    ),
    "ar": (
        "🌍 المرصد الفلكي ثلاثي الأبعاد • {flag} {city}",
        "استكشف نظام الشمس والأرض والقمر ثلاثي الأبعاد مباشرة ({illum}% مضاء) وخرائط رؤية الهلال عالمياً (رمضان، شوال، ذو الحجة). اضغط لفتح المرصد 3D.",
    ),
    "es": (
        "🌍 Observatorio Astronómico 3D • {flag} {city}",
        "Explora en 3D el sistema Sol–Tierra–Luna ({illum}% iluminada) y las zonas mundiales de visibilidad del creciente. Toca para abrir el Observatorio 3D.",
    ),
    "pt": (
        "🌍 Observatório Astronómico 3D • {flag} {city}",
        "Explore em 3D o sistema Sol–Terra–Lua ({illum}% iluminada) e as zonas mundiais de visibilidade do crescente. Toque para abrir o Observatório 3D.",
    ),
    "de": (
        "🌍 Astronomisches 3D-Observatorium • {flag} {city}",
        "Erkunden Sie das Sonne–Erde–Mond-System in 3D ({illum}% beleuchtet) sowie weltweite Mondsichel-Sichtbarkeitszonen. Tippen zum Öffnen.",
    ),
    "it": (
        "🌍 Osservatorio Astronomico 3D • {flag} {city}",
        "Esplora in 3D il sistema Sole–Terra–Luna ({illum}% illuminata) e le zone mondiali di visibilità della falce lunare. Tocca per aprire.",
    ),
    "tr": (
        "🌍 3B Astronomi Gözlemevi • {flag} {city}",
        "Güneş–Dünya–Ay sistemini ({illum}% aydınlık) ve dünya genelinde hilal görünürlük bölgelerini 3 boyutlu keşfedin. Açmak için dokunun.",
    ),
    "id": (
        "🌍 Observatorium Astronomi 3D • {flag} {city}",
        "Jelajahi sistem Matahari–Bumi–Bulan secara 3D ({illum}% bercahaya) dan peta visibilitas hilal dunia. Ketuk untuk membuka Observatorium 3D.",
    ),
    "ru": (
        "🌍 Астрономическая 3D-обсерватория • {flag} {city}",
        "Исследуйте систему Солнце–Земля–Луна в 3D ({illum}% освещено) и мировые зоны видимости серпа Луны. Нажмите, чтобы открыть.",
    ),
    "zh": (
        "🌍 3D 天文观测台 • {flag} {city}",
        "实时探索日–地–月 3D 系统（月面照明 {illum}%）及全球新月可见度预测图。点击立即进入 3D 观测台。",
    ),
    "ja": (
        "🌍 3D 天文観測所 • {flag} {city}",
        "太陽・地球・月のリアルタイム3D軌道（輝面比 {illum}%）と世界の新月可視マップを探索できます。タップして3D観測所を開く。",
    ),
    "ko": (
        "🌍 3D 천문 관측소 • {flag} {city}",
        "태양–지구–달 실시간 3D 시스템(조명률 {illum}%)과 전 세계 초승달 가시성 지도를 탐색하세요. 탭하여 3D 관측소 열기.",
    ),
}


def observatory_3d_notification(lang: str, flag: str, city: str, illum: float | str) -> tuple[str, str]:
    l = (lang or "fr").lower()[:2]
    tpl_t, tpl_b = _OBSERVATORY_3D_I18N.get(l, _OBSERVATORY_3D_I18N["en"])
    return tpl_t.format(flag=flag, city=city), tpl_b.format(city=city, illum=illum)
