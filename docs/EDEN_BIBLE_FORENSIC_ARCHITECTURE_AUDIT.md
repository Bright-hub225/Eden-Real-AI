# EDEN BIBLE -- Full Forensic Architecture, Database & Integration Readiness Audit

**Audit status:** Complete read-only application and database investigation.

**Implementation status:** No application code, database, migration, UI, dependency, test, or configuration file was changed. This report is documentary only.

**Audit scope:** Project structure, database architecture, Bible reader, Study Mode, original-language data, feature dependencies, performance, tests, security, and compatibility with `eden_bible_complete.db`.

## A. Executive Summary

EDEN BIBLE is an offline-first Flutter application using feature-oriented directories, Riverpod providers, GoRouter navigation, a single shared read-only SQLite Bible database, and a separate writable SQLite personal/user database.

The current architecture is coherent for its present database, but it is not immediately compatible with a wholesale replacement by `eden_bible_complete.db`. The current repositories directly assume normalized tables named `book`, `chapter`, `verse`, `bible_text`, and `translation`, as well as existing derived study tables and verse/word alignment conventions. The proposed HGIB/KJV database has a materially different table and identifier model and therefore requires adapter or migration work before integration.

The complete database was not present in the workspace, so the requested schema could not be opened, counted, indexed, or queried directly. All findings concerning `eden_bible_complete.db` are compatibility conclusions based on the verified supplied structure, not runtime measurements.

### Overall verdict

**READY AFTER SPECIFIC FIXES**

The application can become ready for a controlled integration, but only after:

1. Obtaining and inventorying `eden_bible_complete.db`.
2. Establishing explicit mappings for HGIB and KJV verse identifiers.
3. Adding an adapter or repository bridge for the complete database schema.
4. Fixing runtime asset freshness and failed-copy recovery.
5. Adding integration tests for 66 books, 1,189 chapters, 31,102 canonical KJV verses, the single unmapped HGIB coordinate, interlinear words, Strong's lookup, bookmarks, and highlights.
6. Validating performance and Android storage behavior with the actual complete database.

## B. Complete Project Structure

### Entry points and application shell

- [`lib/main.dart`](../lib/main.dart): Initializes Flutter bindings, optionally initializes Supabase, and creates `ProviderScope`.
- [`lib/app/app.dart`](../lib/app/app.dart): Builds `MaterialApp.router`, theme state, launch splash, and router integration.
- [`lib/app/router.dart`](../lib/app/router.dart): Declares application routes and the shell route.
- [`lib/app/navigation/eden_shell.dart`](../lib/app/navigation/eden_shell.dart): Provides the persistent application navigation shell.
- [`lib/app/app_theme.dart`](../lib/app/app_theme.dart): Defines light/dark theme and shared visual conventions.
- [`lib/app/eden_launch_splash.dart`](../lib/app/eden_launch_splash.dart): Displays splash/initialization state.

### State and dependency management

- Flutter Riverpod providers are used for repositories and application state.
- [`lib/app/providers/database_providers.dart`](../lib/app/providers/database_providers.dart) registers the shared database service and Bible repositories.
- [`lib/app/providers/user_data_providers.dart`](../lib/app/providers/user_data_providers.dart) registers the separate user database, study repository, and home dashboard.
- [`lib/app/providers/settings_providers.dart`](../lib/app/providers/settings_providers.dart) manages reader/settings state.
- [`lib/app/providers/authentication_providers.dart`](../lib/app/providers/authentication_providers.dart) integrates authentication state.
- [`lib/app/providers/eden_ai_providers.dart`](../lib/app/providers/eden_ai_providers.dart) provides Eden AI gateway and context services.

### Layer organization

The project uses feature-first organization with domain/data/presentation directories:

- `lib/core`: Shared database, configuration, models, and widgets.
- `lib/app`: App composition, navigation, themes, splash, and Riverpod providers.
- `lib/features/authentication`: Local and Supabase authentication.
- `lib/features/bible`: Reader, search, research, repository and original-language services.
- `lib/features/study`: Writable study records and record management.
- `lib/features/eden_ai`: AI requests, prompt orchestration context, citations, conversations, and UI.
- `lib/features/home`: Home dashboard and daily verse.
- `lib/features/profile`: Profile cache/storage and UI.
- `lib/features/settings`: Reader preferences and application settings.
- `lib/features/notifications`: Local/remote notification UI and repository services.

