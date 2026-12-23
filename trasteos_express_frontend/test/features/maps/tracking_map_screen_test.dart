import 'dart:convert';
import 'dart:typed_data';
import 'package:dartz/dartz.dart' hide State;
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:mocktail/mocktail.dart';
import 'package:trasteos_express_frontend/core/di/injection_container.dart';
import 'package:trasteos_express_frontend/core/enums/driver_cancel_reason.dart';
import 'package:trasteos_express_frontend/core/enums/user_role.dart';
import 'package:trasteos_express_frontend/core/utils/schedule_label.dart';
import 'package:trasteos_express_frontend/features/auth/domain/entities/user_entity.dart';
import 'package:trasteos_express_frontend/features/auth/domain/usecases/get_cached_user_usecase.dart';
import 'package:trasteos_express_frontend/features/maps/data/datasources/maps_remote_datasource.dart';
import 'package:trasteos_express_frontend/features/maps/presentation/screens/tracking_map_screen.dart';
import 'package:trasteos_express_frontend/features/photos/photos_remote_datasource.dart';
import 'package:trasteos_express_frontend/features/reports/report.dart';
import 'package:trasteos_express_frontend/features/services/data/services_remote_datasource.dart';
import 'package:trasteos_express_frontend/features/services/data/trip.dart';
import '../../helpers/fake_maps.dart';
import '../../helpers/fake_picker.dart';

class MockDatasource extends Mock implements ServicesRemoteDatasource {}

class MockMapsDatasource extends Mock implements MapsRemoteDatasource {}

class MockPhotosDatasource extends Mock implements PhotosRemoteDatasource {}

class MockGetCachedUser extends Mock implements GetCachedUserUseCase {}

