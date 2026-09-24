import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

class UserDatabaseService {
  static const databaseName = 'eden_user_data.db';
  static const version = 5;

  Database? _database;

  Future<Database> open() async {
    if (_database != null && _database!.isOpen) return _database!;
    final directory = await getApplicationDocumentsDirectory();
    final databasePath = path.join(directory.path, databaseName);
    _database = await openDatabase(databasePath, version: version, onCreate: _createSchema, onUpgrade: _upgradeSchema);
    return _database!;
  }

  Future<void> close() async {
    await _database?.close();
    _database = null;
  }

  Future<void> _createSchema(Database database, int version) async {
    await database.execute('CREATE TABLE profile_cache (user_id TEXT PRIMARY KEY, display_name TEXT, avatar_url TEXT, role TEXT NOT NULL DEFAULT "user", account_status TEXT NOT NULL DEFAULT "active", email TEXT, created_at INTEGER, updated_at INTEGER, last_seen_at INTEGER)');
    await database.execute('CREATE TABLE user_preferences (key TEXT PRIMARY KEY, value TEXT NOT NULL, updated_at INTEGER NOT NULL)');
    await database.execute('CREATE TABLE reading_progress (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER, last_opened_at INTEGER NOT NULL, UNIQUE(user_id, book, chapter))');
    await database.execute('CREATE TABLE reading_history (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER, opened_at INTEGER NOT NULL)');
    await database.execute('CREATE TABLE bookmarks (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER NOT NULL, created_at INTEGER NOT NULL, UNIQUE(user_id, book, chapter, verse))');
    await database.execute('CREATE TABLE highlights (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER NOT NULL, color TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, UNIQUE(user_id, book, chapter, verse))');
    await database.execute('CREATE TABLE notes (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER NOT NULL, body TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)');
    await database.execute('CREATE TABLE research_sessions (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, title TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)');
    await database.execute('CREATE TABLE research_session_items (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, session_id INTEGER NOT NULL, item_type TEXT NOT NULL, item_key TEXT NOT NULL, content TEXT NOT NULL, created_at INTEGER NOT NULL, FOREIGN KEY(session_id) REFERENCES research_sessions(id) ON DELETE CASCADE)');
    await database.execute('CREATE TABLE local_search_history (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, query TEXT NOT NULL, searched_at INTEGER NOT NULL)');
    await database.execute('CREATE TABLE reading_plans (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, title TEXT NOT NULL, started_at INTEGER NOT NULL, status TEXT NOT NULL)');
    await database.execute('CREATE TABLE reading_plan_progress (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, plan_id INTEGER NOT NULL, day_number INTEGER NOT NULL, completed_at INTEGER, FOREIGN KEY(plan_id) REFERENCES reading_plans(id) ON DELETE CASCADE, UNIQUE(user_id, plan_id, day_number))');
    await database.execute('CREATE TABLE sync_queue (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, entity_type TEXT NOT NULL, entity_id TEXT NOT NULL, operation TEXT NOT NULL, payload TEXT NOT NULL, created_at INTEGER NOT NULL, retry_count INTEGER NOT NULL DEFAULT 0)');
    await database.execute('CREATE INDEX idx_reading_history_opened_at ON reading_history(opened_at DESC)');
    await database.execute('CREATE INDEX idx_notes_verse ON notes(book, chapter, verse)');
    await database.execute('CREATE INDEX idx_sync_queue_created_at ON sync_queue(created_at)');
    await _createAiTables(database);
  }

  Future<void> _upgradeSchema(Database database, int oldVersion, int newVersion) async {
    if (oldVersion < 2) await _createAiTables(database);
    if (oldVersion < 3) await database.execute('CREATE TABLE IF NOT EXISTS user_preferences (key TEXT PRIMARY KEY, value TEXT NOT NULL, updated_at INTEGER NOT NULL)');
    if (oldVersion < 4) {
      await _rebuildReadingProgress(database);
      await _rebuildBookmarks(database);
      await _rebuildHighlights(database);
      await _rebuildReadingPlanTables(database);
      for (final table in const ['reading_history', 'notes', 'research_sessions', 'research_session_items', 'local_search_history', 'sync_queue']) {
        await database.execute('ALTER TABLE $table ADD COLUMN user_id TEXT');
      }
      await database.execute('ALTER TABLE ai_conversations ADD COLUMN user_id TEXT');
      await database.execute('ALTER TABLE ai_messages ADD COLUMN user_id TEXT');
      await _createAiTables(database);
    }
    if (oldVersion < 5) {
      await database.execute('CREATE TABLE IF NOT EXISTS profile_cache (user_id TEXT PRIMARY KEY, display_name TEXT, avatar_url TEXT, role TEXT NOT NULL DEFAULT "user", account_status TEXT NOT NULL DEFAULT "active", email TEXT, created_at INTEGER, updated_at INTEGER, last_seen_at INTEGER)');
    }
  }

