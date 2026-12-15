import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'i18n.dart';
import 'services/offline_astro.dart';

/// URL HTTPS de production configurable au build :
///   flutter build appbundle --dart-define=API_BASE_URL=https://weerwi-app.onrender.com
const String kProdApiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://weerwi-app.onrender.com',
);

/// Cache local persistant (session utilisateur + mode hors-ligne pour les calculs astronomiques)
class LocalCache {
  static Future<void> putJson(String key, Map<String, dynamic> data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('cache_$key', jsonEncode(data));
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> getJson(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('cache_$key');
      if (raw == null || raw.isEmpty) return null;
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveSession({
    required String identity,
    required String fullName,
    required bool isGuest,
    required City city,
    required String lang,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'weerwi_session',
        jsonEncode({
          'identity': identity,
          'full_name': fullName,
          'is_guest': isGuest,
          'lang': lang,
          'access_token': Api.accessToken,
          'city': {
            'name': city.name,
            'country': city.country,
            'flag': city.flag,
            'lat': city.lat,
            'lon': city.lon,
            'tz': city.tz,
            'country_code': city.countryCode,
            'region': city.region,
          },
        }),
      );
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> loadSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('weerwi_session');
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final savedTok = decoded['access_token'] as String?;
      if (savedTok != null && savedTok.isNotEmpty) {
        Api.accessToken = savedTok;
      }
      return decoded;
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearSession() async {
    try {
      Api.accessToken = null;
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('weerwi_session');
    } catch (_) {}
  }
}

class DialCountry {
  final String code; // ex: SN, FR, US, SA, AU
  final String name;
  final String nameEn;
  final String flag;
  final String dial; // ex: +221
  final String continent; // AF, EU, AS, AM, OC
  final String lang; // fr or en
  const DialCountry(
    this.code,
    this.name,
    this.flag,
    this.dial, [
    this.nameEn = '',
    this.continent = 'AF',
    this.lang = 'fr',
  ]);

  String label(String uiLang) => (uiLang != 'fr' && nameEn.isNotEmpty) ? nameEn : name;

  factory DialCountry.fromJson(Map<String, dynamic> j) {
    return DialCountry(
      (j['code'] as String?) ?? 'SN',
      (j['name'] as String?) ?? 'Sénégal',
      (j['flag'] as String?) ?? '🌍',
      (j['dial'] as String?) ?? '+221',
      (j['name_en'] as String?) ?? (j['name'] as String?) ?? '',
      (j['continent'] as String?) ?? 'AF',
      (j['lang'] as String?) ?? 'fr',
    );
  }
}

/// Pays francophones officiels dans le monde (tous les autres basculent automatiquement en anglais)
const Set<String> kFrancophoneCountries = {
  'SN', 'ML', 'MR', 'GN', 'CI', 'BF', 'NE', 'TG', 'BJ', 'GW', 'CV',
  'MA', 'DZ', 'TN', 'TD', 'CM', 'CF', 'GA', 'GQ', 'CG', 'CD', 'ST',
  'MG', 'KM', 'MU', 'SC', 'DJ', 'RW', 'BI',
  'FR', 'BE', 'LU', 'CH', 'AD', 'MC',
  'LB', 'CA', 'HT', 'VU',
};

bool isAnglophoneCountry(String code) => nativeLangForCountry(code) != 'fr';

String langForCountry(String code) => nativeLangForCountry(code);

final Map<String, String> kCountryNamesFr = {
  'SN': 'Sénégal', 'ML': 'Mali', 'GM': 'Gambie', 'MR': 'Mauritanie', 'GN': 'Guinée',
  'CI': "Côte d'Ivoire", 'BF': 'Burkina Faso', 'NE': 'Niger', 'TG': 'Togo', 'BJ': 'Bénin',
  'GW': 'Guinée-Bissau', 'CV': 'Cap-Vert', 'GH': 'Ghana', 'NG': 'Nigeria', 'SL': 'Sierra Leone', 'LR': 'Liberia',
  'MA': 'Maroc', 'DZ': 'Algérie', 'TN': 'Tunisie', 'EG': 'Égypte', 'ZA': 'Afrique du Sud',
  'FR': 'France', 'GB': 'Royaume-Uni', 'ES': 'Espagne', 'DE': 'Allemagne', 'IT': 'Italie', 'BE': 'Belgique', 'CH': 'Suisse',
  'SA': 'Arabie saoudite', 'AE': 'Émirats arabes unis', 'TR': 'Turquie', 'ID': 'Indonésie', 'PK': 'Pakistan', 'IN': 'Inde', 'MY': 'Malaisie',
  'US': 'États-Unis', 'CA': 'Canada', 'MX': 'Mexique', 'BR': 'Brésil', 'AR': 'Argentine', 'CL': 'Chili',
  'AU': 'Australie', 'NZ': 'Nouvelle-Zélande',
};

final Map<String, String> kCountryNamesEn = {
  'SN': 'Senegal', 'ML': 'Mali', 'GM': 'Gambia', 'MR': 'Mauritania', 'GN': 'Guinea',
  'CI': 'Ivory Coast', 'BF': 'Burkina Faso', 'NE': 'Niger', 'TG': 'Togo', 'BJ': 'Benin',
  'GW': 'Guinea-Bissau', 'CV': 'Cape Verde', 'GH': 'Ghana', 'NG': 'Nigeria', 'SL': 'Sierra Leone', 'LR': 'Liberia',
  'MA': 'Morocco', 'DZ': 'Algeria', 'TN': 'Tunisia', 'EG': 'Egypt', 'ZA': 'South Africa',
  'FR': 'France', 'GB': 'United Kingdom', 'ES': 'Spain', 'DE': 'Germany', 'IT': 'Italy', 'BE': 'Belgium', 'CH': 'Switzerland',
  'SA': 'Saudi Arabia', 'AE': 'United Arab Emirates', 'TR': 'Turkey', 'ID': 'Indonesia', 'PK': 'Pakistan', 'IN': 'India', 'MY': 'Malaysia',
  'US': 'United States', 'CA': 'Canada', 'MX': 'Mexico', 'BR': 'Brazil', 'AR': 'Argentina', 'CL': 'Chile',
  'AU': 'Australia', 'NZ': 'New Zealand',
};

void registerWorldCountries(List<DialCountry> list) {
  for (final c in list) {
    kCountryNamesFr[c.code.toUpperCase()] = c.name;
    kCountryNamesEn[c.code.toUpperCase()] = c.nameEn.isNotEmpty ? c.nameEn : c.name;
  }
}

String localizedCountryName(String code, String fallback, String lang) {
  final c = code.toUpperCase();
  if (lang == 'fr') return kCountryNamesFr[c] ?? fallback;
  return kCountryNamesEn[c] ?? fallback;
}

/// Liste initiale de repli (les 195 pays complets des 5 continents sont chargés dynamiquement depuis /countries)
const List<DialCountry> kWestAfricaDialCodes = [
  DialCountry('SN', 'Sénégal', '🇸🇳', '+221', 'Senegal', 'AF', 'fr'),
  DialCountry('ML', 'Mali', '🇲🇱', '+223', 'Mali', 'AF', 'fr'),
  DialCountry('GM', 'Gambie', '🇬🇲', '+220', 'Gambia', 'AF', 'en'),
  DialCountry('MR', 'Mauritanie', '🇲🇷', '+222', 'Mauritania', 'AF', 'fr'),
  DialCountry('GN', 'Guinée', '🇬🇳', '+224', 'Guinea', 'AF', 'fr'),
  DialCountry('CI', "Côte d'Ivoire", '🇨🇮', '+225', 'Ivory Coast', 'AF', 'fr'),
  DialCountry('BF', 'Burkina Faso', '🇧🇫', '+226', 'Burkina Faso', 'AF', 'fr'),
  DialCountry('NE', 'Niger', '🇳🇪', '+227', 'Niger', 'AF', 'fr'),
  DialCountry('TG', 'Togo', '🇹🇬', '+228', 'Togo', 'AF', 'fr'),
  DialCountry('BJ', 'Bénin', '🇧🇯', '+229', 'Benin', 'AF', 'fr'),
  DialCountry('MA', 'Maroc', '🇲🇦', '+212', 'Morocco', 'AF', 'fr'),
  DialCountry('DZ', 'Algérie', '🇩🇿', '+213', 'Algeria', 'AF', 'fr'),
  DialCountry('TN', 'Tunisie', '🇹🇳', '+216', 'Tunisia', 'AF', 'fr'),
  DialCountry('EG', 'Égypte', '🇪🇬', '+20', 'Egypt', 'AF', 'en'),
  DialCountry('GH', 'Ghana', '🇬🇭', '+233', 'Ghana', 'AF', 'en'),
  DialCountry('NG', 'Nigeria', '🇳🇬', '+234', 'Nigeria', 'AF', 'en'),
  DialCountry('ZA', 'Afrique du Sud', '🇿🇦', '+27', 'South Africa', 'AF', 'en'),
  DialCountry('FR', 'France', '🇫🇷', '+33', 'France', 'EU', 'fr'),
  DialCountry('GB', 'Royaume-Uni', '🇬🇧', '+44', 'United Kingdom', 'EU', 'en'),
  DialCountry('ES', 'Espagne', '🇪🇸', '+34', 'Spain', 'EU', 'en'),
  DialCountry('DE', 'Allemagne', '🇩🇪', '+49', 'Germany', 'EU', 'en'),
  DialCountry('SA', 'Arabie saoudite', '🇸🇦', '+966', 'Saudi Arabia', 'AS', 'en'),
  DialCountry('TR', 'Turquie', '🇹🇷', '+90', 'Turkey', 'AS', 'en'),
  DialCountry('ID', 'Indonésie', '🇮🇩', '+62', 'Indonesia', 'AS', 'en'),
  DialCountry('PK', 'Pakistan', '🇵🇰', '+92', 'Pakistan', 'AS', 'en'),
  DialCountry('US', 'États-Unis', '🇺🇸', '+1', 'United States', 'AM', 'en'),
  DialCountry('CA', 'Canada', '🇨🇦', '+1', 'Canada', 'AM', 'fr'),
  DialCountry('MX', 'Mexique', '🇲🇽', '+52', 'Mexico', 'AM', 'en'),
  DialCountry('BR', 'Brésil', '🇧🇷', '+55', 'Brazil', 'AM', 'en'),
  DialCountry('AU', 'Australie', '🇦🇺', '+61', 'Australia', 'OC', 'en'),
  DialCountry('NZ', 'Nouvelle-Zélande', '🇳🇿', '+64', 'New Zealand', 'OC', 'en'),
];

class City {
  final String name, region, country, flag, countryCode;
  final double lat, lon, tz;
  const City(
    this.name,
    this.country,
    this.flag,
    this.lat,
    this.lon,
    this.tz, [
    this.countryCode = 'SN',
    this.region = 'Dakar',
  ]);

  factory City.fromJson(Map<String, dynamic> j) {
    return City(
      (j['name'] as String?) ?? 'Dakar',
      (j['country'] as String?) ?? 'Sénégal',
      (j['flag'] as String?) ?? '🇸🇳',
      toD(j['lat']) ?? 14.6937,
      toD(j['lon']) ?? -17.4441,
      toD(j['tz']) ?? 0,
      (j['country_code'] as String?) ?? 'SN',
      (j['region'] as String?) ?? '',
    );
  }
}

/// Les 14 régions officielles du Sénégal (pays par défaut)
const List<City> kDefaultCountryCities = [
  City('Dakar', 'Sénégal', '🇸🇳', 14.6937, -17.4441, 0, 'SN', 'Dakar'),
  City('Thiès', 'Sénégal', '🇸🇳', 14.7886, -16.9260, 0, 'SN', 'Thiès'),
  City('Diourbel', 'Sénégal', '🇸🇳', 14.6550, -16.2314, 0, 'SN', 'Diourbel'),
  City('Saint-Louis', 'Sénégal', '🇸🇳', 16.0179, -16.4896, 0, 'SN', 'Saint-Louis'),
  City('Louga', 'Sénégal', '🇸🇳', 15.6186, -16.2244, 0, 'SN', 'Louga'),
  City('Kaolack', 'Sénégal', '🇸🇳', 14.1520, -16.0726, 0, 'SN', 'Kaolack'),
  City('Fatick', 'Sénégal', '🇸🇳', 14.3390, -16.4111, 0, 'SN', 'Fatick'),
  City('Kaffrine', 'Sénégal', '🇸🇳', 14.1059, -15.5508, 0, 'SN', 'Kaffrine'),
  City('Matam', 'Sénégal', '🇸🇳', 15.6559, -13.2554, 0, 'SN', 'Matam'),
  City('Tambacounda', 'Sénégal', '🇸🇳', 13.7707, -13.6673, 0, 'SN', 'Tambacounda'),
  City('Kédougou', 'Sénégal', '🇸🇳', 12.5579, -12.1743, 0, 'SN', 'Kédougou'),
  City('Kolda', 'Sénégal', '🇸🇳', 12.8939, -14.9412, 0, 'SN', 'Kolda'),
  City('Sédhiou', 'Sénégal', '🇸🇳', 12.7081, -15.5569, 0, 'SN', 'Sédhiou'),
  City('Ziguinchor', 'Sénégal', '🇸🇳', 12.5681, -16.2719, 0, 'SN', 'Ziguinchor'),
];

const kMonthsFr = [
  'janvier', 'février', 'mars', 'avril', 'mai', 'juin',
  'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'
];
const kMonthsEn = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December'
];
const kDaysFr = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
const kDaysEn = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String frDate(DateTime d, {bool weekday = false, String lang = 'fr'}) {
  final months = kMonthsByLang[lang] ?? kMonthsEn;
  final days = kDaysByLang[lang] ?? kDaysEn;
  if (lang == 'zh' || lang == 'ja') {
    final s = '${d.year}年${months[d.month - 1]}${d.day}日';
    return weekday ? '$s (${days[d.weekday - 1]})' : s;
  }
  if (lang == 'ko') {
    final s = '${d.year}년 ${months[d.month - 1]} ${d.day}일';
    return weekday ? '$s (${days[d.weekday - 1]})' : s;
  }
  final s = '${d.day} ${months[d.month - 1]} ${d.year}';
  if (lang == 'fr' || lang == 'ar' || lang == 'es' || lang == 'pt' || lang == 'it') {
    return weekday ? '${days[d.weekday - 1]} $s' : s;
  }
  return weekday ? '${days[d.weekday - 1]}, $s' : s;
}

double? toD(dynamic v) => (v as num?)?.toDouble();

class Api {
  static String? accessToken;

  static Map<String, String> _jsonHeaders() => {
        'Content-Type': 'application/json',
        if (accessToken != null && accessToken!.isNotEmpty) 'Authorization': 'Bearer $accessToken',
      };

  static String planTileTemplate = 'https://a.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png';
  static String satTileTemplate =
      'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}';

  static String get baseUrl {
    final u = buildUri('');
    final s = u.toString();
    return s.endsWith('/') ? s.substring(0, s.length - 1) : s;
  }

  static Future<Map<String, dynamic>> fetchClientConfig() async {
    try {
      final r = await http.get(buildUri('/config/client')).timeout(const Duration(seconds: 6));
      if (r.statusCode == 200) {
        final cfg = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
        final tiles = cfg['tiles'] as Map<String, dynamic>?;
        if (tiles != null) {
          final p = tiles['plan'] as String?;
          final s = tiles['satellite'] as String?;
          if (p != null && p.contains('{z}')) planTileTemplate = p;
          if (s != null && s.contains('{z}')) satTileTemplate = s;
        }
        return cfg;
      }
    } catch (_) {}
    return {};
  }

  static Uri buildUri(String path, [Map<String, String>? q]) {
    final base = kIsWeb ? Uri.base : Uri.parse(kProdApiBaseUrl);
    return base.replace(path: path, queryParameters: q);
  }

  static Future<Map<String, dynamic>> _decode(http.Response r) async {
    if (r.statusCode != 200) {
      throw Exception('HTTP ${r.statusCode}');
    }
    return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  }

  static Future<List<DialCountry>> countries() async {
    final r = await http.get(buildUri('/countries')).timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
    final raw = (jsonDecode(utf8.decode(r.bodyBytes)) as List).cast<Map<String, dynamic>>();
    final list = raw.map(DialCountry.fromJson).toList();
    registerWorldCountries(list);
    return list;
  }

  static Future<Map<String, dynamic>> sendOtp({
    required String firstName,
    required String lastName,
    required String contact,
    required String channel,
  }) async {
    final r = await http
        .post(
          buildUri('/auth/send-code'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'first_name': firstName,
            'last_name': lastName,
            'contact': contact,
            'channel': channel,
          }),
        )
        .timeout(const Duration(seconds: 20));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> verifyOtp({
    required String contact,
    required String code,
  }) async {
    final r = await http
        .post(
          buildUri('/auth/verify-code'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'contact': contact, 'code': code}),
        )
        .timeout(const Duration(seconds: 20));
    final data = await _decode(r);
    if (data['access_token'] is String && (data['access_token'] as String).isNotEmpty) {
      accessToken = data['access_token'] as String;
    }
    return data;
  }

  static Future<Map<String, dynamic>> evening(
    City c,
    DateTime d, {
    String lang = 'fr',
    String prayerMethod = 'auto',
  }) async {
    final cacheKey = 'evening_${c.countryCode}_${c.name}_${isoDate(d)}_$prayerMethod';
    try {
      final r = await http
          .post(buildUri('/moon'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'latitude': c.lat,
                'longitude': c.lon,
                'date': isoDate(d),
                'utc_offset': c.tz,
                'lang': lang,
                'country_code': c.countryCode,
                'prayer_method': prayerMethod,
              }))
          .timeout(const Duration(seconds: 40));
      final data = await _decode(r);
      await LocalCache.putJson(cacheKey, data);
      return data;
    } catch (_) {
      final cached = await LocalCache.getJson(cacheKey);
      if (cached != null) {
        return {...cached, 'offline_mode': true};
      }
      return OfflineAstroEngine.buildOfflineTonightFallback(
        lat: c.lat,
        lon: c.lon,
        utcOffsetHours: c.tz,
        dateIso: isoDate(d),
        countryCode: c.countryCode,
        lang: lang,
        prayerMethod: prayerMethod,
      );
    }
  }

