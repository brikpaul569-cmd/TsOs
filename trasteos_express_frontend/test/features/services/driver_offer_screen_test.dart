import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trasteos_express_frontend/core/di/injection_container.dart';
import 'package:trasteos_express_frontend/features/services/presentation/screens/driver_offer_screen.dart';

void main() {
  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await initializeDependencies();
  });

  testWidgets('the answer buttons are reachable on a small phone', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(
      home: DriverOfferScreen(offerData: {
        'serviceId': 's1',
        'originAddress': 'Calle 45 # 13-20, Chapinero, Bogotá, Colombia',
        'destinationAddress': 'Carrera 7 # 120-30, Usaquén, Bogotá, Colombia',
        'totalPrice': 1285000,
        'helpersCount': 2,
        'vehicleType': 'MEDIUM',
      }),
    ));
    await tester.pump(const Duration(seconds: 1));

    expect(tester.takeException(), isNull);
    expect(find.text('ACEPTAR').hitTestable(), findsOneWidget);
    expect(find.text('RECHAZAR').hitTestable(), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}
