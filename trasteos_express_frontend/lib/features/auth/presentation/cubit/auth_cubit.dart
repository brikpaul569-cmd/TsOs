import 'package:dartz/dartz.dart' show Either;
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/errors/failures.dart';
import '../../domain/entities/user_entity.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/usecases/get_cached_user_usecase.dart';
import '../../domain/usecases/login_usecase.dart';
import '../../domain/usecases/logout_usecase.dart';

// ─── States ───────────────────────────────────────────────────────────────────

abstract class AuthState extends Equatable {
  const AuthState();
  @override
  List<Object?> get props => [];
}

class AuthInitial extends AuthState {}

class AuthLoading extends AuthState {}

class Authenticated extends AuthState {
  final UserEntity user;
  const Authenticated(this.user);
  @override
  List<Object?> get props => [user];
}

class Unauthenticated extends AuthState {}

class AuthError extends AuthState {
  final String message;
  const AuthError(this.message);
  @override
  List<Object?> get props => [message];
}

// ─── Cubit ────────────────────────────────────────────────────────────────────

class AuthCubit extends Cubit<AuthState> {
  final LoginUseCase loginUseCase;
  final GetCachedUserUseCase getCachedUserUseCase;
  final LogoutUseCase logoutUseCase;
  final AuthRepository authRepository;

  AuthCubit({
    required this.loginUseCase,
    required this.getCachedUserUseCase,
    required this.logoutUseCase,
    required this.authRepository,
  }) : super(AuthInitial());

  // ─── checkAuth ──────────────────────────────────────────────────────────────
  Future<void> checkAuth() async {
    emit(AuthLoading());
    final result = await getCachedUserUseCase();
    result.fold(
      (_) => emit(Unauthenticated()),
      (user) => emit(Authenticated(user)),
    );
  }

  // ─── Login ──────────────────────────────────────────────────────────────────
  Future<void> login(String email, String password) async {
    emit(AuthLoading());
    final result = await loginUseCase(email: email, password: password);
    result.fold(
      (failure) => emit(AuthError(failure.message)),
      (user) => emit(Authenticated(user)),
    );
  }

  // ─── Registro Cliente ────────────────────────────────────────────────────────
  Future<void> registerUser({
    required String name,
    required String email,
    required String password,
    required String phone,
  }) async {
    emit(AuthLoading());
    final result = await authRepository.registerUser(
      name: name,
      email: email,
      password: password,
      phone: phone,
    );
    result.fold(
      (failure) => emit(AuthError(failure.message)),
      (user) => emit(Authenticated(user)),
    );
  }

  // ─── Registro Conductor ──────────────────────────────────────────────────────
  Future<void> registerDriver({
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
    emit(AuthLoading());
    final result = await authRepository.registerDriver(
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
    result.fold(
      (failure) => emit(AuthError(failure.message)),
      (user) => emit(Authenticated(user)),
    );
  }

  // ─── Logout ──────────────────────────────────────────────────────────────────
  Future<void> logout() async {
    emit(AuthLoading());
    final result = await logoutUseCase();
    result.fold(
      (failure) => emit(AuthError(failure.message)),
      (_) => emit(Unauthenticated()),
    );
  }

  /// Deletes the account for good and ends the session. Returns an error message, or null if it was done.
  Future<String?> deleteAccount(String password) async {
    final result = await authRepository.deleteAccount(password);
    return result.fold(
      (failure) => failure.message,
      (_) {
        if (!isClosed) emit(Unauthenticated());
        return null;
      },
    );
  }

  /// Both return an error message, or null once it is saved and on screen.
  Future<String?> changePhone(String phone) => _changeAndRefresh(authRepository.changePhone(phone));

  Future<String?> changeVehicle(VehicleChange vehicle) => _changeAndRefresh(authRepository.changeVehicle(vehicle));

  Future<String?> _changeAndRefresh(Future<Either<Failure, void>> change) async {
    final error = (await change).fold<String?>((failure) => failure.message, (_) => null);
    if (error == null) await refreshUser();
    return error;
  }

  /// Brings what may have changed since the sign-in. Without connection, what is on screen stays.
  Future<void> refreshUser() async {
    final before = state;
    final result = await authRepository.getCurrentUser();
    // Anything that changed meanwhile is newer than this reply.
    if (isClosed || before is! Authenticated || state != before) return;
    result.fold((_) {}, (user) => emit(Authenticated(user)));
  }

  /// Retorna mensaje de error o null si fue exitoso.
  Future<String?> updateDriverAvailability(bool available) async {
    if (state is! Authenticated) return 'Sesión no válida';

    final result = await authRepository.updateDriverAvailability(available);
    return result.fold(
      (failure) => failure.message,
      (user) {
        emit(Authenticated(user));
        return null;
      },
    );
  }
}