Additional directories include `test`, `server`, `supabase/migrations`, `android`, `assets`, and `docs`.

### Toolchain

- Flutter: 3.47.9 stable.
- Dart: 3.13.7.
- Constraint: Dart >=3.5.0 <4.0.0 and Flutter >=3.24.0 from [`pubspec.yaml`](../pubspec.yaml).
- Android: Java/Kotlin target 17, configured in [`android/app/build.gradle.kts`](../android/app/build.gradle.kts).

### Major dependencies

- `flutter_riverpod` for state and dependency injection.
- `go_router` for navigation.
- `sqflite` and `sqflite_common_ffi` for SQLite access.
- `path_provider` for application storage.
- `supabase_flutter` for remote auth/data.
- `share_plus` and `url_launcher` for sharing and external links.
- `crypto` for database and asset hashing.

## C. Architecture Diagram

```mermaid
flowchart LR
  UI[Presentation Screens] --> Providers[Riverpod Providers]
  Providers --> BibleRepo[BibleRepository]
  Providers --> SearchRepo[BibleSearchRepository]
  Providers --> ResearchRepo[BibleResearchRepository]
  Providers --> StudyRepo[UserStudyRepository]

  BibleRepo --> EdenDB[EdenDatabaseService]
  SearchRepo --> EdenDB
  ResearchRepo --> EdenDB
  EdenDB --> CanonicalDB[(eden_bible_research_3.0.db<br/>read-only)]

  StudyRepo --> UserDB[UserDatabaseService]
  UserDB --> UserData[(eden_user_data.db<br/>writable)]

  Providers --> GatewayClient[Eden AI Gateway Client]
  GatewayClient --> Gateway[Node/OpenAI-compatible Gateway]
  Gateway --> Supabase[(Supabase)]
  Gateway --> AIProvider[(External AI Provider)]

  CanonicalDB --> KJV[KJV text and normalized verse graph]
  CanonicalDB --> StudyData[Derived interlinear, lexicon, Strong, morphology]
```

## D. Database Architecture

### Database inventory

| Property | Findings |
|---|---|
| Canonical Bible database name | Logical name `eden_bible_research`; runtime file `eden_bible_research_3.0.db` |
| Asset location | [`assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0_compressed.db`](../assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0_compressed.db) |
| Runtime location | Application documents directory, as [`EdenDatabaseService`](../lib/core/database/eden_database_service.dart) resolves it |
| Packaged asset size | 777,097,216 bytes |
| Root sibling database size | 417,484,800 bytes |
| Schema version | SQLite `PRAGMA user_version = 2000` for both actual databases inspected |
| Tables/views/indexes in packaged asset | 67 tables, 12 views, 46 indexes |
| Main consumers | `BibleRepository`, `BibleSearchRepository`, `BibleResearchRepository`, Eden AI context retrieval |
| Initialization service | `EdenDatabaseService` |
| Read/write mode | Canonical Bible database opens read-only |
| Migration strategy | Asset replacement by filename plus legacy 1.0/2.0 cleanup; no user-note merge |

The root sibling `EDEN_BIBLE_FINAL_RESEARCH_1.0.db` is not the configured application asset. It is different and older/smaller. The app's configured 777 MB asset is internally valid: quick check returned `ok`.

### Verified packaged asset row counts

Important current rows include:

- `book`: 66
- `chapter`: 1,189
- `bible_text`: 31,102
- `verse`: 31,102
- `original_word_occurrence`: 660,250
- `strong_entry`: 14,197
- `lexicon_entry`: 11,847
- `word_occurrence`: 790,612
- `study_greek_word_complete`: 135,438
- `study_word_alignment`: 524,135
- `study_kjv_greek_alignment_corrected`: 172,002
- `research_cross_reference`: 651,869

