import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../local_api.dart';

/// Reports uncaught Flutter runtime errors and serious client issues to the
/// Tobi backend so they appear in real time inside the Admin Dashboard.
class TobiErrorReporter {
  TobiErrorReporter._();

  static bool _installed = false;
  static final Map<String, DateTime> _recentFingerprints = {};

  static void install() {
    if (_installed) return;
    _installed = true;

    final previousFlutterError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      previousFlutterError?.call(details);
      report(
        level: 'error',
        source: 'flutter-client',
        route: details.library ?? 'ui',
        message: details.exceptionAsString(),
        details: details.stack?.toString() ?? '',
      );
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      report(
        level: 'error',
        source: 'flutter-client',
        route: 'async',
        message: error.toString(),
        details: stack.toString(),
      );
      return false;
    };
  }

  static void report({
    String level = 'error',
    String source = 'flutter-client',
    String route = '',
    required String message,
    String details = '',
  }) {
    final cleanMessage = message.trim();
    if (cleanMessage.isEmpty) return;

    // Deduplicate bursts of identical errors within 60 seconds.
    final fingerprint = '$source|$route|${cleanMessage.substring(0, cleanMessage.length > 100 ? 100 : cleanMessage.length)}';
    final now = DateTime.now();
    final last = _recentFingerprints[fingerprint];
    if (last != null && now.difference(last).inSeconds < 60) {
      return;
    }
    if (_recentFingerprints.length > 80) {
      _recentFingerprints.clear();
    }
    _recentFingerprints[fingerprint] = now;

    unawaited(_postError(
      level: level,
      source: source,
      route: route,
      message: cleanMessage.length > 480 ? cleanMessage.substring(0, 480) : cleanMessage,
      details: details.length > 3200 ? details.substring(0, 3200) : details,
    ));
  }

  static Future<void> _postError({
    required String level,
    required String source,
    required String route,
    required String message,
    required String details,
  }) async {
    try {
      final base = LocalApiClient.instance.baseUrl.trim();
      if (base.isEmpty) return;
      final uri = Uri.parse('$base/telemetry/client-error');
      await http
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'level': level,
              'source': source,
              'route': route,
              'message': message,
              'details': details,
            }),
          )
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      // Never cascade error reporting failures.
    }
  }
}
