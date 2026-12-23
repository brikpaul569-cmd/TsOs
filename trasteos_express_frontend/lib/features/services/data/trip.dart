import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../../core/enums/driver_cancel_reason.dart';
import '../../../core/enums/payment_method.dart';
import '../../../core/enums/service_status.dart';
import '../../photos/trip_photo.dart';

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
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? completedAt;
  final PaymentMethod paymentMethod;

  /// Whether the driver confirmed having been paid.
  final bool isPaid;

  /// Stars the signed-in user gave to the other side, or null.
  final int? myRating;

  /// Whether the signed-in user reported a problem nobody has resolved yet.
  final bool reported;

  /// Of the cargo. Only present in the detail response.
  final List<TripPhoto> photos;

  /// Only when the driver ended the trip.
  final DriverCancelReason? cancelReason;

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
    this.createdAt,
    this.updatedAt,
    this.completedAt,
    this.paymentMethod = PaymentMethod.cash,
    this.isPaid = false,
    this.myRating,
    this.reported = false,
    this.photos = const [],
    this.cancelReason,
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
        scheduledAt: _date(json['scheduledAt']),
        createdAt: _date(json['createdAt']),
        updatedAt: _date(json['updatedAt']),
        completedAt: _date(json['completedAt']),
        paymentMethod: PaymentMethod.fromString(json['paymentMethod']),
        isPaid: json['paidAt'] != null,
        myRating: (json['myRating'] as num?)?.toInt(),
        reported: json['reported'] == true,
        photos: TripPhoto.listFrom(json['photos']),
        cancelReason: DriverCancelReason.fromString(json['cancelReason']),
      );

  static DateTime? _date(Object? value) => DateTime.tryParse(value?.toString() ?? '')?.toLocal();

  /// When it was done, or the closest known date for trips that did not finish or are older than that record.
  DateTime? get endedAt => completedAt ?? scheduledAt ?? createdAt;

  /// Nobody took it and the server still lets the client ask again at the same price.
  bool get canSearchAgain =>
      (status == ServiceStatus.noDriversAvailable || status == ServiceStatus.canceledByTimeout) &&
      updatedAt != null &&
      DateTime.now().difference(updatedAt!) < const Duration(hours: 24);

  /// What a photo taken now would show, or null when it is not the time for one. Mirrors the backend.
  PhotoStage? get photoStage => switch (status) {
        ServiceStatus.driverArrived || ServiceStatus.loading => PhotoStage.before,
        ServiceStatus.unloading => PhotoStage.after,
        // The event that tells it was completed does not say when.
        ServiceStatus.completed
            when DateTime.now().difference(completedAt ?? updatedAt ?? DateTime(0)) < const Duration(hours: 24) =>
          PhotoStage.after,
        _ => null,
      };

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
        createdAt: createdAt,
        updatedAt: updatedAt,
        completedAt: completedAt,
        paymentMethod: paymentMethod,
        isPaid: isPaid,
        myRating: myRating,
        reported: reported,
        photos: photos,
        cancelReason: cancelReason,
      );
}

/// Converts a GeoJSON `[longitude, latitude]` pair, or null if malformed.
LatLng? parsePoint(Object? coordinates) {
  if (coordinates is! List || coordinates.length < 2) return null;
  final [lng, lat, ...] = coordinates;
  if (lng is! num || lat is! num) return null;
  return LatLng(lat.toDouble(), lng.toDouble());
}
