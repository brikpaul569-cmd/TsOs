import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../utils/vehicle_label.dart';
import 'sketches.dart';

/// Selectable card with the drawing of a vehicle.
class VehicleOption extends StatelessWidget {
  /// Any value [vehicleLabel] knows.
  final String type;
  final String? description;
  final bool selected;
  final VoidCallback onTap;

  const VehicleOption({
    super.key,
    required this.type,
    this.description,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.primarySoft : AppColors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          side: BorderSide(color: selected ? AppColors.primary : Colors.transparent, width: 2),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 12),
            child: Row(
              children: [
                VehicleSketch(size: type),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(vehicleLabel(type), style: text.titleMedium),
                      if (description != null) Text(description!, style: text.bodySmall),
                    ],
                  ),
                ),
                Icon(
                  selected ? Icons.check_circle : Icons.circle_outlined,
                  color: selected ? AppColors.primary : AppColors.textTertiary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
