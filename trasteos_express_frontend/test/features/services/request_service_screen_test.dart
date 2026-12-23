import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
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
  late MockDio dio;

  setUp(() async {
    await sl.reset();
    quotes = [];
    sent = [];
    dio = MockDio();
    when(() => dio.post<dynamic>('/services/quote', data: any(named: 'data'))).thenAnswer((call) {
      sent.add(call.namedArguments[#data] as Map<String, dynamic>);
      quotes.add(Completer());
      return quotes.last.future;
    });
    final client = MockApiClient();
    when(() => client.dio).thenReturn(dio);
    sl.registerSingleton<ApiClient>(client);
    FlutterSecureStorage.setMockInitialValues({});
    sl.registerSingleton(const FlutterSecureStorage());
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
    await settle(tester);
    expect(find.text('¿Cómo es el acceso?'), findsOneWidget);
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
    await settle(tester);
    await tester.tap(find.text('Continuar'));
    await tester.pump();
    quotes[1].completeError(DioException(requestOptions: RequestOptions()));
    await settle(tester);
    expect(find.text('¿Cómo es el acceso?'), findsOneWidget);

    await tester.tap(find.text('Continuar'));
    await tester.pump();
    quotes[2].complete(quote(210000));
    await settle(tester);
    expect(find.text('Revisa y confirma'), findsOneWidget);
  });

  testWidgets('floors, large items and notes reach the price, the summary and the server', (tester) async {
    when(() => dio.post<dynamic>('/services', data: any(named: 'data')))
        .thenThrow(DioException(requestOptions: RequestOptions()));
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pump();
      await tester.tap(target);
      await settle(tester);
    }

    await open(tester);
    quotes.last.complete(quote(180000));
    await settle(tester);
    await tap(find.text('1'));
    quotes.last.complete(quote(225000));
    await settle(tester);
    await tap(find.text('Continuar'));

    await tap(find.text('Cama'));
    await tap(find.text('Cama × 1'));
    await tap(find.text('Nevera'));
    await tap(find.byTooltip('Quitar: Nevera'));
    expect(find.text('Cama × 2'), findsOneWidget);
    expect(find.text('Nevera'), findsOneWidget);
    await tap(find.text('Continuar'));

    // Nothing to ask about an elevator at street level.
    expect(find.text('Tiene ascensor'), findsNothing);
    await tap(find.byTooltip('Subir: Piso de entrega'));
    await tap(find.byTooltip('Subir: Piso de entrega'));
    expect(find.text('Tiene ascensor'), findsOneWidget);
    expect(sent.last, containsPair('floorDestination', 3));
    expect(sent.last, containsPair('elevatorDestination', false));
    await tester.enterText(find.byType(TextField), 'Entrada por la calle 12');
    quotes.last.complete(quote(260000));
    await settle(tester);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Continuar'));
    await tester.pump();
    quotes.last.complete(Response<dynamic>(requestOptions: RequestOptions(), data: <String, dynamic>{
      'estimatedPrice': 260000,
      'helpersCount': 1,
      'helperFare': 45000,
      'stairsFloors': 2,
      'stairsSurcharge': 35000,
    }));
    await settle(tester);
    expect(find.text('Mediano · 1 ayudante'), findsOneWidget);
    // The extra charge is announced even before opening the detail, which adds up to the total.
    expect(find.text('Incluye escaleras'), findsOneWidget);
    expect(find.textContaining('35.000'), findsNothing);
    await tap(find.text('Detalle del precio'));
    expect(find.textContaining(RegExp(r'^2 pisos: .*35\.000')), findsOneWidget);
    expect(find.textContaining(RegExp(r'^1 × .*45\.000')), findsOneWidget);
    expect(find.textContaining('180.000'), findsOneWidget);
    expect(find.text('Cama × 2'), findsOneWidget);
    await tap(find.text('Nequi'));

    await tester.tap(find.text('Solicitar'));
    await settle(tester);
    final body = verify(() => dio.post<dynamic>('/services', data: captureAny(named: 'data'))).captured.single as Map;
    expect(body['notes'], 'Entrada por la calle 12');
    expect(body['paymentMethod'], 'NEQUI');
    // Preselected next time.
    expect(await const FlutterSecureStorage().read(key: 'last_payment_method'), 'NEQUI');
    expect(body['inventory'], {
      'rooms': 1,
      'largeItems': [
        {'type': 'Cama', 'quantity': 2},
      ],
      'boxesEstimated': 5,
      'hasFragileItems': false,
      'hasStairsOrigin': false,
      'hasStairsDestination': true,
      'floorOrigin': 1,
      'floorDestination': 3,
      'elevatorOrigin': false,
      'elevatorDestination': false,
    });
  });

  testWidgets('a move for another day is priced, shown and sent with its date', (tester) async {
    when(() => dio.post<dynamic>('/services', data: any(named: 'data')))
        .thenThrow(DioException(requestOptions: RequestOptions()));
    await open(tester);
    quotes.last.complete(quote(180000));
    await settle(tester);
    expect(sent.last.containsKey('scheduledAt'), isFalse);

    await tester.tap(find.text('Otro día'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await settle(tester);
    // The pickers propose the day after the minimum notice, at 8:00.
    final day = DateTime.now().add(const Duration(days: 1, hours: 2));
    final expected = DateTime(day.year, day.month, day.day, 8).toUtc().toIso8601String();
    expect(sent.last['scheduledAt'], expected);
    quotes.last.complete(quote(200000));
    await settle(tester);

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Continuar'));
      await settle(tester);
    }
    quotes.last.complete(quote(200000));
    await settle(tester);
    expect(find.text('Fecha'), findsOneWidget);
    expect(find.textContaining('8:00 a. m.'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Programar'));
    await settle(tester);
    final body = verify(() => dio.post<dynamic>('/services', data: captureAny(named: 'data'))).captured.single as Map;
    expect(body['scheduledAt'], expected);
  });

  testWidgets('without a route it explains what is missing and asks for no price', (tester) async {
    await open(tester, withRoute: false);
    await tester.tap(find.text('Continuar'));
    await settle(tester);
    expect(find.textContaining('Vuelve al mapa'), findsOneWidget);
    expect(sent, isEmpty);
  });
}
