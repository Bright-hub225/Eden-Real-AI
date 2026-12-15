import 'dart:io';

import 'package:eden_bible/core/database/user_database_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  test('schema 10 upgrades to 12 without losing user data', () async {
    final directory =
        await Directory.systemTemp.createTemp('eden_learning_migration_');
    final databasePath = path.join(directory.path, 'eden_user_data.db');
    final legacy = await openDatabase(
      databasePath,
      version: 10,
      onCreate: (database, version) async {
        await database.execute(
          'CREATE TABLE preserved_records (id INTEGER PRIMARY KEY, value TEXT NOT NULL)',
        );
        await database.insert('preserved_records', {'id': 1, 'value': 'kept'});
      },
    );
    await legacy.close();

    var service =
        UserDatabaseService(databasePathProvider: () async => databasePath);
    final database = await service.open();
    expect(UserDatabaseService.version, 12);
    expect(await database.query('preserved_records'), [
      {'id': 1, 'value': 'kept'},
    ]);

    final tables = await database.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name LIKE 'learning_%'",
    );
    expect(
      tables.map((row) => row['name']),
      containsAll([
        'learning_catalog_snapshots',
        'learning_catalog_books',
        'learning_downloaded_books',
        'learning_book_notification_state',
        'learning_book_notification_seen',
        'learning_book_notifications',
      ]),
    );
    final indexes = await database.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'index' AND name LIKE 'idx_learning_%'",
    );
    expect(
      indexes.map((row) => row['name']),
      containsAll([
        'idx_learning_catalog_books_position',
        'idx_learning_downloaded_books_recent',
        'idx_learning_book_notifications_unread',
      ]),
    );
    expect(
        (await database.rawQuery('PRAGMA foreign_keys')).single['foreign_keys'],
        1);
    await service.close();

    service =
        UserDatabaseService(databasePathProvider: () async => databasePath);
    final reopened = await service.open();
    expect((await reopened.query('preserved_records')).single['value'], 'kept');
    expect((await reopened.query('learning_downloaded_books')), isEmpty);
    await service.close();
    await directory.delete(recursive: true);
  });

  test('schema 11 adds notifications without losing downloaded-book metadata',
      () async {
    final directory =
        await Directory.systemTemp.createTemp('eden_learning_migration_');
    final databasePath = path.join(directory.path, 'eden_user_data.db');
    final legacy = await openDatabase(
      databasePath,
      version: 11,
      onCreate: (database, version) async {
        await database.execute(
          'CREATE TABLE learning_downloaded_books ('
          'book_id INTEGER PRIMARY KEY, book_json TEXT NOT NULL, '
          'local_pdf_path TEXT NOT NULL, downloaded_at INTEGER NOT NULL, '
          'last_opened_at INTEGER, open_count INTEGER NOT NULL DEFAULT 0)',
        );
        await database.insert('learning_downloaded_books', {
          'book_id': 42,
          'book_json': '{"id":42}',
          'local_pdf_path': r'C:\eden\books\42.pdf',
          'downloaded_at': 123,
          'open_count': 2,
        });
      },
    );
    await legacy.close();

    final service =
        UserDatabaseService(databasePathProvider: () async => databasePath);
    final database = await service.open();
    expect(
      (await database.query('learning_downloaded_books')).single['book_id'],
      42,
    );
    expect(
      await database.query('learning_book_notifications'),
      isEmpty,
    );
    await service.close();
    await directory.delete(recursive: true);
  });
}
