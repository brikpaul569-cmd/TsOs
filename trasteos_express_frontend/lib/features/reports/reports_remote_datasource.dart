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

  Future<void> resolve(String id) => apiClient.dio.patch('/reports/$id', data: {'resolved': true});
}
