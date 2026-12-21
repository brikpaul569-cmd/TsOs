import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Brand palette: black for what matters, soft mint as the accent, light grey behind.
abstract final class AppColors {
  // ── Brand ──
  static const Color primary = Color(0xFF111413); // Actions and key blocks
  static const Color accent = Color(0xFFB9E0D9); // Soft mint. Dark text only: white is unreadable on it
  static const Color primarySoft = Color(0xFFE1F2EE); // Selected or informative background

  // ── Surfaces ──
  static const Color background = Color(0xFFEDEFF0);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFE3E7E7);

  // ── Text: readable on every light surface (4.5:1 or more) ──
  static const Color textPrimary = Color(0xFF111413);
  static const Color textSecondary = Color(0xFF434B49);
  static const Color textTertiary = Color(0xFF515A58);

  // ── Meaning, also used as text ──
  static const Color success = Color(0xFF18644A);
  static const Color warning = Color(0xFF874600);
  static const Color error = Color(0xFFA81F1F);
  static const Color info = Color(0xFF175A91);

  // ── Lines ──
  static const Color border = Color(0xFFD5DBDA);
  static const Color divider = Color(0xFFE3E7E7);
}

/// Espaciado y radios consistentes.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;

  static const double radiusSm = 12;
  static const double radiusMd = 16;
  static const double radiusLg = 24;
  static const double radiusXl = 32;
  static const double radiusFull = 999;
}

/// Single light theme. Screens take sizes from [TextTheme] instead of writing their own.
///
/// displaySmall: prices · headlineSmall: screen titles · titleLarge: sections ·
/// titleMedium/titleSmall: rows · bodyLarge/bodyMedium: text · bodySmall: captions.
abstract final class AppTheme {
  static TextTheme get _textTheme {
    TextStyle style(double size, FontWeight weight, Color color, {double height = 1.4, double spacing = 0}) =>
        GoogleFonts.inter(fontSize: size, fontWeight: weight, color: color, height: height, letterSpacing: spacing);
    const primary = AppColors.textPrimary;
    const secondary = AppColors.textSecondary;
    return TextTheme(
      displaySmall: style(36, FontWeight.w600, primary, height: 1.15, spacing: -1),
      headlineMedium: style(28, FontWeight.w600, primary, height: 1.2, spacing: -0.6),
      headlineSmall: style(24, FontWeight.w600, primary, height: 1.25, spacing: -0.4),
      titleLarge: style(20, FontWeight.w600, primary, height: 1.3, spacing: -0.2),
      titleMedium: style(16, FontWeight.w600, primary),
      titleSmall: style(15, FontWeight.w600, primary),
      bodyLarge: style(16, FontWeight.w400, primary),
      bodyMedium: style(14, FontWeight.w400, secondary),
      bodySmall: style(13, FontWeight.w400, AppColors.textTertiary),
      labelLarge: style(16, FontWeight.w600, primary, height: 1.25),
      labelMedium: style(13, FontWeight.w600, secondary, height: 1.25),
      labelSmall: style(12, FontWeight.w600, AppColors.textTertiary, height: 1.25),
    );
  }

  static ThemeData get lightTheme {
    final text = _textTheme;
    final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSpacing.radiusMd));
    const pill = StadiumBorder();
    const buttonPadding = EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 14);
    OutlineInputBorder inputBorder(Color color, [double width = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.background,
      textTheme: text,
      colorScheme: const ColorScheme.light(
        primary: AppColors.primary,
        onPrimary: Colors.white,
        primaryContainer: AppColors.primarySoft,
        onPrimaryContainer: AppColors.primary,
        secondary: AppColors.accent,
        onSecondary: AppColors.primary,
        secondaryContainer: AppColors.accent,
        onSecondaryContainer: AppColors.primary,
        surface: AppColors.surface,
        onSurface: AppColors.textPrimary,
        onSurfaceVariant: AppColors.textSecondary,
        outline: AppColors.border,
        error: AppColors.error,
        onError: Colors.white,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: AppColors.textSecondary,
        titleTextStyle: text.titleSmall,
        subtitleTextStyle: text.bodySmall,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.surfaceVariant,
          disabledForegroundColor: AppColors.textTertiary,
          elevation: 0,
          minimumSize: const Size(64, 54),
          padding: buttonPadding,
          shape: pill,
          textStyle: text.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          backgroundColor: AppColors.surface,
          side: const BorderSide(color: AppColors.primary, width: 1.5),
          minimumSize: const Size(64, 54),
          padding: buttonPadding,
          shape: pill,
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          minimumSize: const Size(48, 48),
          shape: pill,
          textStyle: text.labelLarge?.copyWith(fontSize: 15),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? AppColors.accent : AppColors.textTertiary,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? AppColors.primary : AppColors.surfaceVariant,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? AppColors.primary : AppColors.textTertiary,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        elevation: 0,
        backgroundColor: AppColors.primary,
        indicatorColor: AppColors.accent,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? AppColors.primary : Colors.white,
          ),
        ),
        labelTextStyle: WidgetStatePropertyAll(text.labelSmall?.copyWith(color: Colors.white)),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.textPrimary,
          selectedBackgroundColor: AppColors.primary,
          selectedForegroundColor: Colors.white,
          side: const BorderSide(color: AppColors.border),
          minimumSize: const Size(48, 48),
          textStyle: text.titleSmall,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.all(AppSpacing.md),
        prefixIconColor: AppColors.textTertiary,
        suffixIconColor: AppColors.textTertiary,
        border: inputBorder(AppColors.border),
        enabledBorder: inputBorder(AppColors.border),
        focusedBorder: inputBorder(AppColors.primary, 2),
        errorBorder: inputBorder(AppColors.error),
        focusedErrorBorder: inputBorder(AppColors.error, 2),
        hintStyle: text.bodyLarge?.copyWith(color: AppColors.textTertiary),
        labelStyle: text.bodyLarge?.copyWith(color: AppColors.textSecondary),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: rounded,
        contentTextStyle: text.bodyMedium?.copyWith(color: Colors.white),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.primary),
      dividerTheme: const DividerThemeData(color: AppColors.divider, thickness: 1, space: 0),
    );
  }
}
