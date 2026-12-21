import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trasteos_express_frontend/core/config/app_theme.dart';

double contrast(Color a, Color b) {
  final (la, lb) = (a.computeLuminance(), b.computeLuminance());
  return (max(la, lb) + 0.05) / (min(la, lb) + 0.05);
}

void main() {
  test('text colours are readable on every light surface (WCAG AA)', () {
    const text = {
      'primary text': AppColors.textPrimary,
      'secondary text': AppColors.textSecondary,
      'tertiary text': AppColors.textTertiary,
      'brand': AppColors.primary,
      'success': AppColors.success,
      'warning': AppColors.warning,
      'error': AppColors.error,
      'info': AppColors.info,
    };
    const surfaces = [AppColors.surface, AppColors.background, AppColors.surfaceVariant, AppColors.primarySoft, AppColors.accent];
    for (final MapEntry(:key, :value) in text.entries) {
      for (final surface in surfaces) {
        expect(contrast(value, surface), greaterThanOrEqualTo(4.5), reason: '$key on $surface');
      }
    }
    expect(contrast(AppColors.accent, AppColors.primary), greaterThanOrEqualTo(4.5));
    expect(contrast(Colors.white, AppColors.primary), greaterThanOrEqualTo(4.5));
  });
}
