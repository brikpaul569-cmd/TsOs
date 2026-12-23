import 'dart:async';
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:trasteos_express_frontend/core/config/app_constants.dart';
import 'package:trasteos_express_frontend/core/errors/exceptions.dart';
import 'package:trasteos_express_frontend/features/auth/data/datasources/auth_remote_datasource.dart';
import 'package:trasteos_express_frontend/features/auth/data/models/user_model.dart';
import 'package:trasteos_express_frontend/core/di/injection_container.dart';
import 'package:trasteos_express_frontend/core/enums/user_role.dart';
import 'package:trasteos_express_frontend/features/auth/domain/entities/user_entity.dart';
import 'package:trasteos_express_frontend/features/auth/domain/usecases/get_cached_user_usecase.dart';
import 'package:trasteos_express_frontend/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:trasteos_express_frontend/features/home/presentation/screens/home_screen.dart';
import 'package:trasteos_express_frontend/features/maps/presentation/widgets/search_bar_widget.dart';
import 'package:trasteos_express_frontend/features/location/driver_location_publisher.dart';
import 'package:trasteos_express_frontend/features/services/data/services_remote_datasource.dart';
import 'package:trasteos_express_frontend/features/services/data/trip.dart';
import 'package:trasteos_express_frontend/features/socket/data/socket_service.dart';

class MockLocation extends Mock implements DriverLocationPublisher {}

class MockDatasource extends Mock implements ServicesRemoteDatasource {}

class MockAuthRemote extends Mock implements AuthRemoteDatasource {}

class MockSocketService extends Mock implements SocketService {}

class MockGetCachedUser extends Mock implements GetCachedUserUseCase {}

const client = UserEntity(
  id: 'c1',
  name: 'Ana Ruiz',
  email: 'e',
  phone: 'p',
  role: UserRole.user,
  isApproved: true,
  isActiveDriver: false,
);

const driver = UserEntity(
  id: 'd1',
  name: 'Luis Mora',
  email: 'e',
  phone: 'p',
  role: UserRole.driver,
  isApproved: true,
  isActiveDriver: true,
  available: false,
  vehicleType: 'FURGON',
  vehiclePlate: 'ABC123',
  rating: 4.8,
);

