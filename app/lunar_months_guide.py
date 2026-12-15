"""
WeerWi — Moteur Spirituel & Notifications Automatiques des 12 Mois Lunaires (Hégiriens).

Calcule à partir des éphémérides NASA JPL DE421 (Skyfield) :
  1. Le mois lunaire en cours, le jour hégirien exact et la date d'entrée du prochain mois lunaire
     (pour annoncer automatiquement la veille « Demain débute le mois de … » et le 1er jour « Aujourd'hui débute … »).
  2. Le rang / grade authentique de chaque mois en Islam (4 Mois Sacrés, Ramadan, Chaabane, Chawwal,
     mois ordinaires avec la Sunna régulière des lundis/jeudis et des 3 Jours Blancs).
  3. Les Hadiths authentiques vérifiés (Coran, Sahih al-Bukhari, Sahih Muslim, Sunan an-Nasa'i / at-Tirmidhi).
  4. Les dates grégoriennes EXACTES des 3 Jours Blancs (13, 14, 15), des prochains lundis et jeudis,
     et des jours méritoires spécifiques (Achoura, 6 jours de Chawwal, 10 jours de Dhou al-Hijja, Arafat).
  5. Le calendrier des notifications push courtes prêtes à être planifiées automatiquement sur Android & iOS.
"""
import datetime as dt
from typing import Any

import astro


