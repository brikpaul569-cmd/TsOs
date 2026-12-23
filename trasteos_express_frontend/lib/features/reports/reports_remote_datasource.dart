import '../../core/network/api_client.dart';
import 'report.dart';

class ReportsRemoteDatasource {
  final ApiClient apiClient;

  ReportsRemoteDatasource({required this.apiClient});

  /// Only for admins: the ones nobody has resolved, oldest first.
  Future<List<Report>> listOpen() async {
    final response = await apiClient.dio.get('/reports');
    return (response.data as List)
        .map((json) => Report.fromJson(Map<String, dynamic>.from(json as Map)))
        .toList();
  }

  /// The server refuses if they wrote something new after the list was loaded.
  Future<void> resolve(Report seen) => apiClient.dio.patch('/reports/${seen.id}', data: {
        'resolved': true,
        'reportedAt': seen.reportedAt.toUtc().toIso8601String(),
      });
}
