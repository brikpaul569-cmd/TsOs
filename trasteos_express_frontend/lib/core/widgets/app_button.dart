import 'package:flutter/material.dart';
import '../config/app_theme.dart';

/// Full-width action. While [isLoading] it cannot be pressed and shows progress.
class AppButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool isLoading;
  final bool _primary;
  final bool _accent;
  final bool _danger;

  const AppButton({super.key, required this.label, required this.onPressed, this.icon, this.isLoading = false})
      : _primary = true,
        _accent = false,
        _danger = false;

  /// For what cannot be undone.
  const AppButton.danger({super.key, required this.label, required this.onPressed, this.icon, this.isLoading = false})
      : _primary = true,
        _accent = false,
        _danger = true;

  /// For dark blocks, where the black button would disappear.
  const AppButton.accent({super.key, required this.label, required this.onPressed, this.icon, this.isLoading = false})
      : _primary = true,
        _accent = true,
        _danger = false;

  const AppButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
  })  : _primary = false,
        _accent = false,
        _danger = false;

  @override
  Widget build(BuildContext context) {
    final action = isLoading ? null : onPressed;
    final child = isLoading
        ? SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              semanticsLabel: label,
              color: _accent ? Colors.white : AppColors.primary,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
              Flexible(child: Text(label, textAlign: TextAlign.center)),
            ],
          );
    return SizedBox(
      width: double.infinity,
      child: _primary
          ? ElevatedButton(
              onPressed: action,
              style: _accent
                  ? ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: AppColors.primary,
                      disabledBackgroundColor: Colors.white24,
                      disabledForegroundColor: Colors.white70,
                    )
                  : _danger
                      ? ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white)
                      : null,
              child: child,
            )
          : OutlinedButton(onPressed: action, child: child),
    );
  }
}
