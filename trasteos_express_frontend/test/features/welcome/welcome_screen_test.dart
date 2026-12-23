import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trasteos_express_frontend/core/config/app_constants.dart';
import 'package:trasteos_express_frontend/core/di/injection_container.dart';
import 'package:trasteos_express_frontend/features/welcome/welcome_screen.dart';

void main() {
  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    GoRoute page(String path, Widget child) => GoRoute(path: path, builder: (_, _) => child);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: GoRouter(initialLocation: '/welcome', routes: [
        page('/welcome', const WelcomeScreen()),
        page('/login', const Text('login')),
        page('/register', const Scaffold(body: BackButton())),
      ]),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> start(Map<String, String> stored) async {
    FlutterSecureStorage.setMockInitialValues(stored);
    await sl.reset();
    await initializeDependencies();
  }

  testWidgets('explains the app once, and registering can go back to the login', (tester) async {
    await start({});
    await open(tester);
    expect(find.text('Precio antes de pedir'), findsOneWidget);
    await tester.tap(find.text('Crear cuenta'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('login'), findsOneWidget);

    await open(tester);
    expect(find.text('login'), findsOneWidget);
  });

  testWidgets('is not shown to somebody already signed in', (tester) async {
    await start({AppConstants.jwtStorageKey: 't'});
    await open(tester);
    expect(find.text('login'), findsOneWidget);
  });
}
