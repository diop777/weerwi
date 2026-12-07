import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'services/offline_astro.dart';

/// Préférences et alarmes natives programmées sur 7 jours (35 créneaux exacts via zonedSchedule)
/// pour les 5 prières (Fajr, Dhuhr, Asr, Maghrib, Isha) + méthode de calcul officielle + choix audio.
class PrayerReminderService {
  static const _kPrefsKey = 'weerwi_prayer_settings_v1';
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static bool _initialized = false;
  static bool _tzInitialized = false;

  static const List<String> prayerKeys = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'];

  static Future<Map<String, dynamic>> loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kPrefsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        return {
          'method': (decoded['method'] as String?) ?? 'auto',
          'lead_minutes': (decoded['lead_minutes'] as int?) ?? 0,
          'sound': (decoded['sound'] as String?) ?? 'adhan',
          'enabled': Map<String, bool>.from((decoded['enabled'] as Map?) ?? {}),
        };
      }
    } catch (_) {}
    return {
      'method': 'auto',
      'lead_minutes': 0,
      'sound': 'adhan',
      'enabled': {
        'fajr': true,
        'dhuhr': false,
        'asr': false,
        'maghrib': true,
        'isha': false,
      },
    };
  }

  static Future<void> saveSettings({
    required String method,
    required int leadMinutes,
    required Map<String, bool> enabled,
    String sound = 'adhan',
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _kPrefsKey,
        jsonEncode({
          'method': method,
          'lead_minutes': leadMinutes,
          'sound': sound,
          'enabled': enabled,
        }),
      );
    } catch (_) {}
  }

  static Future<void> _ensureInitialized() async {
    if (kIsWeb) return;
    if (!_tzInitialized) {
      tz_data.initializeTimeZones();
      _tzInitialized = true;
    }
    if (_initialized) return;
    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinInit = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      await _plugin.initialize(const InitializationSettings(android: androidInit, iOS: darwinInit));
      final androidPlugin =
          _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();
      await androidPlugin?.requestExactAlarmsPermission();
      _initialized = true;
    } catch (_) {}
  }

  static NotificationDetails _detailsForSound(String soundMode) {
    if (soundMode == 'silent') {
      return const NotificationDetails(
        android: AndroidNotificationDetails(
          'weerwi_prayers_silent',
          'WeerWi Prières (Silencieux)',
          channelDescription: 'Rappels visuels des horaires de prière',
          importance: Importance.high,
          priority: Priority.high,
          playSound: false,
        ),
        iOS: DarwinNotificationDetails(presentSound: false),
      );
    }
    if (soundMode == 'chime') {
      return const NotificationDetails(
        android: AndroidNotificationDetails(
          'weerwi_prayers_chime',
          'WeerWi Prières (Sonnerie douce)',
          channelDescription: 'Rappels sonores doux des horaires de prière',
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
        ),
        iOS: DarwinNotificationDetails(presentSound: true),
      );
    }
    return const NotificationDetails(
      android: AndroidNotificationDetails(
        'weerwi_prayers_adhan',
        'WeerWi Prières (Appel mélodique)',
        channelDescription: 'Alarmes exactes des 5 prières quotidiennes',
        importance: Importance.max,
        priority: Priority.max,
        playSound: true,
        sound: RawResourceAndroidNotificationSound('weerwi_adhan'),
      ),
      iOS: DarwinNotificationDetails(presentSound: true, sound: 'weerwi_adhan.wav'),
    );
  }

  /// Programme les vraies alarmes natives Android/iOS sur les 7 prochains jours (app fermée incluse).
  static Future<int> syncNativeAlarms({
    required Map<String, dynamic> prayers,
    required Map<String, bool> enabled,
    required int leadMinutes,
    required String cityName,
    required String lang,
    double? lat,
    double? lon,
    double? utcOffsetHours,
    String method = 'auto',
    String countryCode = 'SN',
    String sound = 'adhan',
  }) async {
    if (kIsWeb) return 0;
    await _ensureInitialized();
    int scheduledCount = 0;
    try {
      await _plugin.cancelAll();
      final names = {
        'fajr': 'Fajr',
        'dhuhr': 'Dhuhr',
        'asr': 'Asr',
        'maghrib': 'Maghrib',
        'isha': 'Isha',
      };
      final details = _detailsForSound(sound);
      final nowUtc = DateTime.now().toUtc();
      final cityOffsetMin = utcOffsetHours != null ? (utcOffsetHours * 60.0).round() : DateTime.now().timeZoneOffset.inMinutes;
      final nowCityClock = nowUtc.add(Duration(minutes: cityOffsetMin));
      final int daysToSchedule = (lat != null && lon != null && utcOffsetHours != null) ? 7 : 1;

      for (int dayOffset = 0; dayOffset < daysToSchedule; dayOffset++) {
        final dayDate = DateTime.utc(nowCityClock.year, nowCityClock.month, nowCityClock.day)
            .add(Duration(days: dayOffset));
        final Map<String, dynamic> dayPrayers = (dayOffset == 0)
            ? prayers
            : OfflineAstroEngine.computePrayerTimes(
                lat: lat!,
                lon: lon!,
                utcOffsetHours: utcOffsetHours!,
                date: dayDate,
                method: method,
                countryCode: countryCode,
              );

        for (int pIdx = 0; pIdx < prayerKeys.length; pIdx++) {
          final key = prayerKeys[pIdx];
          if (enabled[key] != true) continue;
          final hhmm = dayPrayers[key] as String?;
          if (hhmm == null || !hhmm.contains(':')) continue;
          final parts = hhmm.split(':');
          final h = int.tryParse(parts[0]);
          final m = int.tryParse(parts[1]);
          if (h == null || m == null) continue;

          // Instant UTC exact à partir de l'heure locale de la ville (indépendant du fuseau OS de l'appareil)
          final targetUtc = DateTime.utc(dayDate.year, dayDate.month, dayDate.day, h, m)
              .subtract(Duration(minutes: cityOffsetMin + leadMinutes));
          if (!targetUtc.isAfter(nowUtc.add(const Duration(seconds: 5)))) {
            continue;
          }

          final scheduledTz = tz.TZDateTime.from(targetUtc, tz.UTC);
          final notifId = 500 + dayOffset * 10 + pIdx;
          final title = lang == 'fr'
              ? '🕌 ${names[key]} • $hhmm ($cityName)'
              : '🕌 ${names[key]} • $hhmm ($cityName)';
          final body = leadMinutes > 0
              ? (lang == 'fr'
                  ? '${names[key]} dans $leadMinutes min à $cityName ($hhmm).'
                  : '${names[key]} in $leadMinutes min in $cityName ($hhmm).')
              : (lang == 'fr'
                  ? 'C’est l’heure de la prière ${names[key]} à $cityName ($hhmm).'
                  : 'It is time for ${names[key]} prayer in $cityName ($hhmm).');

          await _plugin.zonedSchedule(
            notifId,
            title,
            body,
            scheduledTz,
            details,
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
          );
          scheduledCount++;
        }
      }
    } catch (_) {}
    return scheduledCount;
  }
}
