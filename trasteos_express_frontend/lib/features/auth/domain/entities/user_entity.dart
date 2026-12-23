import 'package:equatable/equatable.dart';
import '../../../../core/enums/user_role.dart';

/// Entidad de dominio pura del usuario autenticado.
///
/// Mapea 1:1 con [AuthUserResponse] del backend NestJS.
/// No depende de ningún framework ni paquete externo.
class UserEntity extends Equatable {
  final String id;
  final String name;
  final String email;
  final String phone;
  final UserRole role;
  final bool isApproved;
  final bool isActiveDriver;
  final VehicleInfo? vehicle;
  final String? vehicleType;
  final String? vehiclePlate;
  final String? vehicleBrand;
  final String? vehicleColor;
  final double? cargoCapacity;
  final bool? available;
  final double? rating;

  /// Photos an admin sent back and the driver has not replaced.
  final int documentsToResend;

  const UserEntity({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.role,
    required this.isApproved,
    required this.isActiveDriver,
    this.vehicle,
    this.vehicleType,
    this.vehiclePlate,
    this.vehicleBrand,
    this.vehicleColor,
    this.cargoCapacity,
    this.available,
    this.rating,
    this.documentsToResend = 0,
  });

  /// Si el usuario es conductor.
  bool get isDriver => role == UserRole.driver;

  bool get isAdmin => role == UserRole.admin;

  @override
  List<Object?> get props => [
        id,
        name,
        email,
        phone,
        role,
        isApproved,
        isActiveDriver,
        vehicle,
        vehicleType,
        vehiclePlate,
        vehicleBrand,
        vehicleColor,
        cargoCapacity,
        available,
        rating,
        documentsToResend,
      ];
}

/// Info embebida del vehículo.
class VehicleInfo extends Equatable {
  final String? plate;
  final String? brand;
  final String? model;

  const VehicleInfo({this.plate, this.brand, this.model});

  @override
  List<Object?> get props => [plate, brand, model];
}

/// The vehicle a driver changes to. The capacity is in kilos.
typedef VehicleChange = ({String plate, String brand, String model, String type, double capacity});
