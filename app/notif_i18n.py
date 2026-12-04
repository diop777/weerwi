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
