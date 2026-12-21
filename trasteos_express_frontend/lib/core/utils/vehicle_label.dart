/// Reads both the sizes a client asks for and the vehicle types a driver registers.
String vehicleLabel(Object? type) => switch (type?.toString().toUpperCase()) {
      'SMALL' => 'Pequeño',
      'MEDIUM' => 'Mediano',
      'LARGE' => 'Grande',
      'CAMIONETA' => 'Camioneta',
      'FURGON' => 'Furgón',
      'CAMION' => 'Camión',
      _ => 'Vehículo',
    };