  static Future<Map<String, dynamic>> qiblaLandmarks(double lat, double lon, {String lang = 'fr'}) async {
    final r = await http
        .get(buildUri('/qibla/landmarks', {
          'lat': lat.toStringAsFixed(6),
          'lon': lon.toStringAsFixed(6),
          'lang': lang,
        }))
        .timeout(const Duration(seconds: 15));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> month(City c, int year, int month, {String lang = 'fr'}) async {
    final r = await http
        .get(buildUri('/month', {
          'lat': '${c.lat}',
          'lon': '${c.lon}',
          'year': '$year',
          'month': '$month',
          'utc_offset': '${c.tz}',
          'lang': lang,
          'country_code': c.countryCode,
        }))
        .timeout(const Duration(seconds: 60));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> hilal(City c, DateTime from, {String lang = 'fr'}) async {
    final r = await http
        .get(buildUri('/hilal', {
          'lat': '${c.lat}',
          'lon': '${c.lon}',
          'date': isoDate(from),
          'utc_offset': '${c.tz}',
          'country_code': c.countryCode,
          'lang': lang,
        }))
        .timeout(const Duration(seconds: 90));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> hijriMonth(City c, int month, {String lang = 'fr'}) async {
    final r = await http
        .get(buildUri('/hijri-month', {
          'lat': '${c.lat}',
          'lon': '${c.lon}',
          'month': '$month',
          'utc_offset': '${c.tz}',
          'country_code': c.countryCode,
          'lang': lang,
        }))
        .timeout(const Duration(seconds: 90));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> regions({
    required String countryCode,
    required DateTime date,
    required int hijriMonth,
    required int dayOffset,
    String lang = 'fr',
  }) async {
    final r = await http
        .get(buildUri('/regions', {
          'country': countryCode,
          'date': isoDate(date),
          'hijri_month': '$hijriMonth',
          'day_offset': '$dayOffset',
          'lang': lang,
        }))
        .timeout(const Duration(seconds: 60));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> searchLocalities({
    required String query,
    required String countryCode,
    String lang = 'fr',
    int limit = 30,
  }) async {
    final r = await http
        .get(buildUri('/localities/search', {
          'q': query,
          'country': countryCode,
          'lang': lang,
          'limit': '$limit',
        }))
        .timeout(const Duration(seconds: 20));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> exploreRegion({
    required String countryCode,
    required String region,
    required DateTime date,
    required int hijriMonth,
    required int dayOffset,
    String lang = 'fr',
  }) async {
    final r = await http
        .get(buildUri('/region/explore', {
          'country': countryCode,
          'region': region,
          'date': isoDate(date),
          'hijri_month': '$hijriMonth',
          'day_offset': '$dayOffset',
          'lang': lang,
        }))
        .timeout(const Duration(seconds: 30));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> evaluateLocality({
    required String name,
    required double lat,
    required double lon,
    required String countryCode,
    String region = '',
    String department = '',
    String kind = 'Village',
    required DateTime date,
    required int hijriMonth,
    required int dayOffset,
    double? tz,
    String lang = 'fr',
  }) async {
    final q = <String, String>{
      'name': name,
      'lat': '$lat',
      'lon': '$lon',
      'country': countryCode,
      'region': region,
      'department': department,
      'kind': kind,
      'date': isoDate(date),
      'hijri_month': '$hijriMonth',
      'day_offset': '$dayOffset',
      'lang': lang,
    };
    if (tz != null) q['tz'] = '$tz';
    final r = await http.get(buildUri('/locality/evaluate', q)).timeout(const Duration(seconds: 30));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> worldTop5({
    required DateTime date,
    required int hijriMonth,
    required int dayOffset,
    String lang = 'fr',
  }) async {
    final r = await http
        .get(buildUri('/world-top5', {
          'date': isoDate(date),
          'hijri_month': '$hijriMonth',
          'day_offset': '$dayOffset',
          'lang': lang,
        }))
        .timeout(const Duration(seconds: 60));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> subscribeNotifications({
    required String subscriberId,
    required String countryCode,
    required String lang,
    required bool enabled,
    List<String>? topics,
  }) async {
    final payload = <String, dynamic>{
      'subscriber_id': subscriberId,
      'country_code': countryCode,
      'lang': lang,
      'enabled': enabled,
    };
    if (topics != null) {
      payload['topics'] = topics;
    }
    final r = await http
        .post(
          buildUri('/notifications/subscribe'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 20));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> weatherAlerts({
    required City city,
    String? lang,
  }) async {
    final q = <String, String>{
      'country_code': city.countryCode,
      'city': city.name,
      'lat': '${city.lat}',
      'lon': '${city.lon}',
    };
    if (lang != null && lang.isNotEmpty) q['lang'] = lang;
    final r = await http.get(buildUri('/weather/alerts', q)).timeout(const Duration(seconds: 20));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> notificationsFeed({
    String? lang,
    City? city,
    DateTime? date,
  }) async {
    final q = <String, String>{};
    if (lang != null && lang.isNotEmpty) q['lang'] = lang;
    if (date != null) q['date'] = isoDate(date);
    if (city != null) {
      q['country_code'] = city.countryCode;
      q['city'] = city.name;
      q['lat'] = '${city.lat}';
      q['lon'] = '${city.lon}';
      q['utc_offset'] = '${city.tz}';
    }
    final r = await http.get(buildUri('/notifications/feed', q)).timeout(const Duration(seconds: 60));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> gpsLocate({
    double? lat,
    double? lon,
    String? countryCode,
    String? lang,
  }) async {
    final q = <String, String>{};
    if (lat != null && lon != null) {
      q['lat'] = '$lat';
      q['lon'] = '$lon';
    }
    if (countryCode != null && countryCode.isNotEmpty) {
      q['country_code'] = countryCode;
    }
    if (lang != null && lang.isNotEmpty) {
      q['lang'] = lang;
    }
    final r = await http.get(buildUri('/gps-locate', q.isEmpty ? null : q)).timeout(const Duration(seconds: 20));
    return _decode(r);
  }

  static String bulletinUrl(City c, DateTime d, int hijriMonth, {String lang = 'fr'}) {
    return buildUri('/bulletin', {
      'city': c.name,
      'country': localizedCountryName(c.countryCode, c.country, lang),
      'country_code': c.countryCode,
      'lat': '${c.lat}',
      'lon': '${c.lon}',
      'utc_offset': '${c.tz}',
      'date': isoDate(d),
      'hijri_month': '$hijriMonth',
      'lang': lang,
    }).toString();
  }

  static String prayersPdfUrl(
    City c,
    DateTime d, {
    String lang = 'fr',
    String prayerMethod = 'auto',
  }) {
    return buildUri('/prayers/pdf', {
      'city': c.name,
      'country': localizedCountryName(c.countryCode, c.country, lang),
      'country_code': c.countryCode,
      'lat': '${c.lat}',
      'lon': '${c.lon}',
      'utc_offset': '${c.tz}',
      'date': isoDate(d),
      'prayer_method': prayerMethod,
      'lang': lang,
    }).toString();
  }

  static Future<List<int>> downloadPrayersPdfBytes(
    City c,
    DateTime d, {
    String lang = 'fr',
    String prayerMethod = 'auto',
  }) async {
    final uri = Uri.parse(prayersPdfUrl(c, d, lang: lang, prayerMethod: prayerMethod));
    final r = await http.get(uri).timeout(const Duration(seconds: 25));
    if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
    return r.bodyBytes;
  }

  static Future<Map<String, dynamic>> loginAccount({
    required String contact,
    required String password,
    String firstName = '',
    String lastName = '',
    String channel = 'sms',
    String countryCode = 'SN',
  }) async {
    final r = await http
        .post(
          buildUri('/auth/login'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'contact': contact,
            'password': password,
            'first_name': firstName,
            'last_name': lastName,
            'channel': channel,
            'country_code': countryCode,
          }),
        )
        .timeout(const Duration(seconds: 20));
    final data = await _decode(r);
    if (data['access_token'] is String && (data['access_token'] as String).isNotEmpty) {
      accessToken = data['access_token'] as String;
    }
    return data;
  }

  static Future<Map<String, dynamic>> deleteAccount(String contact) async {
    final r = await http
        .delete(
          buildUri('/auth/account'),
          headers: _jsonHeaders(),
          body: jsonEncode({'contact': contact}),
        )
        .timeout(const Duration(seconds: 20));
    accessToken = null;
    return _decode(r);
  }

  static Future<Map<String, dynamic>> registerPushToken({
    required String subscriberId,
    required String fcmToken,
    required String platform,
    required String countryCode,
    required String lang,
    required double lat,
    required double lon,
    required String city,
  }) async {
    final r = await http
        .post(
          buildUri('/notifications/register-token'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'subscriber_id': subscriberId,
            'fcm_token': fcmToken,
            'platform': platform,
            'country_code': countryCode,
            'lang': lang,
            'lat': lat,
            'lon': lon,
            'city': city,
          }),
        )
        .timeout(const Duration(seconds: 20));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> registerFcmToken({
    required String subscriberId,
    required String fcmToken,
    required String platform,
    required City city,
    required String lang,
  }) async {
    final r = await http
        .post(
          buildUri('/notifications/register-token'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'subscriber_id': subscriberId,
            'fcm_token': fcmToken,
            'platform': platform,
            'country_code': city.countryCode,
            'lang': lang,
            'lat': city.lat,
            'lon': city.lon,
            'city': city.name,
          }),
        )
        .timeout(const Duration(seconds: 20));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> reportSighting({
    required String reporter,
    required City city,
    required DateTime date,
    required String method,
    required String notes,
    required String lang,
  }) async {
    final r = await http
        .post(
          buildUri('/sightings/report'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'reporter': reporter,
            'country_code': city.countryCode,
            'city': city.name,
            'region': city.region,
            'lat': city.lat,
            'lon': city.lon,
            'date': isoDate(date),
            'utc_offset': city.tz,
            'method': method,
            'notes': notes,
            'lang': lang,
          }),
        )
        .timeout(const Duration(seconds: 25));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> sightings({String? countryCode, int limit = 20}) async {
    final q = <String, String>{'limit': '$limit'};
    if (countryCode != null && countryCode.isNotEmpty) q['country_code'] = countryCode;
    final r = await http.get(buildUri('/sightings', q)).timeout(const Duration(seconds: 20));
    return _decode(r);
  }

  static String privacyUrl(String lang) => buildUri('/privacy', {'lang': lang == 'fr' ? 'fr' : 'en'}).toString();
  static String termsUrl(String lang) => buildUri('/terms', {'lang': lang == 'fr' ? 'fr' : 'en'}).toString();

  static Future<Map<String, dynamic>> observatoryState({
    String? utcIso,
    String? dateIso,
    String criterion = 'odeh',
    required String countryCode,
    String? city,
    double? lat,
    double? lon,
    double? utcOffset,
    String lang = 'fr',
  }) async {
    final q = <String, String>{
      'criterion': criterion,
      'country_code': countryCode,
      'lang': lang,
    };
    if (utcIso != null && utcIso.isNotEmpty) q['utc_iso'] = utcIso;
    if (dateIso != null && dateIso.isNotEmpty) q['date'] = dateIso;
    if (city != null && city.isNotEmpty) q['city'] = city;
    if (lat != null) q['lat'] = lat.toStringAsFixed(4);
    if (lon != null) q['lon'] = lon.toStringAsFixed(4);
    if (utcOffset != null) q['utc_offset'] = '$utcOffset';
    final r = await http.get(buildUri('/observatory/state', q)).timeout(const Duration(seconds: 25));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> observatoryHijriPresets({
    required int year,
    required int hijriMonth,
    String lang = 'fr',
  }) async {
    final r = await http
        .get(buildUri('/observatory/hijri-presets', {
          'year': '$year',
          'hijri_month': '$hijriMonth',
          'lang': lang,
        }))
        .timeout(const Duration(seconds: 20));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> observatoryCountryZoom({
    required String countryCode,
    String? dateIso,
    String criterion = 'odeh',
    String lang = 'fr',
  }) async {
    final q = <String, String>{
      'country_code': countryCode,
      'criterion': criterion,
      'lang': lang,
    };
    if (dateIso != null && dateIso.isNotEmpty) q['date'] = dateIso;
    final r = await http.get(buildUri('/observatory/country-zoom', q)).timeout(const Duration(seconds: 25));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> observatoryRegionZoom({
    required String countryCode,
    required String region,
    double? lat,
    double? lon,
    String? dateIso,
    String criterion = 'odeh',
    String lang = 'fr',
  }) async {
    final q = <String, String>{
      'country_code': countryCode,
      'region': region,
      'criterion': criterion,
      'lang': lang,
    };
    if (lat != null) q['lat'] = lat.toStringAsFixed(4);
    if (lon != null) q['lon'] = lon.toStringAsFixed(4);
    if (dateIso != null && dateIso.isNotEmpty) q['date'] = dateIso;
    final r = await http.get(buildUri('/observatory/region-zoom', q)).timeout(const Duration(seconds: 25));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> hilalCameraStatus({
    required String countryCode,
    DateTime? date,
    double utcOffset = 0.0,
  }) async {
    final q = <String, String>{
      'country_code': countryCode,
      'utc_offset': '$utcOffset',
    };
    if (date != null) q['date'] = isoDate(date);
    final r = await http.get(buildUri('/hilal-camera/status', q)).timeout(const Duration(seconds: 20));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> hilalCameraCapture({
    required String imageBase64,
    required String reporter,
    required City city,
    required DateTime date,
    required double zoomLevel,
    double? pitchDeg,
    double clientScreenScore = 0.0,
    bool isPro = false,
    String lang = 'fr',
  }) async {
    final r = await http
        .post(
          buildUri('/hilal-camera/capture'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'image_base64': imageBase64,
            'reporter': reporter,
            'country_code': city.countryCode,
            'city': city.name,
            'lat': city.lat,
            'lon': city.lon,
            'utc_offset': city.tz,
            'date': isoDate(date),
            'zoom_level': zoomLevel,
            'pitch_deg': pitchDeg,
            'client_screen_score': clientScreenScore,
            'is_pro': isPro,
            'lang': lang,
          }),
        )
        .timeout(const Duration(seconds: 30));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> hilalCameraCountryFeed({
    required String countryCode,
    int limit = 10,
  }) async {
    final r = await http
        .get(buildUri('/hilal-camera/country-feed', {'country_code': countryCode, 'limit': '$limit'}))
        .timeout(const Duration(seconds: 20));
    return _decode(r);
  }
}
