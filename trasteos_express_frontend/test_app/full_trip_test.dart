// The whole app, with its real screens, router, sockets and storage, against a real server.
// Only the native parts are replaced: the map drawing, the GPS, the camera and the address search.
//
// Run from AppTsOs with `npm run test:app`, which starts a server with a temporary database.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:trasteos_express_frontend/core/config/app_constants.dart';
import 'package:trasteos_express_frontend/core/di/injection_container.dart';
import 'package:trasteos_express_frontend/features/maps/data/datasources/maps_remote_datasource.dart';
import 'package:trasteos_express_frontend/features/maps/presentation/screens/tracking_map_screen.dart';
import 'package:trasteos_express_frontend/main.dart';

import '../test/helpers/fake_maps.dart';
import '../test/helpers/fake_picker.dart';

const _shots = String.fromEnvironment('SHOTS');
const _fonts = String.fromEnvironment('FONTS');
const _password = 'Prueba-local-1';

const _home = {'type': 'Point', 'coordinates': [-74.0817, 4.6097]};
const _newHome = {'type': 'Point', 'coordinates': [-74.0721, 4.6158]};

/// Real time and real requests, unlike other widget tests.
class _AppBinding extends LiveTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}

class _Gps extends GeolocatorPlatform {
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) => const Stream.empty();

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async => LocationPermission.whileInUse;

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) async => Position(
        latitude: 4.6100,
        longitude: -74.0820,
        timestamp: DateTime.now(),
        accuracy: 5,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      );
}

class _Addresses extends MapsRemoteDatasource {
  _Addresses() : super(apiClient: sl());

  @override
  Future<List<Map<String, dynamic>>> getAutocomplete(String input) async => [
        {'placeId': input, 'mainText': 'Sugerencia', 'description': input},
      ];

  @override
  Future<Map<String, dynamic>?> getPlaceDetails(String placeId) async {
    final [lng, lat] = ((placeId.startsWith('Calle') ? _home : _newHome)['coordinates'] as List).cast<double>();
    return {
      'location': {'lat': lat, 'lng': lng},
      'address': placeId,
    };
  }
}

/// The other side of the trip, on another phone: it talks to the server without screens.
class _Other {
  final String id;
  final Dio _dio;

  _Other._(this.id, this._dio);

  static Future<_Other> signUp(String path, Map<String, dynamic> data) async {
    final dio = Dio(BaseOptions(baseUrl: AppConstants.apiBaseUrl));
    final body = (await dio.post('/auth/$path', data: {'password': _password, 'phone': '+573001112233', ...data})).data;
    dio.options.headers['Authorization'] = 'Bearer ${body['accessToken']}';
    return _Other._(body['userId'] as String, dio);
  }

  Future<dynamic> get(String path) async => (await _dio.get(path)).data;
  Future<dynamic> post(String path, [Object? data]) async => (await _dio.post(path, data: data)).data;
  Future<dynamic> patch(String path, Object data) async => (await _dio.patch(path, data: data)).data;

  Future<void> goOnline() async {
    await patch('/drivers/me/availability', {'available': true});
    await post('/services/driver/location', {'origin': _home});
  }

  Future<String> request({DateTime? at}) async {
    final trip = await post('/services', {
      'origin': _home,
      'destination': _newHome,
      'originAddress': 'Calle 45 # 13-20, Chapinero, Bogotá',
      'destinationAddress': 'Carrera 7 # 60-10, Chapinero, Bogotá',
      'vehicleType': 'SMALL',
      'helpersCount': 1,
      'inventory': {
        'rooms': 1, 'largeItems': [], 'boxesEstimated': 4, //
        'hasFragileItems': false, 'hasStairsOrigin': false, 'hasStairsDestination': false,
      },
      if (at != null) 'scheduledAt': at.toUtc().toIso8601String(),
    });
    final id = trip['_id'] as String;
    if (at == null) await post('/services/$id/start-driver-search');
    return id;
  }
}

/// Something like the photo of a card, too large to be a trivial upload.
Future<Uint8List> _cardPhoto() async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder)
    ..drawColor(const Color(0xFF5B6B73), BlendMode.src)
    ..drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(80, 120, 1440, 900), const Radius.circular(60)),
      Paint()..color = const Color(0xFFF2E7B9),
    )
    ..drawRect(const Rect.fromLTWH(160, 320, 360, 460), Paint()..color = const Color(0xFF8AA0A8))
    ..drawRect(const Rect.fromLTWH(600, 340, 760, 70), Paint()..color = const Color(0xFF333333))
    ..drawRect(const Rect.fromLTWH(600, 480, 560, 50), Paint()..color = const Color(0xFF777777));
  final image = await recorder.endRecording().toImage(1600, 1140);
  return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

