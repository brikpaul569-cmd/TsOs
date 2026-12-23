import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get_it/get_it.dart';

import '../network/api_client.dart';
import '../../features/auth/data/datasources/auth_remote_datasource.dart';
import '../../features/auth/data/repositories/auth_repository_impl.dart';
import '../../features/auth/domain/repositories/auth_repository.dart';
import '../../features/auth/domain/usecases/login_usecase.dart';
import '../../features/auth/domain/usecases/get_cached_user_usecase.dart';
import '../../features/auth/domain/usecases/logout_usecase.dart';
import '../../features/auth/presentation/cubit/auth_cubit.dart';
import '../../features/socket/data/socket_service.dart';
import '../../features/socket/presentation/cubit/socket_cubit.dart';
import '../../features/maps/data/datasources/maps_remote_datasource.dart';
import '../../features/maps/presentation/cubit/map_cubit.dart';

import '../../features/admin/data/admin_remote_datasource.dart';
import '../../features/documents/documents_remote_datasource.dart';
import '../../features/photos/photos_remote_datasource.dart';
import '../../features/places/places_cubit.dart';
import '../../features/reports/reports_remote_datasource.dart';
import '../../features/services/data/services_remote_datasource.dart';
import '../../features/services/presentation/cubit/trip_cubit.dart';
import '../../features/location/driver_location_publisher.dart';
import '../config/app_router.dart';

/// Service locator global.
final sl = GetIt.instance;

/// Registra todas las dependencias de la app.
///
/// Llamado una sola vez desde [main] antes de [runApp].
Future<void> initializeDependencies() async {
  // ────────────────────────────────────────────
  //  CORE
  // ────────────────────────────────────────────
  const storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  sl.registerLazySingleton<FlutterSecureStorage>(() => storage);

  sl.registerLazySingleton<ApiClient>(
    () => ApiClient(storage: sl<FlutterSecureStorage>()),
  );

  // ────────────────────────────────────────────
  //  FEATURE: AUTH
  // ────────────────────────────────────────────

  // Datasources
  sl.registerLazySingleton<AuthRemoteDatasource>(
    () => AuthRemoteDatasource(apiClient: sl<ApiClient>()),
  );

  // Repositories
  sl.registerLazySingleton<AuthRepository>(
    () => AuthRepositoryImpl(
      remoteDatasource: sl<AuthRemoteDatasource>(),
      secureStorage: sl<FlutterSecureStorage>(),
    ),
  );

  // Use Cases
  sl.registerLazySingleton(() => LoginUseCase(sl<AuthRepository>()));
  sl.registerLazySingleton(() => GetCachedUserUseCase(sl<AuthRepository>()));
  sl.registerLazySingleton(() => LogoutUseCase(sl<AuthRepository>()));

  // Cubit
  sl.registerFactory(
    () => AuthCubit(
      loginUseCase: sl<LoginUseCase>(),
      getCachedUserUseCase: sl<GetCachedUserUseCase>(),
      logoutUseCase: sl<LogoutUseCase>(),
      authRepository: sl<AuthRepository>(),
    ),
  );

  // ────────────────────────────────────────────
  //  FEATURE: SOCKET
  // ────────────────────────────────────────────
  sl.registerLazySingleton<SocketService>(
    () => SocketService(storage: sl<FlutterSecureStorage>()),
  );

  sl.registerFactory(
    () => SocketCubit(socketService: sl<SocketService>()),
  );

  // ────────────────────────────────────────────
  //  FEATURE: SERVICES
  // ────────────────────────────────────────────
  sl.registerLazySingleton(() => ServicesRemoteDatasource(apiClient: sl<ApiClient>()));
  sl.registerLazySingleton(() => AdminRemoteDatasource(apiClient: sl<ApiClient>()));
  sl.registerLazySingleton(() => DocumentsRemoteDatasource(apiClient: sl<ApiClient>()));
  sl.registerLazySingleton(() => ReportsRemoteDatasource(apiClient: sl<ApiClient>()));
  sl.registerLazySingleton(() => PhotosRemoteDatasource(apiClient: sl<ApiClient>()));
  sl.registerLazySingleton(() => PlacesRemoteDatasource(apiClient: sl<ApiClient>()));
  sl.registerFactory(() => PlacesCubit(datasource: sl<PlacesRemoteDatasource>()));
  sl.registerLazySingleton(
    () => DriverLocationPublisher(datasource: sl<ServicesRemoteDatasource>()),
  );
  sl.registerFactoryParam<TripCubit, String, void>(
    (serviceId, _) => TripCubit(
      serviceId: serviceId,
      datasource: sl<ServicesRemoteDatasource>(),
      maps: sl<MapsRemoteDatasource>(),
      photos: sl<PhotosRemoteDatasource>(),
      getCachedUser: sl<GetCachedUserUseCase>(),
      socketService: sl<SocketService>(),
    ),
  );

  sl<ApiClient>().onSessionExpired = () {
    endLiveSession();
    AppRouter.router.go('/login');
  };

  // ────────────────────────────────────────────
  //  FEATURE: MAPS
  // ────────────────────────────────────────────
  sl.registerLazySingleton<MapsRemoteDatasource>(
    () => MapsRemoteDatasource(apiClient: sl<ApiClient>()),
  );

  sl.registerFactory(() => MapCubit(mapsDatasource: sl<MapsRemoteDatasource>()));
}

/// Stops everything tied to the signed-in user. Must run on logout, or the next
/// user would inherit this one's socket and location updates.
void endLiveSession() {
  sl<DriverLocationPublisher>().stop();
  sl<SocketService>().disconnect();
}
