/// Estados de un servicio — espejo exacto de `ServiceStatus` en NestJS.
///
/// Solo incluye los estados canónicos (sin legacy).
/// El backend normaliza antes de emitir, así que aquí solo
/// necesitamos los 10 estados oficiales.
enum ServiceStatus {
  created('CREATED'),
  searchingDriver('SEARCHING_DRIVER'),
  driverAssigned('DRIVER_ASSIGNED'),
  driverAccepted('DRIVER_ACCEPTED'),
  driverArrived('DRIVER_ARRIVED'),
  loading('LOADING'),
  inTransit('IN_TRANSIT'),
  unloading('UNLOADING'),
  completed('COMPLETED'),
  cancelled('CANCELLED'),
  noDriversAvailable('NO_DRIVERS_AVAILABLE'),
  canceledByTimeout('CANCELED_BY_TIMEOUT');

  final String value;
  const ServiceStatus(this.value);

  /// Parsea el string del backend al enum Dart, con normalización legacy.
  static ServiceStatus fromString(String raw) {
    final normalized = _legacyMap[raw.toUpperCase()] ?? raw.toUpperCase();
    return ServiceStatus.values.firstWhere(
      (e) => e.value == normalized,
      orElse: () => ServiceStatus.created,
    );
  }

  /// Mapa de estados legacy → canónicos (mismo mapeo que el backend).
  static const _legacyMap = <String, String>{
    'PENDING': 'CREATED',
    'SEARCHING': 'SEARCHING_DRIVER',
    'ASSIGNED': 'DRIVER_ASSIGNED',
    'ON_WAY': 'DRIVER_ACCEPTED',
    'ARRIVED': 'DRIVER_ARRIVED',
    'DELIVERED': 'UNLOADING',
  };

  bool get isTerminal =>
      this == ServiceStatus.completed || 
      this == ServiceStatus.cancelled ||
      this == ServiceStatus.noDriversAvailable ||
      this == ServiceStatus.canceledByTimeout;

  String get displayLabel => switch (this) {
        ServiceStatus.created => 'Creado',
        ServiceStatus.searchingDriver => 'Buscando conductor…',
        ServiceStatus.driverAssigned => 'Conductor asignado',
        ServiceStatus.driverAccepted => 'Conductor en camino',
        ServiceStatus.driverArrived => 'Conductor llegó',
        ServiceStatus.loading => 'Cargando',
        ServiceStatus.inTransit => 'En tránsito',
        ServiceStatus.unloading => 'Descargando',
        ServiceStatus.completed => 'Completado',
        ServiceStatus.cancelled => 'Cancelado',
        ServiceStatus.noDriversAvailable => 'Sin conductores disponibles',
        ServiceStatus.canceledByTimeout => 'Búsqueda expirada',
      };
}
