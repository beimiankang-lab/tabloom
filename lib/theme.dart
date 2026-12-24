import 'package:flutter/material.dart';

/// Tabloom's visual language: a dark atelier around a sheet of warm paper.
class AppColors {
  static const bg = Color(0xFF0E1513);
  static const surface = Color(0xFF17211E);
  static const surfaceHigh = Color(0xFF202C28);
  static const line = Color(0xFF2C3D37);
  static const text = Color(0xFFF4EDE0);
  static const muted = Color(0xFF9EADA6);
  static const amber = Color(0xFFF3A83B);
  static const amberSoft = Color(0xFFFFD58A);
  static const teal = Color(0xFF61D3C0);
  static const rose = Color(0xFFF07D6B);
  static const paper = Color(0xFFF4E8CE);
  static const paperHigh = Color(0xFFFBF2DF);
  static const paperShade = Color(0xFFE7D7B9);
  static const ink = Color(0xFF231C15);
  static const inkMuted = Color(0xFF75634C);
  static const inkLine = Color(0xFFA5947A);
}

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: AppColors.amber,
    onPrimary: Color(0xFF241707),
    secondary: AppColors.teal,
    onSecondary: Color(0xFF04231E),
    surface: AppColors.surface,
    onSurface: AppColors.text,
    error: AppColors.rose,
    onError: Colors.white,
    outline: AppColors.line,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.bg,
    fontFamily: 'sans-serif',
  );
  return base.copyWith(
    textTheme: base.textTheme
        .apply(bodyColor: AppColors.text, displayColor: AppColors.text)
        .copyWith(
          displayLarge: const TextStyle(
            fontFamily: 'serif',
            fontWeight: FontWeight.w700,
            letterSpacing: -1.2,
            height: 1.02,
          ),
          headlineLarge: const TextStyle(
            fontFamily: 'serif',
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
            height: 1.08,
          ),
          headlineMedium: const TextStyle(
            fontFamily: 'serif',
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
          titleLarge: const TextStyle(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
          titleMedium: const TextStyle(fontWeight: FontWeight.w600),
          bodyMedium: const TextStyle(height: 1.45),
          labelLarge: const TextStyle(
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
          ),
        ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: AppColors.text,
        fontSize: 19,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: AppColors.line),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.amber,
        foregroundColor: const Color(0xFF241707),
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text,
        minimumSize: const Size(48, 46),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        side: const BorderSide(color: AppColors.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.amberSoft,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surfaceHigh,
      labelStyle: const TextStyle(color: AppColors.muted),
      hintStyle: const TextStyle(color: AppColors.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.amber, width: 1.4),
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: AppColors.amber,
      inactiveTrackColor: AppColors.line,
      thumbColor: AppColors.amberSoft,
      overlayColor: AppColors.amber.withValues(alpha: 0.14),
      trackHeight: 4,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? const Color(0xFF241707)
            : AppColors.muted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? AppColors.amber
            : AppColors.surfaceHigh,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.surfaceHigh,
      contentTextStyle: const TextStyle(color: AppColors.text),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: AppColors.line,
    ),
    dividerTheme: const DividerThemeData(
      color: AppColors.line,
      thickness: 1,
      space: 1,
    ),
  );
}

TextStyle serifDisplay(
  BuildContext context, {
  double size = 32,
  Color? color,
}) => TextStyle(
  fontFamily: 'serif',
  fontSize: size,
  height: 1.08,
  fontWeight: FontWeight.w700,
  letterSpacing: -0.6,
  color: color ?? AppColors.text,
);
