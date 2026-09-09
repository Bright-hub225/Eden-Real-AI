# Eden database documentation

## Canonical research database

- File: `assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0.db`
- Ownership: bundled canonical source
- Access: copied to app documents only when absent, then opened read-only
- Writes: prohibited by `EdenDatabaseService`
- Schema policy: repositories inspect `sqlite_master` and `PRAGMA table_info` at runtime; no table names or columns are renamed or assumed.

## Runtime inspection

The Database Diagnostic screen reports file existence, app-owned path, byte size, SQLite open status, `PRAGMA integrity_check`, `PRAGMA foreign_key_check`, tables, views, indexes, FTS5 candidates, row counts, schema categories, and a representative verse query. The exact populated-table report must be captured from the running app/database edition; this documentation intentionally does not invent counts or table names.

## Domain access

`BibleRepository` identifies a verse table only when the actual schema exposes compatible book, chapter, verse, and text columns. It then performs bounded chapter, location, and deterministic daily-verse queries. Research domain availability is exposed from detected schema metadata and unavailable domains remain unavailable in the UI.

## Separate user database

`UserDatabaseService` creates `eden_user_data.db` in application documents storage. It is writable application state and is never the canonical Bible database. Version 1 includes user preferences, reading progress, reading history, bookmarks, highlights, notes, research sessions/items, local search history, reading plans/progress, and a sync queue with indexes and foreign keys.
