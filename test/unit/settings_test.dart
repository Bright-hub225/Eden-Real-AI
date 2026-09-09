import 'package:eden_bible/features/settings/data/settings_repository.dart';
import 'package:eden_bible/features/settings/domain/settings_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('settings defaults are stable', () {
    const settings = SettingsState();

    expect(settings.themeMode, ThemeMode.system);
    expect(settings.showVerseNumbers, isTrue);
    expect(settings.rememberLastPosition, isTrue);
    expect(settings.dailyScriptureReminders, isFalse);
  });

  test('theme values use stable serialization and invalid values use system', () {
    expect(SettingsRepository.encodeThemeMode(ThemeMode.system), 'system');
    expect(SettingsRepository.encodeThemeMode(ThemeMode.light), 'light');
    expect(SettingsRepository.encodeThemeMode(ThemeMode.dark), 'dark');
    expect(SettingsRepository.decodeThemeMode('system'), ThemeMode.system);
    expect(SettingsRepository.decodeThemeMode('light'), ThemeMode.light);
    expect(SettingsRepository.decodeThemeMode('dark'), ThemeMode.dark);
    expect(SettingsRepository.decodeThemeMode('invalid'), ThemeMode.system);
  });

  test('boolean values decode strictly and invalid values use defaults', () {
    expect(SettingsRepository.decodeBool('true', defaultValue: false), isTrue);
    expect(SettingsRepository.decodeBool('false', defaultValue: true), isFalse);
    expect(SettingsRepository.decodeBool('not-a-boolean', defaultValue: true), isTrue);
    expect(SettingsRepository.decodeBool(null, defaultValue: false), isFalse);
  });

  test('settings storage keys are isolated by stable account id', () {
    expect(SettingsRepository.storageKey('settings.theme_mode'), 'settings.theme_mode');
    expect(SettingsRepository.storageKey('settings.theme_mode', accountId: 'user-a'), 'account:user-a:settings.theme_mode');
    expect(SettingsRepository.storageKey('settings.theme_mode', accountId: 'user-b'), isNot(SettingsRepository.storageKey('settings.theme_mode', accountId: 'user-a')));
  });
}