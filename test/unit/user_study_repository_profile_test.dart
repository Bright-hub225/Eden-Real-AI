import 'package:eden_bible/core/database/database_models.dart';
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
    await database.execute(
        'CREATE TABLE reading_progress (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER, last_opened_at INTEGER NOT NULL)');
    await database.execute(
        'CREATE TABLE bookmarks (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER NOT NULL, created_at INTEGER NOT NULL)');
    await database.execute(
        'CREATE TABLE highlights (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER NOT NULL, color TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)');
    await database.execute(
        'CREATE TABLE notes (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER NOT NULL, body TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)');
    await database.insert('reading_progress', {
      'user_id': 'user-a',
      'book': 'John',
      'chapter': 3,
      'verse': 16,
      'last_opened_at': 10
    });
    await database.insert('reading_progress', {
      'user_id': 'user-b',
      'book': 'Romans',
      'chapter': 5,
      'verse': 8,
      'last_opened_at': 20
    });
    await database.insert('bookmarks', {
      'user_id': 'user-a',
      'book': 'John',
      'chapter': 3,
      'verse': 16,
      'created_at': 1
    });
    await database.insert('bookmarks', {
      'user_id': 'user-b',
      'book': 'Romans',
      'chapter': 5,
      'verse': 8,
      'created_at': 2
    });
    for (final userId in const ['user-a', 'user-b']) {
      await database.insert('highlights', {
        'user_id': userId,
        'book': 'John',
        'chapter': 3,
        'verse': 16,
        'color': 'blue',
        'created_at': 1,
        'updated_at': 1
      });
      await database.insert('notes', {
        'user_id': userId,
        'book': 'John',
        'chapter': 3,
        'verse': 16,
        'body': userId,
        'created_at': 1,
        'updated_at': 1
      });
    }
  });

  tearDown(() => database.close());

  test('summary and latest progress are isolated by user id', () async {
    final userA = UserStudyRepository(UserDatabaseService(),
        userId: 'user-a', databaseOpener: () async => database);
    final userB = UserStudyRepository(UserDatabaseService(),
        userId: 'user-b', databaseOpener: () async => database);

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

  test('saveNote persists the selected verse and note body', () async {
    final repository = UserStudyRepository(
      UserDatabaseService(),
      userId: 'user-a',
      databaseOpener: () async => database,
    );

    final noteId = await repository.saveNote(
      verse: const BibleVerse(
        book: 'John',
        chapter: 3,
        verse: 16,
        text: 'For God so loved the world',
      ),
      body: 'A new study note',
    );
    final rows =
        await database.query('notes', where: 'id = ?', whereArgs: [noteId]);

    expect(rows, hasLength(1));
    expect(rows.single['user_id'], 'user-a');
    expect(rows.single['book'], 'John');
    expect(rows.single['chapter'], 3);
    expect(rows.single['verse'], 16);
    expect(rows.single['body'], 'A new study note');
  });

  test('saved highlight colors are retrievable only for their account',
      () async {
    final userA = UserStudyRepository(
      UserDatabaseService(),
      userId: 'user-a',
      databaseOpener: () async => database,
    );
    final userB = UserStudyRepository(
      UserDatabaseService(),
      userId: 'user-b',
      databaseOpener: () async => database,
    );
    await userA.saveHighlight(
      verse: const BibleVerse(
        book: 'John',
        chapter: 3,
        verse: 17,
        text: 'For God sent not his Son',
      ),
      color: 'pink',
    );

    final highlightsA = await userA.highlights(book: 'John', chapter: 3);
    final highlightsB = await userB.highlights(book: 'John', chapter: 3);

    expect(
      highlightsA.singleWhere((highlight) => highlight.verse == 17).color,
      'pink',
    );
    expect(highlightsA, hasLength(2));
    expect(highlightsB, hasLength(1));
    expect(highlightsB.single.color, 'blue');
  });

  test("removeHighlight deletes only the current user's verse highlight",
      () async {
    final userA = UserStudyRepository(
      UserDatabaseService(),
      userId: 'user-a',
      databaseOpener: () async => database,
    );
    final userB = UserStudyRepository(
      UserDatabaseService(),
      userId: 'user-b',
      databaseOpener: () async => database,
    );
    const verse = BibleVerse(
      book: 'John',
      chapter: 3,
      verse: 16,
      text: 'For God so loved the world',
    );

    expect(await userA.removeHighlight(verse: verse), isTrue);
    expect(await userA.highlights(book: 'John', chapter: 3), isEmpty);
    expect(
      (await userB.highlights(book: 'John', chapter: 3)).single.verse,
      16,
    );
    expect(await userA.removeHighlight(verse: verse), isFalse);
  });

  test('study records respect account, search, and inclusive date filters',
      () async {
    final date = DateTime(2026, 5, 4);
    final timestamp =
        date.add(const Duration(hours: 12)).millisecondsSinceEpoch;
    await database.insert('bookmarks', {
      'user_id': 'user-a',
      'book': 'Acts',
      'chapter': 2,
      'verse': 1,
      'created_at': timestamp,
    });
    await database.insert('bookmarks', {
      'user_id': 'user-b',
      'book': 'Romans',
      'chapter': 8,
      'verse': 28,
      'created_at': timestamp,
    });
    await database.insert('notes', {
      'user_id': 'user-a',
      'book': 'John',
      'chapter': 3,
      'verse': 16,
      'body': 'A covenant promise',
      'created_at': timestamp,
      'updated_at': timestamp,
    });
    await database.insert('notes', {
      'user_id': 'user-a',
      'book': 'John',
      'chapter': 3,
      'verse': 17,
      'body': 'A note from another day',
      'created_at': timestamp + const Duration(days: 1).inMilliseconds,
      'updated_at': timestamp + const Duration(days: 1).inMilliseconds,
    });

    final userA = UserStudyRepository(
      UserDatabaseService(),
      userId: 'user-a',
      databaseOpener: () async => database,
    );
    final userB = UserStudyRepository(
      UserDatabaseService(),
      userId: 'user-b',
      databaseOpener: () async => database,
    );

    final bookmarks = await userA.records(
      type: UserStudyRecordType.bookmark,
      query: 'Acts 2:1',
      fromDate: date,
      throughDate: date,
    );
    final notes = await userA.records(
      type: UserStudyRecordType.note,
      query: 'covenant',
      fromDate: date,
      throughDate: date,
    );
    final otherUserBookmarks = await userB.records(
      type: UserStudyRecordType.bookmark,
      query: 'Acts 2:1',
      fromDate: date,
      throughDate: date,
    );

    expect(bookmarks, hasLength(1));
    expect(bookmarks.single.book, 'Acts');
    expect(bookmarks.single.recordedAt,
        DateTime.fromMillisecondsSinceEpoch(timestamp));
    expect(notes, hasLength(1));
    expect(notes.single.content, 'A covenant promise');
    expect(otherUserBookmarks, isEmpty);
  });
}
