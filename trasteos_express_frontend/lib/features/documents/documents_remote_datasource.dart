import 'dart:typed_data';
import 'package:dio/dio.dart';
import '../../core/network/api_client.dart';
import 'driver_document.dart';

class DocumentsRemoteDatasource {
  final ApiClient apiClient;

  DocumentsRemoteDatasource({required this.apiClient});

  Future<Map<DocumentKind, DateTime>> mine() async {
    final response = await apiClient.dio.get('/drivers/me');
    return sentDocuments((response.data as Map)['documents']);
  }

  /// Replaces the one already sent. Returns all the ones sent so far.
  Future<Map<DocumentKind, DateTime>> send(DocumentKind kind, Uint8List photo) async {
    final response = await apiClient.dio.put(
      '/drivers/me/documents/${kind.value}',
      data: FormData.fromMap({'file': MultipartFile.fromBytes(photo, filename: 'photo')}),
    );
    return sentDocuments(response.data);
  }

  /// Only for admins.
  Future<Uint8List> photo(String driverId, DocumentKind kind) async {
    final response = await apiClient.dio.get<List<int>>(
      '/drivers/$driverId/documents/${kind.value}',
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(response.data!);
  }
}
