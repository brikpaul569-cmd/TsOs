import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:trasteos_express_frontend/core/di/injection_container.dart';
import 'package:trasteos_express_frontend/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:trasteos_express_frontend/features/auth/presentation/screens/register_screen.dart';

class MockAuthCubit extends Mock implements AuthCubit {}

void main() {
  late MockAuthCubit cubit;

  setUp(() async {
    await sl.reset();
    cubit = MockAuthCubit();
    when(() => cubit.state).thenReturn(AuthInitial());
    when(() => cubit.stream).thenAnswer((_) => const Stream.empty());
    when(() => cubit.close()).thenAnswer((_) async {});
    when(() => cubit.registerUser(
          name: any(named: 'name'),
          email: any(named: 'email'),
          password: any(named: 'password'),
          phone: any(named: 'phone'),
        )).thenAnswer((_) async {});
    when(() => cubit.registerDriver(
          name: any(named: 'name'),
          email: any(named: 'email'),
          password: any(named: 'password'),
          phone: any(named: 'phone'),
          vehiclePlate: any(named: 'vehiclePlate'),
          vehicleBrand: any(named: 'vehicleBrand'),
          vehicleModel: any(named: 'vehicleModel'),
          vehicleType: any(named: 'vehicleType'),
          vehicleColor: any(named: 'vehicleColor'),
          cargoCapacity: any(named: 'cargoCapacity'),
        )).thenAnswer((_) async {});
    sl.registerFactory<AuthCubit>(() => cubit);
  });

  Future<void> tapVisible(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester, Map<String, String> fields) async {
    for (final MapEntry(:key, :value) in fields.entries) {
      await tester.enterText(find.widgetWithText(TextFormField, key), value);
    }
  }

  const personal = {
    'Nombre completo': 'Luis Mora',
    'Correo electrónico': 'luis@example.com',
    'Teléfono (+573001234567)': '+573001234567',
    'Contraseña': 'test-password',
    'Confirmar contraseña': 'test-password',
  };

  testWidgets('a client signs up in one step', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: RegisterScreen()));
    await fill(tester, personal);
    final button = find.widgetWithText(ElevatedButton, 'Crear cuenta');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    verify(() => cubit.registerUser(
          name: 'Luis Mora',
          email: 'luis@example.com',
          password: 'test-password',
          phone: '+573001234567',
        )).called(1);
  });

  testWidgets('a driver signs up in two steps and keeps the data when going back', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: RegisterScreen()));
    await tapVisible(tester, 'Conductor');

    await tapVisible(tester, 'Continuar');
    expect(find.text('Ingresa tu nombre'), findsOneWidget, reason: 'the first step is checked before moving on');

    await fill(tester, personal);
    await tapVisible(tester, 'Continuar');
    expect(find.text('Tu vehículo'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Luis Mora'), findsOneWidget);
    await tapVisible(tester, 'Continuar');

    await tapVisible(tester, 'Furgón');
    await fill(tester, {'Placa (ABC123)': 'ABC123', 'Marca': 'Chevrolet', 'Modelo': 'NHR'});
    await tapVisible(tester, 'Registrarme como conductor');
    verify(() => cubit.registerDriver(
          name: 'Luis Mora',
          email: 'luis@example.com',
          password: 'test-password',
          phone: '+573001234567',
          vehiclePlate: 'ABC123',
          vehicleBrand: 'Chevrolet',
          vehicleModel: 'NHR',
          vehicleType: 'FURGON',
          vehicleColor: '#FFFFFF',
          cargoCapacity: 1000,
        )).called(1);
  });
}
