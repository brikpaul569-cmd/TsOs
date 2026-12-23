import '../../../../core/enums/user_role.dart';
import '../../../documents/driver_document.dart';
import '../../domain/entities/user_entity.dart';

class UserModel extends UserEntity {
  const UserModel({
    required super.id,
    required super.name,
    required super.email,
    required super.phone,
    required super.role,
    required super.isApproved,
    required super.isActiveDriver,
    super.vehicle,
    super.vehicleType,
    super.vehiclePlate,
    super.vehicleBrand,
    super.vehicleColor,
    super.cargoCapacity,
    super.available,
    super.rating,
    super.documentsToResend,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    VehicleInfo? vehicleInfo;
    if (json['vehicle'] != null && json['vehicle'] is Map) {
      final v = json['vehicle'] as Map<String, dynamic>;
      vehicleInfo = VehicleInfo(
        plate: v['plate']?.toString(),
        brand: v['brand']?.toString(),
        model: v['model']?.toString(),
      );
    }

    return UserModel(
      id: json['id']?.toString() ?? json['_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      role: UserRole.fromString(json['role']?.toString() ?? 'USER'),
      isApproved: json['isApproved'] == true,
      isActiveDriver: json['isActiveDriver'] == true,
      vehicle: vehicleInfo,
      vehicleType: json['vehicleType']?.toString(),
      vehiclePlate: json['vehiclePlate']?.toString(),
      vehicleBrand: json['vehicleBrand']?.toString(),
      vehicleColor: json['vehicleColor']?.toString(),
      cargoCapacity: json['cargoCapacity'] != null 
          ? double.tryParse(json['cargoCapacity'].toString()) 
          : null,
      available: json['available'] == true,
      rating: json['rating'] != null 
          ? double.tryParse(json['rating'].toString()) 
          : null,
      // Some replies count them and others bring the documents.
      documentsToResend: (json['documentsToResend'] as num?)?.toInt() ??
          sentDocuments(json['documents']).values.where((sent) => sent.problem != null).length,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'phone': phone,
      'role': role.value,
      'isApproved': isApproved,
      'isActiveDriver': isActiveDriver,
      if (vehicle != null) 'vehicle': {
        'plate': vehicle!.plate,
        'brand': vehicle!.brand,
        'model': vehicle!.model,
      },
      'vehicleType': vehicleType,
      'vehiclePlate': vehiclePlate,
      'vehicleBrand': vehicleBrand,
      'vehicleColor': vehicleColor,
      'cargoCapacity': cargoCapacity,
      'available': available,
      'rating': rating,
      'documentsToResend': documentsToResend,
    };
  }
}
