import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mocktail/mocktail.dart';
import 'package:trasteos_express_frontend/features/location/driver_location_publisher.dart';
import 'package:trasteos_express_frontend/features/services/data/services_remote_datasource.dart';

class MockDatasource extends Mock implements ServicesRemoteDatasource {}

class FakeGeolocator extends Fake implements GeolocatorPlatform {
  LocationPermission permission = LocationPermission.whileInUse;
  final background = StreamController<Position>.broadcast(sync: true);
  LocationSettings? settings;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    settings = locationSettings;
    return background.stream;
  }

  Position at(double latitude) => Position(
        latitude: latitude,
        longitude: -74.08,
        timestamp: DateTime(2026),
        accuracy: 1,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      );

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async => permission;

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) async => at(4.6);
}

void main() {
  late MockDatasource datasource;
  late FakeGeolocator geolocator;
  late DriverLocationPublisher publisher;

  Future<void> send() => datasource.sendDriverLocation(
        latitude: any(named: 'latitude'),
        longitude: any(named: 'longitude'),
        heading: any(named: 'heading'),
        speed: any(named: 'speed'),
      );

  setUp(() {
    datasource = MockDatasource();
    geolocator = FakeGeolocator();
    when(send).thenAnswer((_) async {});
    publisher = DriverLocationPublisher(datasource: datasource, geolocator: geolocator);
  });

  testWidgets('keeps sending while parked and stops on demand', (tester) async {
    publisher.start();
    await tester.pump();
    await tester.pump(DriverLocationPublisher.interval);
    await tester.pump(DriverLocationPublisher.interval);
    verify(send).called(3);

    publisher.stop();
    await tester.pump(DriverLocationPublisher.interval * 2);
    verifyNever(send);
  });

  testWidgets('goes on behind other apps with a visible notice, until stopped', (tester) async {
    publisher.start();
    await tester.pump();
    final settings = geolocator.settings! as AndroidSettings;
    expect(settings.foregroundNotificationConfig!.enableWakeLock, isTrue);
    expect(geolocator.background.hasListener, isTrue);

    geolocator.background.add(geolocator.at(4.7));
    await tester.pump(DriverLocationPublisher.interval);
    verify(() => datasource.sendDriverLocation(
          latitude: 4.7,
          longitude: any(named: 'longitude'),
          heading: any(named: 'heading'),
          speed: any(named: 'speed'),
        )).called(1);

    // Losing the signal must not end the updates.
    geolocator.background.addError(Exception('no signal'));
    expect(geolocator.background.hasListener, isTrue);

    publisher.stop();
    expect(geolocator.background.hasListener, isFalse);
  });

  testWidgets('a failed request does not stop the next ones', (tester) async {
    when(send).thenThrow(Exception('offline'));
    publisher.start();
    await tester.pump();
    await tester.pump(DriverLocationPublisher.interval);
    verify(send).called(2);
    publisher.stop();
  });

  testWidgets('warns after a minute without a position and clears on success', (tester) async {
    when(send).thenThrow(Exception('offline'));
    publisher.start();
    await tester.pump();
    expect(publisher.isFailing.value, isFalse);
    for (var i = 0; i < 3; i++) {
      await tester.pump(DriverLocationPublisher.interval);
    }
    expect(publisher.isFailing.value, isTrue);

    when(send).thenAnswer((_) async {});
    await tester.pump(DriverLocationPublisher.interval);
    expect(publisher.isFailing.value, isFalse);
    publisher.stop();
  });

  test('explains a missing permission', () async {
    expect(await publisher.ensurePermission(), isNull);
    geolocator.permission = LocationPermission.denied;
    expect(await publisher.ensurePermission(), isNotNull);
  });
}
