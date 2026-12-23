import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config/app_constants.dart';

/// Cliente HTTP centralizado con [Dio].
///
/// Inyecta automáticamente el JWT en cada request y maneja
/// refresh / logout en respuestas 401.
class ApiClient {
  late final Dio _dio;
  final FlutterSecureStorage _storage;

  /// Called when the backend rejects the session (expired or invalid token).
  VoidCallback? onSessionExpired;

  ApiClient({required FlutterSecureStorage storage}) : _storage = storage {
    _dio = Dio(
      BaseOptions(
        baseUrl: AppConstants.apiBaseUrl,
        connectTimeout: AppConstants.connectTimeout,
        receiveTimeout: AppConstants.receiveTimeout,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: _onRequest,
        onError: _onError,
      ),
    );

    if (kDebugMode) {
      _dio.interceptors.add(
        LogInterceptor(
          // Headers and bodies carry tokens and passwords: never log them.
          requestHeader: false,
          responseHeader: false,
          logPrint: (obj) => debugPrint('[Dio] $obj'),
        ),
      );
    }
  }

  Dio get dio => _dio;

  /// Inyecta el Bearer token si existe en el storage.
  Future<void> _onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final token = await _storage.read(key: AppConstants.jwtStorageKey);
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  /// Manejo global de errores HTTP.
  Future<void> _onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    // Un 401 al iniciar sesión son credenciales incorrectas, no una sesión vencida.
    if (err.response?.statusCode == 401 && err.requestOptions.path != '/auth/login') {
      await _storage.delete(key: AppConstants.jwtStorageKey);
      await _storage.delete(key: AppConstants.userStorageKey);
      // The next one to sign in may be someone else.
      await _storage.delete(key: AppConstants.pendingDocumentKey);
      onSessionExpired?.call();
    }
    handler.next(err);
  }
}
