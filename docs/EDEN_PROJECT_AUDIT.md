# Eden Bible project audit

## Architecture
The project is a small Flutter Material 3 application using Riverpod for dependency providers, GoRouter for navigation, and feature folders with data/presentation boundaries. The canonical SQLite file is bundled as a read-only asset and copied to an app-owned path before opening read-only.

## Existing Features
- Five-destination shell: Home, Bible, Eden AI, Settings, Profile.
- Bible repository discovers a verse table from runtime schema metadata and loads chapters without hard-coded table names.
- Database diagnostics inspect SQLite objects, counts, integrity, foreign keys, and schema categories.
- Bible reader supports discovered book/chapter locations, verse rendering, font size, and Study Mode availability indicators.
- Deep Research displays detected research domains and provenance labels.
- Eden AI has authentication gating, modes, incognito indicator, and a backend-neutral gateway.
- Settings, Profile, Notifications, and authentication screens provide local UI foundations.

## Partially Implemented Features
Authentication is an explicit unconfigured repository; no Supabase client or session exists. Settings are currently in-memory and do not persist across launches. Notifications are local in-memory items. Eden AI cannot send until a secure gateway and authentication provider are configured. The reader does not yet persist reading progress.

## Placeholder Features
Cloud sync, reading plans, audio, prayer journal, Strong's detail pages, morphology queries, geography details, and research sessions remain deferred. Search now has a bounded text/reference implementation. Bookmarks, highlights, notes, and reading progress now use the separate local user database.

## Mock Data
There is no mock Bible text or fabricated research data. The local notification examples are UI seed content and should be replaced by a notification repository before production. No fake user, plan, progress, or research records are shown on Home.

## Database Integration
`EdenDatabaseService` uses the asset `assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0.db`, copies it only when the app-owned file is absent, and opens the copy read-only. Runtime inspection uses `sqlite_master`, `table_info`, `integrity_check`, and `foreign_key_check`. The canonical source is never written.

## Supabase Integration
No Supabase package, client, schema, migrations, or credentials are present. Build-time configuration constants exist for a future integration but are not connected.

## Authentication
Login/register screens and an unconfigured repository boundary exist. Offline Bible features do not require authentication. Eden AI routes to the authentication gate.

## Bible Reader
The reader loads real book/chapter locations and verses through `BibleRepository`. It supports readable defaults, font-size controls, and Study Mode disclosure. Reading position is not persisted.

## Bible Search
`BibleSearchRepository` performs bounded text and database-resolved reference searches against the discovered verse table, with a search route and UI. FTS-specific optimization remains pending runtime capability confirmation.

## Strong's
Only schema-category detection exists. No Strong's lookup or detail UI exists.

## Hebrew/Greek
No original-language detail view exists.

## Morphology
Only schema-category detection exists. No morphology query or UI exists.

## Cross References
Only schema-category detection exists. No cross-reference query or graph exists.

## Geography
Only schema-category detection exists. No place query or map view exists.

## Notes
Verse-linked local note storage exists in `UserStudyRepository`; list/edit/search screens are deferred.

## Highlights
Verse-linked local highlights exist in `UserStudyRepository` and are created from the verse action sheet; list/edit screens are deferred.

## Bookmarks
Verse-linked local bookmark toggle and storage exist in `UserStudyRepository`; list/search screen is deferred.

## Reading Plans
Versioned local tables exist, but plan content and UI are deferred. Home presents an empty/deferred state rather than fabricated progress.

## Notifications
A local in-memory notification screen exists with unread state and mark-all-as-read behavior. The app-bar badge is currently static and is not connected to a provider.

## Eden AI
The UI exposes modes and a gateway interface, but the gateway intentionally fails until a secure server-side provider and authenticated session are configured. No API key is embedded.

## Profile
The profile shows an unauthenticated state and routes to login. Cloud profile data is not connected.

## Settings
Theme and reading/notification controls exist in memory. Theme selection is not yet connected to the app-level ThemeMode provider.

## Home Screen
Before this enhancement Home showed a welcome message, real daily verse, and two links. It had no quick actions, reading-plan state, progress state, search entry, or capability explanation.

## Navigation
GoRouter preserves the five main destinations and includes Bible, research, AI, auth, settings, profile, and notifications routes. Search, notes, bookmarks, plans, highlights, and Strong's routes are absent.

## Accessibility
Material controls, tooltips, scalable Bible text, and selected semantic labels exist. The Home redesign keeps touch targets and readable empty states. Full screen-reader audit is still required.

## Offline Functionality
The canonical Bible database and reader are designed for offline use. Progress, history, bookmarks, highlights, and notes now persist in a separate local database; sync queue storage exists but cloud sync is not implemented.

## Performance
Queries are asynchronous and chapter loading is scoped. Database diagnostics currently scans every discovered table and should remain a developer-only operation. Home Daily Scripture performs one bounded row query but currently uses a FutureBuilder rather than a cached Riverpod provider.

## Security
No service-role or AI secrets were found in `lib`. Supabase values are build-time defines. Authentication and AI remain unconfigured. Production signing and RLS are not configured.

## Missing Features
Persistent local user data, search, bookmarks, notes, highlights, reading plans, progress, connectivity state, Supabase sync, secure auth, Strong's/lexicon/morphology details, cross-reference queries, geography, audio, prayer, and production release configuration.

## Recommended Improvements
Add a separate local user-data database, Riverpod AsyncNotifiers for Home data, a schema-specific query adapter after verified database inspection, real search/FTS support, persistent reading progress, auth and sync conflict handling, and integration tests on an Android device. Keep the READ -> STUDY -> RESEARCH -> ASK progression and never manufacture absent scholarly data.
