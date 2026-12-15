# Eden Bible database

The canonical source is `EDEN_BIBLE_FINAL_RESEARCH_1.0.db` at the project root. It is not modified by the application.

At runtime, `EdenDatabaseService` copies the bundled asset to the application documents directory and opens the copy read-only. The service inspects `sqlite_master`, `PRAGMA table_info`, `PRAGMA integrity_check`, and `PRAGMA user_version` at runtime so repositories do not assume table names or columns.

The schema report is intentionally generated from the actual bundled database during app diagnostics. This file documents the access contract; it does not invent table names or Bible records when the database cannot be inspected during development.

## User reading journeys

Reading-plan state is stored separately in the writable `eden_user_data.db`
(schema version 10). The additive migration preserves existing user records and
legacy reading-plan tables. A journey stores its selected duration,
arrangement, configuration, and generated daily chapter assignments; it does
not copy Bible text. Chapter references and verse-count workload data are
loaded from the packaged Bible database.

Version 10 adds lifecycle timestamps and schedule-versioning columns to
`reading_plan_journeys`: `completed_at`, `paused_at`, `cancelled_at`, and
`schedule_version`. Existing journeys receive defaults through an additive
migration. Status remains `active`, `completed`, `paused`, or `cancelled`;
archived journeys use `cancelled` to preserve the existing one-active constraint.

Chapter openings and explicit completion confirmations are distinct,
journey-scoped records. They are not tied to an individual daily assignment,
so regenerating a journey's schedule does not erase its reading history.
The first opening of an assigned chapter is recorded once per journey; later
opens do not create duplicate opening rows or imply completion. Progress is
derived from the saved schedule assignments and journey-scoped completion
records, so a chapter completed ahead of its scheduled date remains complete
when that reading day arrives. Reading-plan schedule generation, navigation,
and saved progress work offline. These behaviors reuse the existing schema;
Phase 2 does not add a migration.
Every writable user-database connection enables SQLite foreign-key enforcement
during connection configuration, before schema creation, migrations, or
application queries.

Canonical, Old and New Testament Together, and Balanced schedules are
available. Chronological selection remains visible, but schedule generation
is intentionally unavailable until a verified, documented chronological
chapter-order dataset is included.
