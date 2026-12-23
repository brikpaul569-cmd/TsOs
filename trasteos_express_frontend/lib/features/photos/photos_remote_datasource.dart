import 'dart:typed_data';
import 'package:dio/dio.dart';
import '../../core/network/api_client.dart';

/// Photos of a trip. They are private, so they need the session and are never saved on the phone.
class PhotosRemoteDatasource {
  final ApiClient apiClient;

  PhotosRemoteDatasource({required this.apiClient});

  Future<void> add(String serviceId, Uint8List photo) => apiClient.dio.post(
        '/services/$serviceId/photos',
        data: FormData.fromMap({'file': MultipartFile.fromBytes(photo, filename: 'photo')}),
      );

  Future<Uint8List> cargo(String serviceId, String photoId) => _read('/services/$serviceId/photos/$photoId');

  Future<Uint8List> driver(String serviceId) => _read('/services/$serviceId/driver-photo');

  Future<Uint8List> _read(String path) async {
    final response = await apiClient.dio.get<List<int>>(path, options: Options(responseType: ResponseType.bytes));
    return Uint8List.fromList(response.data!);
  }
}
