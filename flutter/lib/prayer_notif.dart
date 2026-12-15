import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'services/adhan_player.dart';
import 'services/offline_astro.dart';

/// Préférences et alarmes natives programmées sur 7 jours (35 créneaux exacts via zonedSchedule)
/// avec choix du Muezzin authentique (La Mecque, Médine, Al-Aqsa, Le Caire, Maghreb/Afrique de l'Ouest, Al-Hussary)
/// et Adhan spécial Fajr (« As-salatu khayrun min an-nawm »).
class PrayerReminderService {
  static const _kPrefsKey = 'weerwi_prayer_settings_v1';
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static bool _initialized = false;
  static bool _tzInitialized = false;
  static void Function(String payload)? onNotificationTap;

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
          'sound': normalizeMuezzinId(decoded['sound'] as String?),
          'fajr_special': (decoded['fajr_special'] as bool?) ?? true,
          'enabled': Map<String, bool>.from((decoded['enabled'] as Map?) ?? {}),
        };
      }
    } catch (_) {}
    return {
      'method': 'auto',
      'lead_minutes': 0,
      'sound': 'adhan_makkah',
      'fajr_special': true,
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
    String sound = 'adhan_makkah',
    bool fajrSpecial = true,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _kPrefsKey,
        jsonEncode({
          'method': method,
          'lead_minutes': leadMinutes,
          'sound': normalizeMuezzinId(sound),
          'fajr_special': fajrSpecial,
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
      await _plugin.initialize(
        const InitializationSettings(android: androidInit, iOS: darwinInit),
        onDidReceiveNotificationResponse: (resp) {
          final p = resp.payload;
          if (p != null && p.isNotEmpty) {
            onNotificationTap?.call(p);
          }
        },
      );
      final androidPlugin =
          _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();
      await androidPlugin?.requestExactAlarmsPermission();
      _initialized = true;
    } catch (_) {}
  }

  /// Construit un canal Android dédié par Muezzin (obligatoire sur Android 8+ car le son d'un canal est immuable)
  /// et associe le clip vocal <29s `.wav` correspondant sur iPhone (iOS).
  static NotificationDetails _detailsForMuezzin({
    required String soundMode,
    required bool isFajr,
    required bool fajrSpecial,
  }) {
    final voice = findMuezzinById(soundMode);
    if (voice.id == 'silent') {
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
    if (voice.id == 'chime') {
      return const NotificationDetails(
        android: AndroidNotificationDetails(
          'weerwi_prayers_chime_v2',
          'WeerWi Prières (Sonnerie douce)',
          channelDescription: 'Rappels sonores doux des horaires de prière',
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
          sound: RawResourceAndroidNotificationSound('weerwi_adhan'),
        ),
        iOS: DarwinNotificationDetails(presentSound: true, sound: 'weerwi_adhan.wav'),
      );
    }

    final rawKey = (isFajr && fajrSpecial) ? 'adhan_fajr' : voice.rawResource;
    final chanLabel = (isFajr && fajrSpecial) ? 'Adhan Fajr (La Mecque)' : voice.nameFr;

    return NotificationDetails(
      android: AndroidNotificationDetails(
        'weerwi_muezzin_$rawKey',
        'WeerWi Adhan • $chanLabel',
        channelDescription: 'Appel à la prière par $chanLabel',
        importance: Importance.max,
        priority: Priority.max,
        playSound: true,
        sound: RawResourceAndroidNotificationSound(rawKey),
        audioAttributesUsage: AudioAttributesUsage.alarm,
      ),
      iOS: DarwinNotificationDetails(
        presentSound: true,
        sound: '$rawKey.wav',
      ),
    );
  }

  /// Programme les vraies alarmes natives Android/iOS sur les 7 prochains jours avec la voix du Muezzin choisi.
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
    String sound = 'adhan_makkah',
    bool fajrSpecial = true,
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
      final voice = findMuezzinById(sound);
      final nowUtc = DateTime.now().toUtc();
      final cityOffsetMin =
          utcOffsetHours != null ? (utcOffsetHours * 60.0).round() : DateTime.now().timeZoneOffset.inMinutes;
      final nowCityClock = nowUtc.add(Duration(minutes: cityOffsetMin));
      final int daysToSchedule = (lat != null && lon != null && utcOffsetHours != null) ? 7 : 1;

      for (int dayOffset = 0; dayOffset < daysToSchedule; dayOffset++) {
        final dayDate =
            DateTime.utc(nowCityClock.year, nowCityClock.month, nowCityClock.day).add(Duration(days: dayOffset));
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

          final targetUtc = DateTime.utc(dayDate.year, dayDate.month, dayDate.day, h, m)
              .subtract(Duration(minutes: cityOffsetMin + leadMinutes));
          if (!targetUtc.isAfter(nowUtc.add(const Duration(seconds: 5)))) {
            continue;
          }

          final scheduledTz = tz.TZDateTime.from(targetUtc, tz.UTC);
          final notifId = 500 + dayOffset * 10 + pIdx;
          final details = _detailsForMuezzin(
            soundMode: voice.id,
            isFajr: key == 'fajr',
            fajrSpecial: fajrSpecial,
          );
          final muezzinNote = voice.isAdhanVoice ? ' • ${voice.title(lang)}' : '';
          final title = '🕌 ${names[key]} • $hhmm ($cityName)';
          final body = leadMinutes > 0
              ? (lang == 'fr'
                  ? '${names[key]} dans $leadMinutes min à $cityName ($hhmm)$muezzinNote.'
                  : '${names[key]} in $leadMinutes min in $cityName ($hhmm)$muezzinNote.')
              : (lang == 'fr'
                  ? 'C’est l’heure de la prière ${names[key]} à $cityName ($hhmm)$muezzinNote.'
                  : 'It is time for ${names[key]} prayer in $cityName ($hhmm)$muezzinNote.');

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

  /// Planifie automatiquement sur Android & iOS les notifications courtes des mois lunaires :
  ///  - Veille & 1er jour de chaque nouveau mois lunaire (rang en Islam & mérites)
  ///  - Veille des 3 Jours Blancs (13, 14, 15) avec Hadith du Prophète ﷺ
  ///  - Rappel des lundis et jeudis (Sunna régulière du Prophète ﷺ)
  /// Au clic sur la notification, `payload = 'lunar_month_guide'` déclenche l'interstitiel AdMob puis la fiche complète.
  static Future<int> scheduleLunarMonthNotifications({
    required List<Map<String, dynamic>> items,
    required double utcOffsetHours,
  }) async {
    if (kIsWeb || items.isEmpty) return 0;
    await _ensureInitialized();
    int count = 0;
    try {
      for (int id = 2001; id <= 2020; id++) {
        await _plugin.cancel(id);
      }
      final nowUtc = DateTime.now().toUtc();
      final offsetMin = (utcOffsetHours * 60.0).round();
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'weerwi_lunar_months_v1',
          'WeerWi Mois Lunaires & Sunna',
          channelDescription: 'Annonces automatiques des débuts de mois lunaires, Jours Blancs et lundis/jeudis',
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
        ),
        iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
      );
      for (final item in items) {
        final id = (item['id'] as num?)?.toInt() ?? (2001 + count);
        final dateStr = (item['date'] as String?) ?? '';
        final parsed = DateTime.tryParse(dateStr);
        if (parsed == null) continue;
        final h = (item['hour'] as num?)?.toInt() ?? 18;
        final m = (item['minute'] as num?)?.toInt() ?? 0;
        final title = (item['title'] as String?) ?? '';
        final body = (item['body'] as String?) ?? '';
        if (title.isEmpty) continue;

        final targetUtc = DateTime.utc(parsed.year, parsed.month, parsed.day, h, m)
            .subtract(Duration(minutes: offsetMin));
        if (!targetUtc.isAfter(nowUtc.add(const Duration(seconds: 15)))) {
          continue;
        }
        await _plugin.zonedSchedule(
          id,
          title,
          body,
          tz.TZDateTime.from(targetUtc, tz.UTC),
          details,
          payload: 'lunar_month_guide',
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        );
        count++;
      }
    } catch (_) {}
    return count;
  }

  /// Planifie automatiquement sur Android & iOS les 4 alertes intelligentes :
  ///  - Vendredi (Joumou'a 08:30)
  ///  - Fenêtre Ciel Ouest ouverte (Maghrib - 15 min les soirs de Hilal)
  ///  - Suhoor (Fajr - 30 min) & Iftar (Maghrib) pendant Ramadan
  ///  - Alerte Éclipse Solaire/Lunaire (Salat al-Kousouf)
  static Future<int> scheduleSmartSpiritualNotifications({
    required List<Map<String, dynamic>> items,
    required double utcOffsetHours,
  }) async {
    if (kIsWeb || items.isEmpty) return 0;
    await _ensureInitialized();
    int count = 0;
    try {
      for (int id = 2101; id <= 2120; id++) {
        await _plugin.cancel(id);
      }
      final nowUtc = DateTime.now().toUtc();
      final offsetMin = (utcOffsetHours * 60.0).round();
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'weerwi_smart_spiritual_v1',
          'WeerWi Alertes Spirituelles & Éclipses',
          channelDescription: 'Joumou\'a, Fenêtre Hilal, Suhoor/Iftar Ramadan et Éclipses',
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
        ),
        iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
      );
      for (final item in items) {
        final id = (item['id'] as num?)?.toInt() ?? (2101 + count);
        final dateStr = (item['date'] as String?) ?? '';
        final parsed = DateTime.tryParse(dateStr);
        if (parsed == null) continue;
        final h = (item['hour'] as num?)?.toInt() ?? 8;
        final m = (item['minute'] as num?)?.toInt() ?? 30;
        final title = (item['title'] as String?) ?? '';
        final body = (item['body'] as String?) ?? '';
        final payload = (item['payload'] as String?) ?? 'friday_guide';
        if (title.isEmpty) continue;

        final targetUtc = DateTime.utc(parsed.year, parsed.month, parsed.day, h, m)
            .subtract(Duration(minutes: offsetMin));
        if (!targetUtc.isAfter(nowUtc.add(const Duration(seconds: 15)))) {
          continue;
        }
        await _plugin.zonedSchedule(
          id,
          title,
          body,
          tz.TZDateTime.from(targetUtc, tz.UTC),
          details,
          payload: payload,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        );
        count++;
      }
    } catch (_) {}
    return count;
  }
}
