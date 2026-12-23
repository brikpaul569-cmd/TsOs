import 'dart:convert';
import 'package:dartz/dartz.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../../core/config/app_constants.dart';
import '../../../../core/errors/exceptions.dart';
import '../../../../core/errors/failures.dart';
import '../../domain/entities/user_entity.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/auth_remote_datasource.dart';
import '../models/user_model.dart';

class AuthRepositoryImpl implements AuthRepository {
  final AuthRemoteDatasource remoteDatasource;
  final FlutterSecureStorage secureStorage;

  AuthRepositoryImpl({
    required this.remoteDatasource,
    required this.secureStorage,
  });

  // ─── Login ──────────────────────────────────────────────────────────────────
  @override
  Future<Either<Failure, UserEntity>> login({
    required String email,
    required String password,
  }) async {
    try {
      final res = await remoteDatasource.login(email: email, password: password);
      return _saveAndReturn(res);
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, statusCode: e.statusCode));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }

  // ─── Registro Cliente ────────────────────────────────────────────────────────
  @override
  Future<Either<Failure, UserEntity>> registerUser({
    required String name,
    required String email,
    required String password,
    required String phone,
  }) async {
    try {
      final res = await remoteDatasource.registerUser(
        name: name,
        email: email,
        password: password,
        phone: phone,
      );
      return _saveAndReturn(res);
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, statusCode: e.statusCode));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }

  // ─── Registro Conductor ──────────────────────────────────────────────────────
  @override
  Future<Either<Failure, UserEntity>> registerDriver({
    required String name,
    required String email,
    required String password,
    required String phone,
    required String vehiclePlate,
    required String vehicleBrand,
    required String vehicleModel,
    String vehicleType = 'CAMIONETA',
    String vehicleColor = '#FFFFFF',
    double cargoCapacity = 1000,
  }) async {
    try {
      final res = await remoteDatasource.registerDriver(
        name: name,
        email: email,
        password: password,
        phone: phone,
        vehiclePlate: vehiclePlate,
        vehicleBrand: vehicleBrand,
        vehicleModel: vehicleModel,
        vehicleType: vehicleType,
        vehicleColor: vehicleColor,
        cargoCapacity: cargoCapacity,
      );
      return _saveAndReturn(res);
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, statusCode: e.statusCode));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }

  // ─── Caché ───────────────────────────────────────────────────────────────────
  @override
  Future<Either<Failure, UserEntity>> getCachedUser() async {
    try {
      final userStr = await secureStorage.read(key: AppConstants.userStorageKey);
      if (userStr != null && userStr.isNotEmpty) {
        final userMap = jsonDecode(userStr) as Map<String, dynamic>;
        return Right(UserModel.fromJson(userMap));
      }
      return const Left(CacheFailure(message: 'No hay sesión guardada'));
    } catch (e) {
      return const Left(CacheFailure());
    }
  }

  @override
  Future<Either<Failure, UserEntity>> getCurrentUser() async {
    try {
      final before = await _savedSession();
      final userModel = await remoteDatasource.getMe();
      if (await _savedSession() != before) {
        // They signed out, someone else signed in or the user changed meanwhile: this reply is old.
        return const Left(CacheFailure(message: 'La sesión cambió'));
      }
      await secureStorage.write(
        key: AppConstants.userStorageKey,
        value: jsonEncode(userModel.toJson()),
      );
      return Right(userModel);
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, statusCode: e.statusCode));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> logout() async {
    try {
      await secureStorage.delete(key: AppConstants.jwtStorageKey);
      await secureStorage.delete(key: AppConstants.userStorageKey);
      return const Right(null);
    } catch (e) {
      return const Left(CacheFailure(message: 'Error al eliminar sesión local'));
    }
  }

  @override
  Future<Either<Failure, void>> deleteAccount(String password) async {
    try {
      await remoteDatasource.deleteAccount(password);
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, statusCode: e.statusCode));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
    // The account is gone whatever happens here: a leftover session is rejected by the server.
    try {
      await secureStorage.deleteAll();
    } catch (_) {}
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> changePhone(String phone) => _send(() => remoteDatasource.changePhone(phone));

  @override
  Future<Either<Failure, void>> changeVehicle(VehicleChange vehicle) =>
      _send(() => remoteDatasource.changeVehicle(vehicle));

  Future<Either<Failure, void>> _send(Future<void> Function() request) async {
    try {
      await request();
      return const Right(null);
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, statusCode: e.statusCode));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, UserEntity>> updateDriverAvailability(bool available) async {
    try {
      final userModel = await remoteDatasource.updateDriverAvailability(available);
      await secureStorage.write(
        key: AppConstants.userStorageKey,
        value: jsonEncode(userModel.toJson()),
      );
      return Right(userModel);
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, statusCode: e.statusCode));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }

  Future<(String?, String?)> _savedSession() async => (
        await secureStorage.read(key: AppConstants.jwtStorageKey),
        await secureStorage.read(key: AppConstants.userStorageKey),
      );

  // ─── Helper interno ──────────────────────────────────────────────────────────
  Future<Either<Failure, UserEntity>> _saveAndReturn(
    Map<String, dynamic> res,
  ) async {
    final token = res['accessToken'] as String;
    final userMap = res['user'] as Map<String, dynamic>;
    final userModel = UserModel.fromJson(userMap);
    await secureStorage.write(key: AppConstants.jwtStorageKey, value: token);
    await secureStorage.write(
      key: AppConstants.userStorageKey,
      value: jsonEncode(userModel.toJson()),
    );
    return Right(userModel);
  }
}
