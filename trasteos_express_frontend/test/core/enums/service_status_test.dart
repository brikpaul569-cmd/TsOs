import 'package:flutter_test/flutter_test.dart';
import 'package:trasteos_express_frontend/core/enums/service_status.dart';

void main() {
  group('ServiceStatus parsing', () {
    test('parses exact enum strings correctly', () {
      expect(ServiceStatus.fromString('CREATED'), ServiceStatus.created);
      expect(ServiceStatus.fromString('SEARCHING_DRIVER'), ServiceStatus.searchingDriver);
      expect(ServiceStatus.fromString('NO_DRIVERS_AVAILABLE'), ServiceStatus.noDriversAvailable);
      expect(ServiceStatus.fromString('CANCELED_BY_TIMEOUT'), ServiceStatus.canceledByTimeout);
    });

    test('parses legacy backend strings using mapping', () {
      // "ASSIGNED" maps to "DRIVER_ASSIGNED"
      expect(ServiceStatus.fromString('ASSIGNED'), ServiceStatus.driverAssigned);
      
      // "ON_WAY" maps to "DRIVER_ACCEPTED"
      expect(ServiceStatus.fromString('ON_WAY'), ServiceStatus.driverAccepted);
      
      // "ARRIVED" maps to "DRIVER_ARRIVED"
      expect(ServiceStatus.fromString('ARRIVED'), ServiceStatus.driverArrived);
      
      // "DELIVERED" maps to "UNLOADING"
      expect(ServiceStatus.fromString('DELIVERED'), ServiceStatus.unloading);
    });

    test('defaults to created on unknown string', () {
      expect(ServiceStatus.fromString('SOME_UNKNOWN_STATUS'), ServiceStatus.created);
    });
  });

  group('ServiceStatus properties', () {
    test('isTerminal correctly identifies terminal states', () {
      expect(ServiceStatus.completed.isTerminal, isTrue);
      expect(ServiceStatus.cancelled.isTerminal, isTrue);
      expect(ServiceStatus.noDriversAvailable.isTerminal, isTrue);
      expect(ServiceStatus.canceledByTimeout.isTerminal, isTrue);
      
      expect(ServiceStatus.created.isTerminal, isFalse);
      expect(ServiceStatus.inTransit.isTerminal, isFalse);
    });

    test('displayLabel returns correct Spanish string', () {
      expect(ServiceStatus.created.displayLabel, 'Creado');
      expect(ServiceStatus.noDriversAvailable.displayLabel, 'Sin conductores disponibles');
      expect(ServiceStatus.canceledByTimeout.displayLabel, 'Búsqueda expirada');
    });
  });
}