The asset contains FTS5, Strong, lexicon, morphology, topic, place, cross-reference, Greek, Hebrew/Aramaic, and derived study tables.

### Bible database lifecycle

[`EdenDatabaseService`](../lib/core/database/eden_database_service.dart) is the canonical connection owner.

- The asset and hash are declared in [`app_config.dart`](../lib/core/constants/app_config.dart).
- Android uses a dedicated Kotlin `MethodChannel` to stream-copy the asset into app storage and validate its SHA-256 before renaming it.
- Non-Android copies write a `.partial` file after loading the asset into memory.
- The destination is opened read-only with `openDatabase(..., readOnly: true)`.
- Validation checks `bible_text`, `study_word_alignment`, and `study_kjv_greek_alignment_corrected`.
- Runtime database `eden_bible_research_3.0.db` is reused even if it differs from the configured asset hash.
- Legacy 1.0 and 2.0 runtime files are deleted after validation.
- The current service does not maintain canonical Bible database schema migrations or bundle complete DB replacement atomically.

### Writable user database

[`UserDatabaseService`](../lib/core/database/user_database_service.dart) owns `eden_user_data.db`, currently declared at schema version 7.

It stores:

- Profile cache and preferences.
- Reading progress and history.
- Bookmarks.
- Highlights.
- Notes.
- Research sessions/items.
- Local search history.
- Reading plans/progress.
- Sync queue.
- AI conversations, messages, folders, archive state, and sync status.

It uses `onCreate` and `onUpgrade` migrations. Upgrade logic rebuilds selected tables and adds columns/indexes for later versions. Foreign keys are used for research and AI child tables; no Bible database foreign keys are shared with user records.

### Database consumers

- [`bible_repository.dart`](../lib/features/bible/data/bible_repository.dart): Canonical normalized chapter and location queries.
- [`bible_search_repository.dart`](../lib/features/bible/data/bible_search_repository.dart): References, full-text search, occurrences, structures, pagination, and normalized schema discovery.
- [`bible_research_repository.dart`](../lib/features/bible/data/bible_research_repository.dart): Strong, lexicon, morphology, alignment, occurrences, cross-references, topics, places, and interlinear data.
- [`eden_ai`](../lib/features/eden_ai/domain/ai_context_builder.dart): Local Bible context and evidence retrieval.

## E. Bible Reader Architecture

### Reader data flow

```mermaid
flowchart TD
  Reader[BibleReaderScreen] --> Locations[BibleRepository.availableLocations]
  Locations --> EdenDB[EdenDatabaseService]
  EdenDB --> Ch[chapter/book normalized joins]
  Reader --> LoadChapter[BibleRepository.loadChapter]
  LoadChapter --> EdenDB
  EdenDB --> VerseRows[verse + chapter + book + bible_text + translation]
  VerseRows --> BibleVerse[BibleVerse model]
  BibleVerse --> VerseUI[Reader verse list]
  Reader --> Progress[UserStudyRepository.saveProgress]
  Progress --> PersonalDB[(eden_user_data.db)]
```

### Verified behavior

- **Books/chapter list:** `_readAvailableLocations` joins `chapter` to `book` and orders by `canonical_order`.
- **Chapter loading:** `BibleRepository.loadChapter` joins `verse`, `chapter`, `book`, and `bible_text`.
- **Translation:** `_translationIdForName` resolves a `translation.translation_id`; default behavior selects KJV before the first translation.
- **Navigation:** Reader toolbar uses ordered `BibleLocation` records and chapter/book dropdowns.
- **Reading position:** `_recordProgress` saves book/chapter and optional verse in `eden_user_data.db`.
- **Restoration:** Settings remembers the last position and `_validSavedLocation` matches it against canonical locations.
- **Bookmarks/highlights/notes:** Long-press actions write to `eden_user_data.db`; they do not write to the Bible database.
- **Verse search:** `BibleSearchRepository` discovers normalized schema and maps references/word/phrase searches to canonical `verse_id` and `translation_id`.
- **Cross-references:** Deep Research and research repositories query derived cross-reference tables.
- **Offline:** The app reads its copied SQLite asset locally and has no requirement for network access for Scripture.

