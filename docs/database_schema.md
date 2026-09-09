# Eden Bible database

The canonical source is `EDEN_BIBLE_FINAL_RESEARCH_1.0.db` at the project root. It is not modified by the application.

At runtime, `EdenDatabaseService` copies the bundled asset to the application documents directory and opens the copy read-only. The service inspects `sqlite_master`, `PRAGMA table_info`, `PRAGMA integrity_check`, and `PRAGMA user_version` at runtime so repositories do not assume table names or columns.

The schema report is intentionally generated from the actual bundled database during app diagnostics. This file documents the access contract; it does not invent table names or Bible records when the database cannot be inspected during development.
