import 'dart:io';

import 'package:eden_bible/core/database/user_database_service.dart';
import 'package:eden_bible/features/reading_plans/data/reading_plan_repository.dart';
import 'package:eden_bible/features/reading_plans/domain/reading_plan_models.dart';
import 'package:eden_bible/features/reading_plans/domain/reading_schedule_engine.dart';
import 'package:eden_bible/features/study/data/user_study_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory directory;
  late String databasePath;
  late UserDatabaseService service;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('eden_reading_plans_');
    databasePath = path.join(directory.path, UserDatabaseService.databaseName);
    service =
        UserDatabaseService(databasePathProvider: () async => databasePath);
  });

  tearDown(() async {
    await service.close();
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  });

  test('activation persists the schedule and preferences for an app restart',
      () async {
    final schedule = _createSchedule();
    final configuration = ReadingPlanConfiguration(
      startDate: schedule.startDate,
      preferences: const ReadingPlanPreferences(
        dailyReminderEnabled: true,
        reminderHour: 19,
        reminderMinute: 45,
        adaptiveSchedulingEnabled: true,
        readingAheadEnabled: true,
      ),
    );
    final repository = ReadingPlanRepository(service, userId: 'user-1');

    final created = await repository.activate(
      schedule,
      configuration: configuration,
    );
    expect(created.status, ReadingJourneyStatus.active);
    expect(created.completedChapterCount, 0);

    await service.close();
    service =
        UserDatabaseService(databasePathProvider: () async => databasePath);
    final reopened = ReadingPlanRepository(service, userId: 'user-1');
    final loaded = await reopened.loadActiveJourney();

    expect(loaded, isNotNull);
    expect(loaded!.id, created.id);
    expect(loaded.duration, schedule.duration);
    expect(loaded.arrangement, schedule.arrangement);
    expect(loaded.startDate, schedule.startDate);
    expect(loaded.expectedCompletionDate, schedule.expectedCompletionDate);
    expect(loaded.days, hasLength(schedule.days.length));
    expect(
      loaded.days.expand((day) => day.chapters),
      hasLength(1189),
    );
    expect(loaded.preferences.dailyReminderEnabled, isTrue);
    expect(loaded.preferences.reminderHour, 19);
    expect(loaded.preferences.reminderMinute, 45);
    expect(loaded.preferences.adaptiveSchedulingEnabled, isTrue);
    expect(loaded.preferences.readingAheadEnabled, isTrue);
    expect(
      await ReadingPlanRepository(service, userId: 'other-user')
          .loadActiveJourney(),
      isNull,
    );
  });

  test('pause resume and archive preserve journey assignments', () async {
    final repository = ReadingPlanRepository(service, userId: 'user-1');
    final schedule = _createSchedule();
    final journey = await repository.activate(
      schedule,
      configuration: ReadingPlanConfiguration(startDate: schedule.startDate),
    );

    final paused = await repository.pauseJourney(journey.id);
    expect(paused.status, ReadingJourneyStatus.paused);
    expect(await repository.loadActiveJourney(), isNull);

    final resumed = await repository.resumeJourney(journey.id);
    expect(resumed.status, ReadingJourneyStatus.active);
    expect((await repository.loadActiveJourney())!.id, journey.id);

    final archived = await repository.archiveJourney(journey.id);
    expect(archived.status, ReadingJourneyStatus.cancelled);
    expect(
      (await repository.loadJourneyHistory())
          .singleWhere((item) => item.id == journey.id)
          .status,
      ReadingJourneyStatus.cancelled,
    );
  });

  test('only one complete-Bible journey can be active per user', () async {
    final repository = ReadingPlanRepository(service, userId: 'user-1');
    final schedule = _createSchedule();
    final configuration = ReadingPlanConfiguration(
      startDate: schedule.startDate,
    );

    await repository.activate(schedule, configuration: configuration);

    await expectLater(
      repository.activate(schedule, configuration: configuration),
      throwsA(isA<ActiveReadingJourneyExistsException>()),
    );
    expect(await repository.loadActiveJourney(), isNotNull);

    final otherUserRepository =
        ReadingPlanRepository(service, userId: 'user-2');
    await otherUserRepository.activate(
      schedule,
      configuration: configuration,
    );
    expect(await otherUserRepository.loadActiveJourney(), isNotNull);
  });

  test('chapter openings and explicit completions are separate records',
      () async {
    final repository = ReadingPlanRepository(service, userId: 'user-1');
    final schedule = _createSchedule();
    final journey = await repository.activate(
      schedule,
      configuration: ReadingPlanConfiguration(startDate: schedule.startDate),
    );
    final firstChapter = schedule.days.first.chapters.first;
    final openedAt = DateTime(2025, 1, 2, 8);

    await repository.recordChapterOpened(ChapterOpeningRecord(
      journeyId: journey.id,
      bookOrder: firstChapter.bookOrder,
      chapterNumber: firstChapter.chapterNumber,
      openedAt: openedAt,
    ));
    await repository.recordChapterOpened(ChapterOpeningRecord(
      journeyId: journey.id,
      bookOrder: firstChapter.bookOrder,
      chapterNumber: firstChapter.chapterNumber,
      openedAt: openedAt.add(const Duration(minutes: 5)),
    ));
    expect(await repository.loadChapterOpenings(journey.id), hasLength(1));
    expect(await repository.loadChapterCompletions(journey.id), isEmpty);
    expect(
      (await repository.loadActiveJourney())!.completedChapterCount,
      0,
    );

    await repository.confirmChapterCompleted(ChapterCompletionRecord(
      journeyId: journey.id,
      bookOrder: firstChapter.bookOrder,
      chapterNumber: firstChapter.chapterNumber,
      completedAt: DateTime(2025, 1, 2, 8, 30),
    ));
    await repository.confirmChapterCompleted(ChapterCompletionRecord(
      journeyId: journey.id,
      bookOrder: firstChapter.bookOrder,
      chapterNumber: firstChapter.chapterNumber,
      completedAt: DateTime(2025, 1, 2, 9),
    ));

    expect(await repository.loadChapterOpenings(journey.id), hasLength(1));
    expect(await repository.loadChapterCompletions(journey.id), hasLength(1));
    expect(
      (await repository.loadActiveJourney())!.completedChapterCount,
      1,
    );

    final replacement = _createSchedule(startDate: DateTime(2025, 1, 3));
    await repository.replaceSchedulePreservingProgress(
      journeyId: journey.id,
      schedule: replacement,
    );
    final rescheduledJourney = (await repository.loadActiveJourney())!;
    expect(rescheduledJourney.startDate, DateTime(2025, 1, 3));
    expect(rescheduledJourney.days, hasLength(replacement.days.length));
    expect(rescheduledJourney.completedChapterCount, 1);
    expect(
      (await repository.loadChapterOpenings(journey.id)).single.openedAt,
      openedAt.toUtc(),
    );
    expect(
      (await repository.loadChapterCompletions(journey.id)).single.completedAt,
      DateTime(2025, 1, 2, 8, 30).toUtc(),
    );
  });

  test('foreign keys are enforced, survive reopen, and cascade by journey',
      () async {
    var database = await service.open();
    expect(
      Sqflite.firstIntValue(await database.rawQuery('PRAGMA foreign_keys')),
      1,
    );
    await database.insert('profile_cache', {
      'user_id': 'user-1',
      'display_name': 'Existing user',
    });

    final repository = ReadingPlanRepository(service, userId: 'user-1');
    final schedule = _createSchedule();
    final journey = await repository.activate(
      schedule,
      configuration: ReadingPlanConfiguration(startDate: schedule.startDate),
    );
    await expectLater(
      database.insert('reading_plan_preferences', {
        'journey_id': 'missing-journey',
      }),
      throwsA(isA<DatabaseException>()),
    );

    final chapter = schedule.days.first.chapters.first;
    await repository.recordChapterOpened(ChapterOpeningRecord(
      journeyId: journey.id,
      bookOrder: chapter.bookOrder,
      chapterNumber: chapter.chapterNumber,
      openedAt: DateTime(2025, 1, 2),
    ));
    await repository.confirmChapterCompleted(ChapterCompletionRecord(
      journeyId: journey.id,
      bookOrder: chapter.bookOrder,
      chapterNumber: chapter.chapterNumber,
      completedAt: DateTime(2025, 1, 2, 1),
    ));
    expect(await repository.loadChapterOpenings(journey.id), hasLength(1));
    expect(await repository.loadChapterCompletions(journey.id), hasLength(1));

    await service.close();
    service =
        UserDatabaseService(databasePathProvider: () async => databasePath);
    database = await service.open();
    expect(
      Sqflite.firstIntValue(await database.rawQuery('PRAGMA foreign_keys')),
      1,
    );
    expect(
      (await database.query('profile_cache')).single['display_name'],
      'Existing user',
    );
    expect(await repository.loadChapterOpenings(journey.id), hasLength(1));
    expect(await repository.loadChapterCompletions(journey.id), hasLength(1));

    await database.delete(
      'reading_plan_journeys',
      where: 'journey_id = ?',
      whereArgs: [journey.id],
    );
    for (final table in [
      'reading_plan_preferences',
      'reading_plan_days',
      'reading_plan_chapters',
      'reading_plan_chapter_openings',
      'reading_plan_chapter_completions',
    ]) {
      expect(await database.query(table), isEmpty, reason: '$table cascades');
    }
    expect(
      (await database.query('profile_cache')).single['display_name'],
      'Existing user',
    );
  });

  test('progress history reads are scoped to the owning user', () async {
    final schedule = _createSchedule();
    final configuration =
        ReadingPlanConfiguration(startDate: schedule.startDate);
    final userA = ReadingPlanRepository(service, userId: 'user-a');
    final userB = ReadingPlanRepository(service, userId: 'user-b');
    final journeyA =
        await userA.activate(schedule, configuration: configuration);
    final journeyB =
        await userB.activate(schedule, configuration: configuration);
    final chapter = schedule.days.first.chapters.first;

    await userA.recordChapterOpened(ChapterOpeningRecord(
      journeyId: journeyA.id,
      bookOrder: chapter.bookOrder,
      chapterNumber: chapter.chapterNumber,
      openedAt: DateTime(2025, 1, 2),
    ));
    await userA.confirmChapterCompleted(ChapterCompletionRecord(
      journeyId: journeyA.id,
      bookOrder: chapter.bookOrder,
      chapterNumber: chapter.chapterNumber,
      completedAt: DateTime(2025, 1, 2, 1),
    ));
    await userB.recordChapterOpened(ChapterOpeningRecord(
      journeyId: journeyB.id,
      bookOrder: chapter.bookOrder,
      chapterNumber: chapter.chapterNumber,
      openedAt: DateTime(2025, 1, 3),
    ));
    await userB.confirmChapterCompleted(ChapterCompletionRecord(
      journeyId: journeyB.id,
      bookOrder: chapter.bookOrder,
      chapterNumber: chapter.chapterNumber,
      completedAt: DateTime(2025, 1, 3, 1),
    ));

    expect(await userA.loadChapterOpenings(journeyA.id), hasLength(1));
    expect(await userA.loadChapterCompletions(journeyA.id), hasLength(1));
    expect(await userA.loadChapterOpenings(journeyB.id), isEmpty);
    expect(await userA.loadChapterCompletions(journeyB.id), isEmpty);
    expect(await userA.loadChapterOpenings('unknown-journey'), isEmpty);
    expect(await userA.loadChapterCompletions('unknown-journey'), isEmpty);
    expect(await userB.loadChapterOpenings(journeyB.id), hasLength(1));
    expect(await userB.loadChapterCompletions(journeyB.id), hasLength(1));

    final database = await service.open();
    expect(
      await database.query('reading_plan_chapter_openings'),
      hasLength(2),
    );
    expect(
      await database.query('reading_plan_chapter_completions'),
      hasLength(2),
    );
  });

  test('version 7 user data and legacy reading plans survive migration',
      () async {
    final legacyPath = path.join(directory.path, 'legacy_user_data.db');
    final legacy = await databaseFactory.openDatabase(
      legacyPath,
      options: OpenDatabaseOptions(
        version: 7,
        onCreate: (database, version) async {
          await database.execute(
            'CREATE TABLE protected_user_record '
            '(id INTEGER PRIMARY KEY, value TEXT NOT NULL)',
          );
          await database.insert('protected_user_record', {'value': 'keep'});
          await database.execute(
            'CREATE TABLE reading_plans ('
            'id INTEGER PRIMARY KEY, user_id TEXT, title TEXT NOT NULL, '
            'started_at INTEGER NOT NULL, status TEXT NOT NULL)',
          );
          await database.execute(
            'CREATE TABLE reading_plan_progress ('
            'id INTEGER PRIMARY KEY, user_id TEXT, plan_id INTEGER NOT NULL, '
            'day_number INTEGER NOT NULL, completed_at INTEGER)',
          );
          await database.insert('reading_plans', {
            'id': 42,
            'user_id': 'user-1',
            'title': 'Legacy plan',
            'started_at': 123,
            'status': 'active',
          });
          await database.insert('reading_plan_progress', {
            'id': 7,
            'user_id': 'user-1',
            'plan_id': 42,
            'day_number': 3,
            'completed_at': 456,
          });
        },
      ),
    );
    await legacy.close();

    final migratedService =
        UserDatabaseService(databasePathProvider: () async => legacyPath);
    addTearDown(migratedService.close);
    final migratedDatabase = await migratedService.open();
    expect(
      (await migratedDatabase.query('protected_user_record')).single['value'],
      'keep',
    );
    expect(
      (await migratedDatabase.query('reading_plans')).single['title'],
      'Legacy plan',
    );
    expect(
      (await migratedDatabase.query('reading_plan_progress'))
          .single['completed_at'],
      456,
    );
    expect(
      (await migratedDatabase.query('sqlite_master',
              columns: ['name'],
              where: 'type = ? AND name = ?',
              whereArgs: ['table', 'reading_plan_journeys']))
          .isNotEmpty,
      isTrue,
    );
    expect(
      Sqflite.firstIntValue(
          await migratedDatabase.rawQuery('PRAGMA user_version')),
      UserDatabaseService.version,
    );
  });

  test('version 8 progress records survive the journey-scoped migration',
      () async {
    final legacyPath = path.join(directory.path, 'version_8_user_data.db');
    final legacy = await databaseFactory.openDatabase(
      legacyPath,
      options: OpenDatabaseOptions(
        version: 8,
        onCreate: (database, version) async {
          await database.execute('PRAGMA foreign_keys = ON');
          await database.execute(
            'CREATE TABLE reading_plan_journeys '
            '(journey_id TEXT PRIMARY KEY NOT NULL)',
          );
          await database.execute(
            'CREATE TABLE reading_plan_chapters ('
            'journey_id TEXT NOT NULL, book_order INTEGER NOT NULL, '
            'chapter_number INTEGER NOT NULL, PRIMARY KEY '
            '(journey_id, book_order, chapter_number), '
            'FOREIGN KEY(journey_id) REFERENCES '
            'reading_plan_journeys(journey_id))',
          );
          await database.execute(
            'CREATE TABLE reading_plan_chapter_openings ('
            'id INTEGER PRIMARY KEY AUTOINCREMENT, journey_id TEXT NOT NULL, '
            'book_order INTEGER NOT NULL, chapter_number INTEGER NOT NULL, '
            'opened_at INTEGER NOT NULL, '
            'FOREIGN KEY(journey_id, book_order, chapter_number) REFERENCES '
            'reading_plan_chapters(journey_id, book_order, chapter_number) '
            'ON DELETE CASCADE)',
          );
          await database.execute(
            'CREATE TABLE reading_plan_chapter_completions ('
            'journey_id TEXT NOT NULL, book_order INTEGER NOT NULL, '
            'chapter_number INTEGER NOT NULL, completed_at INTEGER NOT NULL, '
            'PRIMARY KEY(journey_id, book_order, chapter_number), '
            'FOREIGN KEY(journey_id, book_order, chapter_number) REFERENCES '
            'reading_plan_chapters(journey_id, book_order, chapter_number) '
            'ON DELETE CASCADE)',
          );
          await database.insert('reading_plan_journeys', {
            'journey_id': 'journey-1',
          });
          await database.insert('reading_plan_chapters', {
            'journey_id': 'journey-1',
            'book_order': 1,
            'chapter_number': 1,
          });
          await database.insert('reading_plan_chapter_openings', {
            'journey_id': 'journey-1',
            'book_order': 1,
            'chapter_number': 1,
            'opened_at': 10,
          });
          await database.insert('reading_plan_chapter_completions', {
            'journey_id': 'journey-1',
            'book_order': 1,
            'chapter_number': 1,
            'completed_at': 20,
          });
        },
      ),
    );
    await legacy.close();

    final migratedService =
        UserDatabaseService(databasePathProvider: () async => legacyPath);
    addTearDown(migratedService.close);
    final migratedDatabase = await migratedService.open();
    expect(
      (await migratedDatabase.query('reading_plan_chapter_openings'))
          .single['opened_at'],
      10,
    );
    expect(
      (await migratedDatabase.query('reading_plan_chapter_completions'))
          .single['completed_at'],
      20,
    );
    expect(
      (await migratedDatabase.rawQuery(
        'PRAGMA foreign_key_list(reading_plan_chapter_completions)',
      ))
          .map((row) => row['table'])
          .toSet(),
      {'reading_plan_journeys'},
    );
  });

  test('representative version 8 data survives migration and a later reopen',
      () async {
    var database = await service.open();
    await _insertRepresentativeExistingData(database);
    await _rebuildProgressTablesAsVersion8(database);
    await database.execute('PRAGMA user_version = 8');

    final tables = [
      'profile_cache',
      'user_preferences',
      'reading_progress',
      'reading_history',
      'bookmarks',
      'highlights',
      'notes',
      'research_sessions',
      'research_session_items',
      'local_search_history',
      'reading_plans',
      'reading_plan_progress',
      'sync_queue',
      'ai_folders',
      'ai_conversations',
      'ai_messages',
      'reading_plan_journeys',
      'reading_plan_preferences',
      'reading_plan_days',
      'reading_plan_chapters',
      'reading_plan_chapter_openings',
      'reading_plan_chapter_completions',
    ];
    final expectedCounts = <String, int>{
      for (final table in tables) table: (await database.query(table)).length,
    };
    expect(
      Sqflite.firstIntValue(await database.rawQuery('PRAGMA foreign_keys')),
      1,
    );
    await service.close();

    service =
        UserDatabaseService(databasePathProvider: () async => databasePath);
    database = await service.open();
    expect(
      Sqflite.firstIntValue(await database.rawQuery('PRAGMA user_version')),
      UserDatabaseService.version,
    );
    for (final entry in expectedCounts.entries) {
      expect(
        await database.query(entry.key),
        hasLength(entry.value),
        reason: '${entry.key} records should survive the migration',
      );
    }
    expect(
      Sqflite.firstIntValue(await database.rawQuery('PRAGMA foreign_keys')),
      1,
    );
    expect(await database.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    for (final table in [
      'reading_plan_chapter_openings',
      'reading_plan_chapter_completions',
    ]) {
      expect(
        (await database.rawQuery('PRAGMA foreign_key_list($table)'))
            .map((row) => row['table'])
            .toSet(),
        {'reading_plan_journeys'},
      );
    }
    expect(
      (await database.query(
        'reading_plan_chapter_openings',
        where: 'journey_id = ?',
        whereArgs: ['journey-v8'],
      ))
          .single['id'],
      71,
    );
    expect(
      (await database.query(
        'reading_plan_chapter_completions',
        where: 'journey_id = ?',
        whereArgs: ['journey-v8'],
      ))
          .single['completed_at'],
      20250102,
    );

    final studySummary =
        await UserStudyRepository(service, userId: 'user-1').summary();
    expect(studySummary.progress?.book, 'John');
    expect(studySummary.bookmarkCount, 1);
    expect(studySummary.highlightCount, 1);
    expect(studySummary.noteCount, 1);
    final journeyRepository = ReadingPlanRepository(service, userId: 'user-1');
    expect(
      await journeyRepository.loadChapterOpenings('journey-v8'),
      hasLength(1),
    );
    expect(
      await journeyRepository.loadChapterCompletions('journey-v8'),
      hasLength(1),
    );

    await service.close();
    service =
        UserDatabaseService(databasePathProvider: () async => databasePath);
    database = await service.open();
    expect(
      Sqflite.firstIntValue(await database.rawQuery('PRAGMA user_version')),
      UserDatabaseService.version,
    );
    for (final entry in expectedCounts.entries) {
      expect(
        await database.query(entry.key),
        hasLength(entry.value),
        reason: '${entry.key} records should not duplicate on reopen',
      );
    }
    expect(await database.rawQuery('PRAGMA foreign_key_check'), isEmpty);
  });
}