void main() {
  late MockAuthRemote remote;
  late MockLocation location;

  Future<void> showHome(WidgetTester tester, UserEntity user, {SocketService? socket, List<Trip> trips = const []}) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    FlutterSecureStorage.setMockInitialValues({});
    await initializeDependencies();
    sl.allowReassignment = true;
    remote = MockAuthRemote();
    when(() => remote.getMe()).thenThrow(const ServerException(message: 'Sin conexión'));
    sl.registerSingleton<AuthRemoteDatasource>(remote);
    final datasource = MockDatasource();
    when(() => datasource.list()).thenAnswer((_) async => trips);
    sl.registerSingleton<ServicesRemoteDatasource>(datasource);
    location = MockLocation();
    when(() => location.isFailing).thenReturn(ValueNotifier(false));
    when(() => location.ensurePermission()).thenAnswer((_) async => null);
    sl.registerSingleton<DriverLocationPublisher>(location);
    if (socket != null) sl.registerSingleton<SocketService>(socket);
    final getCachedUser = MockGetCachedUser();
    when(() => getCachedUser()).thenAnswer((_) async => Right(user));
    sl.registerSingleton<GetCachedUserUseCase>(getCachedUser);

    await tester.pumpWidget(BlocProvider(
      create: (_) => sl<AuthCubit>(),
      child: MaterialApp.router(
        routerConfig: GoRouter(routes: [
          GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
          GoRoute(path: '/documents', builder: (_, _) => const Scaffold(body: Text('Documentos'))),
          GoRoute(path: '/login', builder: (_, _) => const Scaffold(body: Text('Ingreso'))),
        ]),
      ),
    ));
    // Each animation starts on its own frame.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  setUp(sl.reset);

  testWidgets('the driver sees availability and vehicle on a small phone', (tester) async {
    await showHome(tester, driver);
    expect(tester.takeException(), isNull);
    expect(find.text('No disponible').hitTestable(), findsOneWidget);
    expect(find.text('ABC123 · Furgón'), findsOneWidget);
    expect(find.text('4.8'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a driver who reopens the app mid-trip shares the location again', (tester) async {
    final running = Trip.fromJson(const {
      '_id': 's1', 'status': 'IN_TRANSIT', 'driverId': 'd1', 'totalPrice': 1, //
      'originAddress': 'A', 'destinationAddress': 'B',
      'origin': {'type': 'Point', 'coordinates': [-74.08, 4.6]},
      'destination': {'type': 'Point', 'coordinates': [-74.07, 4.7]},
    });
    await showHome(tester, driver, trips: [running]);
    verify(() => location.start()).called(1);
    await tester.pumpWidget(const SizedBox());

    await sl.reset();
    await showHome(tester, driver);
    verifyNever(() => location.start());
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a driver in review is asked for documents instead of availability', (tester) async {
    const pending = UserEntity(
      id: 'd2', name: 'Luis Mora', email: 'e', phone: 'p', role: UserRole.driver, isApproved: false, isActiveDriver: false, //
    );
    await showHome(tester, pending);
    expect(find.text('Tu cuenta está en revisión'), findsOneWidget);
    expect(find.byType(Switch), findsNothing);
    await tester.tap(find.text('Mis documentos'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Documentos'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the bottom bar opens trips and profile, and back returns home', (tester) async {
    await showHome(tester, driver);
    await tester.tap(find.text('Viajes'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Aún no has completado ningún servicio.'), findsOneWidget);

    await tester.tap(find.text('Perfil'));
    await tester.pump(const Duration(milliseconds: 500));
    // Without connection, what was saved stays.
    expect(find.text('Luis Mora'), findsOneWidget);
    expect(find.text('4.8 de 5'), findsOneWidget);
    expect(find.text('ABC123 · Furgón').hitTestable(), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('No disponible').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the profile brings the current rating and answers questions', (tester) async {
    await showHome(tester, client);
    await sl<FlutterSecureStorage>().write(key: AppConstants.jwtStorageKey, value: 't');
    when(() => remote.getMe()).thenAnswer((_) async => UserModel.fromJson(const {
          'id': 'c1', 'name': 'Ana Ruiz', 'email': 'e', 'phone': 'p', 'role': 'USER', 'rating': 4.5, //
        }));
    await tester.tap(find.text('Perfil'));
    await tester.pump();
    expect(find.text('Aún sin calificaciones'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('4.5 de 5'), findsOneWidget);
    expect(find.byIcon(Icons.local_shipping_outlined), findsOneWidget, reason: 'only the trips tab, no vehicle');

    await tester.ensureVisible(find.text('¿Puedo cancelar?'));
    await tester.pump();
    await tester.tap(find.text('¿Puedo cancelar?'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('hasta que empiecen a cargar'), findsOneWidget);
    await tester.ensureVisible(find.text('Cerrar sesión'));
    await tester.pump();
    expect(find.text('Cerrar sesión').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  Future<void> openProfile(WidgetTester tester) async {
    await sl<FlutterSecureStorage>().write(key: AppConstants.jwtStorageKey, value: 't');
    await tester.tap(find.text('Perfil'));
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('changes the phone, and keeps what was written if it fails', (tester) async {
    await showHome(tester, client);
    await openProfile(tester);
    await press(tester, find.text('Teléfono'));
    await tester.enterText(find.byType(TextField).last, '300');
    await press(tester, find.text('Guardar'));
    expect(find.text('Formato: +57XXXXXXXXXX'), findsOneWidget);
    verifyNever(() => remote.changePhone(any()));

    when(() => remote.changePhone('+573009998877')).thenThrow(const ServerException(message: 'Sin conexión'));
    await tester.enterText(find.byType(TextField).last, ' +573009998877 ');
    await press(tester, find.text('Guardar'));
    expect(find.text('Sin conexión'), findsOneWidget);

    when(() => remote.changePhone('+573009998877')).thenAnswer((_) async {});
    when(() => remote.getMe()).thenAnswer((_) async => UserModel.fromJson(const {
          'id': 'c1', 'name': 'Ana Ruiz', 'email': 'e', 'phone': '+573009998877', 'role': 'USER', //
        }));
    await press(tester, find.text('Guardar'));
    expect(find.text('Guardar'), findsNothing);
    expect(find.text('+573009998877'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('another vehicle sends the driver back to review', (tester) async {
    await showHome(tester, driver);
    await openProfile(tester);
    await press(tester, find.text('ABC123 · Furgón').last);
    expect(find.textContaining('Tu cuenta volverá a revisión'), findsOneWidget);
    expect(tester.takeException(), isNull);
    Finder field(String label) => find.widgetWithText(TextFormField, label);
    await tester.enterText(field('Placa (ABC123)'), 'XYZ987');
    await tester.enterText(field('Marca'), 'Kia');
    await press(tester, find.text('Cambiar y pasar a revisión'));
    expect(find.text('Requerido'), findsOneWidget);

    const vehicle = (plate: 'XYZ987', brand: 'Kia', model: 'K2700', type: 'FURGON', capacity: 1000.0);
    when(() => remote.changeVehicle(vehicle)).thenAnswer((_) async {});
    when(() => remote.getMe()).thenAnswer((_) async => UserModel.fromJson(const {
          'id': 'd1', 'name': 'Luis Mora', 'email': 'e', 'phone': 'p', 'role': 'DRIVER', 'isApproved': false, //
          'vehicle': {'plate': 'XYZ987', 'brand': 'Kia', 'model': 'K2700'}, 'vehicleType': 'FURGON',
          'documentsToResend': 2,
        }));
    await tester.enterText(field('Modelo'), 'K2700');
    await press(tester, find.text('Cambiar y pasar a revisión'));
    verify(() => remote.changeVehicle(vehicle)).called(1);
    verify(() => location.stop()).called(greaterThan(0));
    expect(find.text('Tu cuenta está en revisión'), findsOneWidget);
    expect(find.text('XYZ987 · Furgón'), findsOneWidget);
    await tester.tap(find.text('Inicio'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Debes enviar otra vez algún documento'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('an approved driver is told that a document was sent back', (tester) async {
    await showHome(
      tester,
      UserModel.fromJson(const {
        'id': 'd1', 'name': 'Luis Mora', 'role': 'DRIVER', 'isApproved': true, //
        'documents': [{'kind': 'SOAT', 'uploadedAt': '2026-12-22T15:00:00Z', 'problem': 'EXPIRED'}],
      }),
    );
    expect(find.byType(Switch), findsOneWidget);
    await tester.tap(find.text('Envía otra vez un documento'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Documentos'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('deletes the account with the password, and only then ends the session', (tester) async {
    await showHome(tester, client);
    const storage = FlutterSecureStorage();
    await storage.write(key: AppConstants.jwtStorageKey, value: 't');
    await storage.write(key: 'last_payment_method', value: 'NEQUI');
    await tester.tap(find.text('Perfil'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.ensureVisible(find.text('Eliminar cuenta'));
    await tester.tap(find.text('Eliminar cuenta'));
    await tester.pumpAndSettle();
    expect(find.text('Cancelaremos los trasteos que tengas pendientes.'), findsOneWidget);

    Future<void> confirm() async {
      await tester.ensureVisible(find.text('Eliminar mi cuenta'));
      await tester.tap(find.text('Eliminar mi cuenta'));
      await tester.pump();
      await tester.pump();
    }

    await confirm();
    expect(find.text('Ingresa tu contraseña'), findsOneWidget);
    verifyNever(() => remote.deleteAccount(any()));

    when(() => remote.deleteAccount('mala')).thenThrow(const ServerException(message: 'La contraseña no es correcta'));
    await tester.enterText(find.byType(TextField).last, 'mala');
    await confirm();
    expect(find.text('La contraseña no es correcta'), findsOneWidget);
    expect(await storage.readAll(), hasLength(2));

    when(() => remote.deleteAccount('buena')).thenAnswer((_) async {});
    await tester.enterText(find.byType(TextField).last, 'buena');
    await confirm();
    await tester.pumpAndSettle();
    expect(find.text('Ingreso'), findsOneWidget);
    expect(find.text('¿Eliminar tu cuenta?'), findsNothing);
    expect(find.text('Eliminamos tu cuenta'), findsOneWidget);
    expect(await storage.readAll(), isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the driver is told when the client cancels, even with availability off', (tester) async {
    final updates = StreamController<Map<String, dynamic>>.broadcast();
    addTearDown(updates.close);
    final socket = MockSocketService();
    when(() => socket.serviceUpdatedStream).thenAnswer((_) => updates.stream);
    when(() => socket.driverLocationStream).thenAnswer((_) => const Stream.empty());
    when(() => socket.driverOfferStream).thenAnswer((_) => const Stream.empty());
    when(() => socket.connectionStateStream).thenAnswer((_) => const Stream.empty());
    when(() => socket.isConnected).thenReturn(true);

    // A driver on a trip is not available, and may have just reopened the app.
    await showHome(tester, driver, socket: socket);
    verify(() => socket.joinDriver('d1')).called(1);

    updates.add({'serviceId': 's1', 'status': 'CANCELLED', 'event': 'cancelledByClient'});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('El cliente canceló el trasteo'), findsOneWidget);
    await tester.tap(find.text('Entendido'));
    await tester.pump(const Duration(milliseconds: 500));

    // Other updates of the same trip do not repeat the notice.
    updates.add({'serviceId': 's2', 'status': 'DRIVER_ACCEPTED'});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('El cliente canceló el trasteo'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the client can reach the address fields on a small phone', (tester) async {
    await showHome(tester, client);
    expect(find.text('Hola, Ana'), findsOneWidget);
    expect(find.byType(MapSearchBar).hitTestable(), findsNWidgets(2));
    await tester.pumpWidget(const SizedBox());
  });
}
