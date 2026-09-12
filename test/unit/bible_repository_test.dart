import 'dart:io';

import 'package:eden_bible/core/database/eden_database_service.dart';
import 'package:eden_bible/features/bible/data/bible_repository.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDirectory;
  late EdenDatabaseService databaseService;

  setUpAll(() async {
    tempDirectory = Directory.systemTemp.createTempSync('eden_bible_test_');
    databaseService = EdenDatabaseService();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall methodCall) async {
        if (methodCall.method == 'getApplicationDocumentsDirectory') return tempDirectory.path;
        return null;
      },
    );
    final source = File('assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0.db').absolute;
    final linkedPath = path.join(tempDirectory.path, EdenDatabaseService.fileName);
    final result = Platform.isWindows
      ? await Process.run('powershell.exe', ['-NoProfile', '-Command', 'New-Item -ItemType HardLink -Path "$linkedPath" -Target "${source.path}"'])
        : await Process.run('ln', [source.path, linkedPath]);
    if (result.exitCode != 0) {
      throw StateError('Unable to link the bundled Bible database: ${result.stderr}');
    }
  });

  tearDownAll(() async {
    await databaseService.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      null,
    );
    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  });

  test('loadDailyVerse resolves a verse from the bundled Bible view', () async {
    final repository = BibleRepository(databaseService);

    final verse = await repository.loadDailyVerse();

    expect(verse, isNotNull);
    expect(verse!.book, isNotEmpty);
    expect(verse.chapter, greaterThan(0));
    expect(verse.verse, greaterThan(0));
    expect(verse.text, isNotEmpty);
  });
}