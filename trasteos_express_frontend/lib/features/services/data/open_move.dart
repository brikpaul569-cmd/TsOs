/// A scheduled move a driver may book. It carries nothing that identifies the client.
class OpenMove {
  final String serviceId;
  final DateTime scheduledAt;
  final String originArea;
  final String destinationArea;
  final num totalPrice;
  final num? distanceInKm;
  final num? estimatedMinutes;
  final Object? vehicleType;
  final Object? helpersCount;
  final Object? paymentMethod;
  final Map<String, dynamic> inventory;

  OpenMove.fromJson(Map<String, dynamic> json)
      : serviceId = json['serviceId'].toString(),
        scheduledAt = DateTime.parse(json['scheduledAt'].toString()).toLocal(),
        originArea = json['originArea']?.toString() ?? '',
        destinationArea = json['destinationArea']?.toString() ?? '',
        totalPrice = json['totalPrice'] as num? ?? 0,
        distanceInKm = json['distanceInKm'] as num?,
        estimatedMinutes = json['estimatedMinutes'] as num?,
        vehicleType = json['vehicleType'],
        helpersCount = json['helpersCount'],
        paymentMethod = json['paymentMethod'],
        inventory = Map<String, dynamic>.from(json['inventorySummary'] as Map? ?? const {});
}
