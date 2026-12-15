import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

class UserDatabaseService {
  static const databaseName = 'eden_user_data.db';
  static const version = 12;

  UserDatabaseService({this.databasePathProvider});

  final Future<String> Function()? databasePathProvider;

  Database? _database;

  Future<Database> open() async {
    if (_database != null && _database!.isOpen) return _database!;
    final databasePath = databasePathProvider != null
        ? await databasePathProvider!()
        : path.join(
            (await getApplicationDocumentsDirectory()).path,
            databaseName,
          );
    _database = await openDatabase(
      databasePath,
      version: version,
      onConfigure: (database) async {
        await database.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _createSchema,
      onUpgrade: _upgradeSchema,
    );
    return _database!;
  }

  Future<void> close() async {
    await _database?.close();
    _database = null;
  }

  Future<void> _createSchema(Database database, int version) async {
    await database.execute(
        'CREATE TABLE profile_cache (user_id TEXT PRIMARY KEY, display_name TEXT, avatar_url TEXT, role TEXT NOT NULL DEFAULT "user", account_status TEXT NOT NULL DEFAULT "active", email TEXT, created_at INTEGER, updated_at INTEGER, last_seen_at INTEGER)');
    await database.execute(
        'CREATE TABLE user_preferences (key TEXT PRIMARY KEY, value TEXT NOT NULL, updated_at INTEGER NOT NULL)');
    await database.execute(
        'CREATE TABLE reading_progress (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER, last_opened_at INTEGER NOT NULL, UNIQUE(user_id, book, chapter))');
    await database.execute(
        'CREATE TABLE reading_history (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER, opened_at INTEGER NOT NULL)');
    await database.execute(
        'CREATE TABLE bookmarks (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER NOT NULL, created_at INTEGER NOT NULL, UNIQUE(user_id, book, chapter, verse))');
    await database.execute(
        'CREATE TABLE highlights (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER NOT NULL, color TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, UNIQUE(user_id, book, chapter, verse))');
    await database.execute(
        'CREATE TABLE notes (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER NOT NULL, body TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)');
    await database.execute(
        'CREATE TABLE research_sessions (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, title TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)');
    await database.execute(
        'CREATE TABLE research_session_items (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, session_id INTEGER NOT NULL, item_type TEXT NOT NULL, item_key TEXT NOT NULL, content TEXT NOT NULL, created_at INTEGER NOT NULL, FOREIGN KEY(session_id) REFERENCES research_sessions(id) ON DELETE CASCADE)');
    await database.execute(
        'CREATE TABLE local_search_history (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, query TEXT NOT NULL, searched_at INTEGER NOT NULL)');
    await database.execute(
        'CREATE TABLE reading_plans (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, title TEXT NOT NULL, started_at INTEGER NOT NULL, status TEXT NOT NULL)');
    await database.execute(
        'CREATE TABLE reading_plan_progress (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, plan_id INTEGER NOT NULL, day_number INTEGER NOT NULL, completed_at INTEGER, FOREIGN KEY(plan_id) REFERENCES reading_plans(id) ON DELETE CASCADE, UNIQUE(user_id, plan_id, day_number))');
    await database.execute(
        'CREATE TABLE sync_queue (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, entity_type TEXT NOT NULL, entity_id TEXT NOT NULL, operation TEXT NOT NULL, payload TEXT NOT NULL, created_at INTEGER NOT NULL, retry_count INTEGER NOT NULL DEFAULT 0)');
    await database.execute(
        'CREATE INDEX idx_reading_history_opened_at ON reading_history(opened_at DESC)');
    await database
        .execute('CREATE INDEX idx_notes_verse ON notes(book, chapter, verse)');
    await database.execute(
        'CREATE INDEX idx_sync_queue_created_at ON sync_queue(created_at)');
    await _createAiTables(database);
    await _createReadingJourneySchema(database);
    await _createLearningCenterSchema(database);
    await _createLearningBookNotificationSchema(database);
  }

  Future<void> _upgradeSchema(
      Database database, int oldVersion, int newVersion) async {
    if (oldVersion < 2) await _createAiTables(database);
    if (oldVersion < 3) {
      await database.execute(
          'CREATE TABLE IF NOT EXISTS user_preferences (key TEXT PRIMARY KEY, value TEXT NOT NULL, updated_at INTEGER NOT NULL)');
    }
    if (oldVersion < 4) {
      await _rebuildReadingProgress(database);
      await _rebuildBookmarks(database);
      await _rebuildHighlights(database);
      await _rebuildReadingPlanTables(database);
      for (final table in const [
        'reading_history',
        'notes',
        'research_sessions',
        'research_session_items',
        'local_search_history',
        'sync_queue'
      ]) {
        await database.execute('ALTER TABLE $table ADD COLUMN user_id TEXT');
      }
      await database
          .execute('ALTER TABLE ai_conversations ADD COLUMN user_id TEXT');
      await database.execute('ALTER TABLE ai_messages ADD COLUMN user_id TEXT');
      await _createAiTables(database);
    }
    if (oldVersion < 5) {
      await database.execute(
          'CREATE TABLE IF NOT EXISTS profile_cache (user_id TEXT PRIMARY KEY, display_name TEXT, avatar_url TEXT, role TEXT NOT NULL DEFAULT "user", account_status TEXT NOT NULL DEFAULT "active", email TEXT, created_at INTEGER, updated_at INTEGER, last_seen_at INTEGER)');
    }
    if (oldVersion < 6) {
      await _createAiFolderTables(database);
      await database.execute(
          'CREATE INDEX IF NOT EXISTS idx_ai_conversations_folder ON ai_conversations(user_id, folder_id, archived_at, updated_at DESC)');
    }
    if (oldVersion < 7) {
      final columns = await database.rawQuery('PRAGMA table_info(ai_messages)');
      if (!columns.any((column) => column['name'] == 'sequence_number')) {
        await database.execute(
            'ALTER TABLE ai_messages ADD COLUMN sequence_number INTEGER');
      }
      await database.execute(
          'CREATE INDEX IF NOT EXISTS idx_ai_messages_sequence ON ai_messages(user_id, conversation_id, sequence_number, created_at)');
    }
    if (oldVersion < 8) await _createReadingJourneySchema(database);
    if (oldVersion >= 8 && oldVersion < 9) {
      await _migrateReadingJourneyProgressReferences(database);
    }
    if (oldVersion < 10) {
      await _upgradeReadingJourneyLifecycle(database);
    }
    if (oldVersion < 11) await _createLearningCenterSchema(database);
    if (oldVersion < 12) {
      await _createLearningBookNotificationSchema(database);
    }
  }

  Future<void> _createLearningCenterSchema(Database database) async {
    await database.execute(
      'CREATE TABLE IF NOT EXISTS learning_catalog_snapshots ('
      'cache_key TEXT PRIMARY KEY NOT NULL, schema_version TEXT NOT NULL, '
      'refreshed_at INTEGER NOT NULL, pagination_json TEXT NOT NULL, '
      'categories_json TEXT NOT NULL)',
    );
    await database.execute(
      'CREATE TABLE IF NOT EXISTS learning_catalog_books ('
      'cache_key TEXT NOT NULL, book_id INTEGER NOT NULL, '
      'position INTEGER NOT NULL, book_json TEXT NOT NULL, '
      'PRIMARY KEY(cache_key, book_id), '
      'FOREIGN KEY(cache_key) REFERENCES learning_catalog_snapshots(cache_key) '
      'ON DELETE CASCADE)',
    );
    await database.execute(
      'CREATE INDEX IF NOT EXISTS idx_learning_catalog_books_position '
      'ON learning_catalog_books(cache_key, position)',
    );
    await database.execute(
      'CREATE TABLE IF NOT EXISTS learning_downloaded_books ('
      'book_id INTEGER PRIMARY KEY NOT NULL, book_json TEXT NOT NULL, '
      'local_pdf_path TEXT NOT NULL, downloaded_at INTEGER NOT NULL, '
      'last_opened_at INTEGER, open_count INTEGER NOT NULL DEFAULT 0)',
    );
    await database.execute(
      'CREATE INDEX IF NOT EXISTS idx_learning_downloaded_books_recent '
      'ON learning_downloaded_books(downloaded_at DESC)',
    );
  }

  Future<void> _createLearningBookNotificationSchema(
    Database database,
  ) async {
    await database.execute(
      'CREATE TABLE IF NOT EXISTS learning_book_notification_state ('
      'id INTEGER PRIMARY KEY CHECK(id = 1), baseline_at INTEGER NOT NULL)',
    );
    await database.execute(
      'CREATE TABLE IF NOT EXISTS learning_book_notification_seen ('
      'book_id INTEGER PRIMARY KEY NOT NULL, first_seen_at INTEGER NOT NULL, '
      'publication_date INTEGER)',
    );
    await database.execute(
      'CREATE TABLE IF NOT EXISTS learning_book_notifications ('
      'book_id INTEGER PRIMARY KEY NOT NULL, book_json TEXT NOT NULL, '
      'notified_at INTEGER NOT NULL, is_read INTEGER NOT NULL DEFAULT 0 '
      'CHECK(is_read IN (0, 1)))',
    );
    await database.execute(
      'CREATE INDEX IF NOT EXISTS idx_learning_book_notifications_unread '
      'ON learning_book_notifications(is_read, notified_at DESC)',
    );
  }

  Future<void> _upgradeReadingJourneyLifecycle(Database database) async {
    final columns =
        await database.rawQuery('PRAGMA table_info(reading_plan_journeys)');
    final names = columns.map((column) => column['name']).toSet();
    if (!names.contains('completed_at')) {
      await database.execute(
        'ALTER TABLE reading_plan_journeys ADD COLUMN completed_at TEXT',
      );
    }
    if (!names.contains('paused_at')) {
      await database.execute(
        'ALTER TABLE reading_plan_journeys ADD COLUMN paused_at TEXT',
      );
    }
    if (!names.contains('cancelled_at')) {
      await database.execute(
        'ALTER TABLE reading_plan_journeys ADD COLUMN cancelled_at TEXT',
      );
    }
    if (!names.contains('schedule_version')) {
      await database.execute(
        'ALTER TABLE reading_plan_journeys '
        'ADD COLUMN schedule_version INTEGER NOT NULL DEFAULT 1',
      );
    }
  }

  Future<void> _migrateReadingJourneyProgressReferences(
    Database database,
  ) async {
    await database.execute(
      'CREATE TABLE reading_plan_chapter_openings_v9 ('
      'id INTEGER PRIMARY KEY AUTOINCREMENT, journey_id TEXT NOT NULL, '
      'book_order INTEGER NOT NULL, chapter_number INTEGER NOT NULL, '
      'opened_at INTEGER NOT NULL, '
      'FOREIGN KEY(journey_id) REFERENCES reading_plan_journeys(journey_id) '
      'ON DELETE CASCADE)',
    );
    await database.execute(
      'INSERT INTO reading_plan_chapter_openings_v9 '
      '(id, journey_id, book_order, chapter_number, opened_at) '
      'SELECT id, journey_id, book_order, chapter_number, opened_at '
      'FROM reading_plan_chapter_openings',
    );
    await database.execute('DROP TABLE reading_plan_chapter_openings');
    await database.execute(
      'ALTER TABLE reading_plan_chapter_openings_v9 '
      'RENAME TO reading_plan_chapter_openings',
    );
    await database.execute(
      'CREATE INDEX idx_reading_plan_chapter_openings_journey '
      'ON reading_plan_chapter_openings(journey_id, opened_at)',
    );

    await database.execute(
      'CREATE TABLE reading_plan_chapter_completions_v9 ('
      'journey_id TEXT NOT NULL, book_order INTEGER NOT NULL, '
      'chapter_number INTEGER NOT NULL, completed_at INTEGER NOT NULL, '
      'PRIMARY KEY(journey_id, book_order, chapter_number), '
      'FOREIGN KEY(journey_id) REFERENCES reading_plan_journeys(journey_id) '
      'ON DELETE CASCADE)',
    );
    await database.execute(
      'INSERT INTO reading_plan_chapter_completions_v9 '
      '(journey_id, book_order, chapter_number, completed_at) '
      'SELECT journey_id, book_order, chapter_number, completed_at '
      'FROM reading_plan_chapter_completions',
    );
    await database.execute('DROP TABLE reading_plan_chapter_completions');
    await database.execute(
      'ALTER TABLE reading_plan_chapter_completions_v9 '
      'RENAME TO reading_plan_chapter_completions',
    );
    await database.execute(
      'CREATE INDEX idx_reading_plan_completions_journey '
      'ON reading_plan_chapter_completions(journey_id, completed_at)',
    );
  }

  Future<void> _createReadingJourneySchema(Database database) async {
    await database.execute(
      'CREATE TABLE IF NOT EXISTS reading_plan_journeys ('
      'journey_id TEXT PRIMARY KEY NOT NULL, user_id TEXT, '
      'duration_months INTEGER NOT NULL CHECK(duration_months IN (2, 3, 6, 8, 12)), '
      'arrangement TEXT NOT NULL CHECK(arrangement IN '
      '(\'canonical\', \'oldAndNewTogether\', \'chronological\', \'balanced\')), '
      'started_at TEXT NOT NULL, expected_completion_at TEXT NOT NULL, '
      'status TEXT NOT NULL CHECK(status IN '
      '(\'active\', \'completed\', \'paused\', \'cancelled\')), '
      'total_chapters INTEGER NOT NULL CHECK(total_chapters = 1189), '
      'completed_at TEXT, paused_at TEXT, cancelled_at TEXT, '
      'schedule_version INTEGER NOT NULL DEFAULT 1, '
      'created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
    );
    await database.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_reading_plan_one_active_per_user '
      'ON reading_plan_journeys(COALESCE(user_id, \'\')) '
      'WHERE status = \'active\'',
    );
    await database.execute(
      'CREATE INDEX IF NOT EXISTS idx_reading_plan_journeys_user_status '
      'ON reading_plan_journeys(user_id, status, created_at DESC)',
    );
    await database.execute(
      'CREATE TABLE IF NOT EXISTS reading_plan_preferences ('
      'journey_id TEXT PRIMARY KEY NOT NULL, '
      'daily_reminder_enabled INTEGER NOT NULL DEFAULT 0 '
      'CHECK(daily_reminder_enabled IN (0, 1)), '
      'reminder_hour INTEGER NOT NULL DEFAULT 8 CHECK(reminder_hour BETWEEN 0 AND 23), '
      'reminder_minute INTEGER NOT NULL DEFAULT 0 CHECK(reminder_minute BETWEEN 0 AND 59), '
      'adaptive_scheduling_enabled INTEGER NOT NULL DEFAULT 0 '
      'CHECK(adaptive_scheduling_enabled IN (0, 1)), '
      'reading_ahead_enabled INTEGER NOT NULL DEFAULT 0 '
      'CHECK(reading_ahead_enabled IN (0, 1)), '
      'FOREIGN KEY(journey_id) REFERENCES reading_plan_journeys(journey_id) '
      'ON DELETE CASCADE)',
    );
    await database.execute(
      'CREATE TABLE IF NOT EXISTS reading_plan_days ('
      'journey_id TEXT NOT NULL, day_number INTEGER NOT NULL CHECK(day_number > 0), '
      'reading_date TEXT NOT NULL, estimated_verses INTEGER NOT NULL '
      'CHECK(estimated_verses > 0), PRIMARY KEY(journey_id, day_number), '
      'UNIQUE(journey_id, reading_date), '
      'FOREIGN KEY(journey_id) REFERENCES reading_plan_journeys(journey_id) '
      'ON DELETE CASCADE)',
    );
    await database.execute(
      'CREATE TABLE IF NOT EXISTS reading_plan_chapters ('
      'journey_id TEXT NOT NULL, day_number INTEGER NOT NULL, '
      'chapter_position INTEGER NOT NULL CHECK(chapter_position >= 0), '
      'book_id TEXT NOT NULL, book_order INTEGER NOT NULL CHECK(book_order BETWEEN 1 AND 66), '
      'book_name TEXT NOT NULL, chapter_number INTEGER NOT NULL CHECK(chapter_number > 0), '
      'verse_count INTEGER NOT NULL CHECK(verse_count > 0), '
      'PRIMARY KEY(journey_id, book_order, chapter_number), '
      'UNIQUE(journey_id, day_number, chapter_position), '
      'FOREIGN KEY(journey_id, day_number) '
      'REFERENCES reading_plan_days(journey_id, day_number) ON DELETE CASCADE)',
    );
    await database.execute(
      'CREATE INDEX IF NOT EXISTS idx_reading_plan_chapters_day '
      'ON reading_plan_chapters(journey_id, day_number, chapter_position)',
    );
    await database.execute(
      'CREATE TABLE IF NOT EXISTS reading_plan_chapter_openings ('
      'id INTEGER PRIMARY KEY AUTOINCREMENT, journey_id TEXT NOT NULL, '
      'book_order INTEGER NOT NULL, chapter_number INTEGER NOT NULL, '
      'opened_at INTEGER NOT NULL, '
      'FOREIGN KEY(journey_id) REFERENCES reading_plan_journeys(journey_id) '
      'ON DELETE CASCADE)',
    );
    await database.execute(
      'CREATE INDEX IF NOT EXISTS idx_reading_plan_chapter_openings_journey '
      'ON reading_plan_chapter_openings(journey_id, opened_at)',
    );
    await database.execute(
      'CREATE TABLE IF NOT EXISTS reading_plan_chapter_completions ('
      'journey_id TEXT NOT NULL, book_order INTEGER NOT NULL, '
      'chapter_number INTEGER NOT NULL, completed_at INTEGER NOT NULL, '
      'PRIMARY KEY(journey_id, book_order, chapter_number), '
      'FOREIGN KEY(journey_id) REFERENCES reading_plan_journeys(journey_id) '
      'ON DELETE CASCADE)',
    );
    await database.execute(
      'CREATE INDEX IF NOT EXISTS idx_reading_plan_completions_journey '
      'ON reading_plan_chapter_completions(journey_id, completed_at)',
    );
  }

