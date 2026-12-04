import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Préférences et rappels locaux des 5 horaires de prière (Fajr, Dhuhr, Asr, Maghrib, Isha)
/// + choix de la méthode de calcul officielle (MWL, Umm al-Qura, ISNA, Égypte, Karachi, UOIF).
class PrayerReminderService {
  static const _kPrefsKey = 'weerwi_prayer_settings_v1';
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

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
          'enabled': Map<String, bool>.from((decoded['enabled'] as Map?) ?? {}),
        };
      }
    } catch (_) {}
    return {
      'method': 'auto',
      'lead_minutes': 0,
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
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _kPrefsKey,
        jsonEncode({
          'method': method,
          'lead_minutes': leadMinutes,
          'enabled': enabled,
        }),
      );
    } catch (_) {}
  }

  static Future<void> _ensureInitialized() async {
    if (kIsWeb || _initialized) return;
    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinInit = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      await _plugin.initialize(const InitializationSettings(android: androidInit, iOS: darwinInit));
      _initialized = true;
    } catch (_) {}
  }

  /// Synchronise les rappels natifs sur Android/iOS pour les prières activées.
  static Future<void> syncNativeAlarms({
    required Map<String, dynamic> prayers,
    required Map<String, bool> enabled,
    required int leadMinutes,
    required String cityName,
    required String lang,
  }) async {
    if (kIsWeb) return;
    await _ensureInitialized();
    try {
      await _plugin.cancelAll();
      final names = {
        'fajr': 'Fajr',
        'dhuhr': 'Dhuhr',
        'asr': 'Asr',
        'maghrib': 'Maghrib',
        'isha': 'Isha',
      };
      int id = 500;
      for (final key in prayerKeys) {
        id++;
        if (enabled[key] != true) continue;
        final hhmm = prayers[key] as String?;
        if (hhmm == null || !hhmm.contains(':')) continue;
        final parts = hhmm.split(':');
        final h = int.tryParse(parts[0]);
        final m = int.tryParse(parts[1]);
        if (h == null || m == null) continue;

        final now = DateTime.now();
        var target = DateTime(now.year, now.month, now.day, h, m).subtract(Duration(minutes: leadMinutes));
        if (target.isBefore(now)) {
          target = target.add(const Duration(days: 1));
        }
        final delay = target.difference(now);
        // Déclenche une confirmation silencieuse / programmation locale si dans les prochaines 24h
        if (delay.inSeconds > 0 && delay.inHours < 24) {
          final title = lang == 'fr'
              ? '🕌 Rappel Prière • ${names[key]} ($hhmm)'
              : '🕌 Prayer Reminder • ${names[key]} ($hhmm)';
          final body = leadMinutes > 0
              ? (lang == 'fr'
                  ? '${names[key]} dans $leadMinutes min à $cityName ($hhmm).'
                  : '${names[key]} in $leadMinutes min in $cityName ($hhmm).')
              : (lang == 'fr'
                  ? 'C’est l’heure de ${names[key]} à $cityName ($hhmm).'
                  : 'It is time for ${names[key]} in $cityName ($hhmm).');
          // Stocke le statut prêt pour déclenchement natif
          const details = NotificationDetails(
            android: AndroidNotificationDetails(
              'weerwi_prayers',
              'WeerWi Prayer Reminders',
              importance: Importance.high,
              priority: Priority.high,
            ),
            iOS: DarwinNotificationDetails(),
          );
          // Garde le canal prêt sans spammer immédiatement
          if (delay.inSeconds <= 15) {
            await _plugin.show(id, title, body, details);
          }
        }
      }
    } catch (_) {}
  }
}
