# Eden Bible Subsystem Forensic Architecture Audit

**Audit date:** 2026-11-09  
**Scope:** Bible data, SQLite access, retrieval, reader, local Scripture search, and directly connected reading state.  
**Execution mode:** Read-only audit. No application source, tests, or database records were changed.

## 1. Executive summary

The local database asset is a normalized, populated KJV Bible with a structurally complete Protestant canon: one canon row, 66 books (39 OT and 27 NT), 1,189 chapters, and 31,102 verses. Its one translation is KJV. The expected per-book chapter and verse totals match the stored data; chapter and verse numbering is contiguous; the verse text table has no blank or missing records; no duplicate KJV references or foreign-key violations were found. The Bible FTS5 index contains 31,102 records and matches its source verse text. Eleven requested passages were read from the database and match the expected KJV wording.

The core data is substantially stronger than the surrounding delivery and reader plumbing:

1. **High — Release reproducibility:** Both copies of the 398.14 MiB database are ignored by `.gitignore` and are not tracked. A clean checkout therefore lacks the asset named in `pubspec.yaml`, unless an undocumented external provisioning step supplies it.
2. **High — Incorrect Bible navigation order:** `BibleRepository.availableLocations()` orders by book name, not `book.canonical_order`. The reader's first/previous/next chapter logic uses that list, so opening the reader and navigating between books do not follow the KJV sequence.
3. **High — First-use cost:** The 398.14 MiB asset is loaded wholly into Dart memory and copied on first open. The home dashboard requests a daily verse on the app's initial `/home` route, so the Bible database can be opened before the user enters the Bible tab. The repository test's set-up took 6:34 in this environment.
4. **Medium — Diagnostics on interactive screens:** `diagnostics()` counts non-FTS tables and runs full `PRAGMA integrity_check`. The reader's study panel and research/explorer screens call it from widget builds. A read-only integrity check of this asset took over 180 seconds here before returning `ok`; it is unsuitable as an ordinary interactive-screen operation.
5. **Medium — Reader chapter errors are misrepresented:** The chapter `FutureBuilder` does not check `snapshot.hasError`; an exception is rendered as “No verses were returned,” and the failed future remains cached for that chapter.
6. **Medium — Search result semantics:** The active FTS query treats an unquoted phrase as a set of required terms, not an exact phrase. “The Lord is my shepherd” returns both Psalms 23:1 and Zechariah 13:7. The FTS branch also reports the current page size as `total`, not the actual match count.
7. **Medium — Provenance discrepancy:** The KJV translation catalog says “Public Domain,” but its linked imported `source_file` says `LICENSE UNKNOWN - VERIFY BEFORE REDISTRIBUTION`. Reconcile the source record before relying on redistribution status.

**Overall classification:** The KJV database itself is **VERIFIED FUNCTIONAL** for the measured structural checks and sampled retrieval/search cases. The shipped-runtime path is **PARTIALLY FUNCTIONAL**: the local development copy works, but its artifact is not versioned and the UI has navigation, error-state, and performance weaknesses. Whole-corpus textual equivalence to an independent KJV source was not proven by this audit.

## 2. Scope, evidence, and pre-existing worktree state

The initial repository status was `main...origin/main`, with pre-existing changes. They were left untouched. The database files did not appear in ordinary `git status` because `.gitignore` excludes them.

**Modified tracked paths at audit start**

`analysis_options.yaml`; `android/gradle.properties`; `docs/AI_GATEWAY_SETUP.md`; `docs/EDEN_AI_ARCHITECTURE.md`; `docs/EDEN_AI_DATA_FLOW.md`; `docs/EDEN_AI_RESEARCH_FLOW.md`; `docs/EDEN_DATABASE_CAPABILITY_MAP.md`; `lib/features/bible/data/bible_search_repository.dart`; `lib/features/bible/domain/bible_reference_parser.dart`; `lib/features/eden_ai/data/bible_context_retriever.dart`; `lib/features/eden_ai/domain/ai_context_builder.dart`; `lib/features/eden_ai/domain/eden_ai_citation_parser.dart`; `lib/features/eden_ai/domain/eden_ai_models.dart`; `lib/features/eden_ai/presentation/eden_ai_controller.dart`; `lib/features/home/presentation/home_screen.dart`; `lib/features/home/presentation/widgets/home_widgets.dart`; `pubspec.lock`; `server/src/config.ts`; `server/src/index.test.ts`; `server/src/index.ts`; `server/src/provider.test.ts`; `server/src/provider.ts`; `server/src/request.test.ts`; `server/src/request.ts`; `test/unit/ai_context_builder_test.dart`; `test/unit/bible_reference_parser_test.dart`; `test/unit/bible_repository_test.dart`; `test/unit/eden_ai_citation_parser_test.dart`; `test/unit/eden_ai_controller_test.dart`; `test/unit/eden_ai_models_test.dart`; `test/widget/bible_reader_search_test.dart`; `test/widget/home_test.dart`.

**Untracked paths at audit start**

`EDEN_AI_MODE_AWARE_RETRIEVAL_IMPLEMENTATION_PLAN.md`; `EDEN_AI_MODE_IMPLEMENTATION_PLAN.md`; `lib/features/eden_ai/domain/eden_ai_citation_evidence_verifier.dart`; `lib/features/eden_ai/domain/eden_ai_mode_workflow.dart`; `server/src/config.test.ts`; `test/unit/eden_ai_citation_evidence_verifier_test.dart`.

Findings below describe the checked-out contents, including existing Bible-related edits. They do not attribute those edits to this audit.

**Evidence collected:** source inspection; initial and final Git status; read-only SQLite queries against the declared asset; SHA-256 comparison of the two local database files; the existing SQLite schema report; and the existing targeted Flutter tests. The `sqlite3` Dart package used for inspection reported SQLite 3.53.4. That is the inspection runtime, not a measurement of every target device's platform SQLite version.

## 3. Database identification and runtime path

| Item | Finding |
|---|---|
| Declared Bible asset | `assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0.db`, configured in `lib/core/constants/app_config.dart` and declared in `pubspec.yaml` |
| Local asset size | 417,484,800 bytes (398.14 MiB) |
| Local root-level duplicate | `EDEN_BIBLE_FINAL_RESEARCH_1.0.db`, same size and SHA-256 as the asset |
| SHA-256 for both local copies | `11991734DAB04A9F05B697CDE0A581CCFC6CEA60FC050D89E61CBF6C94E466D6` |
| File used by the app | The declared `assets/database/...` asset; the root-level duplicate is not referenced by app code |
| Runtime copy path | `getApplicationDocumentsDirectory()/eden_bible_research_1.0.db` |
| Open mode | `readOnly: true` |
| SQLite `user_version` | 2000 |
| Integrity check | `PRAGMA integrity_check` returned `ok` |
| Foreign-key check | `PRAGMA foreign_key_check` returned no rows |

