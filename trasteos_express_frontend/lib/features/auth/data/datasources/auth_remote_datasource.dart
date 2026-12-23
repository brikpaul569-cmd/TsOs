import 'package:dio/dio.dart';
import '../../../../core/errors/exceptions.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_error.dart';
import '../../domain/entities/user_entity.dart';
import '../models/user_model.dart';

class AuthRemoteDatasource {
  final ApiClient apiClient;

  AuthRemoteDatasource({required this.apiClient});

  // ─── Login ──────────────────────────────────────────────────────────────────
  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await apiClient.dio.post(
        '/auth/login',
        data: {'email': email, 'password': password},
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return response.data as Map<String, dynamic>;
      }
      throw ServerException(
        message: response.data['message']?.toString() ?? 'Error al iniciar sesión',
        statusCode: response.statusCode,
      );
    } on DioException catch (e) {
      throw ServerException(
        message: _extractMessage(e) ?? 'Error de red en autenticación',
        statusCode: e.response?.statusCode,
      );
    }
  }

  // ─── Registro Cliente ────────────────────────────────────────────────────────
  Future<Map<String, dynamic>> registerUser({
    required String name,
    required String email,
    required String password,
    required String phone,
  }) async {
    try {
      final response = await apiClient.dio.post(
        '/auth/register',
        data: {
          'name': name,
          'email': email,
          'password': password,
          'phone': phone,
        },
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return response.data as Map<String, dynamic>;
      }
      throw ServerException(
        message: response.data['message']?.toString() ?? 'Error en el registro',
        statusCode: response.statusCode,
      );
    } on DioException catch (e) {
      throw ServerException(
        message: _extractMessage(e) ?? 'Error de red en registro',
        statusCode: e.response?.statusCode,
      );
    }
  }

  // ─── Registro Conductor ──────────────────────────────────────────────────────
  Future<Map<String, dynamic>> registerDriver({
    required String name,
    required String email,
    required String password,
    required String phone,
    required String vehiclePlate,
    required String vehicleBrand,
    required String vehicleModel,
    String vehicleType = 'CAMIONETA',
    String vehicleColor = '#FFFFFF',
    double cargoCapacity = 1000,
  }) async {
    try {
      final response = await apiClient.dio.post(
        '/auth/register-driver',
        data: {
          'name': name,
          'email': email,
          'password': password,
          'phone': phone,
          'vehicle': {
            'plate': vehiclePlate.toUpperCase(),
            'brand': vehicleBrand,
            'model': vehicleModel,
          },
          'vehicleType': vehicleType,
          'vehicleColor': vehicleColor,
          'cargoCapacity': cargoCapacity,
        },
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return response.data as Map<String, dynamic>;
      }
      throw ServerException(
        message: response.data['message']?.toString() ?? 'Error en registro de conductor',
        statusCode: response.statusCode,
      );
    } on DioException catch (e) {
      throw ServerException(
        message: _extractMessage(e) ?? 'Error de red en registro de conductor',
        statusCode: e.response?.statusCode,
      );
    }
  }

  Future<UserModel> getMe() async {
    try {
      final response = await apiClient.dio.get('/auth/me');
      if (response.statusCode == 200) {
        return UserModel.fromJson(response.data as Map<String, dynamic>);
      }
      throw ServerException(
        message: 'Error al obtener perfil del servidor',
        statusCode: response.statusCode,
      );
    } on DioException catch (e) {
      throw ServerException(
        message: _extractMessage(e) ?? 'Error al obtener perfil',
        statusCode: e.response?.statusCode,
      );
    }
  }

  Future<UserModel> updateDriverAvailability(bool available) async {
    try {
      final response = await apiClient.dio.patch(
        '/drivers/me/availability',
        data: {'available': available},
      );
      if (response.statusCode == 200) {
        return UserModel.fromJson(response.data as Map<String, dynamic>);
      }
      throw ServerException(
        message: response.data['message']?.toString() ?? 'Error al actualizar disponibilidad',
        statusCode: response.statusCode,
      );
    } on DioException catch (e) {
      throw ServerException(
        message: _extractMessage(e) ?? 'Error al actualizar disponibilidad',
        statusCode: e.response?.statusCode,
      );
    }
  }

  Future<void> deleteAccount(String password) async {
    try {
      await apiClient.dio.post('/account/delete', data: {'password': password});
    } on DioException catch (e) {
      throw ServerException(
        message: apiErrorMessage(e, fallback: 'No pudimos eliminar tu cuenta. Intenta de nuevo.'),
        statusCode: e.response?.statusCode,
      );
    }
  }

  Future<void> changePhone(String phone) =>
      _change('PATCH', '/account', {'phone': phone}, 'No pudimos cambiar tu teléfono. Intenta de nuevo.');

  Future<void> changeVehicle(VehicleChange vehicle) => _change(
        'PUT',
        '/drivers/me/vehicle',
        {
          'plate': vehicle.plate,
          'brand': vehicle.brand,
          'model': vehicle.model,
          'vehicleType': vehicle.type,
          'cargoCapacity': vehicle.capacity,
        },
        'No pudimos cambiar tu vehículo. Intenta de nuevo.',
      );

  Future<void> _change(String method, String path, Object data, String fallback) async {
    try {
      await apiClient.dio.request<void>(path, data: data, options: Options(method: method));
    } on DioException catch (e) {
      throw ServerException(message: apiErrorMessage(e, fallback: fallback), statusCode: e.response?.statusCode);
    }
  }

  // ─── Helper ──────────────────────────────────────────────────────────────────
  String? _extractMessage(DioException e) {
    final data = e.response?.data;
    if (data is Map) {
      final msg = data['message'];
      if (msg is List) return msg.join(', ');
      return msg?.toString();
    }
    return null;
  }
}
