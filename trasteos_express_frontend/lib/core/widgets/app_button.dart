import 'package:flutter/material.dart';

/// Full-width action. While [isLoading] it cannot be pressed and shows progress.
class AppButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool isLoading;
  final bool _primary;

  const AppButton({super.key, required this.label, required this.onPressed, this.icon, this.isLoading = false})
      : _primary = true;

  const AppButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
  }) : _primary = false;

  @override
  Widget build(BuildContext context) {
    final action = isLoading ? null : onPressed;
    final child = isLoading
        ? SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5, semanticsLabel: label),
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
          ? ElevatedButton(onPressed: action, child: child)
          : OutlinedButton(onPressed: action, child: child),
    );
  }
}
