import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../data.dart';
import 'offline_astro.dart';

/// Cache persistant 30 jours pour zones rurales sans Internet (195 pays) :
/// Pré-calcule et stocke localement les 30 prochains jours d'horaires de prière NOAA exacts
/// ainsi que le dernier guide du mois lunaire et les alertes spirituelles.
class Offline30DayCache {
  static const _kPrayersPrefix = 'weerwi_30d_prayers_v1_';
  static const _kSpiritualPrefix = 'weerwi_30d_spiritual_v1_';

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static Future<int> sync30Days({
    required City city,
    required String prayerMethod,
    Map<String, dynamic>? lunarMonthGuide,
    Map<String, dynamic>? smartAlerts,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now();
      final base = DateTime(now.year, now.month, now.day);
      final Map<String, Map<String, dynamic>> daysMap = {};
      for (int i = 0; i < 30; i++) {
        final d = base.add(Duration(days: i));
        daysMap[_iso(d)] = OfflineAstroEngine.computePrayerTimes(
          lat: city.lat,
          lon: city.lon,
          utcOffsetHours: city.tz,
          date: d,
          method: prayerMethod,
          countryCode: city.countryCode,
        );
      }
      final key = '$_kPrayersPrefix${city.countryCode}_${city.name}';
      await prefs.setString(
        key,
        jsonEncode({
          'synced_at': DateTime.now().toUtc().toIso8601String(),
          'city': city.name,
          'country_code': city.countryCode,
          'days': daysMap,
        }),
      );
      if (lunarMonthGuide != null || smartAlerts != null) {
        await prefs.setString(
          '$_kSpiritualPrefix${city.countryCode}',
          jsonEncode({
            'synced_at': DateTime.now().toUtc().toIso8601String(),
            if (lunarMonthGuide != null) 'lunar_month_guide': lunarMonthGuide,
            if (smartAlerts != null) 'smart_alerts': smartAlerts,
          }),
        );
      }
      return daysMap.length;
    } catch (_) {
      return 0;
    }
  }

  static Future<Map<String, dynamic>?> getCachedPrayersForDate(City city, DateTime d) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_kPrayersPrefix${city.countryCode}_${city.name}');
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final days = decoded['days'] as Map<String, dynamic>?;
      final entry = days?[_iso(d)];
      if (entry is Map<String, dynamic>) return entry;
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> loadCachedSpiritualBundle(String countryCode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_kSpiritualPrefix${countryCode.toUpperCase()}');
      if (raw == null || raw.isEmpty) return null;
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }
}
