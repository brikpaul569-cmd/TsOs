/// Excepción del servidor — lanzada desde los datasources.
class ServerException implements Exception {
  final String message;
  final int? statusCode;

  const ServerException({required this.message, this.statusCode});

  @override
  String toString() => 'ServerException($statusCode): $message';
}

/// Excepción de caché / almacenamiento local.
class CacheException implements Exception {
  final String message;

  const CacheException({this.message = 'Error de caché local'});

  @override
  String toString() => 'CacheException: $message';
}

/// Excepción de autenticación (401 / token inválido).
class AuthException implements Exception {
  final String message;

  const AuthException({this.message = 'No autenticado'});

  @override
  String toString() => 'AuthException: $message';
}