### Reader assumptions

The reader assumes:

- `book.name` is a canonical display name.
- `book.canonical_order` defines 1--66.
- `chapter.chapter_id` and `chapter.chapter_number` exist.
- `verse.verse_id` and `verse.verse_number` exist.
- `bible_text.verse_id` and `bible_text.translation_id` exist.
- `translation.name` provides selectable text editions.
- KJV is represented inside `bible_text`.

It has no adapter for a separate KJV table or an HGIB-to-KJV mapping table.

## F. Study Mode Architecture

The reader contains a real toggle named Study Mode and an interlinear mode keyed in [`bible_reader_screen.dart`](../lib/features/bible/presentation/bible_reader_screen.dart).

### Study flow

```mermaid
flowchart TD
  Toggle[Study Mode switch] --> LoadInterlinear[loadInterlinearChapter]
  LoadInterlinear --> EdenDB[EdenDatabaseService]
  EdenDB --> Heb[original_word_occurrence]
  EdenDB --> Greek[study_greek_word_complete]
  EdenDB --> AlignHeb[study_word_alignment]
  EdenDB --> AlignGreek[study_kjv_greek_alignment_corrected]
  Heb --> Builders[Interlinear word builders]
  Greek --> Builders
  AlignHeb --> Builders
  AlignGreek --> Builders
  Builders --> Tiles[Source words, gloss, transliteration, Strong, lemma]
  Tiles --> Sheet[Word Study bottom sheet]
  Sheet --> Morphology[Morphology details]
  Sheet --> Lexicon[Lexicon details]
  Sheet --> Strong[Strong details]
  Sheet --> Occurrences[Verse occurrences]
```

### Original-language implementation

- Hebrew/Aramaic comes primarily from `original_word_occurrence`.
- Greek comes from `study_greek_word_complete`.
- Greek Strong tags come from `study_greek_word_strong_complete`.
- Morphology details come from `original_morphology_code` and derived Greek component tables.
- Lexicon data comes from `lexicon_entry` and `study_lexicon_detail`.
- Strong details come from `strong_entry`.
- Hebrew alignment comes from `study_word_alignment`.
- Greek alignment comes from `study_kjv_greek_alignment_corrected`.
- Occurrences come from `study_strong_occurrence`, derived Strong search tables, and original-word occurrence joins.

Key SQL implementation is in [`bible_research_repository.dart`](../lib/features/bible/data/bible_research_repository.dart), especially `_loadInterlinearChapter`, `_loadMorphologyDetails`, `_loadLexiconDetails`, `_loadStrongDetails`, and `_searchMorphology`.

### Current conventions

- Chapter Study Mode resolves canonical `bible_text` verses and derived original-word IDs.
- Hebrew uses `verse_id`, `original_word_id`, `word_position`, and morphology tags.
- Greek uses `kjv_verse_id`, `greek_word_id`, `word_position`, and Strong-tag tables.
- Strong formats are parsed as H/G/A identifiers and numeric fallbacks.
- Extended Greek Strong identifiers are distinct from base Strong numbers.
- Alignment data is retained separately with alignment method, confidence, source, and KJV text links.
- Rendering warns that original-language links align to KJV wording and may not correspond word-for-word to a non-KJV translation.

This is a substantial implementation, not a placeholder. It depends strongly on derived tables and therefore will not be compatible with a raw HGIB/KJV database until an adapter creates or maps equivalent query data.

## G. New Database Compatibility Matrix