# Référentiel authentique et vérifié des 12 mois de l'année hégirienne (1..12)
MONTHS_RELIGIOUS_CATALOG: dict[int, dict[str, Any]] = {
    1: {
        "is_sacred": True,
        "has_special_fasting": True,
        "rank_fr": "Mois Sacré (Al-Ashhur al-Hurum) • Le Mois d'Allah",
        "rank_en": "Sacred Month (Al-Ashhur al-Hurum) • The Month of Allah",
        "grade_level": "sacred",
        "hadith_fr": "« Le meilleur jeûne après celui du mois de Ramadan est celui du mois d'Allah, Al-Mouharram. » Et au sujet du jour d'Achoura (10 Mouharram) : « J'espère d'Allah qu'il expie les péchés de l'année précédente. »",
        "hadith_en": "“The best fasting after Ramadan is the month of Allah, Al-Muharram.” And regarding the Day of Ashura (10th Muharram): “I hope from Allah that it will expiate the sins of the previous year.”",
        "hadith_source": "Sahih Muslim (1163 & 1162)",
        "virtues_fr": "Mouharram inaugure la nouvelle année hégirienne et fait partie des 4 Mois Sacrés cités dans le Coran (Sourate At-Tawbah, 9:36). Il comporte le jour béni d'Achoura (10 Mouharram), jour où Allah sauva le Prophète Moussa (Moïse) et son peuple. Il est recommandé par la Sunna d'y associer le 9e jour (Tassoua) afin de se distinguer.",
        "virtues_en": "Muharram opens the Islamic New Year and is one of the 4 Sacred Months mentioned in the Quran (Surah At-Tawbah 9:36). It includes the blessed Day of Ashura (10th Muharram), when Allah saved Prophet Musa (Moses) and his people. Fasting the 9th day (Tasu'a) alongside the 10th is recommended in the Sunnah.",
        "fasting_rule_fr": "Jeûne vivement recommandé les 9 et 10 Mouharram (Tassoua & Achoura), ainsi que les 3 Jours Blancs (13, 14, 15) et les lundis et jeudis.",
        "fasting_rule_en": "Highly recommended to fast the 9th & 10th of Muharram (Tasu'a & Ashura), plus the 3 White Days (13th, 14th, 15th) and Mondays & Thursdays.",
        "special_days": [
            (9, "Tassoua (9 Mouharram — jeûne recommandé avec Achoura)", "Tasu'a (9th Muharram — recommended with Ashura)"),
            (10, "Achoura (10 Mouharram — expie l'année écoulée)", "Ashura (10th Muharram — expiates the past year)"),
        ],
    },
    2: {
        "is_sacred": False,
        "has_special_fasting": False,
        "rank_fr": "Mois de la Sunna Régulière • Sans superstition",
        "rank_en": "Month of Regular Sunnah • Free of Superstition",
        "grade_level": "sunnah",
        "hadith_fr": "« Point de mauvais augure en Safar. » (Sahih al-Bukhari). Et concernant la Sunna habituelle du Prophète ﷺ chaque mois : « Les œuvres sont présentées le lundi et le jeudi, et j'aime que mes œuvres soient présentées alors que je jeûne. »",
        "hadith_en": "“There is no bad omen in Safar.” (Sahih al-Bukhari). And regarding the Prophet's ﷺ regular monthly Sunnah: “Deeds are presented on Mondays and Thursdays, and I love for my deeds to be presented while I am fasting.”",
        "hadith_source": "Sahih al-Bukhari (5757) & Sunan at-Tirmidhi (747)",
        "virtues_fr": "Safar est le 2e mois lunaire. L'Islam a aboli toute superstition liée à ce mois : c'est un mois béni comme les autres. Il ne comporte pas de jeûne spécifique obligatoire, mais c'est une belle occasion de maintenir la constance dans le jeûne surérogatoire que le Prophète ﷺ pratiquait toute l'année : les lundis, les jeudis et les 3 Jours Blancs (13, 14, 15).",
        "virtues_en": "Safar is the 2nd lunar month. Islam abolished all superstitions about this month. It has no exclusive prescribed fast, making it an ideal month to preserve the Prophet's ﷺ consistent voluntary fasting: Mondays, Thursdays, and the 3 White Days (13th, 14th, 15th).",
        "fasting_rule_fr": "Aucun jeûne spécifique exclusif à Safar : pratiquez la Sunna constante du Prophète ﷺ en jeûnant les lundis, les jeudis et les 3 Jours Blancs (13, 14, 15).",
        "fasting_rule_en": "No special fast exclusive to Safar: follow the Prophet's ﷺ regular Sunnah by fasting Mondays, Thursdays, and the 3 White Days (13th, 14th, 15th).",
        "special_days": [],
    },
    3: {
        "is_sacred": False,
        "has_special_fasting": False,
        "rank_fr": "Mois de la Naissance et de l'Hégire du Prophète ﷺ",
        "rank_en": "Month of the Prophet's ﷺ Birth & Hijrah",
        "grade_level": "historic",
        "hadith_fr": "Interrogé sur le jeûne du lundi, le Messager d'Allah ﷺ répondit : « C'est le jour où je suis né, et c'est le jour où la révélation m'est descendue. »",
        "hadith_en": "When asked about fasting on Mondays, the Messenger of Allah ﷺ replied: “That is the day on which I was born, and the day on which revelation was sent down to me.”",
        "hadith_source": "Sahih Muslim (1162)",
        "virtues_fr": "Rabi al-Awwal occupe une place particulière dans le cœur des musulmans : c'est le mois de la naissance du Prophète Muhammad ﷺ, de son arrivée à Médine lors de l'Hégire et de la fondation de la première mosquée. Sans jeûne obligatoire dédié, il invite à méditer la Sîra (biographie prophétique), multiplier les prières sur le Prophète ﷺ et jeûner les lundis, jeudis et 3 Jours Blancs.",
        "virtues_en": "Rabi' al-Awwal holds a cherished place in Islamic history as the month of Prophet Muhammad's ﷺ birth and his arrival in Madinah (Hijrah). While it has no exclusive mandatory fast, it inspires sending abundant blessings upon the Prophet ﷺ and observing Monday, Thursday, and White Days fasts.",
        "fasting_rule_fr": "Pas de jeûne exclusif prescrit pour ce mois : honorez la Sunna authentique du Prophète ﷺ en jeûnant les lundis, les jeudis et les 3 Jours Blancs (13, 14, 15).",
        "fasting_rule_en": "No exclusive fast prescribed for this month: observe the Prophet's ﷺ authentic Sunnah of fasting Mondays, Thursdays, and the 3 White Days (13th, 14th, 15th).",
        "special_days": [],
    },
    4: {
        "is_sacred": False,
        "has_special_fasting": False,
        "rank_fr": "Mois de Constance Spirituelle • Sunna des Lundis & Jeudis",
        "rank_en": "Month of Spiritual Steadfastness • Monday & Thursday Sunnah",
        "grade_level": "sunnah",
        "hadith_fr": "« Les œuvres les plus aimées d'Allah sont les plus constantes, même si elles sont peu nombreuses. » Et : « Jeûner trois jours de chaque mois équivaut au jeûne de toute l'année. »",
        "hadith_en": "“The most beloved deeds to Allah are the most consistent ones, even if they are small.” And: “Fasting three days of every month is equivalent to fasting the entire year.”",
        "hadith_source": "Sahih al-Bukhari (6464 & 1979)",
        "virtues_fr": "Rabi ath-Thani (4e mois hégirien) n'a pas de rite ou de jeûne spécifique particulier. C'est précisément dans ces mois calmes que la fidélité aux adorations régulières — prières à l'heure, lecture du Coran, jeûne des lundis et jeudis et des 3 Jours Blancs — porte une immense récompense.",
        "virtues_en": "Rabi' al-Thani (4th Hijri month) has no exclusive prescribed fast. In these calm months, steadfastness in regular worship — timely prayers, Quran recitation, Mondays & Thursdays, and the 3 White Days — carries immense reward.",
        "fasting_rule_fr": "Ce mois ne comporte pas de jeûne spécifique obligatoire : profitez de la Sunna régulière du Prophète ﷺ (lundis, jeudis et 3 Jours Blancs 13, 14, 15).",
        "fasting_rule_en": "No special fast exclusive to this month: follow the Prophet's ﷺ regular Sunnah (Mondays, Thursdays, and the 3 White Days 13th, 14th, 15th).",
        "special_days": [],
    },
    5: {
        "is_sacred": False,
        "has_special_fasting": False,
        "rank_fr": "Mois de Persévérance • Jours Blancs & Lundis/Jeudis",
        "rank_en": "Month of Perseverance • White Days & Mondays/Thursdays",
        "grade_level": "sunnah",
        "hadith_fr": "Abou Dhar (qu'Allah l'agrée) rapporte que le Prophète ﷺ lui dit : « Ô Abou Dhar ! Si tu jeûnes trois jours par mois, jeûne le treizième, le quatorzième et le quinzième jour. »",
        "hadith_en": "Abu Dharr (may Allah be pleased with him) reported that the Prophet ﷺ said to him: “O Abu Dharr! If you fast three days of the month, fast the thirteenth, fourteenth, and fifteenth.”",
        "hadith_source": "Sunan at-Tirmidhi (761) & Sunan an-Nasa'i (2424)",
        "virtues_fr": "Joumada al-Oula (5e mois lunaire) est un mois ordinaire qui ne comporte pas de jeûne spécifique dédié. Il rappelle l'importance de garder le cœur attaché aux rendez-vous lunaires de la Sunna : les 3 Jours Blancs (nuits de pleine lune) et les lundis et jeudis.",
        "virtues_en": "Jumada al-Ula (5th lunar month) has no exclusive dedicated fast. It reminds believers to stay connected to the monthly Sunnah rhythms: the 3 White Days (full-moon days) and Mondays & Thursdays.",
        "fasting_rule_fr": "Pas de jour de jeûne spécifique à ce mois : suivez la pratique habituelle du Prophète ﷺ en jeûnant les 3 Jours Blancs (13, 14, 15) ainsi que les lundis et jeudis.",
        "fasting_rule_en": "No exclusive fast for this month: follow the Prophet's ﷺ habit of fasting the 3 White Days (13th, 14th, 15th) plus Mondays & Thursdays.",
        "special_days": [],
    },
    6: {
        "is_sacred": False,
        "has_special_fasting": False,
        "rank_fr": "Mois Préparatoire avant les Mois Sacrés (Rajab approche)",
        "rank_en": "Preparatory Month before Rajab & Ramadan",
        "grade_level": "sunnah",
        "hadith_fr": "Aïcha (qu'Allah l'agrée) rapporte : « Le Messager d'Allah ﷺ veillait assidûment à jeûner le lundi et le jeudi. »",
        "hadith_en": "Aisha (may Allah be pleased with her) reported: “The Messenger of Allah ﷺ was keen to fast on Mondays and Thursdays.”",
        "hadith_source": "Sunan at-Tirmidhi (745) & Sunan an-Nasa'i (2362)",
        "virtues_fr": "Joumada ath-Thania (6e mois hégirien) marque la moitié de l'année lunaire et précède directement le Mois Sacré de Rajab. Sans jeûne spécifique prescrit, il prépare le croyant à entrer dans le cycle spirituel Rajab – Chaabane – Ramadan par la régularité des lundis, jeudis et Jours Blancs.",
        "virtues_en": "Jumada al-Akhirah (6th Hijri month) marks the midpoint of the lunar year, right before the Sacred Month of Rajab. While it has no special mandatory fast, it prepares the heart for Rajab, Sha'ban, and Ramadan through Monday, Thursday, and White Days fasts.",
        "fasting_rule_fr": "Aucun jeûne spécifique exclusif : maintenez la Sunna du Prophète ﷺ en jeûnant les lundis, les jeudis et les 3 Jours Blancs (13, 14, 15).",
        "fasting_rule_en": "No exclusive fast for this month: maintain the Prophet's ﷺ Sunnah of fasting Mondays, Thursdays, and the 3 White Days (13th, 14th, 15th).",
        "special_days": [],
    },
    7: {
        "is_sacred": True,
        "has_special_fasting": False,
        "rank_fr": "Mois Sacré (Al-Ashhur al-Hurum) • Porte vers Ramadan",
        "rank_en": "Sacred Month (Al-Ashhur al-Hurum) • Gateway to Ramadan",
        "grade_level": "sacred",
        "hadith_fr": "« L'année comporte douze mois, dont quatre sont sacrés : trois consécutifs — Dhou al-Qi'da, Dhou al-Hijja et Mouharram — et Rajab de Moudar, qui se situe entre Joumada et Chaabane. »",
        "hadith_en": "“The year has twelve months, of which four are sacred: three consecutive — Dhu al-Qi'dah, Dhu al-Hijjah, and Muharram — and Rajab of Mudar, which lies between Jumada and Sha'ban.”",
        "hadith_source": "Sahih al-Bukhari (3197) & Sahih Muslim (1679)",
        "virtues_fr": "Rajab est l'un des 4 Mois Sacrés honorés par Allah dans le Coran (Sourate At-Tawbah, 9:36) : les bonnes œuvres y ont une grande valeur et l'injustice y est plus grave. Il ouvre la voie vers Chaabane et Ramadan. Les savants rappellent qu'aucun jeûne exclusif propre à Rajab seul n'est imposé, mais il est vivement encouragé d'y observer la Sunna authentique : les 3 Jours Blancs (13, 14, 15) et les lundis et jeudis.",
        "virtues_en": "Rajab is one of the 4 Sacred Months honored in the Quran (Surah At-Tawbah 9:36), where good deeds carry great weight and wrongdoing is more serious. It is the spiritual gateway toward Sha'ban and Ramadan. While no exclusive fast is mandated specifically for Rajab alone, observing the 3 White Days (13th, 14th, 15th) and Mondays & Thursdays is strongly encouraged.",
        "fasting_rule_fr": "Mois Sacré : observez avec assiduité les 3 Jours Blancs (13, 14, 15 Rajab) ainsi que les lundis et jeudis selon la Sunna authentique du Prophète ﷺ.",
        "fasting_rule_en": "Sacred Month: diligently observe the 3 White Days (13th, 14th, 15th Rajab) as well as Mondays and Thursdays according to the Prophet's ﷺ Sunnah.",
        "special_days": [],
    },
    8: {
        "is_sacred": False,
        "has_special_fasting": True,
        "rank_fr": "Mois de l'Élévation des Œuvres • Préparation au Ramadan",
        "rank_en": "Month of Raising Deeds • Preparation for Ramadan",
        "grade_level": "special",
        "hadith_fr": "« C'est un mois que les gens négligent entre Rajab et Ramadan ; c'est un mois durant lequel les œuvres sont élevées vers le Seigneur des mondes, et j'aime que mes œuvres soient élevées alors que je jeûne. »",
        "hadith_en": "“That is a month people neglect between Rajab and Ramadan; it is a month in which deeds are raised to the Lord of the Worlds, and I love for my deeds to be raised while I am fasting.”",
        "hadith_source": "Sunan an-Nasa'i (2357) & Sahih al-Bukhari (1969)",
        "virtues_fr": "Chaabane (8e mois) est le mois où le Prophète ﷺ multipliait le plus le jeûne surérogatoire après Ramadan, comme en témoigne Aïcha (qu'Allah l'agrée). Il précède immédiatement Ramadan et constitue l'entraînement spirituel idéal (jeûne, lecture du Coran, rattrapage des jours manqués de Ramadan précédent).",
        "virtues_en": "Sha'ban (8th month) is the month in which the Prophet ﷺ fasted most abundantly outside Ramadan, as reported by Aisha (may Allah be pleased with her). It immediately precedes Ramadan and is the ideal spiritual preparation.",
        "fasting_rule_fr": "Jeûne surérogatoire très recommandé durant Chaabane (en particulier les 3 Jours Blancs 13, 14, 15 et les lundis & jeudis), tout en rattrapant d'éventuels jours du Ramadan précédent.",
        "fasting_rule_en": "Abundant voluntary fasting is highly recommended in Sha'ban (especially the 3 White Days 13th, 14th, 15th and Mondays & Thursdays), along with making up any missed Ramadan days.",
        "special_days": [
            (15, "Mi-Chaabane (15 Chaabane — 3e Jour Blanc)", "Mid-Sha'ban (15th Sha'ban — 3rd White Day)"),
        ],
    },
    9: {
        "is_sacred": False,
        "has_special_fasting": True,
        "rank_fr": "Le Mois le Plus Béni • Mois du Coran & du Jeûne Obligatoire",
        "rank_en": "The Most Blessed Month • Month of the Quran & Obligatory Fasting",
        "grade_level": "ramadan",
        "hadith_fr": "« Lorsque vient le mois de Ramadan, les portes du Paradis sont ouvertes, les portes de l'Enfer sont fermées et les démons sont enchaînés. » Et : « Quiconque jeûne Ramadan avec foi et espérance de récompense verra ses péchés passés pardonnés. »",
        "hadith_en": "“When Ramadan arrives, the gates of Paradise are opened, the gates of Hellfire are closed, and the devils are chained.” And: “Whoever fasts Ramadan out of faith and seeking reward will have their past sins forgiven.”",
        "hadith_source": "Sahih al-Bukhari (1899 & 1901) & Sahih Muslim (1079)",
        "virtues_fr": "Ramadan est le sommet spirituel de l'année musulmane : le mois où le Noble Coran fut révélé (Sourate Al-Baqara, 2:185) et qui renferme Laylat al-Qadr (la Nuit du Destin), meilleure que mille mois, à rechercher dans les nuits impaires des 10 derniers jours.",
        "virtues_en": "Ramadan is the spiritual pinnacle of the Islamic year: the month in which the Noble Quran was revealed (Surah Al-Baqarah 2:185), containing Laylat al-Qadr (Night of Decree), better than a thousand months, sought in the odd nights of the last ten days.",
        "fasting_rule_fr": "Jeûne obligatoire tout au long du mois de Ramadan (de l'aube/Fajr au coucher du Soleil/Maghrib), prières nocturnes (Tarawih), aumône et recherche de Laylat al-Qadr.",
        "fasting_rule_en": "Obligatory daily fasting throughout Ramadan (from Fajr dawn to Maghrib sunset), night prayers (Tarawih), charity, and seeking Laylat al-Qadr.",
        "special_days": [
            (1, "1er Ramadan — Début du mois béni", "1st Ramadan — Beginning of the blessed month"),
            (21, "Début des 10 dernières nuits (Laylat al-Qadr)", "Start of the Last 10 Nights (Laylat al-Qadr)"),
            (27, "27e nuit de Ramadan (nuit impaire majeure)", "27th Night of Ramadan (key odd night)"),
        ],
    },
    10: {
        "is_sacred": False,
        "has_special_fasting": True,
        "rank_fr": "Mois de l'Aïd el-Fitr & des 6 Jours de Chawwal",
        "rank_en": "Month of Eid al-Fitr & the 6 Days of Shawwal",
        "grade_level": "special",
        "hadith_fr": "« Quiconque jeûne le mois de Ramadan puis le fait suivre de six jours de Chawwal, c'est comme s'il avait jeûné toute l'année. »",
        "hadith_en": "“Whoever fasts Ramadan and follows it with six days of Shawwal, it is as if they fasted the entire year.”",
        "hadith_source": "Sahih Muslim (1164)",
        "virtues_fr": "Chawwal débute par la grande fête de l'Aïd el-Fitr (1er Chawwal, où le jeûne est strictement interdit). Dès le 2e jour, il offre l'immense mérite des 6 jours de Chawwal (consécutifs ou séparés) qui complètent le Ramadan comme un jeûne perpétuel, et ouvre la saison des mois du pèlerinage (Hajj).",
        "virtues_en": "Shawwal opens with the joyous celebration of Eid al-Fitr (1st Shawwal, when fasting is forbidden). Starting from the 2nd day, fasting any 6 days of Shawwal completes Ramadan like a full year's fast.",
        "fasting_rule_fr": "1er Chawwal (Aïd el-Fitr) : jeûne interdit. À partir du 2 Chawwal : jeûnez 6 jours de Chawwal (consécutifs ou répartis sur le mois, combinables avec les 3 Jours Blancs et lundis/jeudis).",
        "fasting_rule_en": "1st Shawwal (Eid al-Fitr): fasting forbidden. From 2nd Shawwal onward: fast 6 days of Shawwal (consecutive or spread out, combinable with White Days and Mondays/Thursdays).",
        "special_days": [
            (1, "Aïd el-Fitr (1er Chawwal — fête, jeûne interdit)", "Eid al-Fitr (1st Shawwal — festival, fasting forbidden)"),
            (2, "Ouverture des 6 jours de Chawwal", "Opening of the 6 Days of Shawwal"),
        ],
    },
    11: {
        "is_sacred": True,
        "has_special_fasting": False,
        "rank_fr": "Mois Sacré (Al-Ashhur al-Hurum) • Mois des Omras du Prophète ﷺ",
        "rank_en": "Sacred Month (Al-Ashhur al-Hurum) • Month of the Prophet's ﷺ Umrahs",
        "grade_level": "sacred",
        "hadith_fr": "Anas ibn Malik (qu'Allah l'agrée) rapporte : « Le Messager d'Allah ﷺ a accompli quatre Omras, toutes durant le mois de Dhou al-Qi'da (hormis celle accomplie avec son Hajj). »",
        "hadith_en": "Anas ibn Malik (may Allah be pleased with him) reported: “The Messenger of Allah ﷺ performed four Umrahs, all of them in the month of Dhu al-Qi'dah (except the one with his Hajj).”",
        "hadith_source": "Sahih al-Bukhari (1778) & Sahih Muslim (1253)",
        "virtues_fr": "Dhou al-Qi'da est le premier des trois Mois Sacrés consécutifs et un mois du pèlerinage (Hajj). Il ne comporte pas de jeûne exclusif spécifique, mais le respect de sa sacralité, la multiplication des bonnes œuvres, le jeûne des 3 Jours Blancs (13, 14, 15) et des lundis & jeudis y sont hautement récompensés.",
        "virtues_en": "Dhu al-Qi'dah is the first of the three consecutive Sacred Months and a month of Hajj. Though it has no exclusive mandatory fast, honoring its sanctity and observing the 3 White Days (13th, 14th, 15th) and Mondays & Thursdays bring great reward.",
        "fasting_rule_fr": "Mois Sacré sans jeûne exclusif imposé : pratiquez la Sunna authentique du Prophète ﷺ (3 Jours Blancs 13, 14, 15 et lundis & jeudis).",
        "fasting_rule_en": "Sacred Month with no exclusive prescribed fast: observe the Prophet's ﷺ authentic Sunnah (3 White Days 13th, 14th, 15th and Mondays & Thursdays).",
        "special_days": [],
    },
    12: {
        "is_sacred": True,
        "has_special_fasting": True,
        "rank_fr": "Mois Sacré • Les 10 Meilleurs Jours de l'Année, Hajj & Arafat",
        "rank_en": "Sacred Month • The 10 Best Days of the Year, Hajj & Arafah",
        "grade_level": "sacred",
        "hadith_fr": "« Il n'y a pas de jours durant lesquels les bonnes œuvres sont plus aimées d'Allah que ces dix jours (de Dhou al-Hijja). » Et pour le jeûne d'Arafat (9e jour) : « Il expie les péchés de l'année écoulée et de l'année à venir. »",
        "hadith_en": "“There are no days on which righteous deeds are more beloved to Allah than these ten days (of Dhu al-Hijjah).” And for the Day of Arafah (9th): “It expiates the sins of the past year and the coming year.”",
        "hadith_source": "Sahih al-Bukhari (969) & Sahih Muslim (1162)",
        "virtues_fr": "Dhou al-Hijja est un Mois Sacré majeur abritant le Grand Pèlerinage (Hajj), les 10 meilleurs jours de l'année, le Jour d'Arafat (9e jour) et la fête de l'Aïd el-Adha / Tabaski (10e jour). Attention : le jeûne est interdit le 10 (Aïd) et durant les 3 Jours de Tachriq (11, 12, 13 Dhou al-Hijja).",
        "virtues_en": "Dhu al-Hijjah is a major Sacred Month hosting the Hajj pilgrimage, the 10 best days of the year, the Day of Arafah (9th), and Eid al-Adha (10th). Note: fasting is forbidden on the 10th (Eid) and the 3 Days of Tashriq (11th, 12th, 13th).",
        "fasting_rule_fr": "Jeûne vivement recommandé du 1er au 9 Dhou al-Hijja (surtout le 9 : Jour d'Arafat). Jeûne interdit du 10 au 13 (Aïd & Tachriq), puis reprenez les 14, 15, 16 et les lundis & jeudis.",
        "fasting_rule_en": "Strongly recommended to fast days 1–9 of Dhu al-Hijjah (especially Day 9: Arafah). Fasting is forbidden on days 10–13 (Eid & Tashriq); afterward observe days 14–16 and Mondays & Thursdays.",
        "special_days": [
            (1, "Début des 10 meilleurs jours de l'année (1–9 Dhou al-Hijja)", "Start of the 10 Best Days of the Year (1–9 Dhu al-Hijjah)"),
            (9, "Jour d'Arafat (9 Dhou al-Hijja — expie 2 années)", "Day of Arafah (9th Dhu al-Hijjah — expiates 2 years)"),
            (10, "Aïd el-Adha / Tabaski (10 Dhou al-Hijja — jeûne interdit)", "Eid al-Adha (10th Dhu al-Hijjah — fasting forbidden)"),
        ],
    },
}


