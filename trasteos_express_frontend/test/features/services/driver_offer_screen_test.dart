import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:trasteos_express_frontend/core/di/injection_container.dart';
import 'package:trasteos_express_frontend/features/services/presentation/screens/driver_offer_screen.dart';
import 'package:trasteos_express_frontend/features/socket/data/socket_service.dart';

class MockSocketService extends Mock implements SocketService {}

void main() {
  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await initializeDependencies();
  });

  testWidgets('the answer buttons are reachable on a small phone', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final alerts = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('trasteos/offer_alert'),
        (call) async {
      alerts.add(call.method);
      return null;
    });

    await tester.pumpWidget(const MaterialApp(
      home: DriverOfferScreen(offerData: {
        'serviceId': 's1',
        'originAddress': 'Calle 45 # 13-20, Chapinero, Bogotá, Colombia',
        'destinationAddress': 'Carrera 7 # 120-30, Usaquén, Bogotá, Colombia',
        'totalPrice': 1285000,
        'pickupDistanceMeters': 1240,
        'distanceInKm': 8.34,
        'estimatedMinutes': 25,
        'helpersCount': 2,
        'vehicleType': 'MEDIUM',
        'paymentMethod': 'DAVIPLATA',
        'clientRating': 4.5,
        'inventorySummary': {
          'floorOrigin': 4,
          'elevatorOrigin': false,
          'floorDestination': 1,
          'largeItems': [
            {'type': 'Cama', 'quantity': 2},
          ],
          'hasFragileItems': true,
        },
      }),
    ));
    await tester.pump(const Duration(seconds: 1));

    expect(tester.takeException(), isNull);
    expect(find.text('Recogida a 1.2 km').hitTestable(), findsOneWidget);
    expect(find.text('Recorrido 8.3 km · 25 min').hitTestable(), findsOneWidget);
    expect(alerts, ['start']);
    expect(find.text('Recogida: piso 4 sin ascensor'), findsOneWidget);
    expect(find.textContaining('Entrega: piso'), findsNothing);
    expect(find.text('Paga por Daviplata'), findsOneWidget);
    expect(find.textContaining('4.5'), findsOneWidget);
    expect(find.text('Cama × 2'), findsOneWidget);
    expect(find.text('Objetos frágiles'), findsOneWidget);
    expect(find.text('Aceptar').hitTestable(), findsOneWidget);
    expect(find.text('Rechazar').hitTestable(), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    expect(alerts.last, 'stop');
  });

  testWidgets('leaves only once when two closing events arrive', (tester) async {
    final offers = StreamController<Map<String, dynamic>>.broadcast(sync: true);
    addTearDown(offers.close);
    final socket = MockSocketService();
    when(() => socket.driverOfferStream).thenAnswer((_) => offers.stream);
    sl.allowReassignment = true;
    sl.registerSingleton<SocketService>(socket);

    GoRoute page(String path, Widget child, [List<GoRoute> routes = const []]) =>
        GoRoute(path: path, builder: (_, _) => Scaffold(body: child), routes: routes);
    final router = GoRouter(
      initialLocation: '/home/offer',
      routes: [
        page('/', const Text('root'), [
          page('home', const Text('home'), [
            page('offer', const DriverOfferScreen(offerData: {'serviceId': 's1'})),
          ]),
        ]),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump(const Duration(seconds: 1));

    offers.add({'serviceId': 's1', 'event': 'driver:offerTaken'});
    offers.add({'serviceId': 's1', 'event': 'driver:offerExpired'});
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('home').hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
