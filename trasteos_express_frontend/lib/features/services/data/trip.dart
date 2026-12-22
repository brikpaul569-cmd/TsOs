import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../../core/enums/service_status.dart';

/// A moving service as returned by the backend.
class Trip {
  final String id;
  final ServiceStatus status;
  final LatLng origin;
  final LatLng destination;
  final String originAddress;
  final String destinationAddress;
  final num totalPrice;
  final String? driverId;

  /// Contact data (`name`, `phone`, `vehicle`); only present in the detail response.
  final Map<String, dynamic>? driver;

  /// Client's `name` and `phone`; only sent to the assigned driver while the trip is active.
  final Map<String, dynamic>? client;

  /// What is moved and how each place is reached, as sent by the backend.
  final Map<String, dynamic> inventory;
  final String? notes;

  /// Agreed time, or null when it was requested for right away.
  final DateTime? scheduledAt;

  const Trip({
    required this.id,
    required this.status,
    required this.origin,
    required this.destination,
    required this.originAddress,
    required this.destinationAddress,
    required this.totalPrice,
    this.driverId,
    this.driver,
    this.client,
    this.inventory = const {},
    this.notes,
    this.scheduledAt,
  });

  factory Trip.fromJson(Map<String, dynamic> json) => Trip(
        id: json['_id'].toString(),
        status: ServiceStatus.fromString(json['status'].toString()),
        origin: parsePoint((json['origin'] as Map)['coordinates'])!,
        destination: parsePoint((json['destination'] as Map)['coordinates'])!,
        originAddress: json['originAddress']?.toString() ?? '',
        destinationAddress: json['destinationAddress']?.toString() ?? '',
        totalPrice: json['totalPrice'] as num? ?? 0,
        driverId: json['driverId']?.toString(),
        driver: json['driver'] is Map ? Map<String, dynamic>.from(json['driver'] as Map) : null,
        client: json['client'] is Map ? Map<String, dynamic>.from(json['client'] as Map) : null,
        inventory: json['inventory'] is Map ? Map<String, dynamic>.from(json['inventory'] as Map) : const {},
        notes: json['notes']?.toString(),
        scheduledAt: DateTime.tryParse(json['scheduledAt']?.toString() ?? '')?.toLocal(),
      );

  Trip copyWith({ServiceStatus? status, String? driverId, Map<String, dynamic>? driver}) => Trip(
        id: id,
        status: status ?? this.status,
        origin: origin,
        destination: destination,
        originAddress: originAddress,
        destinationAddress: destinationAddress,
        totalPrice: totalPrice,
        driverId: driverId ?? this.driverId,
        driver: driver ?? this.driver,
        client: client,
        inventory: inventory,
        notes: notes,
        scheduledAt: scheduledAt,
      );
}

/// Converts a GeoJSON `[longitude, latitude]` pair, or null if malformed.
LatLng? parsePoint(Object? coordinates) {
  if (coordinates is! List || coordinates.length < 2) return null;
  final [lng, lat, ...] = coordinates;
  if (lng is! num || lat is! num) return null;
  return LatLng(lat.toDouble(), lng.toDouble());
}
