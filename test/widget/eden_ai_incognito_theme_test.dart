import 'package:eden_bible/features/eden_ai/presentation/eden_ai_incognito_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('incognito dark appearance uses black surfaces and readable text', () {
    final theme = edenAiIncognitoTheme(dark: true);

    expect(theme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, Colors.black);
    expect(theme.appBarTheme.backgroundColor, Colors.black);
    expect(theme.colorScheme.surface, Colors.black);
    expect(theme.textTheme.bodyMedium?.color?.computeLuminance(),
        greaterThan(0.5));
  });

  test('incognito light appearance uses white surfaces and readable text', () {
    final theme = edenAiIncognitoTheme(dark: false);

    expect(theme.brightness, Brightness.light);
    expect(theme.scaffoldBackgroundColor, Colors.white);
    expect(theme.appBarTheme.backgroundColor, Colors.white);
    expect(theme.colorScheme.surface, Colors.white);
    expect(
        theme.textTheme.bodyMedium?.color?.computeLuminance(), lessThan(0.5));
  });
}
