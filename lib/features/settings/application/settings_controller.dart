import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/user_data_providers.dart';
import '../../../app/providers/authentication_providers.dart';
import '../data/settings_repository.dart';
import '../domain/settings_state.dart';

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  final authUser = ref.watch(authenticationStateProvider).user;
  return SettingsRepository(ref.watch(userDatabaseServiceProvider),
      accountId: authUser?.id);
});
final settingsProvider =
    AsyncNotifierProvider<SettingsController, SettingsState>(
        SettingsController.new);

class SettingsController extends AsyncNotifier<SettingsState> {
  SettingsRepository get _repository => ref.read(settingsRepositoryProvider);

  @override
  Future<SettingsState> build() async {
    ref.watch(authenticationStateProvider);
    return _repository.loadSettings();
  }

  Future<void> setThemeMode(ThemeMode value) => _update(
      (current) => current.copyWith(themeMode: value),
      (repository) => repository.saveThemeMode(value));
  Future<void> setShowVerseNumbers(bool value) => _update(
      (current) => current.copyWith(showVerseNumbers: value),
      (repository) => repository.saveShowVerseNumbers(value));
  Future<void> setRememberLastPosition(bool value) => _update(
      (current) => current.copyWith(rememberLastPosition: value),
      (repository) => repository.saveRememberLastPosition(value));
  Future<void> setDailyScriptureReminders(bool value) => _update(
      (current) => current.copyWith(dailyScriptureReminders: value),
      (repository) => repository.saveDailyScriptureReminders(value));
  Future<void> setLearningCenterNewBookNotifications(bool value) => _update(
      (current) => current.copyWith(learningCenterNewBookNotifications: value),
      (repository) => repository.saveLearningCenterNewBookNotifications(value));
  Future<void> setReaderFontSize(double value) {
    final normalized = value.clamp(
      SettingsState.minimumReaderFontSize,
      SettingsState.maximumReaderFontSize,
    );
    return _update(
      (current) => current.copyWith(readerFontSize: normalized),
      (repository) => repository.saveReaderFontSize(normalized),
    );
  }

  Future<void> setReaderLineSpacing(ReaderLineSpacing value) => _update(
      (current) => current.copyWith(readerLineSpacing: value),
      (repository) => repository.saveReaderLineSpacing(value));
  Future<void> setScriptureFontStyle(ScriptureFontStyle value) => _update(
      (current) => current.copyWith(scriptureFontStyle: value),
      (repository) => repository.saveScriptureFontStyle(value));
  Future<void> setReaderBackground(ReaderBackground value) => _update(
      (current) => current.copyWith(readerBackground: value),
      (repository) => repository.saveReaderBackground(value));

  Future<void> resetAllSettings() async {
    final previous = state.valueOrNull ?? const SettingsState();
    state = const AsyncData(SettingsState());
    try {
      await _repository.resetAll();
    } catch (_) {
      state = AsyncData(previous.copyWith(
          errorMessage: 'Unable to save this setting. Please try again.'));
    }
  }

  Future<void> _update(SettingsState Function(SettingsState current) next,
      Future<void> Function(SettingsRepository repository) persist) async {
    final previous = state.valueOrNull ?? const SettingsState();
    state = AsyncData(next(previous).copyWith(clearError: true));
    try {
      await persist(_repository);
    } catch (_) {
      state = AsyncData(previous.copyWith(
          errorMessage: 'Unable to save this setting. Please try again.'));
    }
  }
}
