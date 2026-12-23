/// Why a driver leaves a trip before loading, as accepted by the backend.
enum DriverCancelReason {
  vehicleProblem('VEHICLE_PROBLEM', 'Problema con el vehículo'),
  personalProblem('PERSONAL_PROBLEM', 'Emergencia personal'),
  tooFar('TOO_FAR', 'La recogida queda muy lejos'),
  notAsDescribed('NOT_AS_DESCRIBED', 'El trasteo no es como lo describieron', endsTrip: true),
  clientNoShow('CLIENT_NO_SHOW', 'El cliente no apareció', endsTrip: true),
  other('OTHER', 'Otro motivo');

  final String value;
  final String label;

  /// No other driver is looked for.
  final bool endsTrip;

  const DriverCancelReason(this.value, this.label, {this.endsTrip = false});

  static DriverCancelReason? fromString(Object? value) =>
      values.where((reason) => reason.value == value).firstOrNull;

  /// Told to the client when it ended their trip.
  String get clientExplanation => switch (this) {
        clientNoShow => 'El conductor no te encontró en la recogida',
        notAsDescribed => 'El trasteo no era como se describió. Solicítalo de nuevo con los datos reales.',
        _ => 'El conductor canceló el servicio',
      };
}
