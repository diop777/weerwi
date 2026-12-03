"""
Catalogue mondial complet des pays sur les 5 continents (Afrique, Europe, Asie, Amériques, Océanie)
pour WeerWi — Observatoire Scientifique Mondial du Croissant Lunaire.

Format compact de chaque entrée pays :
(code, name_fr, name_en, flag, dial, continent, lang, tz, regions)
où regions = [(region_name, [(city_name, city_type, lat, lon), ...]), ...]
"""

CONTINENTS = {
    "AF": {"fr": "Afrique", "en": "Africa", "icon": "🌍"},
    "EU": {"fr": "Europe", "en": "Europe", "icon": "🌍"},
    "AS": {"fr": "Asie", "en": "Asia", "icon": "🌏"},
    "AM": {"fr": "Amériques", "en": "Americas", "icon": "🌎"},
    "OC": {"fr": "Océanie", "en": "Oceania", "icon": "🌏"},
}

# Métadonnées (indicatif, continent, langue, nom EN) pour les 16 pays d'Afrique de l'Ouest déjà détaillés dans astro.py
WEST_AFRICA_META = {
    "SN": ("Sénégal", "Senegal", "🇸🇳", "+221", "AF", "fr"),
    "ML": ("Mali", "Mali", "🇲🇱", "+223", "AF", "fr"),
    "GM": ("Gambie", "Gambia", "🇬🇲", "+220", "AF", "en"),
    "MR": ("Mauritanie", "Mauritania", "🇲🇷", "+222", "AF", "fr"),
    "GN": ("Guinée", "Guinea", "🇬🇳", "+224", "AF", "fr"),
    "CI": ("Côte d'Ivoire", "Ivory Coast", "🇨🇮", "+225", "AF", "fr"),
    "BF": ("Burkina Faso", "Burkina Faso", "🇧🇫", "+226", "AF", "fr"),
    "NE": ("Niger", "Niger", "🇳🇪", "+227", "AF", "fr"),
    "TG": ("Togo", "Togo", "🇹🇬", "+228", "AF", "fr"),
    "BJ": ("Bénin", "Benin", "🇧🇯", "+229", "AF", "fr"),
    "GW": ("Guinée-Bissau", "Guinea-Bissau", "🇬🇼", "+245", "AF", "fr"),
    "CV": ("Cap-Vert", "Cape Verde", "🇨🇻", "+238", "AF", "fr"),
    "GH": ("Ghana", "Ghana", "🇬🇭", "+233", "AF", "en"),
    "NG": ("Nigeria", "Nigeria", "🇳🇬", "+234", "AF", "en"),
    "SL": ("Sierra Leone", "Sierra Leone", "🇸🇱", "+232", "AF", "en"),
    "LR": ("Liberia", "Liberia", "🇱🇷", "+231", "AF", "en"),
}

