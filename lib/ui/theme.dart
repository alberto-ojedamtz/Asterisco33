import 'package:flutter/material.dart';

/// Paleta propia: noche azul profundo con acentos suaves.
class AppColors {
  static const background = Color(0xFF0E1420);
  static const surface = Color(0xFF172031);
  static const surfaceHigh = Color(0xFF1F2A3F);
  static const outline = Color(0xFF2C3850);
  static const text = Color(0xFFEFF2F8);
  static const textMuted = Color(0xFF9AA6BD);

  static const sleep = Color(0xFF8E9BFF); // lavanda
  static const activity = Color(0xFF5ED3B4); // menta
  static const heart = Color(0xFFFF8A8A); // coral
  static const health = Color(0xFFFFC56B); // ámbar
  static const progress = Color(0xFFE59BEF); // orquídea

  // Fases de sueño
  static const deep = Color(0xFF4B5BD6);
  static const light = Color(0xFF8E9BFF);
  static const rem = Color(0xFF59C3F0);
  static const awake = Color(0xFFFFB27A);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.sleep,
    brightness: Brightness.dark,
  ).copyWith(
    surface: AppColors.background,
    surfaceContainerLowest: AppColors.background,
    surfaceContainerLow: AppColors.surface,
    surfaceContainer: AppColors.surface,
    surfaceContainerHigh: AppColors.surfaceHigh,
    surfaceContainerHighest: AppColors.surfaceHigh,
    onSurface: AppColors.text,
    onSurfaceVariant: AppColors.textMuted,
    outline: AppColors.outline,
    outlineVariant: AppColors.outline,
    primary: AppColors.sleep,
  );
  final base = ThemeData(colorScheme: scheme, useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.background,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: TextStyle(
          fontSize: 22, fontWeight: FontWeight.w600, color: AppColors.text),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      indicatorColor: AppColors.surfaceHigh,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 12, color: AppColors.textMuted)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surfaceHigh,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
    ),
    textTheme: base.textTheme.apply(
        bodyColor: AppColors.text, displayColor: AppColors.text),
  );
}
