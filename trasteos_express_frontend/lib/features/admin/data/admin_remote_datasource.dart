import '../../../core/network/api_client.dart';
import '../../auth/data/models/user_model.dart';
import '../../auth/domain/entities/user_entity.dart';
import '../../documents/driver_document.dart';

/// A driver as the admin sees them.
class DriverRecord {
  final UserEntity user;

  /// When they sent each document.
  final Map<DocumentKind, DateTime> documents;

  final DateTime? approvedAt;

  const DriverRecord({required this.user, this.documents = const {}, this.approvedAt});

  /// Whoever approved them has not seen this photo.
  bool changedSinceApproval(DocumentKind kind) =>
      approvedAt != null && (documents[kind]?.isAfter(approvedAt!) ?? false);

  List<DocumentKind> get missing => [
        for (final kind in DocumentKind.values)
          if (!documents.containsKey(kind)) kind,
      ];

  factory DriverRecord.fromJson(Map<String, dynamic> json) => DriverRecord(
        user: UserModel.fromJson(json),
        documents: sentDocuments(json['documents']),
        approvedAt: DateTime.tryParse('${json['approvedAt']}'),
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
