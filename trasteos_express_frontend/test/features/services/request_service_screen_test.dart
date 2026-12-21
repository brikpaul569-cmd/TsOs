import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:mocktail/mocktail.dart';
import 'package:trasteos_express_frontend/core/di/injection_container.dart';
import 'package:trasteos_express_frontend/core/network/api_client.dart';
import 'package:trasteos_express_frontend/features/services/presentation/screens/request_service_screen.dart';

class MockApiClient extends Mock implements ApiClient {}

class MockDio extends Mock implements Dio {}

void main() {
  late List<Completer<Response<dynamic>>> quotes;
  late List<Map<String, dynamic>> sent;

  setUp(() async {
    await sl.reset();
    quotes = [];
    sent = [];
    final dio = MockDio();
    when(() => dio.post<dynamic>('/services/quote', data: any(named: 'data'))).thenAnswer((call) {
      sent.add(call.namedArguments[#data] as Map<String, dynamic>);
      quotes.add(Completer());
      return quotes.last.future;
    });
    final client = MockApiClient();
    when(() => client.dio).thenReturn(dio);
    sl.registerSingleton<ApiClient>(client);
  });

  Response<dynamic> quote(int price) => Response<dynamic>(
        requestOptions: RequestOptions(),
        data: <String, dynamic>{'estimatedPrice': price, 'distanceInKm': 8.2, 'estimatedMinutes': 30, 'baseFare': 25000},
      );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> open(WidgetTester tester, {bool withRoute = true}) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: RequestServiceScreen(
        origin: withRoute ? const LatLng(4.6, -74.08) : null,
        destination: withRoute ? const LatLng(4.7, -74.07) : null,
      ),
    ));
    await settle(tester);
  }

  testWidgets('the price follows the vehicle and a late answer does not replace it', (tester) async {
    await open(tester);
    expect(find.text('Calculando…'), findsOneWidget);

    await tester.tap(find.text('Pequeño'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Grande'));
    await tester.pump(const Duration(milliseconds: 500));
    // One request for the final choice, not one per tap.
    expect(sent.map((q) => q['vehicleType']), ['MEDIUM', 'LARGE']);

    quotes[1].complete(quote(320000));
    await settle(tester);
    quotes[0].complete(quote(180000));
    await settle(tester);
    expect(find.textContaining('320.000'), findsOneWidget);
    expect(find.textContaining('180.000'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the price stays visible through the steps and is refreshed before confirming', (tester) async {
    await open(tester);
    quotes[0].complete(quote(180000));
    await settle(tester);

    await tester.tap(find.text('Continuar'));
    await settle(tester);
    expect(find.text('¿Qué vas a llevar?'), findsOneWidget);
    expect(find.textContaining('180.000'), findsOneWidget);

    await tester.tap(find.text('Continuar'));
    await tester.pump();
    quotes[1].complete(quote(210000));
    await settle(tester);
    expect(find.text('Revisa y confirma'), findsOneWidget);
    expect(find.textContaining('210.000'), findsOneWidget);
    expect(find.text('Solicitar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed price keeps the step and can be retried', (tester) async {
    await open(tester);
    quotes[0].completeError(DioException(requestOptions: RequestOptions()));
    await settle(tester);
    expect(find.text('Sin precio'), findsOneWidget);
    expect(find.textContaining('Error al cotizar'), findsOneWidget);

    await tester.tap(find.text('Continuar'));
    await settle(tester);
    await tester.tap(find.text('Continuar'));
    await tester.pump();
    quotes[1].completeError(DioException(requestOptions: RequestOptions()));
    await settle(tester);
    expect(find.text('¿Qué vas a llevar?'), findsOneWidget);

    await tester.tap(find.text('Continuar'));
    await tester.pump();
    quotes[2].complete(quote(210000));
    await settle(tester);
    expect(find.text('Revisa y confirma'), findsOneWidget);
  });

  testWidgets('without a route it explains what is missing and asks for no price', (tester) async {
    await open(tester, withRoute: false);
    await tester.tap(find.text('Continuar'));
    await settle(tester);
    expect(find.textContaining('Vuelve al mapa'), findsOneWidget);
    expect(sent, isEmpty);
  });
}
