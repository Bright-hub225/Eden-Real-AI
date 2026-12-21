import 'package:flutter/material.dart';

abstract final class EdenColors {
  static const primary = Color(0xFF1769AA);
  static const onPrimary = Color(0xFFFFFFFF);
  static const primaryContainer = Color(0xFFEAF4FC);
  static const onPrimaryContainer = Color(0xFF0B3D6E);
  static const secondary = Color(0xFF0B3D6E);
  static const onSecondary = Color(0xFFFFFFFF);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceContainer = Color(0xFFF7FAFD);
  static const surfaceContainerHigh = Color(0xFFEFF6FC);
  static const background = Color(0xFFF7FAFD);
  static const onBackground = Color(0xFF102A43);
  static const onSurface = Color(0xFF102A43);
  static const onSurfaceVariant = Color(0xFF627D98);
  static const muted = Color(0xFF627D98);
  static const divider = Color(0xFFD9E5F1);
  static const outline = Color(0xFFC9D8E8);
  static const outlineVariant = Color(0xFFE6EEF6);
  static const error = Color(0xFFB3261E);
  static const darkPrimary = Color(0xFF8AB4F8);
  static const darkOnPrimary = Color(0xFF081C2E);
  static const darkPrimaryContainer = Color(0xFF0B3D6E);
  static const darkOnPrimaryContainer = Color(0xFFDCEBFF);
  static const darkSecondary = Color(0xFFA8C7FA);
  static const darkError = Color(0xFFFFB4AB);
  static const darkOnError = Color(0xFF690005);
  static const warning = Color(0xFFB7791F);
  static const success = Color(0xFF2F7D5A);
  static const info = primary;

  static const blue = primary;
  static const deepBlue = secondary;
  static const softBlue = primaryContainer;
  static const canvas = background;
  static const ink = onSurface;

  static const darkBackground = Color(0xFF081C2E);
  static const darkSurface = Color(0xFF102A43);
  static const darkSurfaceContainer = Color(0xFF163A59);
  static const darkSurfaceContainerHigh = Color(0xFF1E446F);
  static const darkOnSurface = Color(0xFFEAF4FC);
  static const darkOnSurfaceVariant = Color(0xFF9CB4C9);
  static const darkDivider = Color(0xFF1F3C57);
  static const darkOutline = Color(0xFF2D567B);
  static const darkOutlineVariant = Color(0xFF224E74);
}

abstract final class EdenSpacing {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 24.0;
  static const xxxl = 32.0;
}

abstract final class EdenRadius {
  static const small = 8.0;
  static const medium = 12.0;
  static const large = 16.0;
  static const extraLarge = 20.0;
  static const pill = 999.0;
}

abstract final class EdenElevation {
  static const flat = 0.0;
  static const subtle = 1.0;
  static const raised = 4.0;
  static const floating = 6.0;
}

abstract final class EdenTheme {
  static ThemeData get light => _theme(Brightness.light);
  static ThemeData get dark => _theme(Brightness.dark);

  static ThemeData _theme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final baseScheme = ColorScheme.fromSeed(
      seedColor: EdenColors.primary,
      brightness: brightness,
    );
    final colorScheme = baseScheme.copyWith(
      primary: isDark ? EdenColors.darkPrimary : EdenColors.primary,
      onPrimary: isDark ? EdenColors.darkOnPrimary : EdenColors.onPrimary,
      primaryContainer: isDark
          ? EdenColors.darkPrimaryContainer
          : EdenColors.primaryContainer,
      onPrimaryContainer: isDark
          ? EdenColors.darkOnPrimaryContainer
          : EdenColors.onPrimaryContainer,
      secondary: isDark ? EdenColors.darkSecondary : EdenColors.secondary,
      onSecondary: isDark ? EdenColors.darkOnPrimary : EdenColors.onSecondary,
      surface: isDark ? EdenColors.darkSurface : EdenColors.surface,
      onSurface: isDark ? EdenColors.darkOnSurface : EdenColors.onSurface,
      surfaceContainer: isDark
          ? EdenColors.darkSurfaceContainer
          : EdenColors.surfaceContainer,
      surfaceContainerHigh: isDark
          ? EdenColors.darkSurfaceContainerHigh
          : EdenColors.surfaceContainerHigh,
      surfaceContainerHighest: isDark
          ? EdenColors.darkSurfaceContainerHigh
          : EdenColors.surfaceContainerHigh,
      onSurfaceVariant: isDark
          ? EdenColors.darkOnSurfaceVariant
          : EdenColors.onSurfaceVariant,
      outline: isDark ? EdenColors.darkOutline : EdenColors.outline,
      outlineVariant:
          isDark ? EdenColors.darkOutlineVariant : EdenColors.outlineVariant,
      error: isDark ? EdenColors.darkError : EdenColors.error,
      errorContainer:
          isDark ? const Color(0xFF3A1E1E) : const Color(0xFFFDEAEA),
      onError: isDark ? EdenColors.darkOnError : Colors.white,
      onErrorContainer: isDark ? const Color(0xFFF5D6D6) : EdenColors.error,
      tertiary: isDark ? EdenColors.darkPrimary : EdenColors.info,
      onTertiary: isDark ? EdenColors.darkOnPrimary : EdenColors.onPrimary,
    );

    final textTheme = ThemeData(brightness: brightness).textTheme.apply(
          bodyColor: isDark ? EdenColors.darkOnSurface : EdenColors.onSurface,
          displayColor:
              isDark ? EdenColors.darkOnSurface : EdenColors.onSurface,
        );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor:
          isDark ? EdenColors.darkBackground : EdenColors.background,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor:
            isDark ? EdenColors.darkBackground : EdenColors.background,
        foregroundColor:
            isDark ? EdenColors.darkOnSurface : EdenColors.onSurface,
        elevation: EdenElevation.flat,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: isDark ? EdenColors.darkOnSurface : EdenColors.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: EdenElevation.flat,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(EdenRadius.extraLarge)),
        color: isDark ? EdenColors.darkSurface : EdenColors.surface,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isDark ? EdenColors.darkSurface : EdenColors.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(EdenRadius.large)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? EdenColors.darkSurfaceContainer : Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(EdenRadius.large),
          borderSide: BorderSide(
              color: isDark ? EdenColors.darkOutline : EdenColors.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(EdenRadius.large),
          borderSide: BorderSide(
              color: isDark ? EdenColors.darkOutline : EdenColors.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(EdenRadius.large),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(EdenRadius.large),
          borderSide: BorderSide(color: colorScheme.error, width: 1.2),
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(
            color: isDark
                ? EdenColors.darkOnSurfaceVariant
                : EdenColors.onSurfaceVariant),
        labelStyle: textTheme.bodyMedium?.copyWith(
            color: isDark
                ? EdenColors.darkOnSurfaceVariant
                : EdenColors.onSurfaceVariant),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colorScheme.primary,
          foregroundColor: colorScheme.onPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(EdenRadius.large)),
          textStyle:
              textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor:
              isDark ? EdenColors.darkOnSurface : EdenColors.onSurface,
          side: BorderSide(
              color: isDark ? EdenColors.darkOutline : EdenColors.outline),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(EdenRadius.large)),
          textStyle:
              textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colorScheme.primary,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(EdenRadius.medium)),
          textStyle:
              textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor:
              isDark ? EdenColors.darkOnSurface : EdenColors.onSurface,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(EdenRadius.medium)),
        ),
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(EdenRadius.medium)),
      ),
      dividerTheme: DividerThemeData(
        color: isDark ? EdenColors.darkDivider : EdenColors.divider,
        thickness: 1,
      ),
    );
  }
}
