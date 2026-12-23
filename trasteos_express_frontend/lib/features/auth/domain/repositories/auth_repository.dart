import 'package:dartz/dartz.dart';

import '../../../../core/errors/failures.dart';
import '../entities/user_entity.dart';

/// Contrato del repositorio de autenticación (capa Domain).
abstract class AuthRepository {
  /// Inicia sesión con email/password y retorna el usuario autenticado.
  Future<Either<Failure, UserEntity>> login({
    required String email,
    required String password,
  });

  /// Registra un nuevo usuario (rol USER).
  Future<Either<Failure, UserEntity>> registerUser({
    required String name,
    required String email,
    required String password,
    required String phone,
  });

  /// Registra un nuevo conductor (rol DRIVER).
  Future<Either<Failure, UserEntity>> registerDriver({
    required String name,
    required String email,
    required String password,
    required String phone,
    required String vehiclePlate,
    required String vehicleBrand,
    required String vehicleModel,
    String vehicleType,
    String vehicleColor,
    double cargoCapacity,
  });

  /// Recupera el usuario cacheado en secure storage (auto-login).
  Future<Either<Failure, UserEntity>> getCachedUser();

  /// Obtiene el perfil actual desde el backend (GET /auth/me).
  Future<Either<Failure, UserEntity>> getCurrentUser();

  /// Cierra sesión: borra JWT y datos locales.
  Future<Either<Failure, void>> logout();

  /// Elimina la cuenta en el servidor (POST /account/delete) y todo lo guardado en el teléfono.
  Future<Either<Failure, void>> deleteAccount(String password);

  /// Cambia el teléfono propio (PATCH /account).
  Future<Either<Failure, void>> changePhone(String phone);

  /// Cambia el vehículo (PUT /drivers/me/vehicle). La cuenta vuelve a revisión.
  Future<Either<Failure, void>> changeVehicle(VehicleChange vehicle);

  /// Actualiza la disponibilidad del conductor (PATCH /drivers/me/availability).
  Future<Either<Failure, UserEntity>> updateDriverAvailability(bool available);
}