  Future<void> _createAiTables(Database database) async {
    await _createAiFolderTables(database);
    await database.execute(
        'CREATE TABLE IF NOT EXISTS ai_conversations (id TEXT PRIMARY KEY, user_id TEXT, title TEXT NOT NULL, mode TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, incognito INTEGER NOT NULL DEFAULT 0, context_summary TEXT NOT NULL DEFAULT "", folder_id TEXT REFERENCES ai_folders(id) ON DELETE SET NULL, archived_at INTEGER, sync_status TEXT NOT NULL DEFAULT "local")');
    await database.execute(
        'CREATE TABLE IF NOT EXISTS ai_messages (id TEXT PRIMARY KEY, user_id TEXT, conversation_id TEXT NOT NULL, role TEXT NOT NULL, content TEXT NOT NULL, status TEXT NOT NULL, created_at INTEGER NOT NULL, sequence_number INTEGER, FOREIGN KEY(conversation_id) REFERENCES ai_conversations(id) ON DELETE CASCADE)');
    await database.execute(
        'CREATE INDEX IF NOT EXISTS idx_ai_conversations_folder ON ai_conversations(user_id, folder_id, archived_at, updated_at DESC)');
    await database.execute(
        'CREATE INDEX IF NOT EXISTS idx_reading_progress_user ON reading_progress(user_id, last_opened_at DESC)');
    await database.execute(
        'CREATE INDEX IF NOT EXISTS idx_reading_history_user ON reading_history(user_id, opened_at DESC)');
    await database.execute(
        'CREATE INDEX IF NOT EXISTS idx_bookmarks_user ON bookmarks(user_id, created_at DESC)');
    await database.execute(
        'CREATE INDEX IF NOT EXISTS idx_highlights_user ON highlights(user_id, updated_at DESC)');
    await database.execute(
        'CREATE INDEX IF NOT EXISTS idx_notes_user ON notes(user_id, updated_at DESC)');
    await database.execute(
        'CREATE INDEX IF NOT EXISTS idx_ai_conversations_user ON ai_conversations(user_id, updated_at DESC)');
    await database.execute(
        'CREATE INDEX IF NOT EXISTS idx_ai_messages_user ON ai_messages(user_id, conversation_id, created_at)');
    await database.execute(
        'CREATE INDEX IF NOT EXISTS idx_ai_conversations_updated_at ON ai_conversations(updated_at DESC)');
    await database.execute(
        'CREATE INDEX IF NOT EXISTS idx_ai_messages_conversation ON ai_messages(conversation_id, created_at)');
    await database.execute(
        'CREATE INDEX IF NOT EXISTS idx_ai_messages_sequence ON ai_messages(user_id, conversation_id, sequence_number, created_at)');
  }

