import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';

ThemeData edenAiIncognitoTheme({required bool dark}) {
  final theme = dark ? EdenTheme.dark : EdenTheme.light;
  final surface = dark ? Colors.black : Colors.white;
  final colorScheme = theme.colorScheme.copyWith(
    surface: surface,
    surfaceContainer: dark ? const Color(0xFF111111) : const Color(0xFFFAFAFA),
    surfaceContainerHighest:
        dark ? const Color(0xFF1D1D1D) : const Color(0xFFF0F3F5),
  );
  return theme.copyWith(
    scaffoldBackgroundColor: surface,
    colorScheme: colorScheme,
    appBarTheme: theme.appBarTheme.copyWith(backgroundColor: surface),
    cardTheme: theme.cardTheme.copyWith(
      color: colorScheme.surfaceContainerHighest,
    ),
    inputDecorationTheme: theme.inputDecorationTheme.copyWith(
      fillColor: colorScheme.surfaceContainer,
    ),
  );
}