# Modèles multilingues courts pour les notifications push dans les 13 langues de WeerWi
_SHORT_PUSH_I18N: dict[str, dict[str, str]] = {
    "fr": {
        "eve_title": "🌙 Demain débute le mois de {month} ({year} H)",
        "eve_body": "{rank} • Touchez pour découvrir ce que le Prophète ﷺ a dit sur ce mois et ses jours de jeûne.",
        "day1_title": "🌙 Aujourd'hui : 1er {month} {year} H",
        "day1_body": "{rank} • Cliquez pour lire le hadith du mois, les 3 Jours Blancs et les lundis/jeudis.",
        "white_eve_title": "🌕 Demain : les 3 Jours Blancs de {month} ({dates})",
        "white_eve_body": "Hadith du Prophète ﷺ : jeûner les 13, 14 et 15 équivaut au jeûne de toute l'année. Touchez pour tout lire.",
        "active_title": "🌙 Mois de {month} {year} H (Jour {day})",
        "active_body": "{rank} • Jours Blancs ({white_dates}) & Sunna des lundis/jeudis. Touchez pour ouvrir le guide.",
        "mon_thu_title": "🌙 Sunna du Prophète ﷺ • Jeûne de {weekday} ({month})",
        "mon_thu_body": "Le Prophète ﷺ veillait à jeûner les lundis et jeudis. Touchez pour voir les mérites de {month}.",
    },
    "en": {
        "eve_title": "🌙 Tomorrow begins the month of {month} ({year} AH)",
        "eve_body": "{rank} • Tap to read the Prophet's ﷺ guidance, White Days & recommended fasts.",
        "day1_title": "🌙 Today: 1st {month} {year} AH",
        "day1_body": "{rank} • Tap to read this month's Hadith, the 3 White Days & Mondays/Thursdays.",
        "white_eve_title": "🌕 Tomorrow: 3 White Days of {month} ({dates})",
        "white_eve_body": "Prophetic Hadith: fasting days 13, 14 & 15 equals fasting the whole year. Tap for full details.",
        "active_title": "🌙 Month of {month} {year} AH (Day {day})",
        "active_body": "{rank} • White Days ({white_dates}) & Monday/Thursday Sunnah. Tap to open full guide.",
        "mon_thu_title": "🌙 Prophetic Sunnah • Fasting on {weekday} ({month})",
        "mon_thu_body": "The Prophet ﷺ regularly fasted on Mondays & Thursdays. Tap to read the virtues of {month}.",
    },
    "ar": {
        "eve_title": "🌙 غداً يبدأ شهر {month} ({year} هـ)",
        "eve_body": "اضغط لمعرفة فضل هذا الشهر في الإسلام وأيام الصيام المستحبة والأيام البيض.",
        "day1_title": "🌙 اليوم غرّة شهر {month} {year} هـ",
        "day1_body": "اضغط لقراءة حديث النبي ﷺ عن هذا الشهر ومواعيد الأيام البيض والاثنين والخميس.",
        "white_eve_title": "🌕 غداً تبدأ الأيام البيض من شهر {month} ({dates})",
        "white_eve_body": "صيام ثلاثة أيام من كل شهر كصيام الدهر كله — اضغط لقراءة التفاصيل الكاملة.",
        "active_title": "🌙 شهر {month} {year} هـ (اليوم {day})",
        "active_body": "الأيام البيض ({white_dates}) وسنّة صيام الاثنين والخميس — اضغط لقراءة الدليل الكامل.",
        "mon_thu_title": "🌙 سنّة النبي ﷺ • صيام {weekday}",
        "mon_thu_body": "كان النبي ﷺ يتحرى صيام الاثنين والخميس — اضغط لمعرفة فضائل شهر {month}.",
    },
}


