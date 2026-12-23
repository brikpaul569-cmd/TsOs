import '../../../core/network/api_client.dart';
import '../../auth/data/models/user_model.dart';
import '../../auth/domain/entities/user_entity.dart';

/// A driver as the admin sees them.
class DriverRecord {
  final UserEntity user;

  /// File names of what they sent to be verified.
  final List<String> documents;

  const DriverRecord({required this.user, this.documents = const []});

  factory DriverRecord.fromJson(Map<String, dynamic> json) => DriverRecord(
        user: UserModel.fromJson(json),
        documents: [
          for (final document in json['documents'] as List? ?? const []) document['filename'].toString(),
        ],
      );
}

class AdminRemoteDatasource {
  final ApiClient apiClient;

  AdminRemoteDatasource({required this.apiClient});

  Future<List<DriverRecord>> listDrivers({required bool approved}) async {
    final response = await apiClient.dio.get(approved ? '/drivers/approved' : '/drivers/pending');
    return (response.data as List)
        .map((json) => DriverRecord.fromJson(Map<String, dynamic>.from(json as Map)))
        .toList();
  }

  Future<void> setApproval(String driverId, bool approved) =>
      apiClient.dio.patch('/drivers/$driverId/approval', data: {'approved': approved});
}