# Tous les autres pays du monde répartis sur les 5 continents (179 pays supplémentaires -> 195 pays au total)
# Tuple: (code, name_fr, name_en, flag, dial, continent, lang, tz, [(region, [(name, type, lat, lon), ...]), ...])
EXTRA_WORLD_COUNTRIES = [
    # ═══════════════════════════ AFRIQUE (38 autres pays -> 54 pays africains) ═══════════════════════════
    ("MA", "Maroc", "Morocco", "🇲🇦", "+212", "AF", "fr", 1, [
        ("Nord & Atlantique", [("Rabat", "Capitale", 34.0209, -6.8416), ("Casablanca", "Métropole", 33.5731, -7.5898), ("Tanger", "Nord", 35.7595, -5.8340), ("Fès", "Cité historique", 34.0331, -5.0003)]),
        ("Sud & Sahara", [("Marrakech", "Centre", 31.6295, -7.9811), ("Agadir", "Sud-Ouest côtier", 30.4278, -9.5981), ("Dakhla", "Extrême Sud-Ouest", 23.6848, -15.9580)]),
    ]),
    ("DZ", "Algérie", "Algeria", "🇩🇿", "+213", "AF", "fr", 1, [
        ("Nord & Littoral", [("Alger", "Capitale", 36.7538, 3.0588), ("Oran", "Ouest côtier", 35.6969, -0.6331), ("Constantine", "Est", 36.3650, 6.6147)]),
        ("Sahara", [("Tindouf", "Extrême Sud-Ouest", 27.6711, -8.1474), ("Tamanrasset", "Hoggar", 22.7850, 5.5228)]),
    ]),
    ("TN", "Tunisie", "Tunisia", "🇹🇳", "+216", "AF", "fr", 1, [
        ("Nord & Centre", [("Tunis", "Capitale", 36.8065, 10.1815), ("Kairouan", "Cité religieuse", 35.6781, 10.0963), ("Sfax", "Côte Est", 34.7406, 10.7603)]),
        ("Sud", [("Tozeur", "Sud-Ouest", 33.9197, 8.1335), ("Djerba", "Sud-Est", 33.8076, 10.8451)]),
    ]),
    ("LY", "Libye", "Libya", "🇱🇾", "+218", "AF", "en", 2, [
        ("Tripolitaine & Cyrénaïque", [("Tripoli", "Capitale", 32.8872, 13.1913), ("Benghazi", "Est", 32.1167, 20.0667), ("Sabha", "Sud", 27.0377, 14.4283)]),
    ]),
    ("EG", "Égypte", "Egypt", "🇪🇬", "+20", "AF", "en", 2, [
        ("Delta & Nil", [("Le Caire", "Capitale", 30.0444, 31.2357), ("Alexandrie", "Nord-Ouest", 31.2001, 29.9187)]),
        ("Haute-Égypte", [("Louxor", "Sud", 25.6872, 32.6396), ("Assouan", "Extrême Sud", 24.0889, 32.8998)]),
    ]),
    ("SD", "Soudan", "Sudan", "🇸🇩", "+249", "AF", "en", 2, [
        ("Nil & Darfour", [("Khartoum", "Capitale", 15.5007, 32.5599), ("El Fasher", "Ouest", 13.6279, 25.3494), ("Port-Soudan", "Mer Rouge", 19.6158, 37.2164)]),
    ]),
    ("SS", "Soudan du Sud", "South Sudan", "🇸🇸", "+211", "AF", "en", 2, [
        ("Équatoria", [("Djouba", "Capitale", 4.8594, 31.5713), ("Wau", "Nord-Ouest", 7.7029, 27.9953)]),
    ]),
    ("TD", "Tchad", "Chad", "🇹🇩", "+235", "AF", "fr", 1, [
        ("Ouest & Centre", [("N'Djamena", "Capitale", 12.1348, 15.0557), ("Moundou", "Sud-Ouest", 8.5667, 16.0833), ("Abéché", "Est", 13.8292, 20.8324)]),
    ]),
    ("CM", "Cameroun", "Cameroon", "🇨🇲", "+237", "AF", "fr", 1, [
        ("Littoral & Centre", [("Douala", "Métropole côtière", 4.0511, 9.7679), ("Yaoundé", "Capitale", 3.8480, 11.5021)]),
        ("Grand Nord", [("Garoua", "Nord", 9.3014, 13.3977), ("Maroua", "Extrême-Nord", 10.5910, 14.3159)]),
    ]),
    ("CF", "République centrafricaine", "Central African Republic", "🇨🇫", "+236", "AF", "fr", 1, [
        ("Oubangui", [("Bangui", "Capitale", 4.3947, 18.5582), ("Berbérati", "Sud-Ouest", 4.2612, 15.7922)]),
    ]),
    ("GA", "Gabon", "Gabon", "🇬🇦", "+241", "AF", "fr", 1, [
        ("Estuaire & Littoral", [("Libreville", "Capitale", 0.4162, 9.4673), ("Port-Gentil", "Ouest côtier", -0.7193, 8.7815)]),
    ]),
    ("GQ", "Guinée équatoriale", "Equatorial Guinea", "🇬🇶", "+240", "AF", "fr", 1, [
        ("Bioko & Río Muni", [("Malabo", "Capitale", 3.7504, 8.7371), ("Bata", "Littoral", 1.8639, 9.7658)]),
    ]),
    ("CG", "Congo-Brazzaville", "Republic of the Congo", "🇨🇬", "+242", "AF", "fr", 1, [
        ("Pool & Kouilou", [("Brazzaville", "Capitale", -4.2634, 15.2429), ("Pointe-Noire", "Côte Atlantique", -4.7761, 11.8635)]),
    ]),
    ("CD", "RD Congo", "DR Congo", "🇨🇩", "+243", "AF", "fr", 1, [
        ("Ouest & Kongo", [("Kinshasa", "Capitale", -4.4419, 15.2663), ("Matadi", "Ouest", -5.8167, 13.4500)]),
        ("Est & Katanga", [("Lubumbashi", "Sud-Est", -11.6876, 27.5026), ("Goma", "Nord-Kivu", -1.6585, 29.2205)]),
    ]),
    ("ST", "Sao Tomé-et-Principe", "São Tomé and Príncipe", "🇸🇹", "+239", "AF", "fr", 0, [
        ("Archipel", [("São Tomé", "Capitale", 0.3365, 6.7273)]),
    ]),
    ("AO", "Angola", "Angola", "🇦🇴", "+244", "AF", "en", 1, [
        ("Littoral", [("Luanda", "Capitale", -8.8390, 13.2894), ("Lobito", "Centre-Ouest", -12.3598, 13.5360), ("Namibe", "Sud-Ouest", -15.1961, 12.1522)]),
    ]),
    ("NA", "Namibie", "Namibia", "🇳🇦", "+264", "AF", "en", 2, [
        ("Centre & Côte", [("Windhoek", "Capitale", -22.5609, 17.0658), ("Walvis Bay", "Côte Ouest", -22.9576, 14.5053)]),
    ]),
    ("ZA", "Afrique du Sud", "South Africa", "🇿🇦", "+27", "AF", "en", 2, [
        ("Cap & Ouest", [("Le Cap (Cape Town)", "Sud-Ouest", -33.9249, 18.4241), ("Johannesburg", "Gauteng", -26.2041, 28.0473), ("Pretoria", "Capitale", -25.7479, 28.2293), ("Durban", "Côte Est", -29.8587, 31.0218)]),
    ]),
    ("BW", "Botswana", "Botswana", "🇧🇼", "+267", "AF", "en", 2, [
        ("Sud-Est", [("Gaborone", "Capitale", -24.6282, 25.9231), ("Maun", "Nord-Ouest", -19.9953, 23.4181)]),
    ]),
    ("ZW", "Zimbabwe", "Zimbabwe", "🇿🇼", "+263", "AF", "en", 2, [
        ("Mashonaland", [("Harare", "Capitale", -17.8252, 31.0335), ("Bulawayo", "Sud-Ouest", -20.1325, 28.6265)]),
    ]),
    ("ZM", "Zambie", "Zambia", "🇿🇲", "+260", "AF", "en", 2, [
        ("Lusaka & Copperbelt", [("Lusaka", "Capitale", -15.3875, 28.3228), ("Livingstone", "Sud-Ouest", -17.8419, 25.8543)]),
    ]),
    ("MW", "Malawi", "Malawi", "🇲🇼", "+265", "AF", "en", 2, [
        ("Centre & Sud", [("Lilongwe", "Capitale", -13.9626, 33.7741), ("Blantyre", "Sud", -15.7861, 35.0058)]),
    ]),
    ("MZ", "Mozambique", "Mozambique", "🇲🇿", "+258", "AF", "en", 2, [
        ("Sud & Nord", [("Maputo", "Capitale", -25.9692, 32.5732), ("Beira", "Centre", -19.8436, 34.8389)]),
    ]),
    ("LS", "Lesotho", "Lesotho", "🇱🇸", "+266", "AF", "en", 2, [
        ("Maseru", [("Maseru", "Capitale", -29.3167, 27.4833)]),
    ]),
    ("SZ", "Eswatini", "Eswatini", "🇸🇿", "+268", "AF", "en", 2, [
        ("Hhohho", [("Mbabane", "Capitale", -26.3054, 31.1367)]),
    ]),
    ("MG", "Madagascar", "Madagascar", "🇲🇬", "+261", "AF", "fr", 3, [
        ("Hauts Plateaux & Côte", [("Antananarivo", "Capitale", -18.8792, 47.5079), ("Mahajanga", "Nord-Ouest", -15.7167, 46.3167), ("Toliara", "Sud-Ouest", -23.3500, 43.6667)]),
    ]),
    ("KM", "Comores", "Comoros", "🇰🇲", "+269", "AF", "fr", 3, [
        ("Grande Comore", [("Moroni", "Capitale", -11.7172, 43.2473)]),
    ]),
    ("MU", "Maurice", "Mauritius", "🇲🇺", "+230", "AF", "fr", 4, [
        ("Port-Louis", [("Port-Louis", "Capitale", -20.1609, 57.5012)]),
    ]),
    ("SC", "Seychelles", "Seychelles", "🇸🇨", "+248", "AF", "fr", 4, [
        ("Mahé", [("Victoria", "Capitale", -4.6191, 55.4513)]),
    ]),
    ("ET", "Éthiopie", "Ethiopia", "🇪🇹", "+251", "AF", "en", 3, [
        ("Plateaux", [("Addis-Abeba", "Capitale", 9.0320, 38.7469), ("Harar", "Cité historique", 9.3139, 42.1182)]),
    ]),
    ("ER", "Érythrée", "Eritrea", "🇪🇷", "+291", "AF", "en", 3, [
        ("Maekel", [("Asmara", "Capitale", 15.3229, 38.9251)]),
    ]),
    ("DJ", "Djibouti", "Djibouti", "🇩🇯", "+253", "AF", "fr", 3, [
        ("Golfe de Tadjoura", [("Djibouti", "Capitale", 11.8251, 42.5903)]),
    ]),
    ("SO", "Somalie", "Somalia", "🇸🇴", "+252", "AF", "en", 3, [
        ("Banaadir", [("Mogadiscio", "Capitale", 2.0469, 45.3182), ("Hargeisa", "Nord-Ouest", 9.5600, 44.0650)]),
    ]),
    ("KE", "Kenya", "Kenya", "🇰🇪", "+254", "AF", "en", 3, [
        ("Centre & Côte", [("Nairobi", "Capitale", -1.2921, 36.8219), ("Mombasa", "Côte Océan Indien", -4.0435, 39.6682)]),
    ]),
    ("TZ", "Tanzanie", "Tanzania", "🇹🇿", "+255", "AF", "en", 3, [
        ("Côte & Intérieur", [("Dodoma", "Capitale", -6.1630, 35.7516), ("Dar es Salaam", "Métropole", -6.7924, 39.2083), ("Zanzibar", "Archipel", -6.1659, 39.2026)]),
    ]),
    ("UG", "Ouganda", "Uganda", "🇺🇬", "+256", "AF", "en", 3, [
        ("Lac Victoria", [("Kampala", "Capitale", 0.3476, 32.5825)]),
    ]),
    ("RW", "Rwanda", "Rwanda", "🇷🇼", "+250", "AF", "fr", 2, [
        ("Kigali", [("Kigali", "Capitale", -1.9441, 30.0619)]),
    ]),
    ("BI", "Burundi", "Burundi", "🇧🇮", "+257", "AF", "fr", 2, [
        ("Lac Tanganyika", [("Bujumbura", "Métropole", -3.3614, 29.3599), ("Gitega", "Capitale", -3.4271, 29.9246)]),
    ]),

    # ═══════════════════════════ EUROPE (44 pays) ═══════════════════════════
    ("FR", "France", "France", "🇫🇷", "+33", "EU", "fr", 1, [
        ("Île-de-France & Nord", [("Paris", "Capitale", 48.8566, 2.3522), ("Lille", "Nord", 50.6292, 3.0573)]),
        ("Ouest & Sud", [("Brest", "Extrême Ouest", 48.3904, -4.4861), ("Bordeaux", "Sud-Ouest", 44.8378, -0.5792), ("Marseille", "Méditerranée", 43.2965, 5.3698), ("Lyon", "Centre-Est", 45.7640, 4.8357)]),
    ]),
    ("ES", "Espagne", "Spain", "🇪🇸", "+34", "EU", "en", 1, [
        ("Péninsule & Canaries", [("Madrid", "Capitale", 40.4168, -3.7038), ("Séville", "Andalousie", 37.3891, -5.9845), ("Barcelone", "Nord-Est", 41.3874, 2.1686), ("Las Palmas (Canaries)", "Îles Canaries", 28.1235, -15.4363)]),
    ]),
    ("PT", "Portugal", "Portugal", "🇵🇹", "+351", "EU", "en", 0, [
        ("Atlantique & Açores", [("Lisbonne", "Capitale", 38.7223, -9.1393), ("Faro", "Algarve (Sud)", 37.0194, -7.9322), ("Ponta Delgada (Açores)", "Extrême Ouest", 37.7412, -25.6756)]),
    ]),
    ("GB", "Royaume-Uni", "United Kingdom", "🇬🇧", "+44", "EU", "en", 0, [
        ("Angleterre & Écosse", [("Londres", "Capitale", 51.5072, -0.1276), ("Birmingham", "Midlands", 52.4862, -1.8904), ("Manchester", "Nord-Ouest", 53.4808, -2.2426), ("Édimbourg", "Écosse", 55.9533, -3.1883)]),
    ]),
    ("IE", "Irlande", "Ireland", "🇮🇪", "+353", "EU", "en", 0, [
        ("Leinster & Munster", [("Dublin", "Capitale", 53.3498, -6.2603), ("Cork", "Sud-Ouest", 51.8985, -8.4756)]),
    ]),
    ("BE", "Belgique", "Belgium", "🇧🇪", "+32", "EU", "fr", 1, [
        ("Bruxelles & Wallonie", [("Bruxelles", "Capitale", 50.8503, 4.3517), ("Anvers", "Flandre", 51.2194, 4.4025), ("Liège", "Wallonie", 50.6326, 5.5797)]),
    ]),
    ("NL", "Pays-Bas", "Netherlands", "🇳🇱", "+31", "EU", "en", 1, [
        ("Hollande", [("Amsterdam", "Capitale", 52.3676, 4.9041), ("Rotterdam", "Ouest", 51.9244, 4.4777)]),
    ]),
    ("LU", "Luxembourg", "Luxembourg", "🇱🇺", "+352", "EU", "fr", 1, [
        ("Luxembourg", [("Luxembourg", "Capitale", 49.6116, 6.1319)]),
    ]),
    ("CH", "Suisse", "Switzerland", "🇨🇭", "+41", "EU", "fr", 1, [
        ("Romandie & Alémanique", [("Genève", "Ouest", 46.2044, 6.1432), ("Berne", "Capitale", 46.9480, 7.4474), ("Zurich", "Nord", 47.3769, 8.5417)]),
    ]),
    ("DE", "Allemagne", "Germany", "🇩🇪", "+49", "EU", "en", 1, [
        ("Centre & Ouest", [("Berlin", "Capitale", 52.5200, 13.4050), ("Francfort", "Centre-Ouest", 50.1109, 8.6821), ("Munich", "Bavière", 48.1351, 11.5820), ("Cologne", "Rhénanie", 50.9375, 6.9603)]),
    ]),
    ("IT", "Italie", "Italy", "🇮🇹", "+39", "EU", "en", 1, [
        ("Péninsule & Sicile", [("Rome", "Capitale", 41.9028, 12.4964), ("Milan", "Nord", 45.4642, 9.1900), ("Palerme", "Sicile (Sud)", 38.1157, 13.3615)]),
    ]),
    ("AT", "Autriche", "Austria", "🇦🇹", "+43", "EU", "en", 1, [
        ("Vienne", [("Vienne", "Capitale", 48.2082, 16.3738)]),
    ]),
    ("PL", "Pologne", "Poland", "🇵🇱", "+48", "EU", "en", 1, [
        ("Mazovie", [("Varsovie", "Capitale", 52.2297, 21.0122), ("Cracovie", "Sud", 50.0647, 19.9450)]),
    ]),
    ("CZ", "Tchéquie", "Czech Republic", "🇨🇿", "+420", "EU", "en", 1, [
        ("Bohême", [("Prague", "Capitale", 50.0755, 14.4378)]),
    ]),
    ("SK", "Slovaquie", "Slovakia", "🇸🇰", "+421", "EU", "en", 1, [
        ("Bratislava", [("Bratislava", "Capitale", 48.1486, 17.1077)]),
    ]),
    ("HU", "Hongrie", "Hungary", "🇭🇺", "+36", "EU", "en", 1, [
        ("Danube", [("Budapest", "Capitale", 47.4979, 19.0402)]),
    ]),
    ("RO", "Roumanie", "Romania", "🇷🇴", "+40", "EU", "en", 2, [
        ("Valachie", [("Bucarest", "Capitale", 44.4268, 26.1025)]),
    ]),
    ("BG", "Bulgarie", "Bulgaria", "🇧🇬", "+359", "EU", "en", 2, [
        ("Sofia", [("Sofia", "Capitale", 42.6977, 23.3219)]),
    ]),
    ("GR", "Grèce", "Greece", "🇬🇷", "+30", "EU", "en", 2, [
        ("Attique & Crète", [("Athènes", "Capitale", 37.9838, 23.7275), ("Héraklion", "Crète (Sud)", 35.3387, 25.1442)]),
    ]),
    ("CY", "Chypre", "Cyprus", "🇨🇾", "+357", "EU", "en", 2, [
        ("Nicosie", [("Nicosie", "Capitale", 35.1856, 33.3823)]),
    ]),
    ("MT", "Malte", "Malta", "🇲🇹", "+356", "EU", "en", 1, [
        ("Malte", [("La Valette", "Capitale", 35.8989, 14.5146)]),
    ]),
    ("SE", "Suède", "Sweden", "🇸🇪", "+46", "EU", "en", 1, [
        ("Stockholm & Scanie", [("Stockholm", "Capitale", 59.3293, 18.0686), ("Malmö", "Sud", 55.6050, 13.0038)]),
    ]),
    ("NO", "Norvège", "Norway", "🇳🇴", "+47", "EU", "en", 1, [
        ("Oslo", [("Oslo", "Capitale", 59.9139, 10.7522)]),
    ]),
    ("DK", "Danemark", "Denmark", "🇩🇰", "+45", "EU", "en", 1, [
        ("Copenhague", [("Copenhague", "Capitale", 55.6761, 12.5683)]),
    ]),
    ("FI", "Finlande", "Finland", "🇫🇮", "+358", "EU", "en", 2, [
        ("Uusimaa", [("Helsinki", "Capitale", 60.1699, 24.9384)]),
    ]),
    ("IS", "Islande", "Iceland", "🇮🇸", "+354", "EU", "en", 0, [
        ("Reykjavik", [("Reykjavik", "Capitale", 64.1466, -21.9426)]),
    ]),
    ("RU", "Russie", "Russia", "🇷🇺", "+7", "EU", "en", 3, [
        ("Russie européenne", [("Moscou", "Capitale", 55.7558, 37.6173), ("Kazan", "Tatarstan", 55.7963, 49.1088), ("Grozny", "Caucase", 43.3189, 45.6981)]),
    ]),
    ("UA", "Ukraine", "Ukraine", "🇺🇦", "+380", "EU", "en", 2, [
        ("Kyiv", [("Kyiv", "Capitale", 50.4501, 30.5234)]),
    ]),
    ("BY", "Biélorussie", "Belarus", "🇧🇾", "+375", "EU", "en", 3, [
        ("Minsk", [("Minsk", "Capitale", 53.9006, 27.5590)]),
    ]),
    ("MD", "Moldavie", "Moldova", "🇲🇩", "+373", "EU", "en", 2, [
        ("Chisinau", [("Chișinău", "Capitale", 47.0105, 28.8638)]),
    ]),
    ("EE", "Estonie", "Estonia", "🇪🇪", "+372", "EU", "en", 2, [
        ("Harju", [("Tallinn", "Capitale", 59.4370, 24.7536)]),
    ]),
    ("LV", "Lettonie", "Latvia", "🇱🇻", "+371", "EU", "en", 2, [
        ("Riga", [("Riga", "Capitale", 56.9496, 24.1052)]),
    ]),
    ("LT", "Lituanie", "Lithuania", "🇱🇹", "+370", "EU", "en", 2, [
        ("Vilnius", [("Vilnius", "Capitale", 54.6872, 25.2797)]),
    ]),
    ("HR", "Croatie", "Croatia", "🇭🇷", "+385", "EU", "en", 1, [
        ("Zagreb", [("Zagreb", "Capitale", 45.8150, 15.9819)]),
    ]),
    ("SI", "Slovénie", "Slovenia", "🇸🇮", "+386", "EU", "en", 1, [
        ("Ljubljana", [("Ljubljana", "Capitale", 46.0569, 14.5058)]),
    ]),
    ("BA", "Bosnie-Herzégovine", "Bosnia and Herzegovina", "🇧🇦", "+387", "EU", "en", 1, [
        ("Sarajevo", [("Sarajevo", "Capitale", 43.8563, 18.4131)]),
    ]),
    ("RS", "Serbie", "Serbia", "🇷🇸", "+381", "EU", "en", 1, [
        ("Belgrade", [("Belgrade", "Capitale", 44.7866, 20.4489)]),
    ]),
    ("ME", "Monténégro", "Montenegro", "🇲🇪", "+382", "EU", "en", 1, [
        ("Podgorica", [("Podgorica", "Capitale", 42.4304, 19.2594)]),
    ]),
    ("MK", "Macédoine du Nord", "North Macedonia", "🇲🇰", "+389", "EU", "en", 1, [
        ("Skopje", [("Skopje", "Capitale", 41.9981, 21.4254)]),
    ]),
    ("AL", "Albanie", "Albania", "🇦🇱", "+355", "EU", "en", 1, [
        ("Tirana", [("Tirana", "Capitale", 41.3275, 19.8187)]),
    ]),
    ("AD", "Andorre", "Andorra", "🇦🇩", "+376", "EU", "fr", 1, [
        ("Andorre", [("Andorre-la-Vieille", "Capitale", 42.5063, 1.5218)]),
    ]),
    ("MC", "Monaco", "Monaco", "🇲🇨", "+377", "EU", "fr", 1, [
        ("Monaco", [("Monaco", "Capitale", 43.7384, 7.4246)]),
    ]),
    ("LI", "Liechtenstein", "Liechtenstein", "🇱🇮", "+423", "EU", "en", 1, [
        ("Vaduz", [("Vaduz", "Capitale", 47.1410, 9.5209)]),
    ]),
    ("SM", "Saint-Marin", "San Marino", "🇸🇲", "+378", "EU", "en", 1, [
        ("Saint-Marin", [("Saint-Marin", "Capitale", 43.9356, 12.4473)]),
    ]),

    # ═══════════════════════════ ASIE (48 pays) ═══════════════════════════
    ("SA", "Arabie saoudite", "Saudi Arabia", "🇸🇦", "+966", "AS", "en", 3, [
        ("Lieux Saints (Hedjaz)", [("La Mecque (Makkah)", "Cité religieuse", 21.4225, 39.8262), ("Médine (Al-Madinah)", "Cité religieuse", 24.4672, 39.6112), ("Djeddah", "Côte Ouest", 21.4858, 39.1925)]),
        ("Najd & Est", [("Riyad", "Capitale", 24.7136, 46.6753), ("Tumair (Observatoire)", "Observatoire", 25.7069, 45.8686), ("Dammam", "Golfe", 26.4207, 50.0888)]),
    ]),
    ("AE", "Émirats arabes unis", "United Arab Emirates", "🇦🇪", "+971", "AS", "en", 4, [
        ("Émirats", [("Abou Dabi", "Capitale", 24.4539, 54.3773), ("Dubaï", "Métropole", 25.2048, 55.2708)]),
    ]),
    ("QA", "Qatar", "Qatar", "🇶🇦", "+974", "AS", "en", 3, [
        ("Doha", [("Doha", "Capitale", 25.2854, 51.5310)]),
    ]),
    ("KW", "Koweït", "Kuwait", "🇰🇼", "+965", "AS", "en", 3, [
        ("Koweït", [("Koweït", "Capitale", 29.3759, 47.9774)]),
    ]),
    ("BH", "Bahreïn", "Bahrain", "🇧🇭", "+973", "AS", "en", 3, [
        ("Manama", [("Manama", "Capitale", 26.2285, 50.5860)]),
    ]),
    ("OM", "Oman", "Oman", "🇴🇲", "+968", "AS", "en", 4, [
        ("Mascate & Dhofar", [("Mascate", "Capitale", 23.5880, 58.3829), ("Salalah", "Sud", 17.0151, 54.0924)]),
    ]),
    ("YE", "Yémen", "Yemen", "🇾🇪", "+967", "AS", "en", 3, [
        ("Sanaa & Aden", [("Sanaa", "Capitale", 15.3694, 44.1910), ("Aden", "Sud côtier", 12.7855, 45.0187)]),
    ]),
    ("JO", "Jordanie", "Jordan", "🇯🇴", "+962", "AS", "en", 3, [
        ("Amman", [("Amman", "Capitale", 31.9454, 35.9284), ("Aqaba", "Sud", 29.5321, 35.0063)]),
    ]),
    ("PS", "Palestine", "Palestine", "🇵🇸", "+970", "AS", "en", 2, [
        ("Al-Quds", [("Jérusalem (Al-Quds)", "Cité religieuse", 31.7683, 35.2137), ("Ramallah", "Centre", 31.9038, 35.2034)]),
    ]),
    ("IL", "Israël", "Israel", "🇮🇱", "+972", "AS", "en", 2, [
        ("Côte", [("Tel Aviv", "Métropole", 32.0853, 34.7818)]),
    ]),
    ("LB", "Liban", "Lebanon", "🇱🇧", "+961", "AS", "fr", 2, [
        ("Beyrouth", [("Beyrouth", "Capitale", 33.8938, 35.5018)]),
    ]),
    ("SY", "Syrie", "Syria", "🇸🇾", "+963", "AS", "en", 3, [
        ("Damas", [("Damas", "Capitale", 33.5138, 36.2765), ("Alep", "Nord", 36.2021, 37.1343)]),
    ]),
    ("IQ", "Irak", "Iraq", "🇮🇶", "+964", "AS", "en", 3, [
        ("Mésopotamie", [("Bagdad", "Capitale", 33.3152, 44.3661), ("Bassora", "Sud", 30.5085, 47.7804)]),
    ]),
    ("IR", "Iran", "Iran", "🇮🇷", "+98", "AS", "en", 3.5, [
        ("Plateau iranien", [("Téhéran", "Capitale", 35.6892, 51.3890), ("Qom", "Cité religieuse", 34.6416, 50.8746), ("Chiraz", "Sud", 29.5918, 52.5837)]),
    ]),
    ("TR", "Turquie", "Turkey", "🇹🇷", "+90", "AS", "en", 3, [
        ("Marmara & Anatolie", [("Istanbul", "Métropole", 41.0082, 28.9784), ("Ankara", "Capitale", 39.9334, 32.8597), ("Izmir", "Ouest côtier", 38.4237, 27.1428), ("Antalya", "Sud", 36.8969, 30.7133)]),
    ]),
    ("PK", "Pakistan", "Pakistan", "🇵🇰", "+92", "AS", "en", 5, [
        ("Sindh & Pendjab", [("Karachi", "Sud-Ouest côtier", 24.8607, 67.0011), ("Islamabad", "Capitale", 33.6844, 73.0479), ("Lahore", "Pendjab", 31.5204, 74.3587), ("Quetta", "Baloutchistan", 30.1798, 66.9750)]),
    ]),
    ("IN", "Inde", "India", "🇮🇳", "+91", "AS", "en", 5.5, [
        ("Nord & Ouest", [("New Delhi", "Capitale", 28.6139, 77.2090), ("Mumbai", "Côte Ouest", 19.0760, 72.8777), ("Hyderabad", "Deccan", 17.3850, 78.4867), ("Thiruvananthapuram", "Extrême Sud", 8.5241, 76.9366)]),
    ]),
    ("BD", "Bangladesh", "Bangladesh", "🇧🇩", "+880", "AS", "en", 6, [
        ("Dhaka", [("Dhaka", "Capitale", 23.8103, 90.4125), ("Chittagong", "Sud-Est", 22.3569, 91.7832)]),
    ]),
    ("LK", "Sri Lanka", "Sri Lanka", "🇱🇰", "+94", "AS", "en", 5.5, [
        ("Ouest", [("Colombo", "Capitale", 6.9271, 79.8612)]),
    ]),
    ("MV", "Maldives", "Maldives", "🇲🇻", "+960", "AS", "en", 5, [
        ("Malé", [("Malé", "Capitale", 4.1755, 73.5093)]),
    ]),
    ("NP", "Népal", "Nepal", "🇳🇵", "+977", "AS", "en", 5.75, [
        ("Katmandou", [("Katmandou", "Capitale", 27.7172, 85.3240)]),
    ]),
    ("BT", "Bhoutan", "Bhutan", "🇧🇹", "+975", "AS", "en", 6, [
        ("Thimphou", [("Thimphou", "Capitale", 27.4728, 89.6393)]),
    ]),
    ("AF", "Afghanistan", "Afghanistan", "🇦🇫", "+93", "AS", "en", 4.5, [
        ("Kaboul", [("Kaboul", "Capitale", 34.5553, 69.2075), ("Hérat", "Ouest", 34.3529, 62.2040)]),
    ]),
    ("ID", "Indonésie", "Indonesia", "🇮🇩", "+62", "AS", "en", 7, [
        ("Sumatra & Java", [("Banda Aceh", "Extrême Ouest", 5.5483, 95.3238), ("Jakarta", "Capitale", -6.2088, 106.8456), ("Surabaya", "Java Est", -7.2575, 112.7521)]),
    ]),
    ("MY", "Malaisie", "Malaysia", "🇲🇾", "+60", "AS", "en", 8, [
        ("Péninsule", [("Kuala Lumpur", "Capitale", 3.1390, 101.6869), ("Penang", "Nord-Ouest", 5.4141, 100.3288)]),
    ]),
    ("BN", "Brunei", "Brunei", "🇧🇳", "+673", "AS", "en", 8, [
        ("Brunei", [("Bandar Seri Begawan", "Capitale", 4.9031, 114.9398)]),
    ]),
    ("SG", "Singapour", "Singapore", "🇸🇬", "+65", "AS", "en", 8, [
        ("Singapour", [("Singapour", "Capitale", 1.3521, 103.8198)]),
    ]),
    ("TH", "Thaïlande", "Thailand", "🇹🇭", "+66", "AS", "en", 7, [
        ("Centre & Sud", [("Bangkok", "Capitale", 13.7563, 100.5018), ("Phuket", "Sud-Ouest", 7.8804, 98.3923)]),
    ]),
    ("VN", "Vietnam", "Vietnam", "🇻🇳", "+84", "AS", "en", 7, [
        ("Nord & Sud", [("Hanoï", "Capitale", 21.0278, 105.8342), ("Hô Chi Minh-Ville", "Sud", 10.8231, 106.6297)]),
    ]),
    ("KH", "Cambodge", "Cambodia", "🇰🇭", "+855", "AS", "en", 7, [
        ("Phnom Penh", [("Phnom Penh", "Capitale", 11.5564, 104.9282)]),
    ]),
    ("LA", "Laos", "Laos", "🇱🇦", "+856", "AS", "en", 7, [
        ("Vientiane", [("Vientiane", "Capitale", 17.9757, 102.6331)]),
    ]),
    ("MM", "Myanmar", "Myanmar", "🇲🇲", "+95", "AS", "en", 6.5, [
        ("Yangon", [("Naypyidaw", "Capitale", 19.7633, 96.0785), ("Yangon", "Métropole", 16.8409, 96.1735)]),
    ]),
    ("PH", "Philippines", "Philippines", "🇵🇭", "+63", "AS", "en", 8, [
        ("Luçon & Mindanao", [("Manille", "Capitale", 14.5995, 120.9842), ("Davao", "Mindanao", 7.1907, 125.4553)]),
    ]),
    ("TL", "Timor oriental", "Timor-Leste", "🇹🇱", "+670", "AS", "en", 9, [
        ("Dili", [("Dili", "Capitale", -8.5569, 125.5603)]),
    ]),
    ("CN", "Chine", "China", "🇨🇳", "+86", "AS", "en", 8, [
        ("Est & Ouest", [("Pékin (Beijing)", "Capitale", 39.9042, 116.4074), ("Shanghai", "Côte Est", 31.2304, 121.4737), ("Kachgar", "Xinjiang (Ouest)", 39.4677, 75.9898)]),
    ]),
    ("JP", "Japon", "Japan", "🇯🇵", "+81", "AS", "en", 9, [
        ("Honshu & Kyushu", [("Tokyo", "Capitale", 35.6762, 139.6503), ("Osaka", "Kansai", 34.6937, 135.5023), ("Naha (Okinawa)", "Sud-Ouest", 26.2124, 127.6809)]),
    ]),
    ("KR", "Corée du Sud", "South Korea", "🇰🇷", "+82", "AS", "en", 9, [
        ("Séoul", [("Séoul", "Capitale", 37.5665, 126.9780), ("Busan", "Sud-Est", 35.1796, 129.0756)]),
    ]),
    ("KP", "Corée du Nord", "North Korea", "🇰🇵", "+850", "AS", "en", 9, [
        ("Pyongyang", [("Pyongyang", "Capitale", 39.0392, 125.7625)]),
    ]),
    ("MN", "Mongolie", "Mongolia", "🇲🇳", "+976", "AS", "en", 8, [
        ("Oulan-Bator", [("Oulan-Bator", "Capitale", 47.8864, 106.9057)]),
    ]),
    ("KZ", "Kazakhstan", "Kazakhstan", "🇰🇿", "+7", "AS", "en", 5, [
        ("Steppes", [("Astana", "Capitale", 51.1694, 71.4491), ("Almaty", "Sud-Est", 43.2220, 76.8512)]),
    ]),
    ("UZ", "Ouzbékistan", "Uzbekistan", "🇺🇿", "+998", "AS", "en", 5, [
        ("Transoxiane", [("Tachkent", "Capitale", 41.2995, 69.2401), ("Samarcande", "Cité historique", 39.6542, 66.9597)]),
    ]),
    ("TM", "Turkménistan", "Turkmenistan", "🇹🇲", "+993", "AS", "en", 5, [
        ("Achgabat", [("Achgabat", "Capitale", 37.9601, 58.3261)]),
    ]),
    ("KG", "Kirghizistan", "Kyrgyzstan", "🇰🇬", "+996", "AS", "en", 6, [
        ("Bichkek", [("Bichkek", "Capitale", 42.8746, 74.5698)]),
    ]),
    ("TJ", "Tadjikistan", "Tajikistan", "🇹🇯", "+992", "AS", "en", 5, [
        ("Douchanbé", [("Douchanbé", "Capitale", 38.5598, 68.7870)]),
    ]),
    ("AZ", "Azerbaïdjan", "Azerbaijan", "🇦🇿", "+994", "AS", "en", 4, [
        ("Bakou", [("Bakou", "Capitale", 40.4093, 49.8671)]),
    ]),
    ("AM", "Arménie", "Armenia", "🇦🇲", "+374", "AS", "en", 4, [
        ("Erevan", [("Erevan", "Capitale", 40.1792, 44.4991)]),
    ]),
    ("GE", "Géorgie", "Georgia", "🇬🇪", "+995", "AS", "en", 4, [
        ("Tbilissi", [("Tbilissi", "Capitale", 41.7151, 44.8271)]),
    ]),
    ("TW", "Taïwan", "Taiwan", "🇹🇼", "+886", "AS", "en", 8, [
        ("Taipei", [("Taipei", "Capitale", 25.0330, 121.5654)]),
    ]),

    # ═══════════════════════════ AMÉRIQUES (35 pays) ═══════════════════════════
    ("US", "États-Unis", "United States", "🇺🇸", "+1", "AM", "en", -5, [
        ("New York", [("New York", "Métropole", 40.7128, -74.0060, -5), ("Buffalo", "Nord", 42.8864, -78.8784, -5), ("Albany", "Capitale", 42.6526, -73.7562, -5)]),
        ("Washington D.C. & Virginie", [("Washington D.C.", "Capitale", 38.9072, -77.0369, -5), ("Virginia Beach", "Littoral", 36.8529, -75.9780, -5), ("Richmond", "Virginie", 37.5407, -77.4360, -5)]),
        ("Floride", [("Miami", "Sud", 25.7617, -80.1918, -5), ("Orlando", "Centre", 28.5383, -81.3792, -5), ("Tampa", "Côte Ouest", 27.9506, -82.4572, -5)]),
        ("Michigan & Grands Lacs", [("Dearborn", "Cité musulmane", 42.3223, -83.1763, -5), ("Detroit", "Métropole", 42.3314, -83.0458, -5), ("Ann Arbor", "Université", 42.2808, -83.7430, -5)]),
        ("Géorgie & Sud-Est", [("Atlanta", "Métropole", 33.7490, -84.3880, -5), ("Charlotte", "Caroline du Nord", 35.2271, -80.8431, -5)]),
        ("Illinois & Midwest", [("Chicago", "Métropole", 41.8781, -87.6298, -6), ("Springfield", "Capitale", 39.7817, -89.6501, -6)]),
        ("Texas", [("Houston", "Métropole", 29.7604, -95.3698, -6), ("Austin", "Capitale", 30.2672, -97.7431, -6), ("Dallas", "Nord", 32.7767, -96.7970, -6)]),
        ("Colorado & Rocheuses", [("Denver", "Rocheuses", 39.7392, -104.9903, -7), ("Phoenix", "Arizona", 33.4484, -112.0740, -7), ("Salt Lake City", "Utah", 40.7608, -111.8910, -7)]),
        ("Californie", [("Los Angeles", "Sud", 34.0522, -118.2437, -8), ("San Francisco", "Baie", 37.7749, -122.4194, -8), ("San Diego", "Sud-Ouest", 32.7157, -117.1611, -8)]),
        ("Washington & Nord-Ouest", [("Seattle", "Pacifique", 47.6062, -122.3321, -8), ("Portland", "Oregon", 45.5152, -122.6784, -8)]),
        ("Alaska", [("Anchorage", "Sud", 61.2181, -149.9003, -9), ("Fairbanks", "Centre", 64.8378, -147.7164, -9)]),
        ("Hawaï", [("Honolulu", "Pacifique Ouest", 21.3069, -157.8583, -10), ("Kahului (Maui)", "Îles", 20.8893, -156.4729, -10)]),
    ]),
    ("CA", "Canada", "Canada", "🇨🇦", "+1", "AM", "fr", -5, [
        ("Québec", [("Montréal", "Métropole", 45.5017, -73.5673, -5), ("Québec", "Capitale", 46.8139, -71.2080, -5)]),
        ("Ontario", [("Ottawa", "Capitale", 45.4215, -75.6972, -5), ("Toronto", "Métropole", 43.6532, -79.3832, -5)]),
        ("Colombie-Britannique", [("Vancouver", "Côte Pacifique", 49.2827, -123.1207, -8), ("Victoria", "Île", 48.4284, -123.3656, -8)]),
    ]),
    ("MX", "Mexique", "Mexico", "🇲🇽", "+52", "AM", "en", -6, [
        ("Centre", [("Mexico", "Capitale", 19.4326, -99.1332, -6), ("Acapulco", "Sud-Ouest", 16.8531, -99.8237, -6)]),
        ("Basse-Californie", [("La Paz", "Ouest Pacifique", 24.1426, -110.3128, -7), ("Tijuana", "Nord-Ouest", 32.5149, -117.0382, -8)]),
    ]),
    ("GT", "Guatemala", "Guatemala", "🇬🇹", "+502", "AM", "en", -6, [
        ("Guatemala", [("Guatemala", "Capitale", 14.6349, -90.5069)]),
    ]),
    ("BZ", "Belize", "Belize", "🇧🇿", "+501", "AM", "en", -6, [
        ("Belmopan", [("Belmopan", "Capitale", 17.2510, -88.7590)]),
    ]),
    ("HN", "Honduras", "Honduras", "🇭🇳", "+504", "AM", "en", -6, [
        ("Tegucigalpa", [("Tegucigalpa", "Capitale", 14.0723, -87.1921)]),
    ]),
    ("SV", "Salvador", "El Salvador", "🇸🇻", "+503", "AM", "en", -6, [
        ("San Salvador", [("San Salvador", "Capitale", 13.6929, -89.2182)]),
    ]),
    ("NI", "Nicaragua", "Nicaragua", "🇳🇮", "+505", "AM", "en", -6, [
        ("Managua", [("Managua", "Capitale", 12.1150, -86.2362)]),
    ]),
    ("CR", "Costa Rica", "Costa Rica", "🇨🇷", "+506", "AM", "en", -6, [
        ("San José", [("San José", "Capitale", 9.9281, -84.0907)]),
    ]),
    ("PA", "Panama", "Panama", "🇵🇦", "+507", "AM", "en", -5, [
        ("Panama", [("Panama", "Capitale", 8.9824, -79.5199)]),
    ]),
    ("CU", "Cuba", "Cuba", "🇨🇺", "+53", "AM", "en", -5, [
        ("La Havane", [("La Havane", "Capitale", 23.1136, -82.3666)]),
    ]),
    ("JM", "Jamaïque", "Jamaica", "🇯🇲", "+1-876", "AM", "en", -5, [
        ("Kingston", [("Kingston", "Capitale", 17.9712, -76.7936)]),
    ]),
    ("HT", "Haïti", "Haiti", "🇭🇹", "+509", "AM", "fr", -5, [
        ("Ouest", [("Port-au-Prince", "Capitale", 18.5944, -72.3074)]),
    ]),
    ("DO", "République dominicaine", "Dominican Republic", "🇩🇴", "+1-809", "AM", "en", -4, [
        ("Saint-Domingue", [("Saint-Domingue", "Capitale", 18.4861, -69.9312)]),
    ]),
    ("BS", "Bahamas", "Bahamas", "🇧🇸", "+1-242", "AM", "en", -5, [
        ("Nassau", [("Nassau", "Capitale", 25.0443, -77.3504)]),
    ]),
    ("BB", "Barbade", "Barbados", "🇧🇧", "+1-246", "AM", "en", -4, [
        ("Bridgetown", [("Bridgetown", "Capitale", 13.1132, -59.5988)]),
    ]),
    ("TT", "Trinité-et-Tobago", "Trinidad and Tobago", "🇹🇹", "+1-868", "AM", "en", -4, [
        ("Port-d'Espagne", [("Port-d'Espagne", "Capitale", 10.6596, -61.5086)]),
    ]),
    ("AG", "Antigua-et-Barbuda", "Antigua and Barbuda", "🇦🇬", "+1-268", "AM", "en", -4, [
        ("Saint John's", [("Saint John's", "Capitale", 17.1274, -61.8468)]),
    ]),
    ("DM", "Dominique", "Dominica", "🇩🇲", "+1-767", "AM", "en", -4, [
        ("Roseau", [("Roseau", "Capitale", 15.3092, -61.3794)]),
    ]),
    ("GD", "Grenade", "Grenada", "🇬🇩", "+1-473", "AM", "en", -4, [
        ("Saint-Georges", [("Saint-Georges", "Capitale", 12.0561, -61.7488)]),
    ]),
    ("KN", "Saint-Kitts-et-Nevis", "Saint Kitts and Nevis", "🇰🇳", "+1-869", "AM", "en", -4, [
        ("Basseterre", [("Basseterre", "Capitale", 17.3026, -62.7177)]),
    ]),
    ("LC", "Sainte-Lucie", "Saint Lucia", "🇱🇨", "+1-758", "AM", "en", -4, [
        ("Castries", [("Castries", "Capitale", 14.0101, -60.9875)]),
    ]),
    ("VC", "Saint-Vincent-et-les-Grenadines", "Saint Vincent and the Grenadines", "🇻🇨", "+1-784", "AM", "en", -4, [
        ("Kingstown", [("Kingstown", "Capitale", 13.1587, -61.2248)]),
    ]),
    ("CO", "Colombie", "Colombia", "🇨🇴", "+57", "AM", "en", -5, [
        ("Andes & Pacifique", [("Bogota", "Capitale", 4.7110, -74.0721), ("Cali", "Sud-Ouest", 3.4516, -76.5320)]),
    ]),
    ("VE", "Venezuela", "Venezuela", "🇻🇪", "+58", "AM", "en", -4, [
        ("Caracas", [("Caracas", "Capitale", 10.4806, -66.9036)]),
    ]),
    ("GY", "Guyana", "Guyana", "🇬🇾", "+592", "AM", "en", -4, [
        ("Georgetown", [("Georgetown", "Capitale", 6.8013, -58.1551)]),
    ]),
    ("SR", "Suriname", "Suriname", "🇸🇷", "+597", "AM", "en", -3, [
        ("Paramaribo", [("Paramaribo", "Capitale", 5.8520, -55.2038)]),
    ]),
    ("EC", "Équateur", "Ecuador", "🇪🇨", "+593", "AM", "en", -5, [
        ("Andes & Côte", [("Quito", "Capitale", -0.1807, -78.4678, -5), ("Guayaquil", "Côte Pacifique", -2.1894, -79.8891, -5)]),
        ("Galápagos", [("Puerto Ayora", "Pacifique Ouest", -0.7436, -90.3134, -6)]),
    ]),
    ("PE", "Pérou", "Peru", "🇵🇪", "+51", "AM", "en", -5, [
        ("Côte Pacifique", [("Lima", "Capitale", -12.0464, -77.0428), ("Piura", "Nord-Ouest", -5.1945, -80.6328)]),
    ]),
    ("BO", "Bolivie", "Bolivia", "🇧🇴", "+591", "AM", "en", -4, [
        ("Altiplano", [("La Paz", "Capitale", -16.4897, -68.1193)]),
    ]),
    ("BR", "Brésil", "Brazil", "🇧🇷", "+55", "AM", "en", -3, [
        ("Sud-Est", [("Brasília", "Capitale", -15.7975, -47.8919, -3), ("São Paulo", "Métropole", -23.5505, -46.6333, -3), ("Rio de Janeiro", "Littoral", -22.9068, -43.1729, -3)]),
        ("Amazonie", [("Manaus", "Amazonie (Ouest)", -3.1190, -60.0217, -4)]),
    ]),
    ("PY", "Paraguay", "Paraguay", "🇵🇾", "+595", "AM", "en", -4, [
        ("Asuncion", [("Asuncion", "Capitale", -25.2637, -57.5759)]),
    ]),
    ("UY", "Uruguay", "Uruguay", "🇺🇾", "+598", "AM", "en", -3, [
        ("Montevideo", [("Montevideo", "Capitale", -34.9011, -56.1645)]),
    ]),
    ("AR", "Argentine", "Argentina", "🇦🇷", "+54", "AM", "en", -3, [
        ("Pampa & Andes", [("Buenos Aires", "Capitale", -34.6037, -58.3816), ("Mendoza", "Ouest", -32.8895, -68.8458)]),
    ]),
    ("CL", "Chili", "Chile", "🇨🇱", "+56", "AM", "en", -4, [
        ("Centre & Nord", [("Santiago", "Capitale", -33.4489, -70.6693, -4), ("Arica", "Nord (Atacama)", -18.4783, -70.3126, -4)]),
        ("Île de Pâques", [("Hanga Roa", "Pacifique Ouest", -27.1127, -109.3497, -6)]),
    ]),

    # ═══════════════════════════ OCÉANIE (14 pays) ═══════════════════════════
    ("AU", "Australie", "Australia", "🇦🇺", "+61", "OC", "en", 10, [
        ("Nouvelle-Galles du Sud & Est", [("Sydney", "Nouvelle-Galles du Sud", -33.8688, 151.2093, 10), ("Melbourne", "Victoria", -37.8136, 144.9631, 10), ("Canberra", "Capitale", -35.2809, 149.1300, 10)]),
        ("Australie-Occidentale", [("Perth", "Australie-Occidentale", -31.9505, 115.8605, 8)]),
    ]),
    ("NZ", "Nouvelle-Zélande", "New Zealand", "🇳🇿", "+64", "OC", "en", 12, [
        ("Île du Nord", [("Wellington", "Capitale", -41.2865, 174.7762), ("Auckland", "Nord", -36.8485, 174.7633)]),
    ]),
    ("PG", "Papouasie-Nouvelle-Guinée", "Papua New Guinea", "🇵🇬", "+675", "OC", "en", 10, [
        ("Port Moresby", [("Port Moresby", "Capitale", -9.4438, 147.1803)]),
    ]),
    ("FJ", "Fidji", "Fiji", "🇫🇯", "+679", "OC", "en", 12, [
        ("Viti Levu", [("Suva", "Capitale", -18.1416, 178.4419)]),
    ]),
    ("SB", "Îles Salomon", "Solomon Islands", "🇸🇧", "+677", "OC", "en", 11, [
        ("Guadalcanal", [("Honiara", "Capitale", -9.4456, 159.9729)]),
    ]),
    ("VU", "Vanuatu", "Vanuatu", "🇻🇺", "+678", "OC", "fr", 11, [
        ("Éfaté", [("Port-Vila", "Capitale", -17.7333, 168.3273)]),
    ]),
    ("WS", "Samoa", "Samoa", "🇼🇸", "+685", "OC", "en", 13, [
        ("Upolu", [("Apia", "Capitale", -13.8507, -171.7514)]),
    ]),
    ("TO", "Tonga", "Tonga", "🇹🇴", "+676", "OC", "en", 13, [
        ("Tongatapu", [("Nukuʻalofa", "Capitale", -21.1394, -175.2049)]),
    ]),
    ("KI", "Kiribati", "Kiribati", "🇰🇮", "+686", "OC", "en", 12, [
        ("Tarawa", [("Tarawa", "Capitale", 1.3291, 172.9790)]),
    ]),
    ("FM", "Micronésie", "Micronesia", "🇫🇲", "+691", "OC", "en", 11, [
        ("Pohnpei", [("Palikir", "Capitale", 6.9248, 158.1610)]),
    ]),
    ("MH", "Îles Marshall", "Marshall Islands", "🇲🇭", "+692", "OC", "en", 12, [
        ("Majuro", [("Majuro", "Capitale", 7.0897, 171.3803)]),
    ]),
    ("PW", "Palaos", "Palau", "🇵🇼", "+680", "OC", "en", 9, [
        ("Ngerulmud", [("Ngerulmud", "Capitale", 7.5004, 134.6243)]),
    ]),
    ("NR", "Nauru", "Nauru", "🇳🇷", "+674", "OC", "en", 12, [
        ("Yaren", [("Yaren", "Capitale", -0.5477, 166.9209)]),
    ]),
    ("TV", "Tuvalu", "Tuvalu", "🇹🇻", "+688", "OC", "en", 12, [
        ("Funafuti", [("Funafuti", "Capitale", -8.5211, 179.1962)]),
    ]),
]