def compute_lunar_month_guide(
    d: dt.date,
    off: float = 0.0,
    lang: str = "fr",
    notif_lang: str | None = None,
) -> dict[str, Any]:
    """
    Calcule le dossier spirituel et astronomique complet du mois lunaire en cours à la date `d`
    (et les dates exactes de début du mois suivant, des 3 Jours Blancs et des lundis/jeudis).
    """
    astro_lang = "fr" if (lang or "fr").lower().startswith("fr") else "en"
    is_en = astro_lang == "en"
    nlang = (notif_lang or astro_lang).lower()[:2]
    tpl = _SHORT_PUSH_I18N.get(nlang, _SHORT_PUSH_I18N["en"] if is_en else _SHORT_PUSH_I18N["fr"])

    ref_t = astro.local_to_t(d, 19, off)
    prev_nm, next_nm = astro.surrounding_new_moons(astro.shift(ref_t, 0.25))
    prev_conj_local = astro.t_to_local(prev_nm, off).date()
    next_conj_local = astro.t_to_local(next_nm, off).date()

    # Jour 1 astronomique standard : lendemain de la conjonction (si conjonction avant 12h, soir même -> lendemain)
    month_start = prev_conj_local + dt.timedelta(days=1)
    next_month_start = next_conj_local + dt.timedelta(days=1)

    if d < month_start:
        # Juste avant le 1er jour du nouveau mois : on récupère la lunaison précédente
        earlier_prev, _ = astro.surrounding_new_moons(astro.shift(prev_nm, -2.0))
        earlier_conj = astro.t_to_local(earlier_prev, off).date()
        hy, hmo, hname = astro.month_starting_after(earlier_conj, lang=astro_lang)
        month_start = earlier_conj + dt.timedelta(days=1)
        next_hy, next_hmo, next_hname = astro.month_starting_after(prev_conj_local, lang=astro_lang)
        next_month_start = prev_conj_local + dt.timedelta(days=1)
    else:
        hy, hmo, hname = astro.month_starting_after(prev_conj_local, lang=astro_lang)
        next_hy, next_hmo, next_hname = astro.month_starting_after(next_conj_local, lang=astro_lang)

    hijri_day = max(1, min(30, (d - month_start).days + 1))
    days_until_next = (next_month_start - d).days

    meta = MONTHS_RELIGIOUS_CATALOG.get(hmo, MONTHS_RELIGIOUS_CATALOG[2])
    next_meta = MONTHS_RELIGIOUS_CATALOG.get(next_hmo, MONTHS_RELIGIOUS_CATALOG[2])

    # 3 Jours Blancs (13, 14, 15 du mois lunaire — sauf 13 Dhou al-Hijja qui est Tachriq : on propose 14, 15, 16)
    white_day_nums = [14, 15, 16] if hmo == 12 else [13, 14, 15]
    white_days = []
    for wd in white_day_nums:
        gdate = month_start + dt.timedelta(days=wd - 1)
        white_days.append({
            "hijri_day": wd,
            "date": gdate.isoformat(),
            "label": astro.fr_date(gdate, lang=astro_lang),
            "short": f"{gdate.day:02d}/{gdate.month:02d}",
        })
    white_dates_short = ", ".join(w["short"] for w in white_days)

    # Prochains Lundis & Jeudis dans les 16 prochains jours (hors jours interdits : 1er Chawwal, 10-13 Dhou al-Hijja)
    mon_thu_days = []
    for k in range(0, 18):
        cand = d + dt.timedelta(days=k)
        if cand >= next_month_start:
            break
        if cand.weekday() not in (0, 3):  # 0 = Lundi, 3 = Jeudi
            continue
        hd_cand = (cand - month_start).days + 1
        if hmo == 10 and hd_cand == 1:
            continue
        if hmo == 12 and hd_cand in (10, 11, 12, 13):
            continue
        wname = ("Monday" if is_en else "Lundi") if cand.weekday() == 0 else ("Thursday" if is_en else "Jeudi")
        mon_thu_days.append({
            "hijri_day": hd_cand,
            "weekday": wname,
            "date": cand.isoformat(),
            "label": astro.fr_date(cand, lang=astro_lang),
        })
        if len(mon_thu_days) >= 4:
            break

    # Jours méritoires spécifiques du mois avec leurs dates grégoriennes exactes
    special_events = []
    for sday, lbl_fr, lbl_en in meta.get("special_days", []):
        gdate = month_start + dt.timedelta(days=sday - 1)
        special_events.append({
            "hijri_day": sday,
            "date": gdate.isoformat(),
            "date_label": astro.fr_date(gdate, lang=astro_lang),
            "title": lbl_en if is_en else lbl_fr,
        })

    rank_txt = meta["rank_en"] if is_en else meta["rank_fr"]
    next_rank_txt = next_meta["rank_en"] if is_en else next_meta["rank_fr"]

    # Choix de la notification courte prioritaire du jour (veille du prochain mois, 1er jour, veille Jours Blancs, ou mois actif)
    if days_until_next == 1:
        notif_kind = "next_month_eve"
        short_title = tpl["eve_title"].format(month=next_hname, year=next_hy)
        short_body = tpl["eve_body"].format(rank=next_rank_txt)
        featured_month_num = next_hmo
    elif hijri_day == 1:
        notif_kind = "month_day1"
        short_title = tpl["day1_title"].format(month=hname, year=hy)
        short_body = tpl["day1_body"].format(rank=rank_txt)
        featured_month_num = hmo
    elif hijri_day == (white_day_nums[0] - 1) and hmo != 9:
        notif_kind = "white_days_eve"
        short_title = tpl["white_eve_title"].format(month=hname, dates=white_dates_short)
        short_body = tpl["white_eve_body"].format(month=hname, dates=white_dates_short)
        featured_month_num = hmo
    else:
        notif_kind = "month_active"
        short_title = tpl["active_title"].format(month=hname, year=hy, day=hijri_day)
        short_body = tpl["active_body"].format(rank=rank_txt, white_dates=white_dates_short)
        featured_month_num = hmo

    # Notifications automatiques programmables sur Android & iOS (prochains 32 jours)
    scheduled_notifications: list[dict[str, Any]] = []
    eve_next_d = next_month_start - dt.timedelta(days=1)
    if eve_next_d >= d:
        scheduled_notifications.append({
            "id": 2001,
            "kind": "next_month_eve",
            "date": eve_next_d.isoformat(),
            "hour": 18,
            "minute": 0,
            "title": tpl["eve_title"].format(month=next_hname, year=next_hy),
            "body": tpl["eve_body"].format(rank=next_rank_txt),
        })
    if next_month_start >= d:
        scheduled_notifications.append({
            "id": 2002,
            "kind": "next_month_day1",
            "date": next_month_start.isoformat(),
            "hour": 7,
            "minute": 30,
            "title": tpl["day1_title"].format(month=next_hname, year=next_hy),
            "body": tpl["day1_body"].format(rank=next_rank_txt),
        })

    # Veille des 3 Jours Blancs (du mois en cours ou du prochain mois si déjà passés)
    white_eve_cur = month_start + dt.timedelta(days=white_day_nums[0] - 2)
    if white_eve_cur >= d and hmo != 9:
        scheduled_notifications.append({
            "id": 2003,
            "kind": "white_days_eve",
            "date": white_eve_cur.isoformat(),
            "hour": 19,
            "minute": 0,
            "title": tpl["white_eve_title"].format(month=hname, dates=white_dates_short),
            "body": tpl["white_eve_body"].format(month=hname, dates=white_dates_short),
        })
    elif next_hmo != 9:
        nw_nums = [14, 15, 16] if next_hmo == 12 else [13, 14, 15]
        nw_eve = next_month_start + dt.timedelta(days=nw_nums[0] - 2)
        nw_short = ", ".join(
            f"{(next_month_start + dt.timedelta(days=x - 1)).day:02d}/{(next_month_start + dt.timedelta(days=x - 1)).month:02d}"
            for x in nw_nums
        )
        scheduled_notifications.append({
            "id": 2003,
            "kind": "white_days_eve",
            "date": nw_eve.isoformat(),
            "hour": 19,
            "minute": 0,
            "title": tpl["white_eve_title"].format(month=next_hname, dates=nw_short),
            "body": tpl["white_eve_body"].format(month=next_hname, dates=nw_short),
        })

    # Rappels des 2 prochains Lundis/Jeudis (la veille à 19h30 pour préparer l'intention de jeûne)
    for idx_mt, mt in enumerate(mon_thu_days[:2]):
        mt_date = dt.date.fromisoformat(mt["date"])
        eve_mt = mt_date - dt.timedelta(days=1)
        if eve_mt >= d and hmo != 9:
            scheduled_notifications.append({
                "id": 2010 + idx_mt,
                "kind": "monday_thursday_eve",
                "date": eve_mt.isoformat(),
                "hour": 19,
                "minute": 30,
                "title": tpl["mon_thu_title"].format(weekday=mt["weekday"], month=hname),
                "body": tpl["mon_thu_body"].format(month=hname),
            })

    era = "AH" if is_en else "H"
    return {
        "hijri_year": hy,
        "hijri_month": hmo,
        "hijri_month_name": hname,
        "hijri_day": hijri_day,
        "hijri_label": f"{hijri_day} {hname} {hy} {era}",
        "month_start_date": month_start.isoformat(),
        "month_start_label": astro.fr_date(month_start, lang=astro_lang),
        "is_sacred": bool(meta["is_sacred"]),
        "has_special_fasting": bool(meta["has_special_fasting"]),
        "grade_level": meta["grade_level"],
        "rank_badge": rank_txt,
        "hadith_text": meta["hadith_en"] if is_en else meta["hadith_fr"],
        "hadith_source": meta["hadith_source"],
        "virtues_text": meta["virtues_en"] if is_en else meta["virtues_fr"],
        "fasting_guidance": meta["fasting_rule_en"] if is_en else meta["fasting_rule_fr"],
        "white_days": white_days,
        "white_days_hadith": (
            "“Fasting three days of every month (the 13th, 14th, and 15th) is like fasting the entire year.” — Sahih al-Bukhari (1979) & Sunan at-Tirmidhi (761)"
            if is_en else
            "« Jeûner trois jours de chaque mois (les 13e, 14e et 15e — Jours Blancs) équivaut au jeûne de toute l'année. » — Sahih al-Bukhari (1979) & Sunan at-Tirmidhi (761)"
        ),
        "monday_thursday_days": mon_thu_days,
        "monday_thursday_hadith": (
            "“Deeds are presented on Monday and Thursday, so I love for my deeds to be presented while I am fasting.” — Sunan at-Tirmidhi (747)"
            if is_en else
            "« Les œuvres sont présentées le lundi et le jeudi, et j'aime que mes œuvres soient présentées alors que je jeûne. » — Sunan at-Tirmidhi (747)"
        ),
        "special_events": special_events,
        "next_month": {
            "hijri_year": next_hy,
            "hijri_month": next_hmo,
            "hijri_month_name": next_hname,
            "start_date": next_month_start.isoformat(),
            "start_label": astro.fr_date(next_month_start, lang=astro_lang),
            "days_until": days_until_next,
            "is_sacred": bool(next_meta["is_sacred"]),
            "rank_badge": next_rank_txt,
            "hadith_text": next_meta["hadith_en"] if is_en else next_meta["hadith_fr"],
            "hadith_source": next_meta["hadith_source"],
            "virtues_text": next_meta["virtues_en"] if is_en else next_meta["virtues_fr"],
            "fasting_guidance": next_meta["fasting_rule_en"] if is_en else next_meta["fasting_rule_fr"],
        },
        "notification": {
            "kind": notif_kind,
            "featured_month": featured_month_num,
            "short_title": short_title,
            "short_body": short_body,
        },
        "scheduled_notifications": scheduled_notifications,
    }
