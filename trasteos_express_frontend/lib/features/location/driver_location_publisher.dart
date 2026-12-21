import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import '../services/data/services_remote_datasource.dart';

/// Keeps the backend informed of where an available driver is.
///
/// The backend forgets a position after 5 minutes, so it is re-sent on a timer
/// even when the driver is parked. Works while the app is in the foreground.
class DriverLocationPublisher {
  static const interval = Duration(seconds: 15);

  /// Failures in a row before warning the driver: about one minute without a position.
  static const _failuresToWarn = 4;

  final ServicesRemoteDatasource datasource;
  final GeolocatorPlatform _geolocator;
  Timer? _timer;
  bool _sending = false;
  int _failures = 0;

  /// True while the backend is not getting positions, so no nearby offers will arrive.
  final isFailing = ValueNotifier<bool>(false);

  DriverLocationPublisher({required this.datasource, GeolocatorPlatform? geolocator})
      : _geolocator = geolocator ?? GeolocatorPlatform.instance;

  bool get isRunning => _timer != null;

  /// Asks for location access. Returns what the driver must fix, or null if ready.
  Future<String?> ensurePermission() async {
    if (!await _geolocator.isLocationServiceEnabled()) {
      return 'Activa la ubicación del teléfono para recibir solicitudes.';
    }
    var permission = await _geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await _geolocator.requestPermission();
    }
    return switch (permission) {
      LocationPermission.always || LocationPermission.whileInUse => null,
      LocationPermission.deniedForever =>
        'Permite el acceso a la ubicación desde los ajustes del teléfono.',
      _ => 'Necesitamos tu ubicación para enviarte solicitudes cercanas.',
    };
  }

  void start() {
    if (isRunning) return;
    _timer = Timer.periodic(interval, (_) => _publish());
    unawaited(_publish());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _setFailures(0);
  }

  void _setFailures(int count) {
    _failures = count;
    isFailing.value = count >= _failuresToWarn;
  }

  Future<void> _publish() async {
    if (_sending) return;
    _sending = true;
    try {
      final position = await _geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      if (!isRunning) return;
      await datasource.sendDriverLocation(
        latitude: position.latitude,
        longitude: position.longitude,
        heading: position.heading,
        speed: position.speed,
      );
      if (isRunning) _setFailures(0);
    } catch (e) {
      // A missed beat is harmless: the next tick retries.
      if (isRunning) _setFailures(_failures + 1);
      if (kDebugMode) debugPrint('[Location] publish failed: ${e.runtimeType}');
    } finally {
      _sending = false;
    }
  }
}
