# Eden architecture

Eden uses feature-first Flutter architecture with Riverpod providers, GoRouter navigation, repositories for domain queries, and services for infrastructure.

## Data boundaries

- `EdenDatabaseService`: canonical bundled SQLite copy/open/diagnostic service; read-only.
- `BibleRepository`: schema-adaptive canonical Bible queries.
- `UserDatabaseService`: separate writable local application database with migrations.
- `UserStudyRepository`: progress, history, bookmarks, highlights, and notes over the user database.
- `EdenAiGateway`: backend-neutral authenticated AI boundary; no provider secret in Flutter.

Screens do not execute SQL. Canonical Bible data and user-created state never share a database file.

## Current flow

READ -> STUDY -> RESEARCH -> ASK

The reader uses canonical Bible records. Long-press verse actions write only to the user database. Home consumes daily Scripture from the canonical repository and Continue Reading from local progress.

## Next boundaries

Add focused repositories for search, Strong's, morphology, cross references, geography, and reading plans only after the diagnostic report confirms those datasets are populated. Add Riverpod AsyncNotifiers for persistent Home state as those repositories mature.
