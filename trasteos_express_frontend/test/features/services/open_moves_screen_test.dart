import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:trasteos_express_frontend/core/di/injection_container.dart';
import 'package:trasteos_express_frontend/core/utils/schedule_label.dart';
import 'package:trasteos_express_frontend/features/services/data/open_move.dart';
import 'package:trasteos_express_frontend/features/services/data/services_remote_datasource.dart';
import 'package:trasteos_express_frontend/features/services/presentation/screens/open_moves_screen.dart';

class MockDatasource extends Mock implements ServicesRemoteDatasource {}

void main() {
  late MockDatasource datasource;

  setUp(() async {
    await sl.reset();
    sl.registerSingleton<ServicesRemoteDatasource>(datasource = MockDatasource());
  });

  final date = DateTime.now().add(const Duration(days: 10));
  final move = OpenMove.fromJson({
    'serviceId': 's1',
    'scheduledAt': date.toUtc().toIso8601String(),
    'originArea': 'Calle 45, Chapinero',
    'destinationArea': 'Carrera 7, Usaquén',
    'totalPrice': 320000,
    'vehicleType': 'MEDIUM',
    'helpersCount': 1,
    'inventorySummary': {'floorOrigin': 3, 'elevatorOrigin': false},
  });

  Future<void> show(WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: GoRouter(routes: [
        GoRoute(path: '/', builder: (_, _) => const OpenMovesScreen()),
        GoRoute(path: '/tracking/:id', builder: (_, state) => Text('viaje ${state.pathParameters['id']}')),
      ]),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> book(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Reservar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reservar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reservar').last);
    await tester.pumpAndSettle();
  }

  testWidgets('a driver books a move after confirming and lands on it', (tester) async {
    when(() => datasource.listOpen()).thenAnswer((_) async => [move]);
    when(() => datasource.book('s1')).thenAnswer((_) async {});
    await show(tester);
    expect(find.text(scheduleLabel(date)), findsOneWidget);
    expect(find.text('Recogida: piso 3 sin ascensor'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await book(tester);
    expect(find.text('viaje s1'), findsOneWidget);
  });

  testWidgets('a move taken by someone else leaves the list', (tester) async {
    when(() => datasource.listOpen()).thenAnswer((_) async => [move]);
    when(() => datasource.book('s1')).thenAnswer((_) async => throw Exception('taken'));
    await show(tester);
    when(() => datasource.listOpen()).thenAnswer((_) async => []);
    await book(tester);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.textContaining('No hay trasteos programados'), findsOneWidget);
  });

  testWidgets('a failed load can be retried', (tester) async {
    when(() => datasource.listOpen()).thenAnswer((_) async => throw Exception('offline'));
    await show(tester);
    when(() => datasource.listOpen()).thenAnswer((_) async => []);
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No hay trasteos programados'), findsOneWidget);
  });
}
