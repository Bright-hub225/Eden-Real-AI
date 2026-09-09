import 'package:flutter/material.dart';

class SettingsState {
  const SettingsState({
    this.themeMode = ThemeMode.system,
    this.showVerseNumbers = true,
    this.rememberLastPosition = true,
    this.dailyScriptureReminders = false,
    this.errorMessage,
  });

  final ThemeMode themeMode;
  final bool showVerseNumbers;
  final bool rememberLastPosition;
  final bool dailyScriptureReminders;
  final String? errorMessage;

  SettingsState copyWith({
    ThemeMode? themeMode,
    bool? showVerseNumbers,
    bool? rememberLastPosition,
    bool? dailyScriptureReminders,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SettingsState(
      themeMode: themeMode ?? this.themeMode,
      showVerseNumbers: showVerseNumbers ?? this.showVerseNumbers,
      rememberLastPosition: rememberLastPosition ?? this.rememberLastPosition,
      dailyScriptureReminders: dailyScriptureReminders ?? this.dailyScriptureReminders,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  bool operator ==(Object other) => other is SettingsState &&
      other.themeMode == themeMode &&
      other.showVerseNumbers == showVerseNumbers &&
      other.rememberLastPosition == rememberLastPosition &&
      other.dailyScriptureReminders == dailyScriptureReminders &&
      other.errorMessage == errorMessage;

  @override
  int get hashCode => Object.hash(themeMode, showVerseNumbers, rememberLastPosition, dailyScriptureReminders, errorMessage);
}