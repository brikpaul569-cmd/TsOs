import 'package:flutter/material.dart';
import '../config/app_theme.dart';

/// Segmented progress: finished steps and the current one are filled.
class StepProgress extends StatelessWidget {
  /// Zero-based.
  final int current;
  final int total;

  const StepProgress({super.key, required this.current, required this.total});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Paso ${current + 1} de $total',
      child: Row(
        children: [
          for (var i = 0; i < total; i++)
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                height: 6,
                margin: EdgeInsets.only(right: i == total - 1 ? 0 : 4),
                decoration: BoxDecoration(
                  color: i < current
                      ? AppColors.primary
                      : i == current
                          ? AppColors.accent
                          : AppColors.border,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
