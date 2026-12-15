import 'package:eden_bible/core/database/user_database_service.dart';
import 'package:eden_bible/features/settings/data/settings_repository.dart';
import 'package:eden_bible/features/settings/domain/settings_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MemoryUserDatabaseService extends UserDatabaseService {
  _MemoryUserDatabaseService(this.database);

  final Database database;

  @override
  Future<Database> open() async => database;
}

void main() {
  test('settings defaults are stable', () {
    const settings = SettingsState();

    expect(settings.themeMode, ThemeMode.system);
    expect(settings.showVerseNumbers, isTrue);
    expect(settings.rememberLastPosition, isTrue);
    expect(settings.dailyScriptureReminders, isFalse);
    expect(settings.learningCenterNewBookNotifications, isTrue);
    expect(settings.readerFontSize, SettingsState.defaultReaderFontSize);
    expect(settings.readerLineSpacing, ReaderLineSpacing.standard);
    expect(settings.scriptureFontStyle, ScriptureFontStyle.systemDefault);
    expect(settings.readerBackground, ReaderBackground.system);
  });

  test('theme values use stable serialization and invalid values use system',
      () {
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
    expect(SettingsRepository.decodeBool('not-a-boolean', defaultValue: true),
        isTrue);
    expect(SettingsRepository.decodeBool(null, defaultValue: false), isFalse);
  });

  test('reader font size serialization rejects invalid and out-of-range values',
      () {
    expect(SettingsRepository.encodeReaderFontSize(22), '22.0');
    expect(SettingsRepository.decodeReaderFontSize('22.0'), 22);
    expect(
      SettingsRepository.decodeReaderFontSize('13'),
      SettingsState.defaultReaderFontSize,
    );
    expect(
      SettingsRepository.decodeReaderFontSize('NaN'),
      SettingsState.defaultReaderFontSize,
    );
    expect(
      SettingsRepository.decodeReaderFontSize('invalid'),
      SettingsState.defaultReaderFontSize,
    );
  });

  test('reader appearance settings serialize with safe defaults', () {
    expect(
      SettingsRepository.decodeReaderLineSpacing('relaxed'),
      ReaderLineSpacing.relaxed,
    );
    expect(
      SettingsRepository.decodeReaderLineSpacing('unknown'),
      ReaderLineSpacing.standard,
    );
    expect(
      SettingsRepository.decodeScriptureFontStyle('sansSerifCondensed'),
      ScriptureFontStyle.sansSerifCondensed,
    );
    expect(
      SettingsRepository.decodeScriptureFontStyle('unknown'),
      ScriptureFontStyle.systemDefault,
    );
    expect(
      SettingsRepository.decodeReaderBackground('sepia'),
      ReaderBackground.sepia,
    );
    expect(
      SettingsRepository.decodeReaderBackground('unknown'),
      ReaderBackground.system,
    );
    expect(ScriptureFontStyle.values, hasLength(6));
    expect(ScriptureFontStyle.serif.fontFamily, 'serif');
    expect(ScriptureFontStyle.monospace.fontFamily, 'monospace');
  });

  test('reader appearance settings persist and reset per account', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final database = await databaseFactory.openDatabase(inMemoryDatabasePath);
    await database.execute(
      'CREATE TABLE user_preferences (key TEXT PRIMARY KEY, value TEXT NOT NULL, updated_at INTEGER NOT NULL)',
    );

    try {
      final service = _MemoryUserDatabaseService(database);
      final userA = SettingsRepository(service, accountId: 'user-a');
      final userB = SettingsRepository(service, accountId: 'user-b');

      await userA.saveReaderFontSize(24);
      await userA.saveReaderLineSpacing(ReaderLineSpacing.relaxed);
      await userA.saveScriptureFontStyle(ScriptureFontStyle.serif);
      await userA.saveReaderBackground(ReaderBackground.sepia);
      await userA.saveLearningCenterNewBookNotifications(false);
      await userB.saveReaderLineSpacing(ReaderLineSpacing.compact);

      final savedA = await userA.loadSettings();
      expect(savedA.readerFontSize, 24);
      expect(savedA.readerLineSpacing, ReaderLineSpacing.relaxed);
      expect(savedA.scriptureFontStyle, ScriptureFontStyle.serif);
      expect(savedA.readerBackground, ReaderBackground.sepia);
      expect(savedA.learningCenterNewBookNotifications, isFalse);
      expect(
        (await userB.loadSettings()).learningCenterNewBookNotifications,
        isFalse,
      );
      expect(
        (await userB.loadSettings()).readerLineSpacing,
        ReaderLineSpacing.compact,
      );

      await userA.resetAll();
      final resetA = await userA.loadSettings();
      expect(resetA.readerFontSize, SettingsState.defaultReaderFontSize);
      expect(resetA.readerLineSpacing, ReaderLineSpacing.standard);
      expect(resetA.scriptureFontStyle, ScriptureFontStyle.systemDefault);
      expect(resetA.readerBackground, ReaderBackground.system);
      expect(resetA.learningCenterNewBookNotifications, isTrue);
      expect(
        (await userB.loadSettings()).readerLineSpacing,
        ReaderLineSpacing.compact,
      );
    } finally {
      await database.close();
    }
  });

  test('settings storage keys are isolated by stable account id', () {
    expect(SettingsRepository.storageKey('settings.theme_mode'),
        'settings.theme_mode');
    expect(
        SettingsRepository.storageKey('settings.theme_mode',
            accountId: 'user-a'),
        'account:user-a:settings.theme_mode');
    expect(
        SettingsRepository.storageKey('settings.theme_mode',
            accountId: 'user-b'),
        isNot(SettingsRepository.storageKey('settings.theme_mode',
            accountId: 'user-a')));
  });
}
