import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:trasteos_express_frontend/core/di/injection_container.dart';
import 'package:trasteos_express_frontend/features/admin/data/admin_remote_datasource.dart';
import 'package:trasteos_express_frontend/features/admin/presentation/admin_home.dart';
import 'package:trasteos_express_frontend/features/reports/reports_remote_datasource.dart';

class MockDatasource extends Mock implements AdminRemoteDatasource {}

class MockReports extends Mock implements ReportsRemoteDatasource {}

DriverRecord driver(String id, String name, {List<String> documents = const [], String? approvedAt}) => DriverRecord.fromJson({
      '_id': id,
      'name': name,
      'email': 'luis@example.invalid',
      'phone': '+573001112233',
      'role': 'DRIVER',
      'vehicle': {'plate': 'ABC123', 'brand': 'Chevrolet', 'model': 'NHR'},
      'vehiclePlate': 'ABC123',
      'vehicleType': 'CAMIONETA',
      'approvedAt': approvedAt,
      'documents': [for (final kind in documents) {'kind': kind, 'uploadedAt': '2026-12-22T15:00:00Z'}],
    });

void main() {
  late MockDatasource datasource;
  late MockReports reports;

  setUp(() async {
    await sl.reset();
    sl.registerSingleton<AdminRemoteDatasource>(datasource = MockDatasource());
    sl.registerSingleton<ReportsRemoteDatasource>(reports = MockReports());
    when(() => reports.listOpen()).thenAnswer((_) async => []);
  });

  Future<void> show(WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AdminHome())));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets('approves a driver only after confirming', (tester) async {
    when(() => datasource.listDrivers(approved: false))
        .thenAnswer((_) async => [driver('d1', 'Luis Mora', documents: ['LICENSE', 'SOAT'])]);
    when(() => datasource.setApproval('d1', true, seenPlate: 'ABC123')).thenAnswer((_) async {});
    await show(tester);
    expect(find.text('ABC123 · Chevrolet · NHR · Camioneta'), findsOneWidget);
    expect(find.text('Enviado el 22 dic 2026'), findsNWidgets(2));
    expect(find.text('No lo ha enviado'), findsNWidgets(2));
    expect(tester.takeException(), isNull);

    await tap(tester, 'Aprobar');
    expect(find.textContaining('Todavía no ha enviado: Tarjeta de propiedad, Foto del conductor.'), findsOneWidget);
    await tap(tester, 'Ahora no');
    verifyNever(() => datasource.setApproval(any(), any(), seenPlate: any(named: 'seenPlate')));

    when(() => datasource.listDrivers(approved: false)).thenAnswer((_) async => []);
    await tap(tester, 'Aprobar');
    await tap(tester, 'Sí, aprobar');
    verify(() => datasource.setApproval('d1', true, seenPlate: 'ABC123')).called(1);
    expect(find.text('Luis Mora'), findsNothing);
    expect(find.text('Luis Mora ya puede conducir'), findsOneWidget);
  });

  testWidgets('suspends an approved driver, and keeps them listed if it fails', (tester) async {
    when(() => datasource.listDrivers(approved: false)).thenAnswer((_) async => []);
    when(() => datasource.listDrivers(approved: true)).thenAnswer((_) async => [driver('d1', 'Luis Mora')]);
    when(() => datasource.setApproval('d1', false, seenPlate: 'ABC123')).thenAnswer((_) async => throw Exception('offline'));
    await show(tester);
    await tap(tester, 'Aprobados');
    expect(find.text('No lo ha enviado'), findsNWidgets(4));
    await tap(tester, 'Suspender');
    await tap(tester, 'Sí, suspender');
    verify(() => datasource.setApproval('d1', false, seenPlate: 'ABC123')).called(1);
    expect(find.text('Luis Mora'), findsOneWidget);
    expect(find.text('Suspendiste a Luis Mora'), findsNothing);
  });

  testWidgets('points out a photo changed after the approval', (tester) async {
    when(() => datasource.listDrivers(approved: false)).thenAnswer((_) async => []);
    when(() => datasource.listDrivers(approved: true)).thenAnswer((_) async => [
          driver('d1', 'Luis Mora', documents: ['LICENSE'], approvedAt: '2026-12-20T15:00:00Z'),
          driver('d2', 'Ana Gil', documents: ['LICENSE'], approvedAt: '2026-12-24T15:00:00Z'),
        ]);
    await show(tester);
    await tap(tester, 'Aprobados');
    expect(find.text('Foto nueva: la cambió el 22 dic 2026, ya aprobado', skipOffstage: false), findsOneWidget);
  });

  testWidgets('a document sent back is pointed out, also before approving', (tester) async {
    final json = {
      '_id': 'd1', 'name': 'Luis Mora', 'role': 'DRIVER', //
      'documents': [{'kind': 'SOAT', 'uploadedAt': '2026-12-22T15:00:00Z', 'problem': 'EXPIRED'}],
    };
    when(() => datasource.listDrivers(approved: false)).thenAnswer((_) async => [DriverRecord.fromJson(json)]);
    await show(tester);
    expect(find.text('Debe enviarlo otra vez: está vencido', skipOffstage: false), findsOneWidget);
    await tap(tester, 'Aprobar');
    expect(find.textContaining('Debe enviar otra vez: SOAT.'), findsOneWidget);
  });

  testWidgets('says how many problems wait, and the drivers show even if that fails', (tester) async {
    when(() => datasource.listDrivers(approved: false)).thenAnswer((_) async => [driver('d1', 'Luis Mora')]);
    await show(tester);
    expect(find.text('Ninguno por resolver'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    when(() => reports.listOpen()).thenAnswer((_) async => throw Exception('offline'));
    await show(tester);
    expect(find.text('De clientes y conductores'), findsOneWidget);
    expect(find.text('Luis Mora', skipOffstage: false), findsOneWidget);
  });

  testWidgets('a failed load can be retried', (tester) async {
    when(() => datasource.listDrivers(approved: false)).thenAnswer((_) async => throw Exception('offline'));
    await show(tester);
    when(() => datasource.listDrivers(approved: false)).thenAnswer((_) async => [driver('d1', 'Luis Mora')]);
    await tap(tester, 'Reintentar');
    expect(find.text('Luis Mora'), findsOneWidget);
  });
}
