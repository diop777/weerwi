import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

import '../data.dart';

/// Client Firebase Cloud Messaging (FCM / APNs) prêt pour la production.
///
/// S'active automatiquement dès que `google-services.json` (Android) et/ou
/// `GoogleService-Info.plist` (iOS) sont ajoutés par le propriétaire du projet Firebase,
/// tout en restant 100 % silencieux et sans crash si Firebase n'est pas encore configuré.
class WeerWiPushClient {
  static bool _started = false;
  static String? _token;

  static String? get currentToken => _token;

  static Future<void> initAndRegister({
    required String subscriberId,
    required String countryCode,
    required String lang,
    required double lat,
    required double lon,
    required String city,
  }) async {
    if (kIsWeb) return;
    try {
      if (!_started) {
        await Firebase.initializeApp();
        _started = true;
      }
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      final token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        _token = token;
        final platform = defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
        await Api.registerPushToken(
          subscriberId: subscriberId,
          fcmToken: token,
          platform: platform,
          countryCode: countryCode,
          lang: lang,
          lat: lat,
          lon: lon,
          city: city,
        );
      }
      messaging.onTokenRefresh.listen((newTok) async {
        if (newTok.isEmpty) return;
        _token = newTok;
        final platform = defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
        await Api.registerPushToken(
          subscriberId: subscriberId,
          fcmToken: newTok,
          platform: platform,
          countryCode: countryCode,
          lang: lang,
          lat: lat,
          lon: lon,
          city: city,
        );
      });
    } catch (_) {
      // Configuration Firebase native non encore ajoutée : fonctionnement normal sans erreur
    }
  }
}
