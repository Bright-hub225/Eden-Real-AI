import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/user_database_service.dart';
import '../domain/settings_keys.dart';
import '../domain/settings_state.dart';

class SettingsRepository {
  SettingsRepository(this._service, {this.accountId});

  final UserDatabaseService _service;
  final String? accountId;

  List<String> get _keys => SettingsKeys.all.map(_storageKey).toList();

  static String storageKey(String key, {String? accountId}) =>
      accountId == null ? key : 'account:$accountId:$key';

  String _storageKey(String key) =>
      key == SettingsKeys.learningCenterNewBookNotifications
          ? key
          : storageKey(key, accountId: accountId);

  Future<SettingsState> loadSettings() async {
    final database = await _service.open();
    final keys = _keys;
    final rows = await database.query('user_preferences',
        columns: ['key', 'value'],
        where: 'key IN (${List.filled(keys.length, '?').join(', ')})',
        whereArgs: keys);
    final values = {for (final row in rows) '${row['key']}': '${row['value']}'};
    return SettingsState(
      themeMode: decodeThemeMode(values[_storageKey(SettingsKeys.themeMode)]),
      showVerseNumbers: decodeBool(
          values[_storageKey(SettingsKeys.showVerseNumbers)],
          defaultValue: true),
      rememberLastPosition: decodeBool(
          values[_storageKey(SettingsKeys.rememberLastPosition)],
          defaultValue: true),
      dailyScriptureReminders: decodeBool(
          values[_storageKey(SettingsKeys.dailyScriptureReminders)],
          defaultValue: false),
      learningCenterNewBookNotifications: decodeBool(
        values[_storageKey(SettingsKeys.learningCenterNewBookNotifications)],
        defaultValue: true,
      ),
      readerFontSize: decodeReaderFontSize(
          values[_storageKey(SettingsKeys.readerFontSize)]),
      readerLineSpacing: decodeReaderLineSpacing(
          values[_storageKey(SettingsKeys.readerLineSpacing)]),
      scriptureFontStyle: decodeScriptureFontStyle(
          values[_storageKey(SettingsKeys.scriptureFontStyle)]),
      readerBackground: decodeReaderBackground(
          values[_storageKey(SettingsKeys.readerBackground)]),
    );
  }

  Future<void> saveThemeMode(ThemeMode value) =>
      _save(SettingsKeys.themeMode, encodeThemeMode(value));
  Future<void> saveShowVerseNumbers(bool value) =>
      _save(SettingsKeys.showVerseNumbers, encodeBool(value));
  Future<void> saveRememberLastPosition(bool value) =>
      _save(SettingsKeys.rememberLastPosition, encodeBool(value));
  Future<void> saveDailyScriptureReminders(bool value) =>
      _save(SettingsKeys.dailyScriptureReminders, encodeBool(value));
  Future<void> saveLearningCenterNewBookNotifications(bool value) =>
      _save(SettingsKeys.learningCenterNewBookNotifications, encodeBool(value));
  Future<void> saveReaderFontSize(double value) =>
      _save(SettingsKeys.readerFontSize, encodeReaderFontSize(value));
  Future<void> saveReaderLineSpacing(ReaderLineSpacing value) =>
      _save(SettingsKeys.readerLineSpacing, value.name);
  Future<void> saveScriptureFontStyle(ScriptureFontStyle value) =>
      _save(SettingsKeys.scriptureFontStyle, value.name);
  Future<void> saveReaderBackground(ReaderBackground value) =>
      _save(SettingsKeys.readerBackground, value.name);

  Future<void> resetSetting(String key) async {
    if (!SettingsKeys.all.contains(key)) throw ArgumentError.value(key, 'key');
    final database = await _service.open();
    await database.delete('user_preferences',
        where: 'key = ?', whereArgs: [_storageKey(key)]);
  }

  Future<void> resetAll() async {
    final database = await _service.open();
    await database.transaction((transaction) async {
      await transaction.delete('user_preferences',
          where: 'key IN (${List.filled(_keys.length, '?').join(', ')})',
          whereArgs: _keys);
    });
  }

  static String encodeThemeMode(ThemeMode value) => switch (value) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      };

  static ThemeMode decodeThemeMode(String? value) => switch (value) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  static String encodeBool(bool value) => value ? 'true' : 'false';

  static bool decodeBool(String? value, {required bool defaultValue}) =>
      switch (value) {
        'true' => true,
        'false' => false,
        _ => defaultValue,
      };

  static String encodeReaderFontSize(double value) => value.toString();

  static double decodeReaderFontSize(String? value) {
    final fontSize = double.tryParse(value ?? '');
    if (fontSize == null ||
        !fontSize.isFinite ||
        fontSize < SettingsState.minimumReaderFontSize ||
        fontSize > SettingsState.maximumReaderFontSize) {
      return SettingsState.defaultReaderFontSize;
    }
    return fontSize;
  }

  static ReaderLineSpacing decodeReaderLineSpacing(String? value) =>
      ReaderLineSpacing.values.firstWhere(
        (spacing) => spacing.name == value,
        orElse: () => ReaderLineSpacing.standard,
      );

  static ScriptureFontStyle decodeScriptureFontStyle(String? value) =>
      ScriptureFontStyle.values.firstWhere(
        (fontStyle) => fontStyle.name == value,
        orElse: () => ScriptureFontStyle.systemDefault,
      );

  static ReaderBackground decodeReaderBackground(String? value) =>
      ReaderBackground.values.firstWhere(
        (background) => background.name == value,
        orElse: () => ReaderBackground.system,
      );

  Future<void> _save(String key, String value) async {
    final database = await _service.open();
    await database.insert(
        'user_preferences',
        {
          'key': _storageKey(key),
          'value': value,
          'updated_at': DateTime.now().millisecondsSinceEpoch
        },
        conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