void main() {
  setUpAll(() => registerFallbackValue(Uint8List(0)));

  final date = DateTime.now().add(const Duration(days: 10));

  Trip trip(String status, [Map<String, dynamic> extra = const {}]) => Trip.fromJson({
        '_id': 's1',
        'status': status,
        'driverId': 'd1',
        'driver': {'name': 'Luis Mora', 'phone': '300'},
        'client': {'name': 'Ana Ruiz', 'phone': '311'},
        'origin': {'coordinates': [-74.08, 4.6]},
        'destination': {'coordinates': [-74.07, 4.7]},
        'originAddress': 'Calle 45',
        'destinationAddress': 'Carrera 7',
        'totalPrice': 285000,
        'scheduledAt': date.toUtc().toIso8601String(),
        'notes': 'Entrada por la calle 12',
        'inventory': {
          'rooms': 2,
          'boxesEstimated': 5,
          'floorOrigin': 3,
          'elevatorOrigin': false,
          'floorDestination': 8,
          'elevatorDestination': true,
          'largeItems': [
            {'type': 'Nevera', 'quantity': 1},
          ],
        },
        ...extra,
      });

  test('directions lead to the pickup first and to the delivery once loaded', () {
    expect(directionsUri(trip('DRIVER_ACCEPTED')).queryParameters['destination'], '4.6,-74.08');
    expect(directionsUri(trip('IN_TRANSIT')).queryParameters['destination'], '4.7,-74.07');
  });

  late MockDatasource services;

  Future<void> show(
    WidgetTester tester,
    String status, {
    required String userId,
    Map<String, dynamic>? route,
    Map<String, dynamic> extra = const {},
    PhotosRemoteDatasource? photos,
  }) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    GoogleMapsFlutterPlatform.instance = FakeMaps();
    FlutterSecureStorage.setMockInitialValues({});
    await sl.reset();
    await initializeDependencies();
    sl.allowReassignment = true;
    services = MockDatasource();
    when(() => services.getById('s1')).thenAnswer((_) async => trip(status, extra));
    sl.registerSingleton<ServicesRemoteDatasource>(services);
    final maps = MockMapsDatasource();
    when(() => maps.getDirections(any(), any(), any(), any())).thenAnswer((_) async => route);
    sl.registerSingleton<MapsRemoteDatasource>(maps);
    if (photos != null) sl.registerSingleton<PhotosRemoteDatasource>(photos);
    final user = MockGetCachedUser();
    when(() => user()).thenAnswer((_) async => Right(UserEntity(
          id: userId,
          name: 'n',
          email: 'e',
          phone: 'p',
          role: UserRole.user,
          isApproved: true,
          isActiveDriver: true,
        )));
    sl.registerSingleton<GetCachedUserUseCase>(user);

    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const TrackingMapScreen(serviceId: 's1')),
          ),
          child: const Text('Abrir'),
        ),
      ),
    ));
    await tester.tap(find.text('Abrir'));
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  test('tells how long is left', () {
    final now = DateTime(2026, 12, 23, 15, 30);
    expect(arrivalLabel(now.add(const Duration(minutes: 12)), now: now), 'Llega en unos 12 min (3:42 p. m.)');
    expect(arrivalLabel(now.subtract(const Duration(minutes: 3)), now: now), 'Está por llegar');
  });

  testWidgets('the client can search again or choose a date when nobody took it', (tester) async {
    const nobody = {'driverId': null, 'driver': null};
    final recent = {...nobody, 'updatedAt': DateTime.now().toUtc().toIso8601String()};
    await show(tester, 'NO_DRIVERS_AVAILABLE', userId: 'c1', extra: recent);
    when(() => services.retry('s1', at: any(named: 'at'))).thenAnswer((_) async {});
    await tester.tap(find.text('Programarlo para otra hora'));
    // The map never settles.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Fecha del trasteo'), findsOneWidget);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('OK').hitTestable());
      await tester.pump(const Duration(seconds: 1));
    }
    final at = verify(() => services.retry('s1', at: captureAny(named: 'at'))).captured.single as DateTime;
    expect(at.hour, 8);

    when(() => services.getById('s1')).thenAnswer((_) async => trip('SEARCHING_DRIVER', nobody));
    await tester.tap(find.text('Buscar de nuevo').hitTestable());
    await tester.pump(const Duration(seconds: 1));
    verify(() => services.retry('s1')).called(1);
    expect(find.text('Buscando conductor…'), findsOneWidget);
    expect(find.text('Paso 1 de 4'), findsOneWidget);
    await close(tester);

    // The price is no longer kept.
    await show(tester, 'NO_DRIVERS_AVAILABLE', userId: 'c1', extra: {...nobody, 'updatedAt': '2026-01-01T00:00:00Z'});
    expect(find.text('Buscar de nuevo'), findsNothing);
    await close(tester);
  });

  testWidgets('the client sees the face of the driver and adds photos of the cargo', (tester) async {
    final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');
    Map<String, dynamic> withPhotos(int count) => {
          'driver': {'name': 'Luis Mora', 'phone': '300', 'photoAt': '2026-12-23T00:00:00.000Z'},
          'photos': [
            for (var i = 0; i < count; i++)
              {'id': 'p$i', 'stage': 'BEFORE', 'byDriver': i == 0, 'takenAt': '2026-12-23T00:00:00.000Z'},
          ],
        };
    final photos = MockPhotosDatasource();
    when(() => photos.driver('s1')).thenAnswer((_) async => png);
    when(() => photos.cargo('s1', any())).thenAnswer((_) async => png);
    when(() => photos.add('s1', any())).thenAnswer((_) async {});
    ImagePickerPlatform.instance = FakePicker(png);

    await show(tester, 'LOADING', userId: 'c1', extra: withPhotos(1), photos: photos);
    expect(find.bySemanticsLabel('Foto de Luis Mora'), findsOneWidget);
    await tester.ensureVisible(find.text('Fotos de la carga (1)'));
    await tester.pump();
    await tester.tap(find.text('Fotos de la carga (1)'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Conductor').hitTestable(), findsOneWidget);
    expect(find.text('Sin fotos'), findsOneWidget);

    when(() => services.getById('s1')).thenAnswer((_) async => trip('LOADING', withPhotos(2)));
    await tester.tap(find.text('Agregar foto'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Tomar foto'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    verify(() => photos.add('s1', png)).called(1);
    expect(find.text('Cliente').hitTestable(), findsOneWidget);
    // The one already on screen is not downloaded again.
    verify(() => photos.cargo('s1', 'p0')).called(1);

    when(() => photos.add('s1', any())).thenThrow(Exception('offline'));
    await tester.tap(find.text('Agregar foto'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Tomar foto'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.byType(SnackBar), findsOneWidget);
    await close(tester);
  });

  testWidgets('the driver sees one action and the address to go to', (tester) async {
    await show(tester, 'DRIVER_ACCEPTED', userId: 'd1');
    expect(find.text('Ve a la recogida'), findsOneWidget);
    expect(find.text('Calle 45'), findsOneWidget);
    expect(find.text('Llegué al punto de recogida').hitTestable(), findsOneWidget);
    expect(find.byTooltip('Navegar con el mapa').hitTestable(), findsOneWidget);
    await close(tester);

    await show(tester, 'IN_TRANSIT', userId: 'd1');
    expect(find.text('Carrera 7'), findsOneWidget);
    expect(find.text('Calle 45'), findsNothing);
    await close(tester);
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  testWidgets('the driver collects, confirms the payment and is asked to rate', (tester) async {
    await show(tester, 'COMPLETED', userId: 'd1', extra: {'paymentMethod': 'NEQUI'});
    expect(find.text('Cobra al cliente'), findsOneWidget);
    expect(find.text('Nequi'), findsOneWidget);
    expect(find.text('Calificar al cliente'), findsNothing);
    when(() => services.confirmPayment('s1')).thenAnswer((_) async {});
    when(() => services.getById('s1')).thenAnswer((_) async => trip('COMPLETED', {'paidAt': '2026-12-22'}));
    await tester.tap(find.text('Ya recibí el pago'));
    await settle(tester);

    expect(find.text('¿Cómo te fue con tu cliente?'), findsOneWidget);
    when(() => services.rate('s1', stars: 2, tags: ['NOT_READY'], comment: '')).thenAnswer((_) async {});
    // Praise chosen first is dropped when the rating turns into a complaint.
    await tester.tap(find.byTooltip('5 estrellas'));
    await settle(tester);
    await tester.tap(find.text('Todo listo'));
    await tester.tap(find.byTooltip('2 estrellas'));
    await settle(tester);
    await tester.tap(find.text('No estaba listo'));
    await settle(tester);
    expect(tester.takeException(), isNull);
    when(() => services.getById('s1'))
        .thenAnswer((_) async => trip('COMPLETED', {'paidAt': '2026-12-22', 'myRating': 2}));
    await tester.ensureVisible(find.text('Enviar calificación'));
    await settle(tester);
    await tester.tap(find.text('Enviar calificación'));
    await settle(tester);
    verify(() => services.rate('s1', stars: 2, tags: ['NOT_READY'], comment: '')).called(1);
    expect(find.text('Pago recibido'), findsOneWidget);
    expect(find.text('Calificar al cliente'), findsNothing);
    await close(tester);
  });

  testWidgets('the client sees how to pay and can rate later', (tester) async {
    await show(tester, 'COMPLETED', userId: 'c1', extra: {'paymentMethod': 'NEQUI'});
    expect(find.text('Paga a tu conductor'), findsOneWidget);
    // It ended: no steps to follow.
    expect(find.text('¡Trasteo completado!'), findsOneWidget);
    expect(find.textContaining('Paso '), findsNothing);
    expect(find.text('Completado'), findsNothing);
    // Opening an old trip does not interrupt with the question.
    expect(find.textContaining('¿Cómo te fue'), findsNothing);
    await tester.tap(find.text('Calificar al conductor'));
    await settle(tester);
    expect(find.text('¿Cómo te fue con Luis Mora?'), findsOneWidget);
    await tester.tap(find.text('Ahora no'));
    await settle(tester);
    expect(find.text('Volver al inicio').hitTestable(), findsOneWidget);
    await close(tester);
  });

  testWidgets('the driver leaves a trip with a reason', (tester) async {
    await show(tester, 'DRIVER_ACCEPTED', userId: 'd1');
    when(() => services.cancelAsDriver('s1', DriverCancelReason.vehicleProblem)).thenAnswer((_) async {});
    await tester.tap(find.text('No puedo hacerlo'));
    await settle(tester);
    // Only once they are at the pickup.
    expect(find.text('El cliente no apareció'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Problema con el vehículo'));
    await settle(tester);
    verify(() => services.cancelAsDriver('s1', DriverCancelReason.vehicleProblem)).called(1);
    expect(find.text('Abrir'), findsOneWidget);
    await close(tester);

    await show(tester, 'LOADING', userId: 'd1');
    expect(find.text('No puedo hacerlo'), findsNothing);
    await close(tester);
  });

  testWidgets('the client learns why the driver ended the trip', (tester) async {
    await show(tester, 'CANCELLED', userId: 'c1', extra: {'cancelReason': 'CLIENT_NO_SHOW'});
    expect(find.text('El conductor no te encontró en la recogida'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a booked move shows the driver its date and can be given back', (tester) async {
    await show(tester, 'BOOKED', userId: 'd1');
    when(() => services.giveBack('s1')).thenAnswer((_) async {});
    expect(find.text('Trasteo reservado'), findsOneWidget);
    expect(find.text(scheduleLabel(date)), findsOneWidget);
    expect(find.text('Ana Ruiz'), findsOneWidget);
    expect(find.text('Salir a la recogida').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('No puedo hacerlo'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Sí, devolver'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    verify(() => services.giveBack('s1')).called(1);
    expect(find.text('Abrir'), findsOneWidget);
    await close(tester);
  });

  testWidgets('the client can cancel a scheduled move and sees no trip steps yet', (tester) async {
    await show(tester, 'SCHEDULED', userId: 'c1');
    expect(find.text('Trasteo programado'), findsOneWidget);
    expect(find.text(scheduleLabel(date)), findsOneWidget);
    expect(find.text('Cancelar trasteo').hitTestable(), findsOneWidget);
    expect(find.text('No puedo hacerlo'), findsNothing);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('the client drags the panel to see the steps on a small phone', (tester) async {
    await show(tester, 'IN_TRANSIT', userId: 'c1');
    expect(find.text('Luis Mora'), findsOneWidget);
    expect(find.byTooltip('Navegar con el mapa'), findsNothing);
    expect(find.text('Llevar y entregar'), findsNothing);

    Future<void> drag(double dy) async {
      // Slow and with a stop at the end: no fling to rely on.
      await tester.timedDrag(
        find.text('Tus cosas están en camino'),
        Offset(0, dy),
        const Duration(milliseconds: 600),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    await drag(-120);
    expect(find.text('Llevar y entregar'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await drag(120);
    expect(find.text('Llevar y entregar'), findsNothing);
    await close(tester);
  });

  testWidgets('each side sees how to reach the other', (tester) async {
    await show(tester, 'DRIVER_ACCEPTED', userId: 'd1');
    expect(find.text('Ana Ruiz'), findsOneWidget);
    expect(find.byTooltip('Llamar al cliente').hitTestable(), findsOneWidget);
    expect(find.text('Luis Mora'), findsNothing);
    expect(find.text('Cancelar trasteo'), findsNothing);
    expect(tester.takeException(), isNull);
    await close(tester);

    await show(tester, 'DRIVER_ACCEPTED', userId: 'c1');
    expect(find.byTooltip('Llamar al conductor').hitTestable(), findsOneWidget);
    expect(find.text('Ana Ruiz'), findsNothing);
    await close(tester);

    // The number is not needed once the trip is over.
    await show(tester, 'CANCELLED', userId: 'd1');
    expect(find.text('Ana Ruiz'), findsNothing);
    await close(tester);
  });

  testWidgets('the driver sees the floor of the next stop, and the load when expanding', (tester) async {
    await show(tester, 'DRIVER_ACCEPTED', userId: 'd1');
    expect(find.text('Piso 3 sin ascensor'), findsOneWidget);
    expect(find.text('Entrada por la calle 12'), findsNothing);
    await tester.tap(find.text('Ve a la recogida'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Entrada por la calle 12'), findsOneWidget);
    expect(find.text('Nevera'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await close(tester);

    await show(tester, 'IN_TRANSIT', userId: 'd1');
    expect(find.text('Piso 8 con ascensor'), findsOneWidget);
    await close(tester);
  });

  testWidgets('the client cancels only after confirming', (tester) async {
    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    await show(tester, 'DRIVER_ACCEPTED', userId: 'c1');
    when(() => services.cancel('s1')).thenAnswer((_) async {});
    await tester.tap(find.text('Cancelar trasteo'));
    await settle();
    expect(find.textContaining('ya va en camino'), findsOneWidget);
    await tester.tap(find.text('No, continuar'));
    await settle();
    verifyNever(() => services.cancel(any()));

    await tester.tap(find.text('Cancelar trasteo'));
    await settle();
    await tester.tap(find.text('Sí, cancelar'));
    await settle();
    verify(() => services.cancel('s1')).called(1);
    expect(find.text('Cancelado'), findsOneWidget);
    expect(find.text('Volver al inicio'), findsOneWidget);
    await close(tester);
  });

  testWidgets('each side reports a problem with its own reasons, once there is a driver', (tester) async {
    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    await show(tester, 'SEARCHING_DRIVER', userId: 'c1', extra: {'driverId': null, 'driver': null});
    expect(find.text('Reportar'), findsNothing);
    await close(tester);

    await show(tester, 'DRIVER_ACCEPTED', userId: 'd1');
    await tester.tap(find.text('Reportar'));
    await settle();
    expect(find.text('No me pagaron'), findsOneWidget);
    expect(find.text('Me cobraron de más'), findsNothing);
    await close(tester);

    await show(tester, 'COMPLETED', userId: 'c1', extra: {'myRating': 5});
    expect(tester.takeException(), isNull);
    when(() => services.report('s1', ReportReason.damagedItems, 'Rompió la nevera')).thenAnswer((_) async {});
    await tester.tap(find.text('Reportar'));
    await settle();
    expect(find.text('No me pagaron'), findsNothing);
    await tester.tap(find.text('Daños o cosas perdidas'));
    await tester.enterText(find.byType(TextField), ' Rompió la nevera ');
    await tester.pump();
    await tester.ensureVisible(find.text('Enviar reporte'));
    await tester.pump();
    when(() => services.getById('s1'))
        .thenAnswer((_) async => trip('COMPLETED', {'myRating': 5, 'reported': true}));
    await tester.tap(find.text('Enviar reporte'));
    await settle();
    verify(() => services.report('s1', ReportReason.damagedItems, 'Rompió la nevera')).called(1);
    expect(find.text('Recibimos tu reporte'), findsOneWidget);
    await tester.tap(find.text('Entendido'));
    await settle();
    expect(find.text('Reportado'), findsOneWidget);
    await close(tester);
  });

  testWidgets('cancelling is offered until loading starts', (tester) async {
    for (final status in ['SEARCHING_DRIVER', 'DRIVER_ARRIVED']) {
      await show(tester, status, userId: 'c1');
      expect(find.text('Cancelar trasteo').hitTestable(), findsOneWidget, reason: status);
      await close(tester);
    }
    await show(tester, 'LOADING', userId: 'c1');
    expect(find.text('Cancelar trasteo'), findsNothing);
    await close(tester);
  });

  testWidgets('a finished trip offers the way back', (tester) async {
    await show(tester, 'NO_DRIVERS_AVAILABLE', userId: 'c1');
    await tester.tap(find.text('Volver al inicio'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Abrir').hitTestable(), findsOneWidget);
    await close(tester);
  });

  testWidgets('a damaged route only hides the line', (tester) async {
    await show(tester, 'IN_TRANSIT', userId: 'c1', route: {'polyline': '_p~iF~ps|U_'});
    expect(find.text('Luis Mora'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await close(tester);
  });
}