Future<void> _insertRepresentativeExistingData(Database database) async {
  await database.insert('profile_cache', {
    'user_id': 'user-1',
    'display_name': 'Existing user',
    'email': 'user@example.test',
  });
  await database.insert('user_preferences', {
    'key': 'theme_mode',
    'value': 'dark',
    'updated_at': 10,
  });
  await database.insert('reading_progress', {
    'user_id': 'user-1',
    'book': 'John',
    'chapter': 3,
    'verse': 16,
    'last_opened_at': 10,
  });
  await database.insert('reading_history', {
    'user_id': 'user-1',
    'book': 'John',
    'chapter': 3,
    'verse': 16,
    'opened_at': 11,
  });
  await database.insert('bookmarks', {
    'user_id': 'user-1',
    'book': 'John',
    'chapter': 3,
    'verse': 16,
    'created_at': 12,
  });
  await database.insert('highlights', {
    'user_id': 'user-1',
    'book': 'John',
    'chapter': 3,
    'verse': 16,
    'color': 'blue',
    'created_at': 13,
    'updated_at': 14,
  });
  await database.insert('notes', {
    'user_id': 'user-1',
    'book': 'John',
    'chapter': 3,
    'verse': 16,
    'body': 'Existing note',
    'created_at': 15,
    'updated_at': 16,
  });
  await database.insert('research_sessions', {
    'id': 5,
    'user_id': 'user-1',
    'title': 'Existing research',
    'created_at': 17,
    'updated_at': 18,
  });
  await database.insert('research_session_items', {
    'id': 6,
    'user_id': 'user-1',
    'session_id': 5,
    'item_type': 'verse',
    'item_key': 'John.3.16',
    'content': 'Saved research item',
    'created_at': 19,
  });
  await database.insert('local_search_history', {
    'user_id': 'user-1',
    'query': 'grace',
    'searched_at': 20,
  });
  await database.insert('reading_plans', {
    'id': 41,
    'user_id': 'user-1',
    'title': 'Legacy plan',
    'started_at': 21,
    'status': 'active',
  });
  await database.insert('reading_plan_progress', {
    'id': 42,
    'user_id': 'user-1',
    'plan_id': 41,
    'day_number': 7,
    'completed_at': 22,
  });
  await database.insert('sync_queue', {
    'user_id': 'user-1',
    'entity_type': 'note',
    'entity_id': 'note-1',
    'operation': 'upsert',
    'payload': '{}',
    'created_at': 23,
  });
  await database.insert('ai_folders', {
    'id': 'folder-1',
    'user_id': 'user-1',
    'name': 'Saved',
    'created_at': 24,
    'updated_at': 25,
  });
  await database.insert('ai_conversations', {
    'id': 'conversation-1',
    'user_id': 'user-1',
    'title': 'Existing conversation',
    'mode': 'chat',
    'created_at': 26,
    'updated_at': 27,
    'folder_id': 'folder-1',
  });
  await database.insert('ai_messages', {
    'id': 'message-1',
    'user_id': 'user-1',
    'conversation_id': 'conversation-1',
    'role': 'user',
    'content': 'Existing message',
    'status': 'sent',
    'created_at': 28,
    'sequence_number': 1,
  });
  await database.insert('reading_plan_journeys', {
    'journey_id': 'journey-v8',
    'user_id': 'user-1',
    'duration_months': 12,
    'arrangement': 'canonical',
    'started_at': '2025-01-01',
    'expected_completion_at': '2026-01-01',
    'status': 'active',
    'total_chapters': 1189,
    'created_at': 29,
    'updated_at': 30,
  });
  await database.insert('reading_plan_preferences', {
    'journey_id': 'journey-v8',
  });
  await database.insert('reading_plan_days', {
    'journey_id': 'journey-v8',
    'day_number': 1,
    'reading_date': '2025-01-01',
    'estimated_verses': 31,
  });
  await database.insert('reading_plan_chapters', {
    'journey_id': 'journey-v8',
    'day_number': 1,
    'chapter_position': 0,
    'book_id': 'book-1',
    'book_order': 1,
    'book_name': 'Genesis',
    'chapter_number': 1,
    'verse_count': 31,
  });
  await database.insert('reading_plan_chapter_openings', {
    'id': 71,
    'journey_id': 'journey-v8',
    'book_order': 1,
    'chapter_number': 1,
    'opened_at': 20250101,
  });
  await database.insert('reading_plan_chapter_completions', {
    'journey_id': 'journey-v8',
    'book_order': 1,
    'chapter_number': 1,
    'completed_at': 20250102,
  });
}

