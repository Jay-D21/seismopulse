import 'package:flutter/material.dart';

class AppColors {
  const AppColors._();

  static const obsidian = Color(0xFF06090F);
  static const surface = Color(0xFF0E1522);
  static const surfaceElevated = Color(0xFF141E30);
  static const border = Color(0xFF1E2D45);

  static const mint = Color(0xFF00F5A0);
  static const cyan = Color(0xFF00D9F5);
  static const violet = Color(0xFF7B61FF);
  static const amber = Color(0xFFFFB020);
  static const crimson = Color(0xFFFF4D6D);

  static const textPrimary = Color(0xFFF0F6FC);
  static const textSecondary = Color(0xFF8FA5C4);
  static const textMuted = Color(0xFF566B8A);
}

class AppTheme {
  const AppTheme._();

  static const tabularFigures = [FontFeature.tabularFigures()];

  static ThemeData darkTheme() {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.obsidian,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.mint,
        secondary: AppColors.cyan,
        tertiary: AppColors.violet,
        surface: AppColors.surface,
        error: AppColors.crimson,
        onPrimary: AppColors.obsidian,
        onSecondary: AppColors.obsidian,
        onSurface: AppColors.textPrimary,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.obsidian,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.surface,
        indicatorColor: AppColors.mint.withValues(alpha: 0.14),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.mint : AppColors.textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? AppColors.mint : AppColors.textSecondary,
            size: 22,
          );
        }),
      ),
      dividerColor: AppColors.border,
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.surfaceElevated,
        contentTextStyle: const TextStyle(color: AppColors.textPrimary),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.border),
        ),
      ),
    );
  }
}
