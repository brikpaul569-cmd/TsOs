import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:trasteos_express_frontend/core/di/injection_container.dart';
import 'package:trasteos_express_frontend/features/reports/report.dart';
import 'package:trasteos_express_frontend/features/reports/reports_remote_datasource.dart';
import 'package:trasteos_express_frontend/features/reports/reports_screen.dart';

class MockReports extends Mock implements ReportsRemoteDatasource {}

void main() {
  final report = Report.fromJson(const {
    '_id': 'r1', 'serviceId': 's1', 'reason': 'DAMAGED_ITEMS', 'details': 'Rompió la nevera', //
    'reportedAt': '2026-12-22T15:00:00Z', 'reporterRole': 'USER',
    'reporter': {'name': 'Ana Ruiz', 'phone': '+573001112233'},
    'other': {'name': 'Usuario eliminado'},
    'originAddress': 'Calle 45', 'destinationAddress': 'Carrera 7',
  });

  testWidgets('shows who to call, and only leaves the list once resolved', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await sl.reset();
    final reports = MockReports();
    sl.registerSingleton<ReportsRemoteDatasource>(reports);
    when(() => reports.listOpen()).thenAnswer((_) async => [report]);
    when(() => reports.resolve(report)).thenAnswer((_) async => throw Exception('offline'));
    await tester.pumpWidget(const MaterialApp(home: ReportsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Daños o cosas perdidas'), findsOneWidget);
    expect(find.text('Lo reportó el cliente el 22 dic 2026'), findsOneWidget);
    expect(find.text('«Rompió la nevera»'), findsOneWidget);
    expect(find.byTooltip('Llamar a Ana Ruiz'), findsOneWidget);
    expect(find.text('Conductor'), findsOneWidget, reason: 'the one who left has no phone');
    expect(find.byIcon(Icons.phone_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);

    Future<void> resolve() async {
      await tester.tap(find.text('Marcar como resuelto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sí, se resolvió'));
      await tester.pumpAndSettle();
    }

    await resolve();
    expect(find.text('Daños o cosas perdidas'), findsOneWidget);

    when(() => reports.resolve(report)).thenAnswer((_) async {});
    when(() => reports.listOpen()).thenAnswer((_) async => []);
    ScaffoldMessenger.of(tester.element(find.byType(ListView))).clearSnackBars();
    await tester.pumpAndSettle();
    await resolve();
    expect(find.text('No hay problemas por resolver.'), findsOneWidget);
  });
}
