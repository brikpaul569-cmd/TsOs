import 'package:flutter/material.dart';
import '../config/app_theme.dart';

/// Line drawing of the truck for a service size or a registered vehicle type.
class VehicleSketch extends StatelessWidget {
  final String size;
  final double width;

  const VehicleSketch({super.key, required this.size, this.width = 88});

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size(width, width * 0.6),
        painter: _TruckPainter(switch (size) { 'SMALL' || 'CAMIONETA' => 34, 'LARGE' || 'CAMION' => 66, _ => 50 }),
      );
}

/// Stacked moving boxes, for empty screens.
class BoxesSketch extends StatelessWidget {
  final double width;
  const BoxesSketch({super.key, this.width = 140});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(width, width * 0.75), painter: const _BoxesPainter());
}

Paint get _line => Paint()
  ..color = AppColors.primary
  ..style = PaintingStyle.stroke
  ..strokeWidth = 2
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

Paint _fill(Color color) => Paint()..color = color;

/// Drawn on a 100 x 60 grid; [cargo] is the length of the cargo box.
class _TruckPainter extends CustomPainter {
  final double cargo;
  const _TruckPainter(this.cargo);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100, size.height / 60);
    final left = (100 - cargo - 26) / 2;
    final right = left + cargo;
    final top = 48 - cargo * 0.3 - 20;

    final box = RRect.fromLTRBR(left, top, right, 48, const Radius.circular(3));
    canvas
      ..drawRRect(box, _fill(AppColors.accent))
      ..drawRRect(box, _line);

    final cab = Path()
      ..moveTo(right, 48)
      ..lineTo(right, 24)
      ..lineTo(right + 14, 24)
      ..lineTo(right + 24, 36)
      ..lineTo(right + 24, 48)
      ..close();
    canvas
      ..drawPath(cab, _fill(AppColors.surface))
      ..drawPath(cab, _line)
      ..drawPath(
        Path()
          ..moveTo(right + 6, 29)
          ..lineTo(right + 12, 29)
          ..lineTo(right + 18, 36)
          ..lineTo(right + 6, 36)
          ..close(),
        _line,
      );

    for (final x in [left + 10, if (cargo > 60) left + 23, right + 13]) {
      canvas
        ..drawCircle(Offset(x, 49), 6, _fill(AppColors.surface))
        ..drawCircle(Offset(x, 49), 6, _line)
        ..drawCircle(Offset(x, 49), 1.5, _fill(AppColors.primary));
    }
  }

  @override
  bool shouldRepaint(_TruckPainter old) => old.cargo != cargo;
}

class _BoxesPainter extends CustomPainter {
  const _BoxesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 120, size.height / 90);
    void box(Rect r, Color color) {
      final shape = RRect.fromRectAndRadius(r, const Radius.circular(3));
      canvas
        ..drawRRect(shape, _fill(color))
        ..drawRRect(shape, _line)
        // Tape
        ..drawLine(Offset(r.center.dx - 4, r.top), Offset(r.center.dx - 4, r.top + 9), _line)
        ..drawLine(Offset(r.center.dx + 4, r.top), Offset(r.center.dx + 4, r.top + 9), _line);
    }

    box(const Rect.fromLTWH(14, 44, 48, 40), AppColors.accent);
    box(const Rect.fromLTWH(66, 52, 38, 32), AppColors.surface);
    box(const Rect.fromLTWH(28, 12, 38, 32), AppColors.surface);
    canvas.drawLine(const Offset(4, 84), const Offset(116, 84), _line);
  }

  @override
  bool shouldRepaint(_BoxesPainter old) => false;
}
