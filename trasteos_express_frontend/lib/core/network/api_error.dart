import 'package:dio/dio.dart';

/// Readable message for any request failure, whatever the body looks like
/// (NestJS JSON, a proxy's HTML page, or no response at all).
String apiErrorMessage(Object error, {String fallback = 'Ocurrió un error. Intenta de nuevo.'}) {
  if (error is! DioException) return fallback;
  if (error.response == null) return 'Sin conexión con el servidor. Verifica tu red.';
  final data = error.response!.data;
  final message = data is Map ? data['message'] : null;
  if (message is List) return message.join(', ');
  return message?.toString() ?? fallback;
}
