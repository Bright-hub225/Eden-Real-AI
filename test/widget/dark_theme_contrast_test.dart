import 'dart:math' as math;

import 'package:eden_bible/app/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('dark theme text and control colors contrast with their surfaces', () {
    final theme = EdenTheme.dark;
    final colors = theme.colorScheme;
    final contrastPairs = <(Color, Color)>[
      (colors.onSurface, colors.surface),
      (colors.onSurface, colors.surfaceContainer),
      (colors.onSurface, colors.surfaceContainerHigh),
      (colors.onSurfaceVariant, colors.surface),
      (colors.onSurfaceVariant, colors.surfaceContainer),
      (colors.onSurfaceVariant, colors.surfaceContainerHigh),
      (colors.primary, colors.surface),
      (colors.primary, colors.surfaceContainerHigh),
      (colors.primary, colors.primaryContainer),
      (colors.onPrimaryContainer, colors.primaryContainer),
      (colors.secondary, colors.surface),
      (colors.onSecondary, colors.secondary),
      (colors.onSecondaryContainer, colors.secondaryContainer),
      (colors.tertiary, colors.surface),
      (colors.onTertiary, colors.tertiary),
      (colors.onTertiaryContainer, colors.tertiaryContainer),
      (colors.error, colors.surface),
      (colors.onError, colors.error),
      (colors.onErrorContainer, colors.errorContainer),
      (colors.onPrimary, colors.primary),
    ];

    for (final (foreground, background) in contrastPairs) {
      expect(
        _contrastRatio(foreground, background),
        greaterThanOrEqualTo(4.5),
        reason: '$foreground must remain readable on $background',
      );
    }

    expect(
      theme.textButtonTheme.style?.foregroundColor?.resolve({}),
      colors.primary,
    );
    expect(
      theme.filledButtonTheme.style?.foregroundColor?.resolve({}),
      colors.onPrimary,
    );
    expect(
      theme.filledButtonTheme.style?.backgroundColor?.resolve({}),
      colors.primary,
    );
  });
}

double _contrastRatio(Color foreground, Color background) {
  double linearize(double channel) {
    return channel <= 0.04045
        ? channel / 12.92
        : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
  }

  double luminance(Color color) =>
      0.2126 * linearize(color.r) +
      0.7152 * linearize(color.g) +
      0.0722 * linearize(color.b);

  final first = luminance(foreground);
  final second = luminance(background);
  final lighter = first > second ? first : second;
  final darker = first > second ? second : first;
  return (lighter + 0.05) / (darker + 0.05);
}
