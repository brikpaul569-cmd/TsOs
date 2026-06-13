/// Tipos de vehículo del conductor — espejo de `DriverVehicleType`.
enum DriverVehicleType {
  moto('MOTO'),
  camioneta('CAMIONETA'),
  furgon('FURGON'),
  camion('CAMION');

  final String value;
  const DriverVehicleType(this.value);

  static DriverVehicleType fromString(String raw) {
    return DriverVehicleType.values.firstWhere(
      (e) => e.value == raw.toUpperCase(),
      orElse: () => DriverVehicleType.camioneta,
    );
  }

  String get displayLabel => switch (this) {
        DriverVehicleType.moto => 'Moto',
        DriverVehicleType.camioneta => 'Camioneta',
        DriverVehicleType.furgon => 'Furgón',
        DriverVehicleType.camion => 'Camión',
      };
}
