import 'package:flutter/material.dart';
import '../config/app_theme.dart';

/// Icon or initial on a mint circle, or on a soft tone of [color] when it carries a meaning.
class AppBadge extends StatelessWidget {
  final IconData? icon;
  final String? initial;
  final Color? color;
  final double size;

  /// White circle, for use over a mint block.
  final bool onAccent;

  const AppBadge.icon(IconData this.icon, {super.key, this.color, this.size = 44, this.onAccent = false})
      : initial = null;

  AppBadge.initial(String name, {super.key, this.color, this.size = 44, this.onAccent = false})
      : icon = null,
        initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();

  @override
  Widget build(BuildContext context) {
    final foreground = color ?? AppColors.primary;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: onAccent ? AppColors.surface : color?.withValues(alpha: 0.12) ?? AppColors.accent,
        shape: BoxShape.circle,
      ),
      child: icon != null
          ? Icon(icon, color: foreground, size: size / 2)
          : Text(initial!, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: foreground)),
    );
  }
}

/// Short fact with an icon, such as "2 ayudantes".
class AppPill extends StatelessWidget {
  final IconData icon;
  final String label;

  const AppPill({super.key, required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.accent,
        borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: AppColors.primary, size: 18),
          const SizedBox(width: 6),
          Flexible(
            child: Text(label, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: AppColors.primary)),
          ),
        ],
      ),
    );
  }
}
