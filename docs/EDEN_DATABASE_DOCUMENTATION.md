# Eden database documentation

## Canonical packaged Bible database

- File: `tools/database_audit/eden_bible_complete.db`
- Flutter asset path: `tools/database_audit/eden_bible_complete.db`
- Ownership: bundled canonical source
- Access: copied to app documents only when absent, then opened read-only
- Writes: prohibited by `EdenDatabaseService`
- Identity: SHA-256 is declared by `AppConfig.databaseAssetSha256` and validated when installing the packaged database.
- Schema policy: repositories inspect `sqlite_master` and `PRAGMA table_info` at runtime; no table names or columns are renamed or assumed.

The unused root-level `EDEN_BIBLE_FINAL_RESEARCH_1.0.db` legacy database and its stale profile-build copies have been removed. Older forensic reports may still refer to that database to document the earlier project state.

## Runtime inspection

The Database Diagnostic screen reports file existence, app-owned path, byte size, SQLite open status, `PRAGMA integrity_check`, `PRAGMA foreign_key_check`, tables, views, indexes, FTS5 candidates, row counts, schema categories, and a representative verse query. The exact populated-table report must be captured from the running app/database edition; this documentation intentionally does not invent counts or table names.

## Domain access

`BibleRepository` identifies a verse table only when the actual schema exposes compatible book, chapter, verse, and text columns. It then performs bounded chapter, location, and deterministic daily-verse queries. Research domain availability is exposed from detected schema metadata and unavailable domains remain unavailable in the UI.

## Separate user database

`UserDatabaseService` creates `eden_user_data.db` in application documents storage. It is writable application state and is never the canonical Bible database. Version 1 includes user preferences, reading progress, reading history, bookmarks, highlights, notes, research sessions/items, local search history, reading plans/progress, and a sync queue with indexes and foreign keys.
