import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:trasteos_express_frontend/core/config/app_router.dart';
import 'package:trasteos_express_frontend/core/di/injection_container.dart';
import 'package:trasteos_express_frontend/features/services/data/services_remote_datasource.dart';
import 'package:trasteos_express_frontend/features/services/data/trip.dart';
import 'package:trasteos_express_frontend/features/services/presentation/widgets/trips_section.dart';

class MockDatasource extends Mock implements ServicesRemoteDatasource {}

void main() {
  late MockDatasource datasource;
  const empty = 'Aún no has completado ningún servicio.';

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await initializeDependencies();
    sl.allowReassignment = true;
  });

  setUp(() => sl.registerSingleton<ServicesRemoteDatasource>(datasource = MockDatasource()));

  Future<void> show(WidgetTester tester) => tester.pumpWidget(MaterialApp(
        navigatorObservers: [AppRouter.routeObserver],
        home: const Scaffold(body: TripsSection(showHistory: true)),
      ));

  testWidgets('a failed load offers a retry instead of an empty history', (tester) async {
    when(() => datasource.list()).thenAnswer((_) async => throw Exception('offline'));
    await show(tester);
    await tester.pumpAndSettle();
    expect(find.text(empty), findsNothing);

    when(() => datasource.list()).thenAnswer((_) async => []);
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text(empty), findsOneWidget);
  });

  testWidgets('scheduled moves come first by date, not as a running trip', (tester) async {
    Trip move(String id, String status, String date) => Trip.fromJson({
          '_id': id,
          'status': status,
          'origin': {'coordinates': [-74.08, 4.6]},
          'destination': {'coordinates': [-74.07, 4.7]},
          'destinationAddress': 'Destino $id',
          'totalPrice': 1000,
          'scheduledAt': date,
        });
    when(() => datasource.list()).thenAnswer((_) async => [
          move('b', 'SCHEDULED', '2027-01-20T13:00:00.000Z'),
          move('a', 'BOOKED', '2027-01-15T13:00:00.000Z'),
        ]);
    await show(tester);
    await tester.pumpAndSettle();
    expect(find.text('Con conductor · Destino a'), findsOneWidget);
    expect(find.text('Sin conductor aún · Destino b'), findsOneWidget);
    expect(tester.getTopLeft(find.textContaining('Destino a')).dy,
        lessThan(tester.getTopLeft(find.textContaining('Destino b')).dy));
  });

  testWidgets('the history shows dates and grows on request', (tester) async {
    tester.view.physicalSize = const Size(400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    when(() => datasource.list()).thenAnswer((_) async => [
          for (var i = 1; i <= 12; i++)
            Trip.fromJson({
              '_id': '$i',
              'status': 'COMPLETED',
              'origin': {'coordinates': [-74.08, 4.6]},
              'destination': {'coordinates': [-74.07, 4.7]},
              'destinationAddress': 'Destino $i',
              'completedAt': '2026-12-22T17:00:00.000Z',
            }),
        ]);
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: TripsSection(showHistory: true))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Completado · 22 dic 2026'), findsNWidgets(10));
    await tester.tap(find.text('Ver más'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Destino'), findsNWidgets(12));
    expect(find.text('Ver más'), findsNothing);
  });

  testWidgets('reloads when the user comes back from another screen', (tester) async {
    when(() => datasource.list()).thenAnswer((_) async => []);
    await show(tester);
    await tester.pumpAndSettle();
    clearInteractions(datasource);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
    await tester.pumpAndSettle();
    navigator.pop();
    await tester.pumpAndSettle();
    verify(() => datasource.list()).called(1);
  });
}
