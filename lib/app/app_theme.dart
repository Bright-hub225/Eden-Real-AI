import 'package:flutter/material.dart';

abstract final class EdenColors {
  static const blue = Color(0xFF1769AA);
  static const deepBlue = Color(0xFF0B3D6E);
  static const softBlue = Color(0xFFEAF4FC);
  static const canvas = Color(0xFFF7FAFD);
  static const ink = Color(0xFF102A43);
  static const muted = Color(0xFF627D98);
}

abstract final class EdenTheme {
  static ThemeData get light => _theme(Brightness.light);
  static ThemeData get dark => _theme(Brightness.dark);

  static ThemeData _theme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: EdenColors.blue,
      brightness: brightness,
      surface: isDark ? const Color(0xFF102A43) : Colors.white,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: isDark ? const Color(0xFF081C2E) : EdenColors.canvas,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: isDark ? const Color(0xFF081C2E) : EdenColors.canvas,
        foregroundColor: isDark ? Colors.white : EdenColors.ink,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? const Color(0xFF163A59) : Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}