Future<void> _loadFonts() async {
  if (_fonts.isEmpty) return;
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(Future.value(ByteData.sublistView(File('$_fonts/$file').readAsBytesSync())));
    }
    await loader.load();
  }

  const weights = {
    'regular': 'regular', '300': 'light', '500': 'medium', '600': 'bold', '700': 'bold', '800': 'black', '900': 'black', //
  };
  for (final MapEntry(key: name, value: file) in weights.entries) {
    await load('Inter_$name', ['roboto-$file.ttf']);
  }
  await load('Roboto', ['roboto-regular.ttf', 'roboto-medium.ttf', 'roboto-bold.ttf']);
  await load('MaterialIcons', ['materialicons-regular.otf']);
}

void main() {
  _AppBinding().framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('admin, client and driver complete trips from their screens', (tester) async {
    tester.view.physicalSize = const Size(720, 1440);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.binding.setSurfaceSize(const Size(360, 720));
    await _loadFonts();
    // ignore: invalid_use_of_visible_for_testing_member
    FlutterSecureStorage.setMockInitialValues({});
    final files = Directory.systemTemp.createTempSync('trasteos-app-');
    addTearDown(() {
      // The system may have cleaned its temporary folder first.
      if (files.existsSync()) files.deleteSync(recursive: true);
    });
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => files.path,
    );
    GoogleMapsFlutterPlatform.instance = FakeMaps();
    GeolocatorPlatform.instance = _Gps();
    ImagePickerPlatform.instance = FakePicker(await _cardPhoto());
    await initializeDependencies();
    sl.allowReassignment = true;
    sl.registerSingleton<MapsRemoteDatasource>(_Addresses());

    var shots = 0;
    Future<void> shot(String name) async {
      if (_shots.isEmpty) return;
      await tester.pump(const Duration(milliseconds: 700));
      final image = await captureImage(tester.element(find.byType(TrasteoExpressApp)));
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_shots/${(++shots).toString().padLeft(2, '0')}-$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    }

    /// Waits as a person would: until it can be seen, or it takes too long.
    Future<void> see(Finder finder, {int seconds = 20}) async {
      final end = DateTime.now().add(Duration(seconds: seconds));
      while (finder.evaluate().isEmpty) {
        if (DateTime.now().isAfter(end)) {
          await shot('fallo');
          final visible = find.byType(Text).evaluate().map((e) => (e.widget as Text).data).nonNulls.toSet();
          fail('Never appeared: $finder\nOn screen: $visible');
        }
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(milliseconds: 400));
    }

    Future<void> tapOn(Finder finder) async {
      await see(finder);
      await tester.ensureVisible(finder.last);
      await tester.pump(const Duration(milliseconds: 400));
      // Something covering a button is a defect of the screen, except while it moves.
      await see(finder.hitTestable(), seconds: 2);
      await tester.tap(finder.last);
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> tap(String label) => tapOn(find.text(label));

    Future<void> write(String label, String value) async {
      final field = find.widgetWithText(TextField, label);
      await see(field);
      await tester.ensureVisible(field);
      await tester.enterText(field, value);
      await tester.pump(const Duration(milliseconds: 200));
    }

    Future<void> signIn(String email) async {
      await write('Correo electrónico', email);
      await write('Contraseña', _password);
      await tap('Ingresar');
      await see(find.text('Perfil'));
    }

    Future<void> signOut() async {
      await tap('Perfil');
      await tap('Cerrar sesión');
      await see(find.text('Ingresar'));
    }

    Future<void> rate(String button) async {
      // The app asks by itself when the trip closes.
      await see(find.byTooltip('5 estrellas'));
      await shot(button);
      await tapOn(find.byTooltip('5 estrellas'));
      await tap('Enviar calificación');
      await tap('Volver al inicio');
      await see(find.text('Perfil'));
    }

    /// From the current stage to the end of the trip, as its driver.
    Future<void> driveToTheEnd() async {
      for (final step in [
        'Llegué al punto de recogida',
        'Empezar a cargar',
        'Iniciar viaje',
        'Llegué al destino, descargar',
        'Finalizar servicio',
      ]) {
        await see(find.text(step));
        if (step == 'Iniciar viaje') await shot('conductor-cargando');
        await tap(step);
      }
      await tap('Ya recibí el pago');
    }

    final driver = await _Other.signUp('register-driver', {
      'name': 'Luis Mora',
      'email': 'luis@example.invalid',
      'vehicle': {'plate': 'ABC123', 'brand': 'Chevrolet', 'model': 'NHR'},
      'vehicleType': 'CAMIONETA',
    });

    await tester.pumpWidget(const TrasteoExpressApp());

    debugPrint('>> the app introduces itself');
    await see(find.text('Precio antes de pedir'));
    await shot('bienvenida');
    await tap('Ya tengo cuenta');

    debugPrint('>> the driver sends the documents');
    await signIn('luis@example.invalid');
    await see(find.text('Tu cuenta está en revisión'));
    await shot('conductor-en-revision');
    await tap('Mis documentos');
    for (var sent = 1; sent <= 4; sent++) {
      await tapOn(find.text('Enviar foto').first);
      await tap('Tomar foto');
      await see(find.textContaining('Enviado el').at(sent - 1));
    }
    expect(find.text('Falta enviarlo'), findsNothing);
    await shot('conductor-documentos');
    await tapOn(find.byType(BackButton));
    await signOut();

    debugPrint('>> admin sees them and approves the driver');
    await signIn('admin@example.invalid');
    await see(find.text('Luis Mora'));
    await shot('admin-por-aprobar');
    await tap('SOAT');
    await see(find.byType(RawImage));
    await shot('admin-documento');
    await tap('Pedir otra foto');
    await shot('admin-pedir-otra-foto');
    await tap('Está vencido');
    await see(find.text('Debe enviarlo otra vez: está vencido'));
    await shot('admin-documento-devuelto');
    await signOut();

    debugPrint('>> the driver sends another photo of the one sent back');
    await signIn('luis@example.invalid');
    await see(find.textContaining('Debes enviar otra vez'));
    await tap('Mis documentos');
    await see(find.text('Está vencido. Envía el vigente.'));
    await shot('conductor-documento-devuelto');
    await tap('Enviar otra foto');
    await tap('Tomar foto');
    await see(find.text('Ya los enviaste todos. Si alguno vence, cambia la foto aquí.'));
    await tapOn(find.byType(BackButton));
    await see(find.textContaining('Envía una foto de tu licencia'));
    await signOut();
    await signIn('admin@example.invalid');
    await tap('Aprobar');
    await tap('Sí, aprobar');
    await see(find.text('No hay conductores por aprobar. Desliza para actualizar.'));
    await tap('Aprobados');
    await see(find.text('Suspender'));
    await shot('admin-aprobados');
    await tap('Perfil');
    expect(find.text('Administrador'), findsOneWidget);
    expect(find.text('Eliminar cuenta'), findsNothing);
    await signOut();

    debugPrint('>> a new client asks for a move and follows it');
    await tap('¿No tienes cuenta? Regístrate');
    await write('Nombre completo', 'Ana Ruiz');
    await write('Correo electrónico', 'ana@example.invalid');
    await write('Teléfono (+573001234567)', '+573001112233');
    await write('Contraseña', _password);
    await write('Confirmar contraseña', _password);
    // The title says the same.
    await tapOn(find.widgetWithText(ElevatedButton, 'Crear cuenta'));
    await see(find.text('¿A dónde vamos?'));
    for (final (hint, address) in [
      ('Dirección de recogida', 'Calle 45 # 13-20, Chapinero, Bogotá'),
      ('Dirección de entrega', 'Carrera 7 # 60-10, Chapinero, Bogotá'),
    ]) {
      await write(hint, address);
      await tap('Sugerencia');
    }
    await shot('cliente-inicio');
    await tap('Solicitar trasteo');
    await tapOn(find.textContaining('Pequeño'));
    await tap('Continuar');
    await tap('Continuar');
    await tap('Continuar');
    await see(find.text('Revisa y confirma'));
    await shot('cliente-resumen');
    await tap('Solicitar');
    // Nobody is available yet.
    await see(find.text('Buscar de nuevo'));
    await shot('cliente-sin-conductores');
    await driver.goOnline();
    await tap('Buscar de nuevo');
    await see(find.text('Buscando conductor…'));
    await shot('cliente-buscando');

    final trip = tester.widget<TrackingMapScreen>(find.byType(TrackingMapScreen)).serviceId;
    // Refused until the search reaches this driver.
    for (var accepted = false, i = 0; !accepted; i++) {
      if (i == 40) fail('The driver never got the offer');
      accepted = await driver
          .post('/services/$trip/driver-response', {'accept': true}).then((_) => true, onError: (Object _) => false);
      await tester.pump(const Duration(milliseconds: 250));
    }
    await see(find.text('Conductor en camino'));
    await see(find.text('Luis Mora'));
    await driver.post('/services/driver/location', {'origin': _newHome});
    await see(find.textContaining(RegExp('Llega en|Está por llegar')));
    await shot('cliente-conductor-en-camino');
    await tap('Reportar');
    await tap('Mal trato o inseguridad');
    await shot('cliente-reporta');
    await tap('Enviar reporte');
    await tap('Entendido');
    await see(find.text('Reportado'));
    await shot('cliente-reportado');
    await driver.patch('/services/$trip/status', {'status': 'DRIVER_ARRIVED'});
    await see(find.text('Conductor llegó'));
    await tap('Fotos de la carga');
    await tap('Agregar foto');
    await tap('Tomar foto');
    await see(find.text('Cliente'));
    await see(find.byType(RawImage));
    await shot('cliente-fotos');
    await tapOn(find.byType(BackButton));
    await see(find.text('Fotos de la carga (1)'));
    await shot('cliente-conductor-llego');
    for (final (status, label) in [
      ('LOADING', 'Cargando'),
      ('IN_TRANSIT', 'En tránsito'),
      ('UNLOADING', 'Descargando'),
      ('COMPLETED', '¡Trasteo completado!'),
    ]) {
      await driver.patch('/services/$trip/status', {'status': status});
      await see(find.text(label));
    }
    await rate('cliente-califica');
    await signOut();
    await driver.post('/services/$trip/payment-received');

    debugPrint('>> the driver takes an immediate move');
    final client = await _Other.signUp('register', {'name': 'Marta Gil', 'email': 'marta@example.invalid'});
    await driver.patch('/drivers/me/availability', {'available': false});
    await signIn('luis@example.invalid');
    await tapOn(find.byType(Switch));
    await see(find.text('Estás recibiendo solicitudes'));
    await tester.pump(const Duration(seconds: 1));
    await shot('conductor-inicio');
    final immediate = await client.request();
    await see(find.text('Nueva solicitud'));
    await shot('conductor-solicitud');
    await tap('Aceptar');
    await see(find.text('Marta Gil'));
    await shot('conductor-viaje');
    await driveToTheEnd();
    await rate('conductor-califica');
    final done = await client.get('/services/$immediate');
    expect(done['status'], 'COMPLETED');
    expect(done['paidAt'], isNotNull);

    debugPrint('>> the driver books a scheduled move and does it');
    final scheduled = await client.request(at: DateTime.now().add(const Duration(hours: 2, minutes: 30)));
    await tap('Inicio');
    await tap('Trasteos programados');
    await see(find.text('Reservar'));
    await shot('conductor-programados');
    await tap('Reservar');
    await tap('Reservar');
    await tap('Salir a la recogida');
    await driveToTheEnd();
    await rate('conductor-califica-programado');
    expect((await client.get('/services/$scheduled'))['status'], 'COMPLETED');

    debugPrint('>> the driver changes phone and vehicle');
    await tap('Perfil');
    await tap('Teléfono');
    await write('Teléfono (+573001234567)', '+573009998877');
    await tap('Guardar');
    await see(find.text('+573009998877'));
    await tap('Chevrolet NHR');
    await write('Placa (ABC123)', 'XYZ987');
    await shot('conductor-cambia-vehiculo');
    await tap('Cambiar y pasar a revisión');
    await see(find.text('Tu cuenta está en revisión'));
    await see(find.textContaining('XYZ987'));
    await shot('conductor-perfil-en-revision');

    debugPrint('>> the driver deletes the account');
    await tap('Eliminar cuenta');
    await write('Tu contraseña', _password);
    await tap('Eliminar mi cuenta');
    await see(find.text('Ingresar'));
    expect((await client.get('/services/$scheduled'))['driver']['name'], 'Usuario eliminado');

    debugPrint('>> the admin cancels a stuck move');
    final stuck = await client.request(at: DateTime.now().add(const Duration(hours: 5)));
    await tester.pump(const Duration(seconds: 4));
    await signIn('admin@example.invalid');
    await tap('Viajes');
    await tapOn(find.textContaining('Sin conductor aún'));
    await tap('Cancelar trasteo');
    await tap('Sí, cancelar');
    await see(find.text('Cancelado'));
    expect((await client.get('/services/$stuck'))['status'], 'CANCELLED');

    debugPrint('>> the admin resolves what the client reported');
    await tap('Volver al inicio');
    await tap('Inicio');
    await see(find.text('1 por resolver'));
    await shot('admin-inicio-con-reporte');
    await tap('Problemas reportados');
    await see(find.text('Mal trato o inseguridad'));
    await shot('admin-reportes');
    await tap('Marcar como resuelto');
    await tap('Sí, se resolvió');
    await see(find.text('No hay problemas por resolver.'));

    endLiveSession();
    await tester.pumpWidget(const SizedBox());
  }, timeout: const Timeout(Duration(minutes: 7)));
}
