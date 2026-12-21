import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trasteos_express_frontend/core/config/app_constants.dart';
import 'package:trasteos_express_frontend/core/network/api_client.dart';

class UnauthorizedAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? body, Future<void>? cancel) async =>
      ResponseBody.fromString('{}', 401);

  @override
  void close({bool force = false}) {}
}

void main() {
  const storage = FlutterSecureStorage();
  late ApiClient client;
  late int expired;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({AppConstants.jwtStorageKey: 'token'});
    expired = 0;
    client = ApiClient(storage: storage)..onSessionExpired = () => expired++;
    client.dio.httpClientAdapter = UnauthorizedAdapter();
  });

  test('wrong credentials do not end the session', () async {
    await expectLater(client.dio.post('/auth/login'), throwsA(isA<DioException>()));
    expect(expired, 0);
    expect(await storage.read(key: AppConstants.jwtStorageKey), 'token');
  });

  for (final path in ['/auth/me', '/services']) {
    test('an expired token on $path ends the session', () async {
      await expectLater(client.dio.get(path), throwsA(isA<DioException>()));
      expect(expired, 1);
      expect(await storage.read(key: AppConstants.jwtStorageKey), isNull);
    });
  }
}
