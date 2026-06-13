/// Constantes globales de la aplicación Trasteos Express.
///
/// Las URLs base se configuran aquí para apuntar al backend NestJS.
/// En producción, cámbiala por el dominio real.
import 'package:flutter/foundation.dart';

abstract final class AppConstants {
  // ── API ──
  static String get apiBaseUrl {
    if (kIsWeb) return 'http://localhost:3000'; // web
    return 'http://10.0.2.2:3000'; // emulador Android
  }

  // ── WebSocket ──
  static String get socketUrl {
    if (kIsWeb) return 'http://localhost:3000';
    return 'http://10.0.2.2:3000';
  }

  // ── Secure Storage Keys ──
  static const String jwtStorageKey = 'trasteos_jwt_token';
  static const String userStorageKey = 'trasteos_user_data';

  // ── Mapas (Bogotá centro) ──
  static const double bogotaLat = 4.6097;
  static const double bogotaLng = -74.0817;
  static const double defaultZoom = 14.0;

  // ── Timeouts ──
  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 15);
}
