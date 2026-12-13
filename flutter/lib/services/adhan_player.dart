export 'adhan_player_mobile.dart' if (dart.library.html) 'adhan_player_web.dart';

/// Métadonnées d'une voix de Muezzin ou sonnerie de prière dans WeerWi.
class MuezzinVoice {
  final String id;
  final String icon;
  final String nameFr;
  final String nameEn;
  final String mosqueFr;
  final String mosqueEn;
  final String rawResource; // Nom du fichier dans res/raw (Android), ios/Runner (.wav) et audio/ (.mp3)
  final bool isAdhanVoice;

  const MuezzinVoice({
    required this.id,
    required this.icon,
    required this.nameFr,
    required this.nameEn,
    required this.mosqueFr,
    required this.mosqueEn,
    required this.rawResource,
    this.isAdhanVoice = true,
  });

  String title(String lang) => lang == 'fr' ? nameFr : nameEn;
  String subtitle(String lang) => lang == 'fr' ? mosqueFr : mosqueEn;
}

/// Catalogue officiel des Muezzins authentiques intégrés 100 % hors-ligne dans WeerWi.
const List<MuezzinVoice> kWeerWiMuezzins = [
  MuezzinVoice(
    id: 'adhan_makkah',
    icon: '🕋',
    nameFr: 'Cheikh Ali Ahmed Mulla',
    nameEn: 'Sheikh Ali Ahmed Mulla',
    mosqueFr: 'La Mecque • Masjid al-Haram',
    mosqueEn: 'Makkah • Masjid al-Haram',
    rawResource: 'adhan_makkah',
  ),
  MuezzinVoice(
    id: 'adhan_madinah',
    icon: '🕌',
    nameFr: 'Adhan de Médine',
    nameEn: 'Madinah Adhan',
    mosqueFr: 'Médine • Masjid an-Nabawi',
    mosqueEn: 'Madinah • Masjid an-Nabawi',
    rawResource: 'adhan_madinah',
  ),
  MuezzinVoice(
    id: 'adhan_aqsa',
    icon: '🌙',
    nameFr: 'Cheikh Naji Qazzaz',
    nameEn: 'Sheikh Naji Qazzaz',
    mosqueFr: 'Jérusalem • Mosquée Al-Aqsa',
    mosqueEn: 'Jerusalem • Al-Aqsa Mosque',
    rawResource: 'adhan_aqsa',
  ),
  MuezzinVoice(
    id: 'adhan_cairo',
    icon: '🇪🇬',
    nameFr: 'Cheikh Abdul Basit Abdus Samad',
    nameEn: 'Sheikh Abdul Basit Abdus Samad',
    mosqueFr: 'Le Caire • École égyptienne classique',
    mosqueEn: 'Cairo • Classic Egyptian Recitation',
    rawResource: 'adhan_cairo',
  ),
  MuezzinVoice(
    id: 'adhan_maghreb',
    icon: '🌍',
    nameFr: 'Adhan Maliki Traditionnel',
    nameEn: 'Traditional Maliki Adhan',
    mosqueFr: 'Afrique de l’Ouest & Maghreb',
    mosqueEn: 'West Africa & Maghreb Style',
    rawResource: 'adhan_maghreb',
  ),
  MuezzinVoice(
    id: 'adhan_hussary',
    icon: '🎙️',
    nameFr: 'Cheikh Mahmoud Khalil Al-Hussary',
    nameEn: 'Sheikh Mahmoud Khalil Al-Hussary',
    mosqueFr: 'Adhan mélodique apaisant',
    mosqueEn: 'Soothing Melodic Adhan',
    rawResource: 'adhan_hussary',
  ),
  MuezzinVoice(
    id: 'chime',
    icon: '🔔',
    nameFr: 'Sonnerie douce discrète',
    nameEn: 'Soft Discreet Chime',
    mosqueFr: 'Idéal au travail ou en réunion',
    mosqueEn: 'Ideal at work or in meetings',
    rawResource: 'weerwi_adhan',
    isAdhanVoice: false,
  ),
  MuezzinVoice(
    id: 'silent',
    icon: '🔕',
    nameFr: 'Notification silencieuse',
    nameEn: 'Silent Visual Alert',
    mosqueFr: 'Alerte visuelle uniquement (sans son)',
    mosqueEn: 'Visual notification only (no sound)',
    rawResource: '',
    isAdhanVoice: false,
  ),
];

String normalizeMuezzinId(String? raw) {
  if (raw == null || raw.isEmpty || raw == 'adhan') return 'adhan_makkah';
  for (final m in kWeerWiMuezzins) {
    if (m.id == raw) return m.id;
  }
  return 'adhan_makkah';
}

MuezzinVoice findMuezzinById(String? id) {
  final norm = normalizeMuezzinId(id);
  return kWeerWiMuezzins.firstWhere((m) => m.id == norm, orElse: () => kWeerWiMuezzins.first);
}
