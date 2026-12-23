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
  canceledByTimeout('CANCELED_BY_TIMEOUT'),
  /// For a later date, waiting for a driver to book it.
  scheduled('SCHEDULED'),
  /// For a later date and with a driver, who has not set off yet.
  booked('BOOKED');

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

  /// Being searched, assigned or executed right now.
  bool get isActive => !isTerminal && !isUpcoming && this != ServiceStatus.created;

  /// Agreed for a later date and not started.
  bool get isUpcoming => this == ServiceStatus.scheduled || this == ServiceStatus.booked;

  /// The client may still cancel: nothing has been loaded yet. Mirrors the backend.
  bool get clientCanCancel => switch (this) {
        ServiceStatus.created ||
        ServiceStatus.scheduled ||
        ServiceStatus.booked ||
        ServiceStatus.searchingDriver ||
        ServiceStatus.driverAssigned ||
        ServiceStatus.driverAccepted ||
        ServiceStatus.driverArrived =>
          true,
        _ => false,
      };

  /// Before loading, another driver can still take over.
  bool get driverCanCancel =>
      this == ServiceStatus.driverAssigned ||
      this == ServiceStatus.driverAccepted ||
      this == ServiceStatus.driverArrived;

  /// Loaded and heading to, or at, the destination.
  bool get isDelivering => this == ServiceStatus.inTransit || this == ServiceStatus.unloading;

  /// Next step the assigned driver may take, or null if there is none.
  /// Mirrors the transitions enforced by the backend.
  ServiceStatus? get nextForDriver => switch (this) {
        ServiceStatus.booked => ServiceStatus.driverAccepted,
        ServiceStatus.driverAssigned => ServiceStatus.driverAccepted,
        ServiceStatus.driverAccepted => ServiceStatus.driverArrived,
        ServiceStatus.driverArrived => ServiceStatus.loading,
        ServiceStatus.loading => ServiceStatus.inTransit,
        ServiceStatus.inTransit => ServiceStatus.unloading,
        ServiceStatus.unloading => ServiceStatus.completed,
        _ => null,
      };

  /// Button text for [nextForDriver].
  String? get driverActionLabel => switch (this) {
        ServiceStatus.booked => 'Salir a la recogida',
        ServiceStatus.driverAssigned => 'Aceptar viaje',
        ServiceStatus.driverAccepted => 'Llegué al punto de recogida',
        ServiceStatus.driverArrived => 'Empezar a cargar',
        ServiceStatus.loading => 'Iniciar viaje',
        ServiceStatus.inTransit => 'Llegué al destino, descargar',
        ServiceStatus.unloading => 'Finalizar servicio',
        _ => null,
      };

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
        ServiceStatus.scheduled => 'Trasteo programado',
        ServiceStatus.booked => 'Conductor reservado',
      };

  /// Explains the status to the client.
  String get description => switch (this) {
        ServiceStatus.created => 'Tu servicio ha sido registrado',
        ServiceStatus.searchingDriver => 'Buscando el conductor más cercano…',
        ServiceStatus.driverAssigned => 'Un conductor ha sido asignado',
        ServiceStatus.driverAccepted => 'El conductor va hacia tu ubicación',
        ServiceStatus.driverArrived => 'El conductor está en tu puerta',
        ServiceStatus.loading => 'Cargando tus pertenencias',
        ServiceStatus.inTransit => 'Tus cosas están en camino',
        ServiceStatus.unloading => 'Descargando en el destino',
        ServiceStatus.completed => '¡Trasteo completado!',
        ServiceStatus.cancelled => 'El servicio fue cancelado',
        ServiceStatus.noDriversAvailable => 'No hay conductores disponibles',
        ServiceStatus.canceledByTimeout => 'Cancelado por tiempo de espera',
        ServiceStatus.scheduled => 'Esperando que un conductor lo reserve',
        ServiceStatus.booked => 'Tu conductor irá en la fecha acordada',
      };

  /// [displayLabel] as told to the driver of the trip.
  String get driverLabel => switch (this) {
        ServiceStatus.booked => 'Trasteo reservado',
        ServiceStatus.driverAssigned => 'Viaje asignado',
        ServiceStatus.driverAccepted => 'Ve a la recogida',
        ServiceStatus.driverArrived => 'Estás en la recogida',
        ServiceStatus.inTransit => 'Ve a la entrega',
        _ => displayLabel,
      };

  /// [description] as told to the driver of the trip.
  String get driverDescription => switch (this) {
        ServiceStatus.booked => 'Puedes salir desde 3 horas antes',
        ServiceStatus.driverAssigned => 'Acéptalo para empezar',
        ServiceStatus.driverAccepted => 'El cliente te está esperando',
        ServiceStatus.driverArrived => 'Avisa cuando empieces a cargar',
        ServiceStatus.loading => 'Inicia el viaje cuando todo esté cargado',
        ServiceStatus.inTransit => 'Lleva la carga al destino',
        ServiceStatus.unloading => 'Finaliza cuando hayas entregado todo',
        ServiceStatus.cancelled => 'Ya no tienes que hacer este viaje',
        _ => description,
      };
}