`EdenDatabaseService.open()` resolves an app-documents path, copies the asset if that file does not exist, then opens the copy read-only. This is the intended runtime path. No target-device installation or app sandbox was available, so an already-installed device's actual copy and version cannot be confirmed.

**Release blocker:** `.gitignore` lines 51-52 explicitly ignore both database paths. `git ls-files` returned no tracked database asset, and `git check-ignore -v` confirmed both ignore rules. The file is present only in this workspace. A fresh clone/build needs a documented, reliable artifact-delivery step; simply removing the ignore rule is not recommended until the source and redistribution records are reconciled.

The existing runtime copy is trusted solely because it exists. `_ensureDatabaseAssetCopied()` does not compare a hash, schema version, or asset version when the file is already present. An app upgrade that changes the bundled database can therefore continue opening a stale on-device copy.

## 4. Bible subsystem architecture

### Dependency and execution map

```text
App starts at /home
  -> HomeScreen watches homeDashboardProvider
  -> HomeActivityService.load()
  -> BibleRepository.loadDailyVerse()
  -> EdenDatabaseService.open()
  -> declared asset copied (if runtime file is absent), then opened read-only

Bible destination (/bible)
  -> GoRouter -> BibleReaderScreen
  -> bibleRepositoryProvider -> BibleRepository
  -> availableLocations() + UserStudyRepository.latestProgress()
  -> user selection -> cached loadChapter(book, chapter) Future
  -> verse/chapter/book/translation JOIN -> FutureBuilder -> lazy ListView

Bible search (/bible/search)
  -> BibleSearchScreen -> BibleSearchRepository.search()
  -> normalized-schema detection -> BibleReferenceParser for references
  -> FTS5 bible_fts for text, LIKE fallback on FTS error
  -> BibleVerse/BibleSearchResult -> highlighted result list

Long-press verse / reading progress
  -> UserStudyRepository
  -> separate writable eden_user_data.db (progress, history, bookmarks,
     highlights, notes); not the read-only Scripture database

Home, Scripture Explorer, and local Bible-context retrieval
  -> reuse BibleRepository or BibleSearchRepository
```

`EdenDatabaseService` is a lazy Riverpod provider shared by the Bible and search repositories in a provider container. The service caches a `Database` instance and exposes `close()`, but the provider does not register a disposal callback. `BibleRepository` handles daily verse, location, chapter, and diagnostics operations. `BibleSearchRepository` separately discovers schema, parses references, executes FTS/text searches, and exposes translations. This is a mostly coherent normalized data access boundary; database lifecycle, translation selection, and canonical navigation are not consistently owned by a domain/controller layer.

### Runtime flow details

1. `EdenShell` routes the Bible tab to `/bible`; the router builds `BibleReaderScreen`.
2. The reader starts `availableLocations()` and `latestProgress()` during `initState`.
3. It restores a saved book/chapter only when `rememberLastPosition` is enabled and that location is present. Otherwise it selects `locations.first`.
4. It requests a chapter through `BibleRepository.loadChapter()`, cached in an unbounded map keyed by `book:chapter`.
5. The repository looks up KJV's `translation_id`, joins `verse`, `chapter`, `book`, and `bible_text`, and orders returned verses by `verse_number`.
6. The reader renders one row per verse with `ListView.separated`; it provides font controls, a chapter dropdown, adjacent-chapter buttons, and long-press actions.

`HomeActivityService.load()` calls `loadDailyVerse()`, and `HomeScreen` watches that dashboard provider. As a result, the initial home route can trigger the 398 MiB database copy/open before the Bible tab is selected.

## 5. Actual SQLite schema

### Normalized Scripture relationship

The actual chain is:

```text
canon (1 Protestant 66-book record)
  -> book (66 canonical records, canonical_order 1..66)
  -> chapter (1,189 records)
  -> verse (31,102 records)
  -> bible_text (31,102 KJV rows; one row per verse/translation)
  -> translation (one record: KJV)
```

### Core table definitions

| Table | Columns and relationships | Keys/constraints | Rows |
|---|---|---|---:|
| `canon` | `canon_id`, `name`, `description` | PK `canon_id`; unique `name` | 1 |
| `book` | `book_id`, `canon_id`, `canonical_order`, `osis_id`, `name`, `testament`, `osis_code` | PK `book_id`; FK `canon_id`; unique `osis_id`, `name` | 66 |
| `chapter` | `chapter_id`, `book_id`, `chapter_number` | PK `chapter_id`; FK `book_id`; unique `(book_id, chapter_number)` | 1,189 |
| `verse` | `verse_id`, `chapter_id`, `verse_number` | PK `verse_id`; FK `chapter_id`; unique `(chapter_id, verse_number)` | 31,102 |
| `translation` | `translation_id`, `name`, `language`, `edition`, `status`, `source_id` | PK `translation_id`; unique `name`; FK `source_id` | 1 |
| `bible_text` | `text_id`, `verse_id`, `translation_id`, `text`, `strongs`, `verification_status`, `source_id`, `import_run_id`, `original_record_id` | PK `text_id`; FKs `verse_id`, `translation_id`, `source_id`, `import_run_id`; unique `(verse_id, translation_id)` | 31,102 |

Declared data types are primarily `INTEGER` and `TEXT`. The core tables do not declare `NOT NULL` or positive-number `CHECK` constraints for every relationship/number field, and `book.canonical_order` is not declared unique. The inspected rows nevertheless satisfy the expected identifiers and ranges. Referential constraints exist in the schema; the read-only inspection connection reported `PRAGMA foreign_keys=0` (enforcement is connection-configured), while `foreign_key_check` found no current violations.

### Other database objects

SQLite reported 56 tables, 37 explicit indexes, 10 views, and no triggers. Table totals include FTS5 shadow/support tables. The logical Bible/search tables include:

