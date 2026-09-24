import 'dart:io';

import 'package:eden_bible/core/database/eden_database_service.dart';
import 'package:eden_bible/core/database/database_models.dart';
import 'package:eden_bible/features/bible/data/bible_repository.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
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

    final databasePath = await databaseService.databasePath();
    final databaseFile = File(databasePath);
    if (!await databaseFile.exists()) {
      final data = await rootBundle.load(EdenDatabaseService.assetPath);
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      await databaseFile.parent.create(recursive: true);
      await databaseFile.writeAsBytes(bytes, flush: true);
    }

    await databaseService.open();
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

  test('lifts unsupported fts tables out of table introspection without disabling Bible features', () {
    final databaseObject = const DatabaseObject(
      type: 'table',
      name: 'bible_fts',
      tableName: 'bible_fts',
      sql: 'CREATE VIRTUAL TABLE bible_fts USING fts5(book_name, text)',
    );

    expect(EdenDatabaseService.shouldSkipTableInspection(databaseObject), isTrue);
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