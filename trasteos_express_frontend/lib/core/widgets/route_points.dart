import 'package:flutter/material.dart';
import '../config/app_theme.dart';

/// Pickup and drop-off joined by a line. The same drawing everywhere a route is shown.
class RoutePoints extends StatelessWidget {
  final String origin;
  final String destination;

  const RoutePoints({super.key, required this.origin, required this.destination});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _Point(label: 'Recogida', address: origin, isOrigin: true),
        _Point(label: 'Entrega', address: destination, isOrigin: false),
      ],
    );
  }
}

class _Point extends StatelessWidget {
  final String label;
  final String address;
  final bool isOrigin;

  const _Point({required this.label, required this.address, required this.isOrigin});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 20,
            child: Column(
              children: [
                const SizedBox(height: 3),
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: isOrigin ? AppColors.surface : AppColors.primary,
                    shape: isOrigin ? BoxShape.circle : BoxShape.rectangle,
                    borderRadius: isOrigin ? null : BorderRadius.circular(3),
                    border: Border.all(color: AppColors.primary, width: 3),
                  ),
                ),
                if (isOrigin)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.only(top: 3),
                      color: AppColors.border,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isOrigin ? AppSpacing.md : 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: text.bodySmall),
                  const SizedBox(height: 2),
                  Text(address.isEmpty ? 'Sin elegir' : address, style: text.titleSmall),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