- Core: `canon`, `book`, `chapter`, `verse`, `translation`, `bible_text`.
- Scripture search/structure: `bible_fts`, `sentence`, `sentence_fts`, `word_occurrence`, `v_verse_reference`, `v_sentence`, `v_word_occurrence`.
- Bible study/research: `bible_place`, `bible_strong_link`, `verse_place`, `research_cross_reference`, `research_topic`, `research_topic_verse`, `study_bookmarks`, `study_cross_references`, `study_highlights`, `study_notes`, `study_strong_occurrence`, `study_strongs`, `study_strong_search`, `study_verse_notes`, `original_language_verse`, `original_word_occurrence`, `strong_entry`, `lexicon_entry`, `morphology_record`, `v_cross_reference_graph`, `v_original_language_verse`, `v_original_word_study`, `v_place_study`, `v_strong_number_lookup`, `v_strong_study`, `v_study_verse_notes`.
- Source/import/support: `research_source`, `research_attribution`, `research_data_dictionary`, `research_validation`, `source_file`, `import_event`, `import_run`, `unresolved_record`, `metadata`, `android_metadata`, `reading_plans`, `reading_plan_days`, `prayer_journal`.
- FTS5 also creates shadow tables such as `bible_fts_data`, `bible_fts_idx`, `bible_fts_content`, and `bible_fts_docsize` (and equivalent sentence/Strong's search tables).

Core indexes include `idx_chapter_book_number(book_id, chapter_number)`, `idx_bible_text_verse_translation(verse_id, translation_id)`, `idx_bible_reference(translation_id, verse_id)`, and `idx_bible_text_source(source_id)`. Unique constraints also provide SQLite autoindexes. `bible_fts` is an internal-content FTS5 table with `text_id`, `verse_id`, and `testament` unindexed; searchable `book_name` and `text`; and `unicode61 remove_diacritics 1` tokenization. No FTS maintenance triggers were present.

`v_verse_reference` exposes the normalized reference/text join, but the shipped normalized-schema search path uses explicit joins instead. It is referenced by the repository's alternate/legacy search path. The current reader does not use `canon` or `osis_code`; it uses full book names.

### Auxiliary logical table inventory

The following are the 35 non-core logical tables and their actual row counts. The table columns/keys below are from `PRAGMA table_info` and the stored DDL. These tables enlarge the database substantially, but their existence does not mean the Bible reader has a corresponding feature. In the active Bible UI/repository path, only `bible_fts` is used from this inventory.

| Table | Rows | Columns; keys and relationships |
|---|---:|---|
| `android_metadata` | 1 | `locale`; SQLite/platform metadata |
| `bible_place` | 40 | `place_id` PK, `name`, `alternate_names`, `place_type`, coordinates/precision/status, `description`, `source_id` FK to `research_source` |
| `bible_strong_link` | 318,993 | `link_id` PK, `text_id` FK to `bible_text`, `strong_number`, `source_id` FK to `source_file`, `import_run_id` FK to `import_run`, `verification_status`; unique `(text_id,strong_number)` |
| `sentence` | 35,101 | `sentence_id` PK, `text_id` FK to `bible_text`, `verse_id` FK to `verse`, `sentence_position`, `sentence_text`, `normalized_text`, `word_count`; unique `(text_id,sentence_position)` |
| `sentence_fts` | 35,101 | FTS5 external-content index over sentence ID/text/verse/book/sentence text; associated FTS shadow tables |
| `word_occurrence` | 790,612 | `occurrence_id` PK, `text_id` FK to `bible_text`, `verse_id` FK to `verse`, word position/forms/offsets; unique `(text_id,word_position)` |
| `lexicon_entry` | 11,847 | `lexicon_entry_id` PK, language/lemma/transliteration/definition/references/raw text, `source_id` FK to `source_file`, `import_run_id` FK to `import_run`, original ID/status |
| `morphology_record` | 8,674 | `morphology_id` PK, language/Strong number/lemma/tag/surface form, `source_id` FK to `source_file`, `import_run_id` FK to `import_run`, original ID/status |
| `original_language_verse` | 31,102 | `original_verse_id` PK, `verse_id` FK to `verse`, language/source/text/normalized text/transliteration/word count/status; unique `(verse_id,language,source_id)` |
| `original_word_occurrence` | 355,850 | `original_word_id` PK, original verse/verse FKs, language/position/forms/lemma/transliteration/Strong/morphology/offset/status/source fields; unique `(original_verse_id,word_position)` |
| `strong_entry` | 14,197 | `strong_entry_id` PK, Strong/language/lemma/transliteration/pronunciation/definition/derivation, source/import FKs, original ID/status; unique `(strong_number,language,source_id)` |
| `study_strongs` | 14,089 | `strong_number` PK, language/numeric number/count/lemma forms/definition/transliteration/pronunciation/derivation/source entry ID |
| `study_strong_occurrence` | 374,069 | `occurrence_id` PK, `text_id` and `verse_id` FKs, occurrence index/Strong/language/English phrase/original lemma/morphology/source position/offsets; Strong FK to `study_strongs` |
| `study_strong_search` | 374,069 | FTS5 external-content index on `study_strong_occurrence` (`strong_number`, `english_phrase`, `original_lemma`, `morphology`); associated FTS shadow tables |
| `study_verse_notes` | 6,959 | `note_id` PK, `verse_id` FK to `verse`, note type/catch word/text/source note ID |
| `study_bookmarks` | 0 | `bookmark_id` PK, `verse_id` FK to `verse` with cascade, label, creation time |
| `study_cross_references` | 0 | `cross_reference_id` PK, `verse_id` FK to `verse` with cascade, target OSIS/reference/type/note |
| `study_highlights` | 0 | `highlight_id` PK, `verse_id` FK to `verse` with cascade, color/selected text/offsets/creation time |
| `study_notes` | 0 | `study_note_id` PK, `verse_id` FK to `verse` with cascade, title/body/timestamps |
| `verse_place` | 10,354 | `verse_place_id` PK, `verse_id` and `place_id` FKs with cascade, match text/method/confidence/note; unique `(verse_id,place_id,match_method)` |
| `research_cross_reference` | 310,487 | `cross_reference_id` PK, source/target verse FKs with cascade, reference strings/type/score/shared count, optional source FK/note; unique source-target-type |
| `research_topic` | 10 | `topic_id` PK, unique name, description/source type, optional `source_id` FK |
| `research_topic_verse` | 4,781 | composite PK `(topic_id,verse_id)`, topic and verse FKs, relationship type/confidence |
| `research_source` | 6 | `source_id` PK, unique short name, title/version/language/data type/license/attribution/URL/citation/notes |
| `research_attribution` | 4 | `attribution_id` PK, `source_id` FK, component/attribution/license; unique `(source_id,component)` |
| `source_file` | 5 | `source_id` PK, unique path, filename/hash/license status/source family/notes |
| `import_run` | 1 | `run_id` PK, start/completion/status/script |
| `import_event` | 5 | `event_id` PK, source and import-run FKs, category/attempted/imported/rejected/status |
| `unresolved_record` | 0 | `unresolved_id` PK, source/import FKs, original ID/category/reason/raw text/status |
| `research_validation` | 12 | `validation_id` PK, run time/check/status/expected and actual counts/details |
| `research_data_dictionary` | 12 | `object_name` PK, object type/purpose/mobile use |
| `metadata` | 44 | `key` PK, non-null `value` |
| `reading_plans` / `reading_plan_days` | 0 / 0 | Plan/day IDs and reference ranges; `reading_plan_days.plan_id` references `reading_plans` with cascade |
| `prayer_journal` | 0 | Prayer ID/title/body/answered/timestamps |

The ten views are `v_cross_reference_graph`, `v_original_language_verse`, `v_original_word_study`, `v_place_study`, `v_sentence`, `v_strong_number_lookup`, `v_strong_study`, `v_study_verse_notes`, `v_verse_reference`, and `v_word_occurrence`; they project the corresponding research/verse tables. Only `v_verse_reference` is used by a non-normalized fallback path.

`sentence_fts` and `study_strong_search` are external-content FTS5 indexes; their underlying content tables are populated. There are no triggers in the database, so those external-content indexes are not automatically maintained if the read-only asset is rebuilt or edited outside its import process. They are not used by the current Bible text search repository.

## 6. KJV canonical verification

The database contains exactly one canon row named **“Protestant 66-book canon”**, not 66 canon rows. The 66 `book` rows are canonical books, and the 1,189 chapter/31,102 verse rows are separate hierarchical records. The one translation row is `KJV` / `King James Version (1769)`. No additional translation or noncanonical book records were found.

Each book's actual chapter count and verse total matched the conventional KJV reference totals below. Chapter numbers span 1 through the expected maximum, with the expected number of distinct chapters. The database's uniqueness constraints and per-chapter `MIN(verse_number)=1`, `MAX(verse_number)=COUNT(*)` check found no missing or duplicated verse numbers.

| Book | Testament | Expected chapters | Actual chapters | Expected/known verse structure | Actual verses | Status |
|---|---|---:|---:|---:|---:|---|
| Genesis | OT | 50 | 50 | 1,533 | 1,533 | PASS |
| Exodus | OT | 40 | 40 | 1,213 | 1,213 | PASS |
| Leviticus | OT | 27 | 27 | 859 | 859 | PASS |
| Numbers | OT | 36 | 36 | 1,288 | 1,288 | PASS |
| Deuteronomy | OT | 34 | 34 | 959 | 959 | PASS |
| Joshua | OT | 24 | 24 | 658 | 658 | PASS |
| Judges | OT | 21 | 21 | 618 | 618 | PASS |
| Ruth | OT | 4 | 4 | 85 | 85 | PASS |
| 1 Samuel | OT | 31 | 31 | 810 | 810 | PASS |
| 2 Samuel | OT | 24 | 24 | 695 | 695 | PASS |
| 1 Kings | OT | 22 | 22 | 816 | 816 | PASS |
| 2 Kings | OT | 25 | 25 | 719 | 719 | PASS |
| 1 Chronicles | OT | 29 | 29 | 942 | 942 | PASS |
| 2 Chronicles | OT | 36 | 36 | 822 | 822 | PASS |
| Ezra | OT | 10 | 10 | 280 | 280 | PASS |
| Nehemiah | OT | 13 | 13 | 406 | 406 | PASS |
| Esther | OT | 10 | 10 | 167 | 167 | PASS |
| Job | OT | 42 | 42 | 1,070 | 1,070 | PASS |
| Psalms | OT | 150 | 150 | 2,461 | 2,461 | PASS |
| Proverbs | OT | 31 | 31 | 915 | 915 | PASS |
| Ecclesiastes | OT | 12 | 12 | 222 | 222 | PASS |
| Song of Solomon | OT | 8 | 8 | 117 | 117 | PASS |
| Isaiah | OT | 66 | 66 | 1,292 | 1,292 | PASS |
| Jeremiah | OT | 52 | 52 | 1,364 | 1,364 | PASS |
| Lamentations | OT | 5 | 5 | 154 | 154 | PASS |
| Ezekiel | OT | 48 | 48 | 1,273 | 1,273 | PASS |
| Daniel | OT | 12 | 12 | 357 | 357 | PASS |
| Hosea | OT | 14 | 14 | 197 | 197 | PASS |
| Joel | OT | 3 | 3 | 73 | 73 | PASS |
| Amos | OT | 9 | 9 | 146 | 146 | PASS |
| Obadiah | OT | 1 | 1 | 21 | 21 | PASS |
| Jonah | OT | 4 | 4 | 48 | 48 | PASS |
| Micah | OT | 7 | 7 | 105 | 105 | PASS |
| Nahum | OT | 3 | 3 | 47 | 47 | PASS |
| Habakkuk | OT | 3 | 3 | 56 | 56 | PASS |
| Zephaniah | OT | 3 | 3 | 53 | 53 | PASS |
| Haggai | OT | 2 | 2 | 38 | 38 | PASS |
| Zechariah | OT | 14 | 14 | 211 | 211 | PASS |
| Malachi | OT | 4 | 4 | 55 | 55 | PASS |
| Matthew | NT | 28 | 28 | 1,071 | 1,071 | PASS |
| Mark | NT | 16 | 16 | 678 | 678 | PASS |
| Luke | NT | 24 | 24 | 1,151 | 1,151 | PASS |
| John | NT | 21 | 21 | 879 | 879 | PASS |
| Acts | NT | 28 | 28 | 1,007 | 1,007 | PASS |
| Romans | NT | 16 | 16 | 433 | 433 | PASS |
| 1 Corinthians | NT | 16 | 16 | 437 | 437 | PASS |
| 2 Corinthians | NT | 13 | 13 | 257 | 257 | PASS |
| Galatians | NT | 6 | 6 | 149 | 149 | PASS |
| Ephesians | NT | 6 | 6 | 155 | 155 | PASS |
| Philippians | NT | 4 | 4 | 104 | 104 | PASS |
| Colossians | NT | 4 | 4 | 95 | 95 | PASS |
| 1 Thessalonians | NT | 5 | 5 | 89 | 89 | PASS |
| 2 Thessalonians | NT | 3 | 3 | 47 | 47 | PASS |
| 1 Timothy | NT | 6 | 6 | 113 | 113 | PASS |
| 2 Timothy | NT | 4 | 4 | 83 | 83 | PASS |
| Titus | NT | 3 | 3 | 46 | 46 | PASS |
| Philemon | NT | 1 | 1 | 25 | 25 | PASS |
| Hebrews | NT | 13 | 13 | 303 | 303 | PASS |
| James | NT | 5 | 5 | 108 | 108 | PASS |
| 1 Peter | NT | 5 | 5 | 105 | 105 | PASS |
| 2 Peter | NT | 3 | 3 | 61 | 61 | PASS |
| 1 John | NT | 5 | 5 | 105 | 105 | PASS |
| 2 John | NT | 1 | 1 | 13 | 13 | PASS |
| 3 John | NT | 1 | 1 | 14 | 14 | PASS |
| Jude | NT | 1 | 1 | 25 | 25 | PASS |
| Revelation | NT | 22 | 22 | 404 | 404 | PASS |
| **Total** | **OT 39 / NT 27** | **1,189** | **1,189** | **31,102** | **31,102** | **PASS** |

**Identifier note:** `canonical_order` is 1-66 and `osis_code` contains useful short codes such as `Gen`, `Exod`, and `Ps`. The separate column named `osis_id` contains `B1` through `B66`, not standard OSIS book identifiers. The app currently queries full book names, so this metadata inconsistency does not break the current reader; consumers should not treat those `B#` values as OSIS IDs.

The checks establish chapter/verse reference continuity and conventional per-book counts. They do not compare all 1,189 chapter-specific verse maxima against a separately provisioned canonical reference manifest; that should be added to CI if exact versification regression proof is required.

## 7. Data integrity and passage checks

| Check | Result |
|---|---|
| `PRAGMA integrity_check` | `ok` |
| `PRAGMA foreign_key_check` | 0 rows |
| Canonical book/chapter/verse totals | 66 / 1,189 / 31,102 |
| KJV `bible_text` rows | 31,102 |
| KJV rows with null/empty text or missing verse text | 0 |
| Duplicate KJV chapter/verse references | 0 |
| Chapters with non-contiguous verse numbering | 0 |
| Bible FTS records | 31,102 |
| FTS rows whose text ID, verse ID, or text mismatched `bible_text` | 0 |
| `bible_text.verification_status` distribution | 31,102 `VERIFIED` rows |

The stored book/canon/translation joins and FK check found no orphaned book/chapter/verse relationships. The database uses explicit FKs and unique constraints rather than a denormalized `book/chapter/verse/text` table.

### Requested passage samples

All rows below were queried from the bundled asset through the `bible_text -> verse -> chapter -> book -> translation` join. The reference label and verse number matched the requested passage, and the text matched the expected KJV wording.

| Requested passage | Stored book/chapter/verse | Stored KJV text |
|---|---|---|
| Genesis 1:1 | Genesis 1:1 | In the beginning God created the heaven and the earth. |
| Genesis 1:31 | Genesis 1:31 | And God saw every thing that he had made, and, behold, it was very good. And the evening and the morning were the sixth day. |
| Psalm 23:1 | Psalms 23:1 | The Lord is my shepherd; I shall not want. |
| Psalm 119:105 | Psalms 119:105 | Thy word is a lamp unto my feet, and a light unto my path. |
| Isaiah 53:5 | Isaiah 53:5 | But he was wounded for our transgressions, he was bruised for our iniquities: the chastisement of our peace was upon him; and with his stripes we are healed. |
| Matthew 1:1 | Matthew 1:1 | The book of the generation of Jesus Christ, the son of David, the son of Abraham. |
| John 1:1 | John 1:1 | In the beginning was the Word, and the Word was with God, and the Word was God. |
| John 3:16 | John 3:16 | For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life. |
| Romans 8:28 | Romans 8:28 | And we know that all things work together for good to them that love God, to them who are the called according to his purpose. |
| Zechariah 13:1 | Zechariah 13:1 | In that day there shall be a fountain opened to the house of David and to the inhabitants of Jerusalem for sin and for uncleanness. |
| Revelation 22:21 | Revelation 22:21 | The grace of our Lord Jesus Christ be with you all. Amen. |

These are strong samples, not a full-text comparison of all 31,102 rows against an independently sourced KJV corpus. The row-level `VERIFIED` marker is database metadata and is not, by itself, proof of independent textual verification.

### Source provenance

The `translation` row identifies `KJV`, edition `King James Version (1769)`, status `VERIFIED SOURCE IMPORT`, and `source_id=1`. Its linked `research_source` declares “Public Domain”; the linked `source_file` is `bible_kjv_export_clean.csv`, SHA-256 `2a107649a0a27649ef51c3efa38173ae5a68ee815e0fa0f1843365d10ed64bf6`, and `license_status` is `LICENSE UNKNOWN - VERIFY BEFORE REDISTRIBUTION`. This catalog/import inconsistency is unresolved. The local database itself is not Git-tracked, so provenance and redistribution also affect how the app can be released.

## 8. Retrieval implementation and behavior

### Book and chapter retrieval

`BibleRepository.availableLocations()` selects distinct `book.name` and `chapter_number`, ordered by `b.name, c.chapter_number`. It does not use the available `canonical_order`, and does not join `translation`/`bible_text` to ensure a location has KJV text. In this asset the KJV chapters are complete, so the latter does not create an empty chapter; the ordering is still incorrect.

`BibleRepository.loadChapter()` filters on exact book name, chapter number, and the selected default translation. It joins the normalized tables and orders by ascending verse number. It returns an empty list for an unknown/unavailable location; the repository does not validate result completeness itself. An equivalent normalized join was queried against the production asset, and the surrounding real-database tests passed, but there is no direct real-database `loadChapter()` unit test.

`_defaultTranslationId()` prefers `LOWER(name)='kjv'` and otherwise falls back to the first translation or ID 1. This asset contains KJV, so the fallback is not reached for the inspected database. For the strict KJV product requirement, silently selecting another translation or a synthetic ID would be unsafe if a future asset omitted KJV.

### Reading history and verse actions

Reading progress, history, bookmarks, highlights, and notes are stored in the separate writable `eden_user_data.db`, not in the Scripture asset. Progress is saved by book/chapter; the reader neither records the visible verse/scroll offset nor restores it. Long-press actions call the study repository to save/toggle bookmarks, highlights, or notes. No Bible database write is attempted.

## 9. Bible reader architecture

| Reader surface | Classification | Observed behavior |
|---|---|---|
| Book/chapter location loading | PARTIALLY FUNCTIONAL | Async `FutureBuilder`; explicit loading and initial location error state, but alphabetical rather than canonical order |
| Chapter loading | PARTIALLY FUNCTIONAL | Async chapter future and verse list; does not distinguish query exception from empty result |
| Verse rendering | VERIFIED FUNCTIONAL (sampled) | Stored text rendered as verse-number `RichText` rows in a lazy `ListView.separated` |
| Previous/next chapter | PARTIALLY FUNCTIONAL | Uses adjacent items in the misordered `availableLocations` list |
| Book/chapter picker | PARTIALLY FUNCTIONAL | One eager dropdown containing all 1,189 chapter locations; no separate book-first selector |
| Font controls | IMPLEMENTED | In-memory 14-28 range; changing font rebuilds the reader, no persistence |
| Reading-position restore | PARTIALLY FUNCTIONAL | Restores book/chapter only if the setting is enabled; does not restore verse or scroll offset |
| Verse action sheet | IMPLEMENTED | Long-press launches AI context, Scripture Explorer, bookmark, highlight, and note actions |
| Study mode | PARTIALLY FUNCTIONAL | Displays database diagnostics/table presence; it does not itself execute those study domains |

On fast chapter changes, each request is kept in `_chapterFutures`; the keyed `AnimatedSwitcher` prevents the new chapter widget from being confused with the previous location, but outstanding requests are not cancelled and the map is never bounded/cleared. Revisited chapters reuse their future, including a failed future. The chapter `FutureBuilder` uses `snapshot.data ?? []` and only distinguishes “loading” from “done”; an exception therefore appears as “No verses were returned.” By contrast, location-loading errors have an explicit error message, and Scripture Explorer has its own error and missing-verse messages.

Long Psalm chapters are rendered through a lazy list, which avoids eagerly building every verse widget. The 1,189-item dropdown and the cached chapter results still create avoidable work/memory as a session progresses. No reader scroll-performance benchmark or position-restoration test exists.

## 10. Bible search architecture

For the inspected normalized schema, `BibleSearchRepository.search()`:

1. Discovers tables and columns.
2. Recognizes `book`, `chapter`, `verse`, `bible_text`, and `translation`.
3. Parses a potential Bible reference against normalized locations.
4. Sends recognized references through normalized joins.
5. Sends text queries to `bible_fts` with `MATCH` and BM25 ranking.
6. Uses normalized `LIKE` search only if FTS throws; if FTS returns an empty list, it returns that empty list without fallback.

The actual `bible_fts` table is a populated internal-content FTS5 index. Its 31,102 rows matched all 31,102 source text IDs, verse IDs, and text values. The user-requested terms all returned real KJV rows: `Jesus`, `Faith`, `Grace`, `Love`, `The Lord is my shepherd`, and `For God so loved the world`. The final phrase returned John 3:16. The shepherd query also returned Zechariah 13:7 because the unquoted query requires the tokens but does not require the exact phrase/order. The search UI highlights the literal full query, so such token matches can be unhighlighted.

`BibleSearchResult.total` in the FTS branch is set to `rows.length`, which is only the current limited page (default 30), not the total number of matches. The UI currently does not expose pagination or use this total, but repository clients can receive a false count. FTS exceptions are broadly caught and silently trigger a slower `LIKE` fallback; FTS errors are not surfaced or logged. `availableTranslations()` also converts any database error into an empty translation list.

The reference lookup path handles references separately from full-text FTS. `v_verse_reference` is present and supports the alternate path; the current normalized path explicitly joins core tables. `BibleSearchScreen` submits only on keyboard action or button tap, shows loading/error/empty states, and highlights a literal substring. There is no incremental/debounced search or pagination control.

**Classification:** VERIFIED FUNCTIONAL for the inspected KJV text index and tested query set; PARTIALLY FUNCTIONAL for phrase semantics, totals, fallback observability, and UI navigation through search result pages.

## 11. Performance and resource management

| Cost/risk | Evidence and impact |
|---|---|
| Large asset copy | 417,484,800 bytes; `_ensureDatabaseAssetCopied()` calls `rootBundle.load()` then writes the complete byte buffer. This creates a large memory and I/O spike on first open. |
| Work occurs on the initial route | `/home` is the initial route; `HomeScreen` watches the dashboard, whose `HomeActivityService.load()` calls `loadDailyVerse()` and opens the Bible database. |
| Measured cold test setup | In `flutter test test/unit/bible_repository_test.dart`, the existing `setUpAll` copy/open phase reached its first test at 06:34; all 14 tests passed at 07:05. These are measurements of this Windows test environment, not a mobile-device benchmark. |
| Full integrity diagnostics | Read-only `PRAGMA integrity_check` returned `ok` but took more than 180 seconds in this environment. `diagnostics()` also counts each non-FTS table. Reader study mode and research/explorer UI invoke diagnostics, making this work user-triggerable. |
| Query indexing | Chapter/book and verse/text join indexes exist; whole-chapter reads are bounded by one selected chapter and sorted by verse number. |
| FTS | FTS5 index is complete and consistent; current text search uses the index. The fallback `LIKE '%term%'` path scans text when FTS fails. |
| Connection/cache lifecycle | The service caches a connection per instance; provider disposal does not close it. The reader caches all chapter futures without a limit. |
| UI build work | Chapter text uses a lazy list, but the dropdown constructs all 1,189 chapter options. Font/reader state changes rebuild the reader subtree. |
| Measurement gaps | No target-device cold-open, query-plan, memory, or long-chapter frame-time benchmarks are in the test suite. Platform SQLite version/performance was not measurable from this workspace. |

The local code uses asynchronous `sqflite` APIs and awaits the operations; it does not create its own isolate or specify a background executor. The native plugin's dispatch behavior is platform-dependent. No claim is made here that every native database operation executes on a particular thread on every supported device.

## 12. Existing test coverage and observed results

### Tests inspected

- `test/unit/bible_repository_test.dart`: bundled DB setup; daily verse; exact John 3:16 reference/text; concurrent reference/text searches; FTS introspection helper; actual Bible search; AI-context adapter cases; no-match and incomplete-reference behavior; missing-schema and translation safeguards.
- `test/unit/bible_reference_parser_test.dart`: reference parsing, location validation, and numeric bounds.
- `test/unit/database_models_test.dart`: basic model construction.
- `test/widget/bible_reader_search_test.dart`: reader/search/research widgets, but repositories are fakes for display tests.
- `test/widget/home_test.dart`: home behavior with fake Bible data.

### Validation run during this audit

| Command | Result |
|---|---|
| `flutter test test/unit/bible_repository_test.dart` | **14 passed**; includes real bundled database queries and exact John 3:16 assertion |
| `flutter test test/unit/bible_reference_parser_test.dart test/widget/bible_reader_search_test.dart` | **6 passed, 2 failed**. The `Study tools expose Scripture search and research actions` test timed out in `pumpAndSettle` at line 162; `Deep Research searches Scripture and opens a result in context` timed out at line 199. Both paths invoke database diagnostics not overridden by the fake repository, leaving the diagnostic/loading animation active during settling. No test or code was changed to mask these failures. |

The widget fake uses “one and only Son” for John 3:16, which is not the KJV wording (“only begotten Son”). That is a mock value, not evidence that the bundled Bible text is wrong; it does mean the widget tests do not enforce the KJV-only text requirement.

### Proposed Bible verification matrix

| Area | Current evidence | Recommended automated check |
|---|---|---|
| Asset availability/initialization | Test copies asset and opens it | CI verifies the provisioned asset exists, matches an approved hash, opens read-only, and has the expected schema/version |
| Book retrieval/order | SQL confirms 66 ordered books; repository order differs | Assert `availableLocations()` begins Genesis 1, follows all 66 canonical orders, and has 1,189 chapters |
| Chapter retrieval | SQL and sample passages verified; no direct repository chapter test | Test Genesis 1, Psalm 119, boundary chapters, invalid location, and strictly increasing verse numbers through `BibleRepository.loadChapter()` |
| Verse retrieval/passages | John 3:16 exact test; 11 direct SQL samples | Test all requested references through the repository and compare to independently sourced expected text/checksums |
| Canon/chapter/verse completeness | SQL counts and contiguous numbering pass | CI compares every book and every chapter's verse maximum with an approved canonical reference manifest |
| Text integrity | No null/empty text; sampled KJV rows match | Validate all KJV text rows against an authorized reference export/hash and check encoding/normalization |
| Navigation | Header rendered with fake repository | Tap previous/next across chapter and book boundaries; test first/last chapter and canonical order |
| Search | Actual FTS query tests pass for some terms | Test six requested terms, phrase-vs-AND semantics, punctuation, no match, ranking, stable ordering, totals, offset/limit, FTS-disabled fallback |
| Font/scroll | UI controls implemented | Verify font bounds, long-chapter scrolling, scroll preservation/reset semantics, and memory over many chapter switches |
| Loading/error/empty states | Search/location/explorer have states; chapter error path is missing | Inject failed and empty chapter futures; assert distinct retryable error and empty UI |
| Performance | Cold test setup timing only | Benchmark first open/copy, chapter lookup, FTS queries, diagnostics, Psalm 119 frame time, and peak memory on minimum supported devices |
| Reading state/actions | Separate user DB repository and UI wiring | Test chapter resume, verse/scroll resume decision, read errors, bookmark/highlight/note persistence and user isolation |

## 13. Identified architectural weaknesses

Each item describes existing behavior and does not represent a fix performed in this audit.

| ID / severity | File and symbol | Actual behavior vs expected | Evidence / root cause | Recommended action |
|---|---|---|---|---|
| F-01 / **High** | `.gitignore`; `pubspec.yaml`; `AppConfig.databaseAsset` | The manifest requires an asset that Git ignores and does not track. Local checkout works only because the ignored file is present. Expected: reproducible documented asset provisioning in clean CI/builds. | `git check-ignore` matched both database files; `git ls-files` found no asset. Blanket ignore rule conflicts with the Flutter asset declaration. | Establish a licensed, versioned delivery mechanism and make CI fail clearly when the exact expected asset is absent. |
| F-02 / **High** | `BibleRepository.availableLocations()` | Reader locations are sorted lexically by book name; expected canonical KJV order. Previous/next navigation and default first location inherit the wrong ordering. | Query orders by `b.name`; schema contains `canonical_order`. Cause is the SQL ordering key. | Use canonical order consistently and cover first/last/book-boundary navigation in tests. |
| F-03 / **High** | `EdenDatabaseService._ensureDatabaseAssetCopied()` | A 398.14 MiB asset is loaded into one `ByteData` buffer and copied on first open. Expected: bounded, measurable startup/storage behavior for supported devices. | Full `rootBundle.load()` and `writeAsBytes()`; home requests a daily verse on initial route. | Measure target-device memory/startup; design a versioned, atomic provisioning path suitable for the asset size, preserving the existing Bible data. |
| F-04 / **Medium** | `EdenDatabaseService._ensureDatabaseAssetCopied()` | Any existing runtime file is accepted without verifying the current asset/version. Expected: asset upgrades produce a known current DB or a clear incompatibility error. | Early return when the destination exists; no checksum/schema comparison or Bible migrations. | Add a version/hash manifest and safe upgrade/recovery policy; do not silently replace user data (the Bible asset is read-only). |
| F-05 / **Medium** | `EdenDatabaseService.diagnostics()`; `_StudyToolsPanel`; research/explorer screens | Full `integrity_check` and table counts are callable from UI builds. Expected: expensive integrity scans belong in offline diagnostics/CI, not repeated interactive state builds. | Direct `PRAGMA integrity_check`, table-count loop; measured check exceeded 180 seconds. | Separate lightweight cached capability metadata from explicit full diagnostics; avoid full scans during normal reader interactions. |
| F-06 / **Medium** | `BibleReaderScreen._ReaderContent.build()`; `_chapterFutureFor()` | Chapter exceptions fall through to the empty-list message; failed futures remain in `_chapterFutures`. Expected: distinguish error from genuine empty chapter and allow retry. | Only loading/done and empty handling are present; no chapter `snapshot.hasError` branch; `putIfAbsent` retains error future. | Add explicit retryable error state and remove/replace failed cache entries. |
| F-07 / **Medium** | `BibleSearchRepository._searchFts()` | Unquoted text is AND-token search; result `total` is only `rows.length`; caught FTS errors silently switch to LIKE. Expected: documented phrase semantics, accurate counts, observable fallback behavior. | FTS `MATCH`/BM25 query; row mapper sets `total: rows.length`; broad catch returns `null`. Phrase sample also matched Zechariah 13:7. | Define phrase/term semantics, return a true total if the API exposes it, and record or surface fallback diagnostics. |
| F-08 / **Medium** | `translation` / `source_file` records | KJV source declares Public Domain in one catalog but unknown redistribution status in its imported-file row. Expected: consistent source/license evidence before distribution. | Source ID 1: `research_source.license=Public Domain`; `source_file.license_status=LICENSE UNKNOWN - VERIFY BEFORE REDISTRIBUTION`. | Reconcile source archive, provenance, attribution, and legal review before deciding how the ignored asset is distributed. |
| F-09 / **Low** | `database_providers.dart`; `EdenDatabaseService.close()`; `BibleReaderScreen._chapterFutures` | Provider does not close the cached DB; reader's futures grow for every distinct chapter visited. Expected: explicit connection lifecycle and bounded cache policy. | `close()` exists but is not registered with provider disposal; map has no eviction. | Add lifecycle ownership and measure whether an LRU/bounded cache is needed before adding caching complexity. |
| F-10 / **Low** | `BibleSearchScreen._buildHighlightedSpans()` | Highlighting searches for the literal full query, while FTS matches query tokens independently. Expected: highlights correspond to actual matched terms/phrase mode. | “The Lord is my shepherd” returns a different-order token match that cannot contain the literal query. | Align highlighting with the chosen query semantics. |

### Classification summary

| Component | Classification | Reason |
|---|---|---|
| Local Bible asset and normalized KJV data | VERIFIED FUNCTIONAL (in this workspace) | Full expected counts, valid references, non-empty KJV text, integrity check `ok`; asset is not Git-deliverable |
| Canon and chapter/verse structure | VERIFIED FUNCTIONAL | 66 books, 1,189 chapters, 31,102 contiguous verses; per-book totals match |
| BibleRepository chapter list/navigation | PARTIALLY FUNCTIONAL | Retrieves known locations, but lexical order breaks canonical navigation |
| BibleRepository chapter text query | PARTIALLY FUNCTIONAL | Correct normalized SQL and order; missing direct repository test and reader error distinction |
| KJV passage search/FTS | VERIFIED FUNCTIONAL for tested corpus | Populated consistent FTS index and real matching results |
| Search result semantics/API | PARTIALLY FUNCTIONAL | Phrase token behavior, inaccurate FTS total, silent fallback |
| Reading position/actions | PARTIALLY FUNCTIONAL | Chapter progress and verse actions are wired to a separate user DB; no verse/scroll resume |
| Database diagnostic UI | IMPLEMENTED BUT NOT FUNCTIONAL as lightweight interactive diagnostics | It runs full scans and reports table presence rather than validating each research feature |
| Optional language/lexical/geographic/research records | DATA PRESENT BUT NOT CONNECTED | Populated tables/views exist, but the Bible reader/search repository does not retrieve those domains |
| Asset provisioning from a clean Git clone | MISSING | The required local asset is ignored and not tracked; no provisioning workflow was verified |
| Full-corpus external KJV text proof | UNVERIFIED | Only sampled passages and internal status flags were checked |

## 14. Recommended target architecture

Preserve the current normalized, read-only Scripture database and the direct SQLite retrieval approach. Do not replace the Bible database or rewrite the reader as a first step. Improve the boundaries around the existing foundation:

1. **Bible data layer:** Keep one immutable, versioned KJV dataset; document schema/user version and provenance; verify its asset hash and integrity in CI; define a safe, atomic app-support copy/version policy. Resolve license metadata before distribution. Keep user-owned progress/notes in the separate writable user database.
2. **Bible domain layer:** Represent `BibleBook`, `BibleChapter`, `BibleVerse`, `BibleReference`, and the KJV translation explicitly. Treat `canonical_order` as the sole navigation order; validate book/chapter/verse bounds.
3. **Repository layer:** Centralize KJV selection and normalized joins; provide explicit book list, chapter list, chapter load, verse/range lookup, and FTS search with documented phrase semantics, true result totals where needed, stable result ordering, and surfaced database errors.
4. **Application/state layer:** Own current book/chapter/verse/scroll state, reading-progress writes, request cancellation/stale-request handling, retryable load errors, and a bounded cache policy. Keep database work asynchronous and avoid full integrity diagnostics in state builds.
5. **Presentation layer:** Keep the reader, selectors, verse list, font controls, search list, and user actions presentation-only. Use canonical chapter navigation and preserve the intended reading position.
6. **Verification layer:** Make canonical counts, per-book totals, per-chapter verse maxima, reference uniqueness, text checksums, FTS consistency, asset provenance, and supported-device performance measurable CI checks.

Suggested flow:

```text
versioned read-only KJV asset
  -> asset verifier/provisioner
  -> Bible database service (lifecycle + schema/version checks)
  -> typed Bible repository (canonical order, KJV-only retrieval, FTS)
  -> Bible reading/search state
  -> reader, selectors, search results

reader verse actions -> separate user-data repository/database
```

The additional research tables may remain in the current database, but their existence should not be treated as proof that a usable research feature is implemented. The current reader's diagnostics panel mostly reports table/category presence.

## 15. Prioritized remediation roadmap (recommendations only)

No remediation was implemented.

1. **P0 — Reproducible, authorized asset delivery.** Decide how the ignored 398 MiB database is provisioned in CI/release builds, reconcile KJV source-file licensing metadata, and verify checksum/schema at build and open time.
2. **P1 — Canonical user-visible behavior.** Change the location ordering to use `canonical_order`; establish Genesis 1 default and test transitions at book boundaries.
3. **P1 — Reliable reader failures.** Add separate chapter error and empty states, retry behavior, and failed-future eviction. Make progress-save failures observable.
4. **P1 — First-open and diagnostics performance.** Measure supported devices; eliminate whole-database integrity/count scans from ordinary widget builds; define safe DB copy/version behavior and resource lifecycle.
5. **P2 — Search contract.** Decide exact phrase vs all-term behavior, align highlighting, report accurate totals, test FTS failure/no-index fallback, and expose pagination only if needed.
6. **P2 — Durable verification.** Add automated full-canon/per-chapter manifest checks, independent KJV text verification, real DB reader-widget tests, loading/error/navigation tests, and performance budgets.

## 16. Open questions / areas requiring further investigation

- What is the approved source archive and authorized release method for `bible_kjv_export_clean.csv` and this database? Why does `source_file` say license unknown while `research_source` says Public Domain?
- What external step is intended to provide the ignored database to CI and clean clones? Is the root-level duplicate an archival backup or a second maintained artifact?
- What is the actual app-documents database path and SQLite version on each supported production OS/device? Does any installed app currently have a stale copy?
- What minimum-memory device must support the 398 MiB first-open asset load, and what startup/memory budget should be met?
- Should text queries mean exact phrase or all terms, and should result counts/pagination be part of the public repository contract?
- Is reading-position restoration expected to resume at chapter only, or at verse/scroll offset?
- Can an independent, licensed KJV export/checksum and per-chapter versification manifest be used to prove all stored text and chapter-specific verse counts, rather than relying on database status flags and aggregate totals?

## Final audit boundary

This report is the only requested deliverable. The Bible database was opened read-only; no SQLite rows, schema, application source, or existing tests were modified. Existing worktree changes listed above were preserved. The audit's temporary local probe scripts were removed after inspection.
