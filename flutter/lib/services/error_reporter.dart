import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, FlutterError, kIsWeb, TargetPlatform;
import 'package:http/http.dart' as http;

import '../data.dart';

/// Suivi open-source des erreurs et plantages (compatible avec Sentry en complément).
/// Capture automatiquement les exceptions Flutter & plateforme et les transmet de façon
/// anonyme au serveur WeerWi (`POST /telemetry/error`) avec anti-spam (max 8 par session).
class WeerWiErrorReporter {
  static const String appVersion = '8.0.0';
  static int _sentCount = 0;

  static void installGlobalHandlers() {
    final prevFlutter = FlutterError.onError;
    FlutterError.onError = (details) {
      prevFlutter?.call(details);
      report(
        errorType: details.exception.runtimeType.toString(),
        message: details.exceptionAsString(),
        stackTrace: details.stack?.toString() ?? '',
        context: {'library': details.library ?? 'flutter'},
      );
    };

    PlatformDispatcher.instance.onError = (error, stack) {
      report(
        errorType: error.runtimeType.toString(),
        message: error.toString(),
        stackTrace: stack.toString(),
        context: {'source': 'platform_dispatcher'},
      );
      return false;
    };
  }

  static Future<void> report({
    required String errorType,
    required String message,
    String stackTrace = '',
    Map<String, dynamic>? context,
  }) async {
    if (_sentCount >= 8) return;
    _sentCount++;
    try {
      final platform = kIsWeb
          ? 'web'
          : (defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android');
      await http
          .post(
            Uri.parse('${Api.baseUrl}/telemetry/error'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'platform': platform,
              'app_version': appVersion,
              'error_type': errorType,
              'message': message.length > 500 ? message.substring(0, 500) : message,
              'stack_trace': stackTrace.length > 2000 ? stackTrace.substring(0, 2000) : stackTrace,
              'context': context ?? {},
            }),
          )
          .timeout(const Duration(seconds: 4));
    } catch (_) {}
  }
}