def enrich_catalog(base_catalog: dict) -> tuple[dict, dict, set]:
    """
    Fusionne le catalogue détaillé d'Afrique de l'Ouest avec tous les autres pays des 5 continents.
    Retourne (full_catalog, country_names_en, anglophone_codes).
    """
    catalog = {}
    names_en = {}
    anglophone = set()

    # 1. Pays d'Afrique de l'Ouest déjà détaillés
    for code, entry in base_catalog.items():
        if code == "WORLD":
            continue
        meta = WEST_AFRICA_META.get(code)
        c_copy = dict(entry)
        if meta:
            name_fr, name_en, flag, dial, continent, lang = meta
            c_copy.update({
                "name_fr": name_fr,
                "name_en": name_en,
                "flag": flag,
                "dial": dial,
                "continent": continent,
                "lang": lang,
            })
            names_en[code] = name_en
            if lang == "en":
                anglophone.add(code)
        catalog[code] = c_copy

    # 2. Tous les autres pays du monde (Afrique, Europe, Asie, Amériques, Océanie)
    for code, name_fr, name_en, flag, dial, continent, lang, tz, raw_regs in EXTRA_WORLD_COUNTRIES:
        regions = []
        for reg_name, locs in raw_regs:
            loc_dicts = []
            for item in locs:
                n, t, lat, lon = item[:4]
                d_loc = {"name": n, "type": t, "lat": lat, "lon": lon}
                if len(item) >= 5 and item[4] is not None:
                    d_loc["tz"] = item[4]
                loc_dicts.append(d_loc)
            regions.append({
                "region": reg_name,
                "localities": loc_dicts,
            })
        catalog[code] = {
            "code": code,
            "name": name_fr,
            "name_fr": name_fr,
            "name_en": name_en,
            "flag": flag,
            "dial": dial,
            "continent": continent,
            "lang": lang,
            "tz": tz,
            "regions": regions,
        }
        names_en[code] = name_en
        if lang == "en":
            anglophone.add(code)

    # Conserver aussi WORLD si présent
    if "WORLD" in base_catalog:
        w = dict(base_catalog["WORLD"])
        w.update({"name_fr": "Monde & Lieux Saints", "name_en": "World & Holy Sites", "continent": "WORLD", "dial": "", "lang": "fr"})
        catalog["WORLD"] = w
        names_en["WORLD"] = "World & Holy Sites"

    return catalog, names_en, anglophone
