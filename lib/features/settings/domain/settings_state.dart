import 'package:flutter/material.dart';

enum ReaderLineSpacing {
  compact('Compact', 1.5),
  standard('Standard', 1.9),
  relaxed('Relaxed', 2.3);

  const ReaderLineSpacing(this.label, this.height);

  final String label;
  final double height;
}

enum ScriptureFontStyle {
  systemDefault('System default', null),
  sansSerif('Sans-serif', 'sans-serif'),
  sansSerifLight('Sans-serif light', 'sans-serif-light'),
  sansSerifCondensed('Sans-serif condensed', 'sans-serif-condensed'),
  serif('Serif', 'serif'),
  monospace('Monospace', 'monospace');

  const ScriptureFontStyle(this.label, this.fontFamily);

  final String label;
  final String? fontFamily;
}

enum ReaderBackground {
  system('Match app theme'),
  light('Light'),
  sepia('Sepia'),
  dark('Dark');

  const ReaderBackground(this.label);

  final String label;
}

class SettingsState {
  static const defaultReaderFontSize = 18.0;
  static const minimumReaderFontSize = 14.0;
  static const maximumReaderFontSize = 28.0;

  const SettingsState({
    this.themeMode = ThemeMode.system,
    this.showVerseNumbers = true,
    this.rememberLastPosition = true,
    this.dailyScriptureReminders = false,
    this.learningCenterNewBookNotifications = true,
    this.readerFontSize = defaultReaderFontSize,
    this.readerLineSpacing = ReaderLineSpacing.standard,
    this.scriptureFontStyle = ScriptureFontStyle.systemDefault,
    this.readerBackground = ReaderBackground.system,
    this.errorMessage,
  });

  final ThemeMode themeMode;
  final bool showVerseNumbers;
  final bool rememberLastPosition;
  final bool dailyScriptureReminders;
  final bool learningCenterNewBookNotifications;
  final double readerFontSize;
  final ReaderLineSpacing readerLineSpacing;
  final ScriptureFontStyle scriptureFontStyle;
  final ReaderBackground readerBackground;
  final String? errorMessage;

  SettingsState copyWith({
    ThemeMode? themeMode,
    bool? showVerseNumbers,
    bool? rememberLastPosition,
    bool? dailyScriptureReminders,
    bool? learningCenterNewBookNotifications,
    double? readerFontSize,
    ReaderLineSpacing? readerLineSpacing,
    ScriptureFontStyle? scriptureFontStyle,
    ReaderBackground? readerBackground,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SettingsState(
      themeMode: themeMode ?? this.themeMode,
      showVerseNumbers: showVerseNumbers ?? this.showVerseNumbers,
      rememberLastPosition: rememberLastPosition ?? this.rememberLastPosition,
      dailyScriptureReminders:
          dailyScriptureReminders ?? this.dailyScriptureReminders,
      learningCenterNewBookNotifications: learningCenterNewBookNotifications ??
          this.learningCenterNewBookNotifications,
      readerFontSize: readerFontSize ?? this.readerFontSize,
      readerLineSpacing: readerLineSpacing ?? this.readerLineSpacing,
      scriptureFontStyle: scriptureFontStyle ?? this.scriptureFontStyle,
      readerBackground: readerBackground ?? this.readerBackground,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SettingsState &&
      other.themeMode == themeMode &&
      other.showVerseNumbers == showVerseNumbers &&
      other.rememberLastPosition == rememberLastPosition &&
      other.dailyScriptureReminders == dailyScriptureReminders &&
      other.learningCenterNewBookNotifications ==
          learningCenterNewBookNotifications &&
      other.readerFontSize == readerFontSize &&
      other.readerLineSpacing == readerLineSpacing &&
      other.scriptureFontStyle == scriptureFontStyle &&
      other.readerBackground == readerBackground &&
      other.errorMessage == errorMessage;

  @override
  int get hashCode => Object.hash(
      themeMode,
      showVerseNumbers,
      rememberLastPosition,
      dailyScriptureReminders,
      learningCenterNewBookNotifications,
      readerFontSize,
      readerLineSpacing,
      scriptureFontStyle,
      readerBackground,
      errorMessage);
}
