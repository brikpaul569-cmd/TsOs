import 'package:dio/dio.dart';
import '../../../../core/network/api_client.dart';

/// Datasource para interactuar con las APIs de mapas vía backend NestJS.
class MapsRemoteDatasource {
  final ApiClient apiClient;

  MapsRemoteDatasource({required this.apiClient});

  Future<List<Map<String, dynamic>>> getAutocomplete(String input) async {
    if (input.isEmpty) return [];

    try {
      final response = await apiClient.dio.get(
        '/maps/autocomplete',
        queryParameters: {'input': input},
      );
      return List<Map<String, dynamic>>.from(response.data);
    } catch (_) {
      return [];
    }
  }

  Future<Map<String, dynamic>?> getPlaceDetails(String placeId) async {
    try {
      final response = await apiClient.dio.get('/maps/place-details/$placeId');
      return Map<String, dynamic>.from(response.data);
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> getDirections(
    double originLat,
    double originLng,
    double destLat,
    double destLng,
  ) async {
    try {
      final response = await apiClient.dio.post(
        '/maps/directions',
        data: {
          'originLat': originLat,
          'originLng': originLng,
          'destLat': destLat,
          'destLng': destLng,
        },
      );
      return Map<String, dynamic>.from(response.data);
    } on DioException {
      return null;
    }
  }
}