Future<void> _rebuildProgressTablesAsVersion8(Database database) async {
  // The committed v8 schema is unavailable; this uses the known v8 child keys
  // from the existing migration fixture and current production table schemas.
  await database.execute('PRAGMA foreign_keys = OFF');
  await database.execute(
    'CREATE TABLE reading_plan_chapter_openings_v8 ('
    'id INTEGER PRIMARY KEY AUTOINCREMENT, journey_id TEXT NOT NULL, '
    'book_order INTEGER NOT NULL, chapter_number INTEGER NOT NULL, '
    'opened_at INTEGER NOT NULL, '
    'FOREIGN KEY(journey_id, book_order, chapter_number) '
    'REFERENCES reading_plan_chapters(journey_id, book_order, chapter_number) '
    'ON DELETE CASCADE)',
  );
  await database.execute(
    'INSERT INTO reading_plan_chapter_openings_v8 '
    '(id, journey_id, book_order, chapter_number, opened_at) '
    'SELECT id, journey_id, book_order, chapter_number, opened_at '
    'FROM reading_plan_chapter_openings',
  );
  await database.execute('DROP TABLE reading_plan_chapter_openings');
  await database.execute(
    'ALTER TABLE reading_plan_chapter_openings_v8 '
    'RENAME TO reading_plan_chapter_openings',
  );
  await database.execute(
    'CREATE INDEX idx_reading_plan_chapter_openings_journey '
    'ON reading_plan_chapter_openings(journey_id, opened_at)',
  );

  await database.execute(
    'CREATE TABLE reading_plan_chapter_completions_v8 ('
    'journey_id TEXT NOT NULL, book_order INTEGER NOT NULL, '
    'chapter_number INTEGER NOT NULL, completed_at INTEGER NOT NULL, '
    'PRIMARY KEY(journey_id, book_order, chapter_number), '
    'FOREIGN KEY(journey_id, book_order, chapter_number) '
    'REFERENCES reading_plan_chapters(journey_id, book_order, chapter_number) '
    'ON DELETE CASCADE)',
  );
  await database.execute(
    'INSERT INTO reading_plan_chapter_completions_v8 '
    '(journey_id, book_order, chapter_number, completed_at) '
    'SELECT journey_id, book_order, chapter_number, completed_at '
    'FROM reading_plan_chapter_completions',
  );
  await database.execute('DROP TABLE reading_plan_chapter_completions');
  await database.execute(
    'ALTER TABLE reading_plan_chapter_completions_v8 '
    'RENAME TO reading_plan_chapter_completions',
  );
  await database.execute(
    'CREATE INDEX idx_reading_plan_completions_journey '
    'ON reading_plan_chapter_completions(journey_id, completed_at)',
  );
  await database.execute('PRAGMA foreign_keys = ON');
}

ReadingPlanSchedule _createSchedule({DateTime? startDate}) =>
    const ReadingScheduleEngine().generate(
      duration: ReadingPlanDuration.twoMonths,
      arrangement: ReadingArrangement.balanced,
      startDate: startDate ?? DateTime(2025, 1, 1),
      canonicalChapters: _makeCatalog(),
    );

List<ReadingPlanChapter> _makeCatalog() => [
      for (var bookOrder = 1; bookOrder <= 66; bookOrder++)
        for (var chapter = 1; chapter <= (bookOrder == 1 ? 19 : 18); chapter++)
          ReadingPlanChapter(
            bookId: 'book-$bookOrder',
            bookOrder: bookOrder,
            bookName: 'Book $bookOrder',
            chapterNumber: chapter,
            verseCount: 10 + (bookOrder * 7 + chapter * 11) % 70,
          ),
    ];
