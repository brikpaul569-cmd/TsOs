import '../../../core/enums/driver_cancel_reason.dart';
import '../../../core/enums/service_status.dart';
import '../../../core/network/api_client.dart';
import '../../reports/report.dart';
import 'open_move.dart';
import 'trip.dart';

class ServicesRemoteDatasource {
  final ApiClient apiClient;

  ServicesRemoteDatasource({required this.apiClient});

  /// Own services for a client, assigned ones for a driver, newest first.
  Future<List<Trip>> list() async {
    final response = await apiClient.dio.get('/services');
    return (response.data as List)
        .map((json) => Trip.fromJson(Map<String, dynamic>.from(json as Map)))
        .toList();
  }

  Future<Trip> getById(String id) async {
    final response = await apiClient.dio.get('/services/$id');
    return Trip.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  Future<void> updateStatus(String id, ServiceStatus status) =>
      apiClient.dio.patch('/services/$id/status', data: {'status': status.value});

  /// Scheduled moves the signed-in driver could book, soonest first.
  Future<List<OpenMove>> listOpen() async {
    final response = await apiClient.dio.get('/services/open');
    return (response.data as List)
        .map((json) => OpenMove.fromJson(Map<String, dynamic>.from(json as Map)))
        .toList();
  }

  Future<void> book(String id) => apiClient.dio.post('/services/$id/book');

  /// Returns a booked move so that another driver can take it.
  Future<void> giveBack(String id) => apiClient.dio.delete('/services/$id/book');

  /// Cancels an own service. The server refuses once loading has started.
  Future<void> cancel(String id) => apiClient.dio.post('/services/$id/cancel');

  /// Looks for a driver again after finding none, or leaves the move open for [at].
  Future<void> retry(String id, {DateTime? at}) => apiClient.dio.post('/services/$id/retry', data: {
        if (at != null) 'scheduledAt': at.toUtc().toIso8601String(),
      });

  /// The assigned driver leaves a trip that has not been loaded.
  Future<void> cancelAsDriver(String id, DriverCancelReason reason) =>
      apiClient.dio.post('/services/$id/driver-cancel', data: {'reason': reason.value});

  /// Tells the admin about a problem. A second one replaces the first.
  Future<void> report(String id, ReportReason reason, String details) =>
      apiClient.dio.post('/services/$id/report', data: {
        'reason': reason.value,
        if (details.isNotEmpty) 'details': details,
      });

  Future<void> confirmPayment(String id) => apiClient.dio.post('/services/$id/payment-received');

  Future<void> rate(String id, {required int stars, required List<String> tags, required String comment}) =>
      apiClient.dio.post('/services/$id/rating', data: {
        'stars': stars,
        'tags': tags,
        if (comment.isNotEmpty) 'comment': comment,
      });

  Future<void> sendDriverLocation({
    required double latitude,
    required double longitude,
    required double heading,
    required double speed,
  }) =>
      apiClient.dio.post('/services/driver/location', data: {
        'origin': {
          'type': 'Point',
          'coordinates': [longitude, latitude],
        },
        // The device reports negative values when it cannot measure them.
        'heading': heading < 0 ? 0 : heading,
        'speed': speed < 0 ? 0 : speed,
      });
}
