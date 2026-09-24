import 'package:eden_bible/core/database/user_database_service.dart';
import 'package:eden_bible/features/study/data/user_study_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database database;

  setUp(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    database = await databaseFactory.openDatabase(inMemoryDatabasePath);
    await database.execute('CREATE TABLE reading_progress (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER, last_opened_at INTEGER NOT NULL)');
    await database.execute('CREATE TABLE bookmarks (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER NOT NULL, created_at INTEGER NOT NULL)');
    await database.execute('CREATE TABLE highlights (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER NOT NULL, color TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)');
    await database.execute('CREATE TABLE notes (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER NOT NULL, body TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)');
    await database.insert('reading_progress', {'user_id': 'user-a', 'book': 'John', 'chapter': 3, 'verse': 16, 'last_opened_at': 10});
    await database.insert('reading_progress', {'user_id': 'user-b', 'book': 'Romans', 'chapter': 5, 'verse': 8, 'last_opened_at': 20});
    await database.insert('bookmarks', {'user_id': 'user-a', 'book': 'John', 'chapter': 3, 'verse': 16, 'created_at': 1});
    await database.insert('bookmarks', {'user_id': 'user-b', 'book': 'Romans', 'chapter': 5, 'verse': 8, 'created_at': 2});
    for (final userId in const ['user-a', 'user-b']) {
      await database.insert('highlights', {'user_id': userId, 'book': 'John', 'chapter': 3, 'verse': 16, 'color': 'blue', 'created_at': 1, 'updated_at': 1});
      await database.insert('notes', {'user_id': userId, 'book': 'John', 'chapter': 3, 'verse': 16, 'body': userId, 'created_at': 1, 'updated_at': 1});
    }
  });

  tearDown(() => database.close());

  test('summary and latest progress are isolated by user id', () async {
    final userA = UserStudyRepository(UserDatabaseService(), userId: 'user-a', databaseOpener: () async => database);
    final userB = UserStudyRepository(UserDatabaseService(), userId: 'user-b', databaseOpener: () async => database);

    final summaryA = await userA.summary();
    final summaryB = await userB.summary();

    expect(summaryA.bookmarkCount, 1);
    expect(summaryA.highlightCount, 1);
    expect(summaryA.noteCount, 1);
    expect(summaryA.progress?.book, 'John');
    expect(summaryB.bookmarkCount, 1);
    expect(summaryB.highlightCount, 1);
    expect(summaryB.noteCount, 1);
    expect(summaryB.progress?.book, 'Romans');
  });
}