| Area | Current implementation | New DB compatibility | Required work | Risk |
|---|---|---|---|---|
| Bible reader | Normalized `book/chapter/verse/bible_text/translation` joins | Not directly | Map or adapt `kjv_verse`, preserve separate HGIB verse IDs | High |
| Book/chapter navigation | 66 books and `chapter_number` queried from normalized tables | Potentially compatible through `kjv_verse` grouping | Adapter must group 66 books and 1,189 chapters | High |
| Verse retrieval | `verse_id -> bible_text.translation_id -> text` | New KJV text is in `kjv_verse.verse_text` | Add a repository path keyed by `kjv_verse_id` | High |
| Study Mode | Chapter verse map plus derived interlinear/alignments | HGIB interlinear can supply words, but derived schemas differ | Map HGIB verse to KJV verse and expose original words by HGIB record | Critical |
| Interlinear words | `original_word_occurrence` and `study_greek_word_complete` | Must use HGIB `INTERLINEAR_WORD` plus preserved HGIB `VERSE` | Add normalized adapter queries, preserve word ordering and language | Critical |
| Strong's lookup | `strong_entry`, `study_strongs`, morphology and occurrences | Supplied structure says `STRONGS_WORD` is preserved; compatibility unknown until inspected | Verify exact columns/data, create lookup adapter | High |
| Word Study | Bottom sheet loads morphology, lexicon, Strong and verse context | Lexicon/morphology may require mapping from complete DB metadata | Extend models/adapters; do not assume columns match current `strong_entry`/lexicon | High |
| Search | FTS plus normalized KJV joins | KJV text may need dedicated `kjv_verse` search or derived FTS | Add dedicated text index/adapter; preserve full current search behavior | High |
| Bookmarks | Personal records keyed by book/chapter/verse | Compatible only if canonical book name/chapter/verse remain stable | Validate existing 31,102 verse coordinates; keep personal DB | Low |
| Highlights | Personal records keyed by book/chapter/verse/color | Same coordinate requirement | Retain user DB, test migration and rendering | Low |
| Offline operation | Asset copy to app documents and read-only open | Complete DB can remain local if bundled and copied safely | Update asset declaration/hash/copy lifecycle; size test | High |

## H. Feature Dependency Map

| Feature | Database dependency | Integration impact |
|---|---|---|
| Home/daily verse | `BibleRepository.loadDailyVerse`, normalized verse/bible_text joins | Rewrite/add adapter for `kjv_verse` while preserving category weighting |
| Bible reader | `availableLocations`, `loadChapter`, personal progress/highlights/notes | Canonical coordinate adapter required |
| Study Mode | Original-word tables, Greek derived tables, alignments | Highest-risk integration; HGIB mapping needed |
| Strong's lookup | `strong_entry`, `study_strongs`, Strong occurrence tables | Verify `STRONGS_WORD` and create compatibility records/adapters |
| Word Study | Morphology, lexicon, alignment, original word and KJV context | Requires full repository extension/test matrix |
| Deep Study/Research | Multiple research categories, cross-references, topics, places | Existing derived tables may remain but need source compatibility |
| Bible search | Normalized references and FTS/word occurrence | Add complete DB search path and exact pagination |
| Scripture Explorer | `loadChapter` and surrounding verse | Low/medium impact with canonical coordinate adapter |
| Bookmarks | Writable user DB only | Preserve; verify canonical names and verse numbering |
| Highlights | Writable user DB only | Preserve; test personal data independently |
| Reading history/progress | Writable user DB plus canonical location | Preserve personal DB; add no verse-ID foreign key |
| Daily verse | Canonical normalized KJV text | Adapter required; deterministic behavior must remain |
| Notes | Writable user DB | Preserve; no canonical DB writes |
| Cross-references | Research/cross-reference derived tables | Adapter needed unless current derived table is preserved |
| Eden AI | Canonical context repositories plus online gateway | Add complete DB retrieval adapter; verify evidence/citation behavior |
| Offline | Asset copy and read-only SQLite | Complete DB asset size and Android copy must be retested |

## I. Performance and Scalability Findings

### Positive findings

- `BibleRepository` caches default translation and available locations.
- `BibleSearchRepository` caches table discovery, normalized locations, and selected verse sets.
- `BibleResearchRepository` caches at most 32 interlinear chapter loads.
- Bible reader caches at most three displayed/prefetched chapters.
- Study interlinear loading is scoped to one chapter.
- The canonical database has dedicated indexes for Strong numbers, verse joins, word occurrences, alignments, lexicon lemmas, and chapter/verse references.

