import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../../core/config/app_theme.dart';

/// Marker images, by marker id: origin, destination and driver.
Future<Map<String, BitmapDescriptor>> loadMapPins(double pixelRatio) async => {
      'origin': await _pin(Icons.inventory_2, AppColors.accent, AppColors.primary, pixelRatio),
      'destination': await _pin(Icons.flag, AppColors.primary, Colors.white, pixelRatio),
      'driver': await _pin(Icons.local_shipping, AppColors.primary, AppColors.accent, pixelRatio),
    };

/// Applies [pins], keeping the default icon of the markers they do not cover.
Set<Marker> withPins(Set<Marker> markers, Map<String, BitmapDescriptor> pins) => {
      for (final marker in markers)
        if (pins[marker.markerId.value] case final pin?)
          marker.copyWith(iconParam: pin, anchorParam: const Offset(0.5, 0.5))
        else
          marker,
    };

Future<BitmapDescriptor> _pin(IconData icon, Color background, Color foreground, double pixelRatio) async {
  const size = 40.0;
  const center = Offset(size / 2, size / 2);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(pixelRatio);
  canvas
    ..drawCircle(center, size / 2, Paint()..color = Colors.white)
    ..drawCircle(center, size / 2 - 3, Paint()..color = background);
  final glyph = TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(
      text: String.fromCharCode(icon.codePoint),
      style: TextStyle(fontFamily: icon.fontFamily, fontSize: 20, color: foreground),
    ),
  )..layout();
  glyph.paint(canvas, center - Offset(glyph.width / 2, glyph.height / 2));

  final pixels = (size * pixelRatio).round();
  final image = await recorder.endRecording().toImage(pixels, pixels);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return BitmapDescriptor.bytes(bytes!.buffer.asUint8List(), width: size, height: size);
}
