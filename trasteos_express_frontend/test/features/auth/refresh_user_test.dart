import 'dart:async';
import 'package:dartz/dartz.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:trasteos_express_frontend/core/config/app_constants.dart';
import 'package:trasteos_express_frontend/features/auth/data/datasources/auth_remote_datasource.dart';
import 'package:trasteos_express_frontend/features/auth/data/models/user_model.dart';
import 'package:trasteos_express_frontend/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:trasteos_express_frontend/features/auth/domain/repositories/auth_repository.dart';
import 'package:trasteos_express_frontend/features/auth/domain/usecases/get_cached_user_usecase.dart';
import 'package:trasteos_express_frontend/features/auth/domain/usecases/login_usecase.dart';
import 'package:trasteos_express_frontend/features/auth/domain/usecases/logout_usecase.dart';
import 'package:trasteos_express_frontend/features/auth/presentation/cubit/auth_cubit.dart';

class MockRemote extends Mock implements AuthRemoteDatasource {}

class MockRepository extends Mock implements AuthRepository {}

UserModel user(String id, {bool available = false}) => UserModel.fromJson({
      'id': id, 'name': id, 'email': 'e', 'phone': 'p', 'role': 'DRIVER', 'available': available, //
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('a profile that arrives late is not saved', () {
    const storage = FlutterSecureStorage();
    late Completer<UserModel> reply;
    late AuthRepositoryImpl repository;

    setUp(() {
      FlutterSecureStorage.setMockInitialValues({AppConstants.jwtStorageKey: 'token-a'});
      reply = Completer();
      final remote = MockRemote();
      when(() => remote.getMe()).thenAnswer((_) => reply.future);
      repository = AuthRepositoryImpl(remoteDatasource: remote, secureStorage: storage);
    });

    test('after signing out', () async {
      final result = repository.getCurrentUser();
      await pumpEventQueue();
      await repository.logout();
      reply.complete(user('a'));
      expect((await result).isLeft(), isTrue);
      expect(await storage.read(key: AppConstants.userStorageKey), isNull);
    });

    test('after someone else signed in', () async {
      final result = repository.getCurrentUser();
      await pumpEventQueue();
      await storage.write(key: AppConstants.jwtStorageKey, value: 'token-b');
      reply.complete(user('a'));
      expect((await result).isLeft(), isTrue);
      expect(await storage.read(key: AppConstants.userStorageKey), isNull);
    });
  });

  test('a late profile does not undo a change made meanwhile', () async {
    final repository = MockRepository();
    when(repository.getCachedUser).thenAnswer((_) async => Right(user('a')));
    when(() => repository.updateDriverAvailability(true)).thenAnswer((_) async => Right(user('a', available: true)));
    final late = Completer<UserModel>();
    when(repository.getCurrentUser).thenAnswer((_) async => Right(await late.future));
    final cubit = AuthCubit(
      loginUseCase: LoginUseCase(repository),
      getCachedUserUseCase: GetCachedUserUseCase(repository),
      logoutUseCase: LogoutUseCase(repository),
      authRepository: repository,
    );
    addTearDown(cubit.close);
    await cubit.checkAuth();
    final refresh = cubit.refreshUser();
    await cubit.updateDriverAvailability(true);
    late.complete(user('a'));
    await refresh;
    expect((cubit.state as Authenticated).user.available, isTrue);
  });
}