### Risks

1. **Asset size:** The configured database is 777 MB. Android asset copying, APK packaging, initial setup, disk usage, and ROM fragmentation require production testing.
2. **Full asset memory:** The non-Android copy path loads the entire asset into memory before writing a `.partial` file.
3. **Runtime freshness:** Existing `eden_bible_research_3.0.db` is reused without hash or asset identity comparison.
4. **Failed-copy recovery:** A corrupted or partially incompatible runtime file can remain and prevent a fresh copy.
5. **Interlinear chapter cost:** Loading a complete NT/HB chapter can join original words, Strong tags, alignments, KJV text, and source metadata. Pagination or lazy loading is not used.
6. **Large result sets:** Searches and Strong occurrence queries rely on limits but can still fetch large derived result sets or perform expensive broad `LIKE` searches.
7. **Transactions:** The read-only canonical database has no explicit transaction boundaries in repositories. The writable user database does limited migration-level rebuilding, not application-level batching for all operations.
8. **Concurrent access:** All Bible repositories share one `EdenDatabaseService` connection. This is preferable to many connections but can block if queries are long.
9. **Complete DB unknown:** The actual size and SQLite indexes of `eden_bible_complete.db` were not inspectable because it is absent.

## J. Existing Bugs and Technical Debt

1. **Asset/runtime freshness defect:** A retained 3.0 runtime database is not compared to the bundled asset.
2. **Failed runtime database self-healing defect:** Validation failure leaves the existing runtime file; subsequent opens skip copying.
3. **Documentation drift:** Some existing docs name a smaller root database or `.db` asset as current even though the configured asset is a compressed 777 MB database.
4. **Natural-SQL fallback code:** Search and diagnostics include schema discovery but repository assumptions remain normalized-table-specific.
5. **Translation mismatch:** Interlinear links are explicitly KJV and are only warned as potentially mismatched for alternate translations.
6. **Reading progress:** Save operations do not preserve visible/scroll verse offset, only chapter plus optional explicit verse.
7. **No complete DB file:** The key compatibility target is absent from the workspace.
8. **Tests rely on packaged 777 MB database setup:** Full suite runtime is substantial and database setup can dominate test duration.

## K. Test Results

### Executed

- `flutter analyze`: passed, "No issues found."
- Full unit/widget test invocation: 293 tests passed and 1 test failed.
- The sole failure was:
  - [`test/unit/bible_repository_test.dart`](../test/unit/bible_repository_test.dart): `Word Study prepares context for "What does agape mean?" from packaged database`
- Database inspection script:
  - Configured packaged asset is 777,097,216 bytes and passes `PRAGMA quick_check`.
  - `PRAGMA user_version = 2000`.
  - Root database is 417,484,800 bytes and also passes integrity.
- Backend TypeScript tests: not executed because `node`/`npm` were unavailable in the shell.

### Not executable

- `eden_bible_complete.db` integration/schema tests.
- Complete DB performance tests.
- Complete DB Android asset-copy test.
- Backend Vitest suite and TypeScript build.

The existing single Flutter failure is considered pre-existing and isolated unless rerun after database changes. It was not changed by this audit.

## L. Integration Risks

| Risk | Severity | Rationale |
|---|---:|---|
| Complete DB absent | Critical | No direct schema, size, index, or query validation is possible |
| Identifier incompatibility | Critical | HGIB `VERSE.ID`, `VERSE_TEXT.VERSE_ID`, KJV `kjv_verse_id`, and mapping IDs must remain distinct |
| Direct SQL assumptions | Critical | Reader/repository code assumes normalized `book/chapter/verse/bible_text/translation` tables |
| 3 John 1:15 unmapped coordinate | Critical | It must be isolated and never guessed into a KJV verse |
| Study alignment assumptions | High | Derived tables and Greek/KJV verse joins are not guaranteed in complete DB |
| KJV/HGIB ENGLISH conflation | High | KJV `verse_text` is not HGIB `ENGLISH` gloss text |
| Runtime asset replacement | High | Existing runtime DB freshness is not verified |
| Asset size/copy | High | 777 MB style packaging/copy behavior can cause install or startup regressions |
| Search migration | High | Existing FTS and word-occurrence indexes may not exist or match |
| Personal data preservation | Medium | Personal DB is separate and likely safe if it is never deleted |
| Settings/navigation | Low | Names and canonical coordinates can remain stable if adapter maps correctly |

