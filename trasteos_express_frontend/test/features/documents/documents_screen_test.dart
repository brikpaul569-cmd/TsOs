import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:mocktail/mocktail.dart';
import 'package:trasteos_express_frontend/core/config/app_constants.dart';
import 'package:trasteos_express_frontend/core/di/injection_container.dart';
import 'package:trasteos_express_frontend/features/documents/document_viewer.dart';
import 'package:trasteos_express_frontend/features/documents/documents_remote_datasource.dart';
import 'package:trasteos_express_frontend/features/documents/documents_screen.dart';
import 'package:trasteos_express_frontend/features/documents/driver_document.dart';

import '../../helpers/fake_picker.dart';

class MockDatasource extends Mock implements DocumentsRemoteDatasource {}

final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');
final _date = DateTime(2026, 12, 22);

void main() {
  late MockDatasource datasource;
  late FakePicker picker;

  setUpAll(() {
    registerFallbackValue(DocumentKind.soat);
    registerFallbackValue(Uint8List(0));
  });

  setUp(() async {
    await sl.reset();
    sl.registerSingleton<DocumentsRemoteDatasource>(datasource = MockDatasource());
    FlutterSecureStorage.setMockInitialValues({});
    sl.registerSingleton(const FlutterSecureStorage());
    ImagePickerPlatform.instance = picker = FakePicker(_png);
    when(() => datasource.mine()).thenAnswer((_) async => {DocumentKind.license: _date});
  });

  Future<void> show(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: screen));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('sends the photo of the chosen document and marks it as sent', (tester) async {
    when(() => datasource.send(DocumentKind.ownershipCard, any()))
        .thenAnswer((_) async => {DocumentKind.license: _date, DocumentKind.ownershipCard: _date});
    await show(tester, const DocumentsScreen());
    expect(find.text('Enviado el 22 dic 2026'), findsOneWidget);
    expect(find.text('Falta enviarlo'), findsNWidgets(2));
    expect(tester.takeException(), isNull);

    await tap(tester, find.text('Enviar foto').first);
    await tap(tester, find.text('Tomar foto'));
    expect(picker.sources, [ImageSource.camera]);
    expect(verify(() => datasource.send(DocumentKind.ownershipCard, captureAny())).captured.single, _png);
    expect(find.text('Enviado el 22 dic 2026'), findsNWidgets(2));
  });

  testWidgets('sends nothing if they change their mind', (tester) async {
    picker.photo = null;
    await show(tester, const DocumentsScreen());
    await tap(tester, find.text('Enviar foto').first);
    await tap(tester, find.text('Elegir de la galería'));
    expect(picker.sources, [ImageSource.gallery]);
    verifyNever(() => datasource.send(any(), any()));
    expect(find.text('Enviar foto'), findsNWidgets(2));
  });

  testWidgets('explains a missing permission and a failed upload, and can go on', (tester) async {
    when(() => datasource.send(any(), any()))
        .thenAnswer((_) async => throw DioException(requestOptions: RequestOptions()));
    await show(tester, const DocumentsScreen());
    await tap(tester, find.text('Enviar foto').first);
    await tap(tester, find.text('Tomar foto'));
    expect(find.text('Sin conexión con el servidor. Verifica tu red.'), findsOneWidget);
    expect(find.text('Falta enviarlo'), findsNWidgets(2));
    ScaffoldMessenger.of(tester.element(find.byType(ListView))).clearSnackBars();
    await tester.pumpAndSettle();

    picker.failure = PlatformException(code: 'camera_access_denied');
    await tap(tester, find.text('Enviar foto').first);
    await tap(tester, find.text('Tomar foto'));
    expect(find.textContaining('Revisa los permisos'), findsOneWidget);
  });

  testWidgets('sends the photo taken before Android closed the app, only once', (tester) async {
    FlutterSecureStorage.setMockInitialValues({AppConstants.pendingDocumentKey: 'SOAT'});
    picker.lost = _png;
    when(() => datasource.send(DocumentKind.soat, any()))
        .thenAnswer((_) async => {DocumentKind.license: _date, DocumentKind.soat: _date});
    await show(tester, const DocumentsScreen());
    expect(find.text('Enviado el 22 dic 2026'), findsNWidgets(2));
    await tester.pumpWidget(const SizedBox());
    await show(tester, const DocumentsScreen());
    verify(() => datasource.send(DocumentKind.soat, any())).called(1);
  });

  testWidgets('the admin sees the photo, also after a failed attempt', (tester) async {
    when(() => datasource.photo('d1', DocumentKind.soat))
        .thenAnswer((_) async => throw DioException(requestOptions: RequestOptions()));
    await show(tester, const DocumentViewer(driverId: 'd1', driverName: 'Luis Mora', kind: DocumentKind.soat));
    when(() => datasource.photo('d1', DocumentKind.soat)).thenAnswer((_) async => _png);
    await tap(tester, find.text('Reintentar'));
    expect(find.bySemanticsLabel('SOAT de Luis Mora'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