  Future<void> _createAiFolderTables(Database database) async {
    await database.execute(
        'CREATE TABLE IF NOT EXISTS ai_folders (id TEXT PRIMARY KEY, user_id TEXT NOT NULL, name TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, sync_status TEXT NOT NULL DEFAULT "local")');
    await database.execute(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_ai_folders_user_name ON ai_folders(user_id, name COLLATE NOCASE)');
    final columns =
        await database.rawQuery('PRAGMA table_info(ai_conversations)');
    final existingColumns = columns.map((column) => column['name']).toSet();
    if (existingColumns.isNotEmpty && !existingColumns.contains('folder_id')) {
      await database.execute(
          'ALTER TABLE ai_conversations ADD COLUMN folder_id TEXT REFERENCES ai_folders(id) ON DELETE SET NULL');
    }
    if (existingColumns.isNotEmpty &&
        !existingColumns.contains('archived_at')) {
      await database.execute(
          'ALTER TABLE ai_conversations ADD COLUMN archived_at INTEGER');
    }
    if (existingColumns.isNotEmpty) {
      await database.execute(
          'CREATE INDEX IF NOT EXISTS idx_ai_conversations_folder ON ai_conversations(user_id, folder_id, archived_at, updated_at DESC)');
    }
  }

  Future<void> _rebuildReadingProgress(Database database) async {
    await database.execute(
        'CREATE TABLE reading_progress_v4 (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER, last_opened_at INTEGER NOT NULL, UNIQUE(user_id, book, chapter))');
    await database.execute(
        'INSERT INTO reading_progress_v4 (id, book, chapter, verse, last_opened_at) SELECT id, book, chapter, verse, last_opened_at FROM reading_progress');
    await database.execute('DROP TABLE reading_progress');
    await database
        .execute('ALTER TABLE reading_progress_v4 RENAME TO reading_progress');
  }

  Future<void> _rebuildBookmarks(Database database) async {
    await database.execute(
        'CREATE TABLE bookmarks_v4 (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER NOT NULL, created_at INTEGER NOT NULL, UNIQUE(user_id, book, chapter, verse))');
    await database.execute(
        'INSERT INTO bookmarks_v4 (id, book, chapter, verse, created_at) SELECT id, book, chapter, verse, created_at FROM bookmarks');
    await database.execute('DROP TABLE bookmarks');
    await database.execute('ALTER TABLE bookmarks_v4 RENAME TO bookmarks');
  }

  Future<void> _rebuildHighlights(Database database) async {
    await database.execute(
        'CREATE TABLE highlights_v4 (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER NOT NULL, color TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, UNIQUE(user_id, book, chapter, verse))');
    await database.execute(
        'INSERT INTO highlights_v4 (id, book, chapter, verse, color, created_at, updated_at) SELECT id, book, chapter, verse, color, created_at, updated_at FROM highlights');
    await database.execute('DROP TABLE highlights');
    await database.execute('ALTER TABLE highlights_v4 RENAME TO highlights');
  }

  Future<void> _rebuildReadingPlanTables(Database database) async {
    await database.execute(
        'CREATE TABLE reading_plans_v4 (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, title TEXT NOT NULL, started_at INTEGER NOT NULL, status TEXT NOT NULL)');
    await database.execute(
        'INSERT INTO reading_plans_v4 (id, title, started_at, status) SELECT id, title, started_at, status FROM reading_plans');
    await database.execute(
        'CREATE TABLE reading_plan_progress_v4 (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, plan_id INTEGER NOT NULL, day_number INTEGER NOT NULL, completed_at INTEGER, FOREIGN KEY(plan_id) REFERENCES reading_plans_v4(id) ON DELETE CASCADE, UNIQUE(user_id, plan_id, day_number))');
    await database.execute(
        'INSERT INTO reading_plan_progress_v4 (id, plan_id, day_number, completed_at) SELECT id, plan_id, day_number, completed_at FROM reading_plan_progress');
    await database.execute('DROP TABLE reading_plan_progress');
    await database.execute('DROP TABLE reading_plans');
    await database
        .execute('ALTER TABLE reading_plans_v4 RENAME TO reading_plans');
    await database.execute(
        'ALTER TABLE reading_plan_progress_v4 RENAME TO reading_plan_progress');
  }
}
