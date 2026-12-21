import 'package:flutter/material.dart';
import '../config/app_theme.dart';

/// Standard surface: white, thin border, no shadow. Raised only when it floats over a map.
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final bool floating;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.md),
    this.color = AppColors.surface,
    this.floating = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      elevation: floating ? 6 : 0,
      shadowColor: Colors.black38,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        side: floating ? BorderSide.none : const BorderSide(color: AppColors.border),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}
