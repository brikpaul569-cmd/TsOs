import 'package:flutter/foundation.dart';

/// Constantes globales de la aplicación Trasteos Express.
abstract final class AppConstants {
  // ── API ──
  /// Set per build: `flutter build apk --dart-define=API_BASE_URL=https://api.example.com`.
  /// Defaults to a backend on the development machine, as seen from web or the Android emulator.
  static const String _configuredUrl = String.fromEnvironment('API_BASE_URL');

  static String get apiBaseUrl {
    if (_configuredUrl.isNotEmpty) return _configuredUrl;
    return kIsWeb ? 'http://localhost:3000' : 'http://10.0.2.2:3000';
  }

  // ── WebSocket ──
  static String get socketUrl => apiBaseUrl;

  // ── Secure Storage Keys ──
  static const String jwtStorageKey = 'trasteos_jwt_token';
  static const String userStorageKey = 'trasteos_user_data';

  /// Document whose photo was being taken, in case Android closes the app meanwhile.
  static const String pendingDocumentKey = 'trasteos_pending_document';

  /// Whether this phone already showed what the app is about.
  static const String welcomeSeenKey = 'trasteos_welcome_seen';

  // ── Mapas (Bogotá centro) ──
  static const double bogotaLat = 4.6097;
  static const double bogotaLng = -74.0817;
  static const double defaultZoom = 14.0;

  // ── Timeouts ──
  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 15);
}