  Future<void> _createAiTables(Database database) async {
    await database.execute('CREATE TABLE IF NOT EXISTS ai_conversations (id TEXT PRIMARY KEY, user_id TEXT, title TEXT NOT NULL, mode TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, incognito INTEGER NOT NULL DEFAULT 0, context_summary TEXT NOT NULL DEFAULT "", sync_status TEXT NOT NULL DEFAULT "local")');
    await database.execute('CREATE TABLE IF NOT EXISTS ai_messages (id TEXT PRIMARY KEY, user_id TEXT, conversation_id TEXT NOT NULL, role TEXT NOT NULL, content TEXT NOT NULL, status TEXT NOT NULL, created_at INTEGER NOT NULL, FOREIGN KEY(conversation_id) REFERENCES ai_conversations(id) ON DELETE CASCADE)');
    await database.execute('CREATE INDEX IF NOT EXISTS idx_reading_progress_user ON reading_progress(user_id, last_opened_at DESC)');
    await database.execute('CREATE INDEX IF NOT EXISTS idx_reading_history_user ON reading_history(user_id, opened_at DESC)');
    await database.execute('CREATE INDEX IF NOT EXISTS idx_bookmarks_user ON bookmarks(user_id, created_at DESC)');
    await database.execute('CREATE INDEX IF NOT EXISTS idx_highlights_user ON highlights(user_id, updated_at DESC)');
    await database.execute('CREATE INDEX IF NOT EXISTS idx_notes_user ON notes(user_id, updated_at DESC)');
    await database.execute('CREATE INDEX IF NOT EXISTS idx_ai_conversations_user ON ai_conversations(user_id, updated_at DESC)');
    await database.execute('CREATE INDEX IF NOT EXISTS idx_ai_messages_user ON ai_messages(user_id, conversation_id, created_at)');
    await database.execute('CREATE INDEX IF NOT EXISTS idx_ai_conversations_updated_at ON ai_conversations(updated_at DESC)');
    await database.execute('CREATE INDEX IF NOT EXISTS idx_ai_messages_conversation ON ai_messages(conversation_id, created_at)');
  }

  Future<void> _rebuildReadingProgress(Database database) async {
    await database.execute('CREATE TABLE reading_progress_v4 (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER, last_opened_at INTEGER NOT NULL, UNIQUE(user_id, book, chapter))');
    await database.execute('INSERT INTO reading_progress_v4 (id, book, chapter, verse, last_opened_at) SELECT id, book, chapter, verse, last_opened_at FROM reading_progress');
    await database.execute('DROP TABLE reading_progress');
    await database.execute('ALTER TABLE reading_progress_v4 RENAME TO reading_progress');
  }

  Future<void> _rebuildBookmarks(Database database) async {
    await database.execute('CREATE TABLE bookmarks_v4 (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER NOT NULL, created_at INTEGER NOT NULL, UNIQUE(user_id, book, chapter, verse))');
    await database.execute('INSERT INTO bookmarks_v4 (id, book, chapter, verse, created_at) SELECT id, book, chapter, verse, created_at FROM bookmarks');
    await database.execute('DROP TABLE bookmarks');
    await database.execute('ALTER TABLE bookmarks_v4 RENAME TO bookmarks');
  }

  Future<void> _rebuildHighlights(Database database) async {
    await database.execute('CREATE TABLE highlights_v4 (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, book TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER NOT NULL, color TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, UNIQUE(user_id, book, chapter, verse))');
    await database.execute('INSERT INTO highlights_v4 (id, book, chapter, verse, color, created_at, updated_at) SELECT id, book, chapter, verse, color, created_at, updated_at FROM highlights');
    await database.execute('DROP TABLE highlights');
    await database.execute('ALTER TABLE highlights_v4 RENAME TO highlights');
  }

  Future<void> _rebuildReadingPlanTables(Database database) async {
    await database.execute('CREATE TABLE reading_plans_v4 (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, title TEXT NOT NULL, started_at INTEGER NOT NULL, status TEXT NOT NULL)');
    await database.execute('INSERT INTO reading_plans_v4 (id, title, started_at, status) SELECT id, title, started_at, status FROM reading_plans');
    await database.execute('CREATE TABLE reading_plan_progress_v4 (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, plan_id INTEGER NOT NULL, day_number INTEGER NOT NULL, completed_at INTEGER, FOREIGN KEY(plan_id) REFERENCES reading_plans_v4(id) ON DELETE CASCADE, UNIQUE(user_id, plan_id, day_number))');
    await database.execute('INSERT INTO reading_plan_progress_v4 (id, plan_id, day_number, completed_at) SELECT id, plan_id, day_number, completed_at FROM reading_plan_progress');
    await database.execute('DROP TABLE reading_plan_progress');
    await database.execute('DROP TABLE reading_plans');
    await database.execute('ALTER TABLE reading_plans_v4 RENAME TO reading_plans');
    await database.execute('ALTER TABLE reading_plan_progress_v4 RENAME TO reading_plan_progress');
  }
}
