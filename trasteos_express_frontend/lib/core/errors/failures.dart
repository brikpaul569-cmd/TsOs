import 'package:equatable/equatable.dart';

/// Tipo base de fallo para toda la aplicación.
///
/// Extiende [Equatable] para comparación directa en tests y BLoC.
/// Cada feature puede extender esta clase para fallos específicos.
abstract class Failure extends Equatable {
  final String message;
  final int? statusCode;

  const Failure({required this.message, this.statusCode});

  @override
  List<Object?> get props => [message, statusCode];
}

/// Error del servidor (4xx / 5xx).
class ServerFailure extends Failure {
  const ServerFailure({required super.message, super.statusCode});
}

/// Sin conexión a internet.
class NetworkFailure extends Failure {
  const NetworkFailure({
    super.message = 'Sin conexión a internet. Verifica tu red.',
  });
}

/// Error de caché / almacenamiento local.
class CacheFailure extends Failure {
  const CacheFailure({
    super.message = 'Error al acceder al almacenamiento local.',
  });
}

/// Credenciales inválidas o token expirado.
class AuthFailure extends Failure {
  const AuthFailure({
    super.message = 'Sesión expirada. Inicia sesión nuevamente.',
    super.statusCode = 401,
  });
}

/// Error desconocido / inesperado.
class UnexpectedFailure extends Failure {
  const UnexpectedFailure({
    super.message = 'Ocurrió un error inesperado. Intenta de nuevo.',
  });
}