## M. Recommended Integration Architecture

Do not replace the current database service by pointing it directly at the complete DB. First introduce a compatibility boundary:

1. **Preserve `eden_user_data.db`.** Never use the Bible replacement lifecycle to delete or rewrite personal data.
2. **Add a canonical Bible adapter/repository port** that presents the app's existing `BibleVerse`, `BibleLocation`, interlinear, Strong, lexicon, and search models.
3. **Use the complete DB's explicit mapping table** for HGIB-to-KJV verse resolution:
   - HGIB `VERSE.ID` / `VERSE_TEXT.VERSE_ID` remain HGIB coordinates.
   - `kjv_verse.kjv_verse_id` is a separate KJV coordinate.
   - `hgib_kjv_verse_map.hgib_verse_id` and `.kjv_verse_id` are joined only through the mapping table.
4. **Keep KJV text separate from HGIB glosses.** KJV reading/search must use `kjv_verse.verse_text`; Study alignment may use HGIB English only when explicitly identified.
5. **Map 3 John 1:15 carefully.** Return no KJV verse or guessed mapping for that unmapped HGIB coordinate.
6. **Use read-only access** for the canonical complete database.
7. **Fix runtime identity checks** before integration by comparing or recording asset hash against runtime database identity.
8. **Add database capabilities and feature flags** if both databases must coexist during migration.

The safest architecture is: complete database -> dedicated adapter/compatibility repository -> existing app-facing models -> existing UI. This preserves UI and personal-data behavior.

## N. Recommended Integration Phases

1. **Inventory the actual complete DB**
   - Verify all listed tables, columns, counts, indexes, metadata, and integrity.
   - Record schema SHA-256 and size.
2. **Build a read-only inspection harness**
   - Separate queries for KJV, HGIB, and mapping tables.
   - Test all canonical count assumptions.
3. **Create canonical coordinate adapters**
   - Map 66 books and 1,189 chapters.
   - Map every 31,102 KJV verses.
   - Preserve unmapped HGIB 3 John 1:15.
4. **Add Bible reader repository support**
   - KJV chapter loading.
   - Available locations.
   - Search and daily verse.
5. **Add Study/Word Study adapter support**
   - HGIB interlinear.
   - Strong lookup.
   - Morphology.
   - Lexicon.
   - KJV-aligned context only through the mapping table.
6. **Preserve user data**
   - Run migration tests around the separate `eden_user_data.db`.
   - Verify bookmarks, highlights, notes, progress, and history remain untouched.
7. **Productionize asset lifecycle**
   - Update asset declaration/hash.
   - Atomic Android copy.
   - Runtime hash/version validation.
   - Failed-copy self-healing.
8. **Performance and device validation**
   - APK/package size.
   - First launch copy time.
   - Chapter loading.
   - Strong lookup.
   - All-occurrence search.
   - Interlinear switching.
9. **Regression suite**
   - Unit, widget, repository, database, KJV/HGIB mapping, and unmapped-verse tests.
   - Eden AI source/citation tests.

## O. Final Readiness Verdict

### READY AFTER SPECIFIC FIXES

The app is architecturally mature enough to support a future database integration, and the separate personal-data database minimizes one major migration risk. However, direct integration is not safe at this point because:

- `eden_bible_complete.db` is absent and unvalidated.
- The current code has direct normalized-schema assumptions.
- HGIB, KJV, and mapping identifiers are distinct and currently unsupported by app-facing models.
- Runtime asset replacement lacks existing-file hash validation.
- Full complete-database performance and Android copy behavior are unknown.

No database integration work should begin until `eden_bible_complete.db` is supplied and this audit's schema, mapping, lifecycle, and test prerequisites are addressed.
