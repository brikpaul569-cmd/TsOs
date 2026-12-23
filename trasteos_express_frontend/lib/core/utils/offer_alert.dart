import 'package:flutter/services.dart';

/// Rings and vibrates like a call while a trip offer waits for an answer. Android only.
abstract final class OfferAlert {
  static const _channel = MethodChannel('trasteos/offer_alert');

  static void start() => _send('start');
  static void stop() => _send('stop');

  /// The offer is on screen anyway, so a phone that cannot ring is not a problem to report.
  static void _send(String method) => _channel.invokeMethod<void>(method).catchError((Object _) {});
}
