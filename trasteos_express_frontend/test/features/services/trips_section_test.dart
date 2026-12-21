import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:trasteos_express_frontend/core/config/app_router.dart';
import 'package:trasteos_express_frontend/core/di/injection_container.dart';
import 'package:trasteos_express_frontend/features/services/data/services_remote_datasource.dart';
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
