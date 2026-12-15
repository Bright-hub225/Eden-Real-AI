# EDEN Bible — Phase 3 Application Integration and Scholarly Accuracy Audit

**Audit date:** 2026-11-27  
**Repository:** `C:\Users\Personal\Desktop\Eden`  
**Branch / HEAD:** `main` / `d1cf4c95e8833156e0a2891a241a2c9b6acee252`  
**Mode:** Read-only forensic inspection. No application tests, build, migration, import, or device run.

## 1. Executive summary

The current working-tree application is connected to Database A through one shared `EdenDatabaseService`. Bible reading, interlinear Study Mode, research categories, Scripture Explorer, and local AI context retrieval use the configured packaged asset or repositories backed by that service. The Greek interlinear uses the complete STEPBible TAGNT table; it does not merge the separate UGNT layer. Hebrew exact OSHB tokens are preferred, and KJV alignment rows are kept separate from the source gloss on the main interlinear tiles.

That integration is not a complete or independently verified original-language research feature. The application has concrete defects in Strong key handling, extended Strong preservation, Hebrew composite morphology, Aramaic morphology routing, contextual-gloss labeling, occurrence retrieval, search navigation, quoted FTS phrase handling, and place-coordinate detail selection. The data model also leaves normalized forms and Hebrew verse-level punctuation out of the interlinear view. Database A's current asset identity is confirmed by hash, but neither a production release database nor an installed runtime database is available. The runtime copy code does not identify or refresh an existing database by hash or source version.

**Audit counts:** 12 confirmed application defects; 6 suspected issues; 15 of 30 completion-matrix requirements are partial, incomplete, unverified, or blocked. No row qualifies as **COMPLETE AND VERIFIED**. One requirement—Aramaic language identity—is explicitly blocked by source-level evidence.

The highest-priority risk is unresolved runtime database identity combined with copy-if-absent behavior. The most direct scholarly presentation defects are the detail-sheet substitution of dictionary gloss for a missing contextual gloss, unresolved Hebrew/Aramaic identity, and loss of extended Greek Strong identifiers. No alignment is declared linguistically correct based on its database relationship or confidence value.

## 2. Scope and read-only guarantees

The audit traced current code and tests, reviewed the actual Phase 1 and Phase 2 reports, verified both current database hashes, and ran a focused SQL query against Database A using the existing Dart SQLite runner in read-only mode. The runner opens SQLite with `OpenMode.readOnly` and sets `PRAGMA query_only=ON`; no database writes or migrations were run.

No Flutter test, static analyzer, build, app launch, emulator, or installed-device inspection was performed. This avoided generating or changing `.dart_tool` outputs and avoided running tests that construct temporary database copies or exercise user-data paths. No external dataset, web source, AI endpoint, or credentials were inspected. The focused SQL input and output were created under the system temporary directory, not in the project.

The Phase 3 report path was confirmed absent before this final report was created. No other project file was created or changed by this audit. No files were staged, committed, restored, deleted, or overwritten.

### 2.1 Worktree preservation record, captured before code inspection

At audit start, `git status --porcelain=v2 --branch --untracked-files=all` showed branch `main`, HEAD `d1cf4c95e8833156e0a2891a241a2c9b6acee252`, zero staged changes, 73 tracked paths modified in the worktree, 50 untracked paths, and no unmerged paths. `git ls-files --others --ignored --exclude-standard` returned 6,845 ignored paths: `build` 3,127; `server` 1,934; `.venv` 1,498; `.dart_tool` 216; `android` 50; repository root 15; `.idea` 5. The root-level Database B is among the pre-existing ignored data and remains untouched.

The exact pre-existing tracked modified paths were:

```text
analysis_options.yaml
android/app/build.gradle.kts
android/app/src/main/AndroidManifest.xml
android/app/src/main/kotlin/com/example/eden_bible/MainActivity.kt
android/app/src/main/res/mipmap-hdpi/ic_launcher.png
android/app/src/main/res/mipmap-mdpi/ic_launcher.png
android/app/src/main/res/mipmap-xhdpi/ic_launcher.png
android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png
android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png
android/gradle.properties
docs/AI_GATEWAY_SETUP.md
docs/EDEN_AI_ARCHITECTURE.md
docs/EDEN_AI_DATA_FLOW.md
docs/EDEN_AI_RESEARCH_FLOW.md
docs/EDEN_DATABASE_CAPABILITY_MAP.md
docs/SUPABASE_SETUP.md
lib/app/navigation/eden_shell.dart
lib/app/providers/authentication_providers.dart
lib/app/providers/database_providers.dart
lib/app/providers/eden_ai_providers.dart
lib/app/router.dart
lib/core/constants/app_config.dart
lib/core/database/eden_database_service.dart
lib/core/database/user_database_service.dart
lib/features/authentication/presentation/authentication_screen.dart
lib/features/bible/data/bible_repository.dart
lib/features/bible/data/bible_search_repository.dart
lib/features/bible/domain/bible_reference_parser.dart
lib/features/bible/presentation/bible_reader_screen.dart
lib/features/bible/presentation/deep_research_screen.dart
lib/features/bible/presentation/scripture_explorer_screen.dart
lib/features/eden_ai/data/bible_context_retriever.dart
lib/features/eden_ai/data/eden_ai_conversation_repository.dart
lib/features/eden_ai/data/eden_ai_gateway.dart
lib/features/eden_ai/data/eden_ai_gateway_client.dart
lib/features/eden_ai/data/eden_ai_preferences_repository.dart
lib/features/eden_ai/domain/ai_context_builder.dart
lib/features/eden_ai/domain/eden_ai_citation_parser.dart
lib/features/eden_ai/domain/eden_ai_models.dart
lib/features/eden_ai/presentation/eden_ai_controller.dart
lib/features/eden_ai/presentation/eden_ai_screen.dart
lib/features/home/data/home_activity_service.dart
lib/features/home/presentation/home_screen.dart
lib/features/home/presentation/widgets/home_widgets.dart
lib/features/settings/application/settings_controller.dart
lib/features/settings/data/settings_repository.dart
lib/features/settings/domain/settings_keys.dart
lib/features/settings/domain/settings_state.dart
lib/features/settings/presentation/settings_screen.dart
pubspec.lock
pubspec.yaml
server/.env.example
server/src/config.ts
server/src/index.test.ts
server/src/index.ts
server/src/persistence.test.ts
server/src/persistence.ts
server/src/provider.test.ts
server/src/provider.ts
server/src/request.test.ts
server/src/request.ts
test/unit/ai_context_builder_test.dart
test/unit/bible_reference_parser_test.dart
test/unit/bible_repository_test.dart
test/unit/eden_ai_citation_parser_test.dart
test/unit/eden_ai_controller_test.dart
test/unit/eden_ai_models_test.dart
test/unit/settings_test.dart
test/unit/user_study_repository_profile_test.dart
test/widget/bible_reader_search_test.dart
test/widget/home_test.dart
test/widget/navigation_test.dart
test/widget/settings_test.dart
```

The exact pre-existing untracked paths were:

```text
EDEN_AI_MODE_AWARE_RETRIEVAL_IMPLEMENTATION_PLAN.md
EDEN_AI_MODE_IMPLEMENTATION_PLAN.md
EDEN_BIBLE_DIAGNOSTICS_ARCHITECTURE_FIX.md
EDEN_BIBLE_MASTER_DATABASE_FORENSIC_INVENTORY.md
EDEN_BIBLE_POST_FIX_VERIFICATION.md
EDEN_BIBLE_SUBSYSTEM_FORENSIC_ARCHITECTURE_AUDIT.md
EDEN_PHASE_1_DATABASE_AUTHORITY_AND_PRESERVATION_AUDIT.md
EDEN_PHASE_2_BIBLICAL_DATA_INTEGRITY_AND_SCHOLARLY_ACCURACY_AUDIT.md
assets/branding/eden_logo.svg
assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0_compressed.db
docs/BIBLE_SCREEN_ARCHITECTURE.md
docs/EDEN_AI_FOUR_MODE_IMPLEMENTATION_BLUEPRINT.md
docs/EDEN_AI_PERSISTENCE_REPAIR_PLAN.md
docs/EDEN_AI_SIX_MODE_FORENSIC_AUDIT.md
lib/features/authentication/domain/authentication_error_diagnostics.dart
lib/features/bible/data/bible_research_repository.dart
lib/features/bible/domain/bible_book_names.dart
lib/features/bible/presentation/bible_reference_navigation.dart
lib/features/eden_ai/data/eden_ai_feedback_repository.dart
lib/features/eden_ai/domain/eden_ai_citation_display.dart
lib/features/eden_ai/domain/eden_ai_citation_evidence_verifier.dart
lib/features/eden_ai/domain/eden_ai_long_term_memory.dart
lib/features/eden_ai/domain/eden_ai_mode_workflow.dart
lib/features/eden_ai/domain/eden_ai_sources.dart
lib/features/eden_ai/presentation/eden_ai_history_sheet.dart
lib/features/eden_ai/presentation/eden_ai_incognito_theme.dart
lib/features/eden_ai/presentation/eden_ai_markdown.dart
lib/features/eden_ai/presentation/eden_ai_mode_controls.dart
server/src/config.test.ts
server/src/source_retrieval.test.ts
server/src/source_retrieval.ts
supabase/migrations/202611200001_eden_ai_folders.sql
supabase/migrations/202611200002_eden_ai_message_sequence.sql
supabase/migrations/202611230001_eden_ai_response_feedback.sql
supabase/migrations/202611240001_eden_ai_edit_message_turn.sql
test/unit/authentication_error_diagnostics_test.dart
test/unit/bible_research_database_inventory_test.dart
test/unit/eden_ai_citation_display_test.dart
test/unit/eden_ai_citation_evidence_verifier_test.dart
test/unit/eden_ai_conversation_repository_test.dart
test/unit/eden_ai_feedback_repository_test.dart
test/unit/eden_ai_long_term_memory_test.dart
test/unit/eden_ai_markdown_test.dart
test/unit/home_activity_service_test.dart
test/widget/authentication_navigation_test.dart
test/widget/authentication_screen_test.dart
test/widget/eden_ai_account_switch_test.dart
test/widget/eden_ai_incognito_theme_test.dart
test/widget/eden_ai_mode_controls_test.dart
test/widget/scripture_explorer_test.dart
```

Untracked status does not establish when or by whom those files were created. At the end of this audit, the Phase 3 report is the only additional project path.

## 3. Phase 1 and Phase 2 evidence reviewed

The complete [Phase 1 database authority and preservation audit](./EDEN_PHASE_1_DATABASE_AUTHORITY_AND_PRESERVATION_AUDIT.md) and [Phase 2 biblical data integrity and scholarly accuracy audit](./EDEN_PHASE_2_BIBLICAL_DATA_INTEGRITY_AND_SCHOLARLY_ACCURACY_AUDIT.md) were read. Phase 2's earlier master inventory findings were also checked where relevant.

The two current files still match the sizes and hashes recorded by the prior phases:

| Asset | Current path | Bytes | Current SHA-256 | Application status |
|---|---|---:|---|---|
| A | `assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0_compressed.db` | 777,097,216 | `7F3B48AA0BA1D759C19FF14843C3EC63D98ADA069480414877BC72C0C9371472` | Configured packaged asset in the current worktree |
| B | `EDEN_BIBLE_FINAL_RESEARCH_1.0.db` | 417,484,800 | `11991734DAB04A9F05B697CDE0A581CCFC6CEA60FC050D89E61CBF6C94E466D6` | Separate ignored candidate; preserve |

Both have `user_version=2000` and `application_id=1162755662`; their `schema_version` values differ (A 194, B 127). Phase 1 found both structurally valid but different, and no release APK/AAB or installed production copy resolved which is canonical. This audit does not designate either database canonical. The Phase 2 counts, source samples, and limitations remain applicable to the current file because its hash is unchanged.

## 4. Actual application architecture and data flow

### 4.1 Shared database and repositories

`AppConfig.databaseAsset` points to A and `pubspec.yaml` declares that exact asset. Riverpod's `edenDatabaseServiceProvider` constructs `EdenDatabaseService`; `bibleRepositoryProvider`, `bibleSearchRepositoryProvider`, and `bibleResearchRepositoryProvider` share that service. There is no separate active interlinear or Strong repository. The active data flows are:

| User path | UI / event | Provider and method | Actual database path | Result handling |
|---|---|---|---|---|
| Read a passage | `/bible`, book/chapter selectors, next/previous chapter, or route parameters | `BibleReaderScreen` -> `BibleRepository.availableLocations` / `loadChapter` | `chapter`, `book`, `verse`, `bible_text`, `translation` | Ordered verses; screen shows error/empty states. |
| Study Mode | Toggle in `_ReaderToolbar`; `_ReaderContent._loadInterlinearData` | `bibleResearchRepositoryProvider.loadInterlinearChapter` | Hebrew/Aramaic: `original_word_occurrence`, `study_word_alignment`; Greek: `study_greek_word_complete`, `study_greek_word_strong_complete`, `study_kjv_greek_alignment_corrected` | Token tiles in source position; separate KJV links and an unlinked-KJV-word list. |
| Tap source word / Strong button | `_InterlinearWordTile.onTap` / Strong button | `_showWordStudy` -> `loadWordStudyDetails`; occurrence button -> `findWordOccurrences` | `original_morphology_code`, Greek morphology components, `study_lexicon_detail`, `lexicon_entry`, `strong_entry`, alignment tables | Scrollable bottom sheet; error and retry, unavailable-field, and no-occurrence messages. |
| Search Scripture | `/bible/search`, submit or button | `BibleSearchRepository.search` | schema discovery, `bible_fts`, then normalized `bible_text` LIKE query if FTS throws | Verse text and highlights; error/no-match states. Result cards have no passage-opening handler. |
| Local research | Study Tools, `/bible/research`, category route | `BibleResearchRepository.search` / `deepResearch` | Strong, lexicon, morphology, cross-reference, topic, place, and note tables | Cards show database provenance; stored scripture references open `/bible`. |
| Scripture Explorer | Long-press verse -> Research this verse | `ScriptureExplorerScreen` -> `BibleRepository.loadChapter` | KJV chapter text | Selected verse and surrounding five-verse window; no direct research-table query. |
| Eden AI context | Eden AI screen/controller -> `AIContextBuilder` | `LocalBibleContextRetriever` and `BibleResearchDataSource` | Same search and research repositories; a configured gateway can then be called | Local Bible citations are checked against local text; research records are marked unverified. Live external answers were not audited. |

`main()` initializes optional Supabase and starts the app; the Bible database is opened lazily by repositories on their first request. `/bible`, `/bible/search`, `/bible/research`, `/bible/research/tool`, `/bible/explorer`, and `/eden-ai` are registered routes. No call site for `BibleRepository.inspectDatabase()` or `EdenDatabaseService.diagnostics()` was found in the app. A Bible search does perform one cached schema scan through `BibleSearchRepository._readTableInfo`; it enumerates `sqlite_master` and reads table columns, not all data rows. A full database inventory is not run during ordinary screen rendering.

### 4.2 Diagnostics and failures

`EdenDatabaseService._buildDiagnostics` reports `integrity: 'deferred for UI diagnostics'`, uses empty foreign-key-violation results, and only counts four common Bible tables. It does not execute `integrity_check` or `foreign_key_check`. It is not currently called from a screen, so this is not a present rendering claim; if exposed later, those fields must not be presented as a completed integrity check.

The Bible reader, Study Mode, word-study sheet, Scripture Search, and Deep Research each distinguish at least some loading, error, and empty states. The search repository catches every FTS exception and continues with LIKE without surfacing or logging why FTS failed. This loses information about index/query failures even when fallback returns results.

### 4.3 Exact source-file locators

The following paths are repository-relative and name the active code inspected for the findings and matrix below:

| Code path | Exact file and principal symbols |
|---|---|
| Runtime database selection/open/copy/validation/diagnostics | `lib/core/database/eden_database_service.dart` — `EdenDatabaseService.open`, `_ensureDatabaseAssetCopied`, `_validateUpdatedDatabase`, `diagnostics`, `_buildDiagnostics`. |
| Asset declaration | `lib/core/constants/app_config.dart` — `AppConfig.databaseAsset`; `pubspec.yaml` — `flutter.assets`. |
| Android streaming copy | `android/app/src/main/kotlin/com/example/eden_bible/MainActivity.kt` — database asset copy method. |
| Dependency injection and shared DB | `lib/app/providers/database_providers.dart` — `edenDatabaseServiceProvider`, `bibleRepositoryProvider`, `bibleSearchRepositoryProvider`, `bibleResearchRepositoryProvider`. |
| Bible text and passage retrieval | `lib/features/bible/data/bible_repository.dart` — `BibleRepository.availableLocations`, `loadChapter`. |
| Reference parsing/navigation | `lib/features/bible/domain/bible_reference_parser.dart` — `BibleReferenceParser.parse`; `lib/features/bible/presentation/bible_reference_navigation.dart` — passage-opening helper; `lib/app/router.dart` — Bible/research/explorer routes. |
| Interlinear SQL, records, Strong tags, morphology, lexicon, research queries and models | `lib/features/bible/data/bible_research_repository.dart` — `loadInterlinearChapter` (approximately lines 363–520), `findWordOccurrences` (564–640), morphology (642–701), lexicon (703–772), Strong details/search (774–944), morphology search (1047–1255), references/topics/places (1259–1405), and token/model builders (1636–1775). |
| Reader Study Mode, token tiles and word-study sheet | `lib/features/bible/presentation/bible_reader_screen.dart` — `_loadInterlinearData` (approximately 353–432), tile builders (469–537 and 1400–1526), `_showWordStudy`/occurrences (549–630), Study Tools (960–1220), and `_WordStudySheetState` (1528–1750). |
| Scripture Search SQL/FTS/LIKE | `lib/features/bible/data/bible_search_repository.dart` — `_readTableInfo` (approximately line 157), `_searchFts` (370), `_ftsMatchQuery` (412), `search`. |
| Scripture Search result UI | `lib/features/bible/presentation/bible_search_screen.dart` — result builder (approximately lines 115–150). |
| Deep Research UI | `lib/features/bible/presentation/deep_research_screen.dart` — research categories, results, errors and reference navigation. |
| Scripture Explorer UI | `lib/features/bible/presentation/scripture_explorer_screen.dart` — selected verse, KJV context and Eden AI handoff. |
| Local AI context and citation evidence | `lib/features/eden_ai/data/bible_context_retriever.dart`, `lib/features/eden_ai/domain/eden_ai_citation_evidence_verifier.dart`, and `lib/features/eden_ai/presentation/eden_ai_screen.dart`. |
| Tests inspected | `test/unit/bible_repository_test.dart`, `test/unit/bible_research_database_inventory_test.dart`, `test/widget/bible_reader_search_test.dart`, and `test/widget/scripture_explorer_test.dart`. |

## 5. Greek interlinear findings

### 5.1 Source, ordering, and fields

`BibleResearchRepository.loadInterlinearChapter` reads Greek rows from `study_greek_word_complete`, which Phase 2 identified as source 13 / STEPBible TAGNT. The separate UGNT rows are in `original_word_occurrence` under source 3. No app query for `UGNT`, `study_greek_verse_complete`, `study_greek_verse_map`, `study_greek_word_lookup`, or `study_nt_greek_interlinear` was found; these remain data resources, not selectable interlinear editions.

The Greek query orders by verse, `g.word_position`, and alignment ID. The UI sorts each language by `BibleInterlinearWord.position`; this correctly uses `word_position`, not the gapped `source_position`. Romans 10:9 has 21 consecutive displayed positions, while Phase 2 recorded `source_position` gaps at 4–5 and 10–12. Those source-position semantics remain unverified.

The Greek query/model keeps surface, lemma, transliteration, morphology code, source gloss, source reference, edition marker, source/version/license, and KJV alignments in separate properties. `g.gloss` is the interlinear gloss; the SQL does not substitute a KJV word. Alignment rows are left-joined, so a Greek token survives without a KJV alignment. The query gathers `study_greek_word_strong_complete.strong_number` ordered by `tag_order`; an earlier production-asset test checks Matthew 2:9 `κἀγὼ` as `G2532`, then `G1473`.

The query does **not** select `g.normalized_form`, `g.extended_strong_number`, or `tag.raw_strong_tag`. `BibleInterlinearWord` has no normalized-form or extended-Strong property. These database distinctions are therefore not independently preserved in the app model.

### 5.2 Extended Strong identifiers — DEFECT CONFIRMED

The focused read-only production query for Romans 10:9 returned:

| `word_position` | `strong_number` | `extended_strong_number` | ordered tag-table `strong_number` | Consequence in current builder |
|---:|---|---|---|---|
| 1 | `G3754` | `G3754H` | `G3754` | Only `G3754` is passed to the tile. |
| 14 | `G3754` | `G3754G` | `G3754` | Only `G3754` is passed to the tile. |
| 17 | `G846` | `G0846` | `G846` | The extended spelling is not passed to the tile. |

The SQL selects only scalar/tag `strong_number`; the builder does not read the omitted extended column or raw tag. Therefore the visible Strong buttons cannot reproduce the actual extended IDs for these records. The Strong search regular expression also accepts only `^[HG]\d+$`; its fallback searches `study_strongs.strong_number` and does not search the extended field or raw tag. Searching `G3754H` or `G3754G` is not supported by that path.

### 5.3 Gloss and alignment presentation

The main tile displays the original TAGNT gloss verbatim. Angle-bracket notation such as `<the>` is rendered as ordinary Flutter text, not parsed as HTML. The stored `unknown` value is also rendered verbatim; the app does not state whether it is a literal source gloss or placeholder. Phase 2 found 5,652 TAGNT glosses containing angle brackets and one `unknown`; their linguistic meaning was not independently checked.

John 3:16 positions 4, 9, and 17 remain separate from KJV links in the repository and tile:

- Position 4 retains `<the>` with no alignment.
- Position 9 retains `the` with the stored KJV link `God`.
- Position 17 retains `who` with the stored KJV link `Son`.

The code preserves that data distinction, but it does not establish scholarly correctness of the links. The details sheet explicitly labels linked KJV words and says stored confidence is not independent verification. Missing gloss is shown as `-` on the tile, while missing alignment is represented by absence of a link and an explicit detail-sheet message.

## 6. Hebrew interlinear findings

### 6.1 Exact-token preference and fallback separation

The Hebrew/Aramaic query reads `original_word_occurrence` and left-joins `study_word_alignment`. It filters `language IN ('Hebrew','Aramaic')`. Rows marked `LEXEME_FALLBACK_NOT_EXACT_TOKEN` are suppressed where an exact-token row exists at the same verse, language, and `word_position`; a fallback can still appear where no exact row occupies that position. `surface_form_status` and source/license are retained in the model and detail sheet.

This keeps exact OSHB source-7 tokens distinct from source-2 fallback rows in the data flow, and a missing alignment does not remove a token. The tile does not display the surface-form status or source label, however. A source-2 fallback phrase therefore looks like an ordinary Hebrew source token until a user opens details. This is a confirmed presentation limitation; the fallback is not used as an English gloss.

### 6.2 Fields not exposed by the interlinear

The Hebrew SQL reads `surface_form`, `transliteration`, `lemma`, Strong number, morphology, source status, and alignment, but does not select `original_word_occurrence.normalized_form`. The model has no normalized-form field. It also does not read `original_language_verse.text` or `normalized_text`; the screen uses the KJV verse and separate Hebrew token tiles, not the original-language verse string.

Phase 2's direct OSHB Unicode checks found vowel points and cantillation in exact token surfaces. They also found Hebrew punctuation in the verse-level Exodus 33:1 text while the tested token surfaces contained none of the tested maqaf/paseq/sof-pasuq/geresh/gershayim characters. Thus the app can render the token surface strings as stored, but the interlinear query cannot reproduce the verse-level punctuation or show its attachment to a token. Corpus-wide punctuation attachment was not independently compared against upstream OSHB.

The tile displays `-` for an absent contextual gloss and transliteration. Missing lemma is not displayed on the tile; missing Strong numbers produce no Strong button. The details sheet labels unavailable values. No Hebrew KJV alignment is used as a contextual gloss. Phase 2 found zero contextual English glosses for all 304,400 exact Hebrew tokens and 5,930 exact tokens lacking lemma, transliteration, and Strong number. The database limitation is not a code-generated translation gap; the current UI correctly shows `-` on the main tile but can show a dictionary brief gloss under a generic `Gloss` label in details (see Finding WS-01).

Diagnostic coverage from Phase 2 used Genesis 1:1, Psalm 23:1, Isaiah 53:5, and Exodus 33:1. The repository test source also asserts exact positions for Exodus 33:1, but that test was not rerun in Phase 3.

## 7. Aramaic language identity and morphology

The focused read-only query against the current hash-matched Database A found 4,901 source-7 rows whose morphology tag exactly matches a definition marked `Aramaic`, grouped as:

| Book as stored | Stored `original_word_occurrence.language` | Rows |
|---|---|---:|
| Daniel | Hebrew | 3,655 |
| Ezra | Hebrew | 1,229 |
| Jeremiah | Hebrew | 15 |
| Genesis | Hebrew | 2 |

These are **Aramaic-dictionary-code matches**, not 4,901 independently certified Aramaic tokens. The data's source metadata describes an OSHB Hebrew/Aramaic corpus, but the token language field says `Hebrew`. The database has no separate Aramaic verse/token partition. Book identity alone is not used by the app and cannot establish the language of every row.

The application selects `ow.language` directly, does not inspect book/chapter boundaries or a per-record language map, and renders the word-study heading from that stored language. The morphology decoder then filters `original_morphology_code.language = word.language`. Consequently, rows stored as Hebrew are rendered as Hebrew and Aramaic-only morphology descriptions do not resolve. The detail sheet has no language override or warning that a morphology code matched another language dictionary. Hebrew/Aramaic lexicon retrieval also queries both language labels without storing the result language in `BibleWordLexiconDetail`.

**Classification:**

- **Verified Hebrew as stored:** records with `language='Hebrew'` and no Aramaic-dictionary-code match are labeled Hebrew by the database and app. This is not independent upstream linguistic verification.
- **Aramaic-code matches:** 4,901 source-7 rows above. Their code language is directly evidenced; their token language is not established by the available app/database fields.
- **Ambiguous:** all 4,901 code-matched rows, including the unexpected Genesis and Jeremiah records. The app cannot reliably distinguish their identity.
- **Cannot be established:** any assertion that all Daniel 2–7/Ezra 4–7 rows are Aramaic, or that all records elsewhere are Hebrew, based only on book/chapter or morphology labels.

Minimum evidence to resolve this is the licensed upstream OSHB release/archive and its record-level language segmentation or an authoritative source-to-token mapping, with an import manifest that maps each database token to that source. Qualified language review is needed for discrepancies. Do not relabel records from book heuristics alone.

## 8. Strong's search, identifiers, and lexicons

### 8.1 User path and queries

The "Strong's word study" research category calls `_searchStrongs`. It uppercases input and removes spaces; `^[HG]\d+$` is treated as an exact identifier. The method first calls `_searchMorphology` and returns those token-level records if any match. Otherwise, it queries `study_strongs`, left-joins `strong_entry` by exact `strong_number`, and joins `study_strong_occurrence` for KJV passage references. The search does not use `study_strong_search`; `bible_strong_link` is also not queried by the app. Greek lexicon search separately queries `study_lexicon_detail`; Hebrew lexicon search queries `lexicon_entry`.

The word-study sheet calls `_loadStrongDetails`, which queries `strong_entry.strong_number IN (...)` by exact string. It does not fall back to `study_strongs`. A Greek entry can still have a populated separate Greek lexicon section, so the exact-key failure does not imply all lexical information is unavailable; it does mean the distinct Strong dictionary section can report unavailable.

### 8.2 Greek key-format mismatch — DEFECT CONFIRMED

Phase 2 counted 5,523 Greek `strong_entry` keys stored as zero-padded numeric strings (`03670`, for example) while `study_strongs` uses identifiers such as `G3670`. The current read-only query confirmed examples:

| Study identifier | Study definition | Exact legacy key returned by numeric comparison | Current exact app lookup |
|---|---|---|---|
| `G3670` | `to confess/profess` | `03670` | No `G3670` row in `strong_entry` |
| `G3588` | `the/this/who` | `03588` | No `G3588` row in `strong_entry` |
| `G2316` | `God` | `02316` | No `G2316` row in `strong_entry` |

The previous audit found another 5,324 Greek study IDs without a legacy entry even after numeric normalization. There is no exact-key normalization in `_loadStrongDetails`, `_attachStrongEntryDetails`, or the Strong search join. For Greek tokens, the UI can display a separate lexicon detail while the Strong dictionary section says the definition/derivation is unavailable. The application does not appear to substitute an unrelated Strong entry; it uses exact equality, and the fallback in the general search is the same `study_strongs` identifier.

### 8.3 Multi-Strong and extended ID handling

Ordered multi-Strong tags are retrieved from the tag table, but the extended field is not. Romans 10:9's extended identifiers (`G3754H`, `G3754G`, `G0846`) are absent from the model path, and the Strong-search regex excludes their alphanumeric suffix or leading-zero spelling. Thus the feature preserves the base Strong tag order for known examples, but not every stored Strong identifier.

The detail sheet's `selectedStrongNumber` is a label only: the repository loads lexicon/Strong details for the full `word.strongNumbers` list, and the occurrence button also searches using the full token's Strong list. This is clearly token-level behavior, but it is not a per-selected-tag occurrence filter.

### 8.4 Lexicon behavior and language distinction

Greek detail lookup selects `study_lexicon_detail` by exact Strong IDs (or lemma when there are no Strong IDs), and the Greek research category labels the source/version/license. Phase 2 found 10,965 Greek detail rows covering 10,847 Strong IDs. Hebrew search filters the category to `language='Hebrew'`; word detail instead queries lexicon entries in both Hebrew and Aramaic by lemma/transliteration and does not return a language field in the model. If equal lemmas exist in both languages, the detail sheet could display mixed entries without identifying their language; a colliding row was not established in this audit.

Dictionary definitions are not verse-specific contextual glosses. The UI separates a Lexicon section, but the separate top-level `Gloss` field can fall back to a dictionary brief gloss and is not labeled as such.

## 9. Morphology decoder

Greek word details query `study_greek_morphology_component_complete`, join definitions with `language='Greek'`, and order by `component_order`. Phase 2 established that all 1,115 codes used by the TAGNT complete layer have Greek definitions. No separate current UI test was run.

Hebrew/Aramaic word details split `morphologyTag` on `/` and whitespace, deduplicate fragments, then query `original_morphology_code` using the stored `word.language`; rows are ordered alphabetically by code, not by original component order. For `HC/Vpw3ms`, the database has a full composite definition; current code splits it, finds `HC`, and omits the verb information because no standalone `Vpw3ms` definition is available. Since the detail sheet displays the resulting list without a partial-decoding warning, it can present an incomplete description as the full parse. **DEFECT CONFIRMED.**

For Aramaic-code matches, `word.language` is `Hebrew`, so the same decoder queries Hebrew definitions and fails to retrieve the Aramaic-only descriptions. **DEFECT CONFIRMED for decoder routing; language identity remains unresolved.** Unknown codes are not synthesized; if no definition resolves, the screen says the decoded description is unavailable and retains the stored tag.

The separate research-category morphology query aggregates Greek descriptions with `GROUP_CONCAT(DISTINCT ...)` without an explicit component-order clause. This creates a possible ordering inconsistency relative to the ordered word-detail decoder; a user-visible reversed result was not verified.

## 10. Word-study detail experience

Tapping an original-language surface opens `_WordStudySheet`; tapping a Strong button opens the same sheet with a selected-ID label. The sheet displays surface form, transliteration, dictionary lemma, Strong numbers, gloss, stored morphology tag and descriptions, lexicon entries, Strong dictionary entries, source/version/license, surface/Strong-link statuses, KJV alignment metadata, and current/adjacent KJV context. It has a scrollable body, database-error retry, explicit unavailable text, and a separate "Search other occurrences" action.

KJV occurrence references in that occurrence sheet are clickable and call `openBibleReference` with the returned book/chapter/verse. The UI does not show an occurrence count. Results are limited to 100.

`findWordOccurrences` uses an **inner join** from the alignment table (`study_kjv_greek_alignment_corrected` or `study_word_alignment`) to the source token, and returns distinct KJV verses excluding the current verse. Therefore only tokens with at least one stored KJV alignment can be returned. An unaligned source token that genuinely occurs elsewhere is omitted, and the empty state says "No other occurrences were found in this database." This is not a complete source-token occurrence search. **DEFECT CONFIRMED.**

Finding **WS-01 — contextual gloss / dictionary brief gloss conflation (DEFECT CONFIRMED):** `_WordStudySheetState._buildDetails` chooses `word.originalLanguageGloss` when non-empty, otherwise the first non-empty lexicon `entry.gloss`, and always labels the result `Gloss`. The main interlinear tile correctly displays `-` for missing contextual gloss; the detail sheet can display dictionary gloss content under a generic label. This violates the distinction between contextual source gloss and dictionary brief gloss. Recommended wording: show `Contextual source gloss: Unavailable` and `Dictionary brief gloss` as a separate field.

## 11. KJV reading, search, and passage navigation

`BibleRepository.loadChapter` joins `verse`, `chapter`, `book`, and `bible_text` using a selected translation ID and orders by `verse_number`; the default prefers KJV. Available locations are ordered by `canonical_order`. The reader exposes book/chapter dropdowns, previous/next chapter, and route-based book/chapter/verse/range focus. It validates that the requested verse range exists before scrolling and highlights the range. These are direct code-path findings, not a Phase 3 device run.

`BibleSearchRepository.search` parses a reference first, otherwise attempts `bible_fts`, then uses normalized `bible_text` LIKE search when FTS throws. Phase 2 independently checked Database A's FTS population and representative consistency; no new FTS data query was needed because A's hash is unchanged. The search UI displays references and highlighted verse text, but its result builder is a `Padding`/`Column` with no `onTap`, `InkWell`, or `openBibleReference` callback. Users cannot open a passage from a Scripture Search result. The existing widget test asserts displayed text only; it does not test navigation. **DEFECT CONFIRMED.**

Finding **SEARCH-01 — quoted phrase semantics (DEFECT CONFIRMED):** `_ftsMatchQuery` strips double quotes in its return path. For example, an explicitly quoted `"king of kings"` is passed to FTS without phrase quotes, changing phrase semantics to the FTS parser's unquoted token behavior. The ordinary unquoted multi-word path adds quotes, so explicit quoting behaves inconsistently.

Finding **SEARCH-02 — search result navigation (DEFECT CONFIRMED):** results are not interactive, as described above. Deep Research result references are interactive; this defect is specific to Scripture Search.

Finding **SEARCH-03 — swallowed FTS failures (DEFECT CONFIRMED as observability defect):** `_searchFts` catches all errors and returns `null`, silently selecting LIKE fallback. This can hide a malformed index/query or other FTS failure from logs and the user. Database A's Phase 2 index checks were internally positive, so this does not establish a current FTS false result.

The FTS path returns an empty list directly when a valid FTS query returns no rows; it does not try LIKE in that case. Internal FTS coverage was previously found consistent, so false negatives are not demonstrated. `BibleSearchResult.total` is not used by the widget and the UI has no pagination despite a default result limit of 30.

## 12. Cross-reference, topical, geography, and research features

| Feature | Actual implementation and source | User-facing status |
|---|---|---|
| Cross-references / TSK | `_searchCrossReferences` queries `research_cross_reference`, joins target verse and KJV text, retains source/version/license, type, note, score, and shared-Strong count. Lexical Strong overlap is explicitly labeled derived and not a theological authority; other current rows are labeled imported with source. `study_cross_references` is not queried directly. | Implemented with source distinction; accuracy of each relation remains unverified. References open Bible passages. |
| Topics | `_searchTopics` queries `research_topic` and `research_topic_verse`, joins KJV records and source metadata. | Real database records; source/type is presented. A repository integration test exists but was not run here. |
| Biblical places | `_searchPlaces` queries `bible_place` and `verse_place`, including coordinates, coordinate status, match method, confidence, note, and KJV verse joins. | Real records and clickable references. **DEFECT CONFIRMED:** query does not select `bp.coordinate_precision_m`, but the result builder reads that key. The UI therefore always renders coordinate precision as `Unavailable`, even if the table has a value. |
| Study notes | `_searchStudyNotes` queries `study_verse_notes` for a parsed verse and returns stored note text linked to KJV text. | Implemented; source-note ID and note type shown; not a user-note editor. |
| Word occurrences | Strong search uses `study_strong_occurrence`; word-study occurrence browsing uses alignment tables only. | Partial: no complete raw source-token occurrence scan or count, and unaligned rows are omitted. |
| Sentence/phrase research | No app query for `sentence`, `sentence_fts`, or `study_strong_search` was found. Scripture Search uses verse-level FTS and LIKE only. | Sentence/phrase datasets are not integrated as research results. |
| Scripture Explorer | `ScriptureExplorerScreen` calls `BibleRepository.loadChapter`, renders one selected KJV verse and adjacent context, and offers Eden AI. | Partial context reader, not a cross-reference/original-language explorer. Its static line "Context and provenance for this passage" overstates the screen: no source/edition provenance is retrieved or shown. |
| Deep Research | `BibleResearchRepository.deepResearch` combines KJV search, reference-specific cross-reference/Strong/morphology records, and topic/place queries; selected short word-study prompts add Strong and lexicon searches. Research cards expose provenance and clickable references. | Local database records, not an independently sourced scholarly synthesis. The screen says results are database records, not generated explanations—an appropriate qualification. |
| Study Tools | Reader panel links to Scripture Search, Deep Research, and all repository categories. | Routes connect to the local repository; widget tests use fake repositories. |
| Eden AI integration | `AIContextBuilder` receives the same local Bible and research providers. Bible evidence is marked verified when it matches the local DB; research items are marked `verified: false`. The source strip shows a check icon for `verified`. | Local text match is not independent KJV/source verification. No live gateway response was tested. |

## 13. Runtime database identity

`AppConfig.databaseAsset` and the `pubspec.yaml` asset declaration both point to Database A. `EdenDatabaseService` copies it to `eden_bible_research_3.0.db` in application documents and opens the destination read-only. On Android, `MainActivity` streams to a `.partial` file, syncs and renames it; the Dart non-Android path loads the entire asset into memory before writing a `.partial` file.

The service copies only when the runtime file does not exist. It does not compare the existing runtime file to the packaged asset by hash, asset version, size, or `user_version`. `_validateUpdatedDatabase` probes for KJV text plus nonempty `study_word_alignment` and `study_kjv_greek_alignment_corrected`; it does not establish that the database is the current asset. On successful validation, the service deletes named legacy 1.0/2.0 database files. No service code was executed during the audit.

**DB-01 — runtime identity/freshness gap (DEFECT CONFIRMED in code; installed impact BLOCKED):** a previous `eden_bible_research_3.0.db` is reused without asset comparison. A stale but schema-compatible file can be read silently. An incompatible existing file can fail validation; because it remains present and copying is skipped on subsequent opens, the failure may repeat rather than self-heal. Whether any installed device actually has such a file is unknown.

`databasePath()` can return the runtime location. `diagnostics()` can report size and `PRAGMA user_version` if called, but no caller/UI was found; it reports no hash or declared source identity and marks integrity as deferred. The release artifact and installed runtime copy are still unavailable. Database B is not canonical and must not be overwritten or discarded.

## 14. Scholarly presentation and user-facing claims

| Visible wording / behavior | Assessment | Evidence and qualification |
|---|---|---|
| Study Mode: "show original-language links" | Supported with qualification | The app loads Greek TAGNT and Hebrew/Aramaic-labeled rows and displays stored KJV relations. It does not independently verify every gloss/alignment or resolve Aramaic identity. |
| Study Mode: "Keep the full KJV" | Supported only for default KJV route | `BibleReaderScreen` accepts a translation route parameter. A non-KJV route displays that translation and correctly warns that source links align to KJV wording. The fixed subtitle is not true for that case. |
| Morphology category: "Greek and Hebrew/Aramaic morphology and decoding records" | Misleading for Aramaic decoding | Aramaic-code matches are filtered using the stored Hebrew language and fail to resolve against Aramaic definitions. |
| Scripture Explorer: "Context and provenance" | Unsupported as a provenance claim | The screen loads KJV chapter text and surrounding verses, but no source/edition provenance. |
| Word-study top field: "Gloss" | Misleading when contextual gloss is missing | It can show a dictionary brief gloss under the generic label. The Lexicon section itself separately shows a dictionary gloss/definition. |
| KJV link / confidence fields | Supported with qualification | Alignment is explicitly labeled as KJV link and stored metadata, not independent verification. |
| Eden AI check icon | Suspected overclaim risk | `verified=true` means exact text/citation evidence matched the local database, not that the KJV edition or biblical source was independently certified. The source strip shows only a check icon and source name. |
| TAGNT gloss value `unknown` | Unverified interpretation | The app displays it verbatim. It may be a valid source value or a placeholder; no local source note explains it. |
| Complete / independently verified interlinear claim | Not found in inspected Bible UI | Current labels do not establish completeness or scholarly verification. No such claim should be added until the data and provenance gaps are resolved. |

## 15. Test coverage and safe validation results

### 15.1 Existing tests inspected; not run

| Test source | Classification | What its code asserts | Limit |
|---|---|---|---|
| `test/unit/bible_repository_test.dart` | Production-asset repository integration test | In `setUpAll`, copies the bundled asset into a temporary documents directory when absent and opens it. Tests KJV verse lookup/navigation ordering, Strong/lexicon/morphology, references/topics/places/notes, TAGNT ordering, John 3:16 positions and glosses, Exodus 33:1 exact positions and unaligned tokens, Romans 10:9 positions, and Matthew 2:9 ordered multi-Strong tags. | Exercises stored repository output, not linguistic correctness. The test creates and later recursively deletes a temporary directory. Not run in Phase 3. |
| `test/unit/bible_research_database_inventory_test.dart` | Read-only database inventory test | Opens the configured asset `readOnly: true` and checks table presence/count thresholds and one lexicon-license value. | Does not validate runtime copy identity, UI, word alignment correctness, or source fidelity. Not run. |
| `test/widget/bible_reader_search_test.dart` | Widget tests with fake repositories | Checks reader selectors/routes, Study Mode text/actions, fake source-gloss rendering, fake alignment labels, research category navigation, and Bible Search result display. | Fake records do not establish production result behavior. Search test does not tap/open result references. Not a device test. Not run. |
| `test/widget/scripture_explorer_test.dart` | Widget test with fake Bible repository | Checks the "Prepare for Eden AI" route and query parameters. | Does not test production KJV source, research tables, or provenance. Not run. |
| Device/manual and performance tests | Not found in inspected test paths | No installed runtime, UI device session, or schema-scan benchmark evidence. | Unverified. |

Existing Phase 1 reports recorded successful commands for the production-asset inventory test, an interlinear repository test, and a fake-data Study Mode widget test. Those are historical results, not Phase 3 reruns. The current modified test sources were inspected, but no Flutter test command was executed. No test establishes Aramaic identity, Hebrew composite decoding, Greek extended-ID preservation, exact Strong legacy normalization, contextual-vs-dictionary gloss labeling, search result navigation, runtime mismatch handling, or independent alignment scholarship.

### 15.2 Phase 3 validation actually executed

- Database `Get-Item` and `Get-FileHash` commands for A and B; sizes and hashes match Section 3.
- Read-only Dart SQLite query against A for Romans 10:9 extended/tag fields, representative Strong key forms, and source-7 Aramaic-code-match counts; runner exit code 0, output file 6,811 bytes.
- Static code/test inspection only. **No automated test, build, analyzer, migration, import, or UI test was run.**

## 16. Requirement-by-requirement completion matrix

| # | Requirement | Database support | Application implementation / actual behavior | Test evidence | Status | Remaining work |
|---:|---|---|---|---|---|---|
| 1 | KJV passage reading | KJV records present in current A; Phase 2 verified internal structure only. | `BibleRepository.loadChapter` joins translation and returns ordered verse text. | Prior production repository test; not rerun. No device test. | IMPLEMENTED BUT NOT VERIFIED | Confirm installed runtime identity and compare against an independent named KJV edition. |
| 2 | Book/chapter/verse navigation | Normalized canon/book/chapter/verse tables present. | Dropdowns, adjacent chapters, reference parser, route params, and range highlight exist. Search result cards do not navigate. | Fake widget navigation tests; no Phase 3 run. | PARTIALLY IMPLEMENTED | Connect Scripture Search result to passage route; validate reference edge cases in app. |
| 3 | KJV search and FTS | Phase 2 found FTS populated and representative searches consistent with `bible_text`. | FTS, LIKE fallback, reference parser; explicit quote handling strips quotes; all FTS errors are swallowed. | Repository search tests exist; fake widget only display; none run. | IMPLEMENTED WITH CONFIRMED DEFECT | Preserve explicit phrase semantics; make fallback/error observable; verify navigation and edge cases. |
| 4 | Greek TAGNT interlinear | 135,438 TAGNT tokens and 7,958 source references in A. | Uses `study_greek_word_complete`, ordered by `word_position`; source gloss separated from KJV alignment. | Production test source covers John 3:16; no fresh run or external collation. | IMPLEMENTED BUT NOT VERIFIED | Verify exact source edition and all token/gloss relationships; run safe integration/UI tests later. |
| 5 | UGNT source distinction | Separate 128,654-token UGNT layer exists. | App uses TAGNT complete table; no edition selector or UGNT query found. | No UGNT app test. | DATA AVAILABLE BUT NOT INTEGRATED | Decide if UGNT is an intended user-facing edition; keep sources distinct. |
| 6 | Greek source gloss preservation | TAGNT gloss values are populated; one `unknown`, 5,652 angle-bracket values. | Main tile reads `g.gloss`; word-study top Gloss may substitute lexicon brief gloss. | Repository test asserts selected source glosses; widget uses fakes. | IMPLEMENTED WITH CONFIRMED DEFECT | Label contextual and dictionary gloss separately; document/verify source notation. |
| 7 | Greek Strong tag retrieval | Ordered tag rows exist; extended Strong column and raw tag data exist. | Ordered base tags are grouped, but `extended_strong_number` / `raw_strong_tag` are not selected. | One prior test checks a two-tag token only. | IMPLEMENTED WITH CONFIRMED DEFECT | Preserve and test every tag form including extension/homonym IDs. |
| 8 | Greek morphology decoding | All 1,115 used TAGNT codes have Greek definitions. | Ordered Greek morphology components and language-specific lookup are used in word details. | Repository morphology test source, no Phase 3 run. | IMPLEMENTED BUT NOT VERIFIED | Validate runtime display, component order, source/edition metadata and unknown-code state. |
| 9 | Hebrew exact-token interlinear | 304,400 exact OSHB source-7 tokens; fallback source 2 distinct. | Exact tokens preferred; source-2 fallback allowed where exact position missing; token surfaces rendered in order. | Exodus/Genesis assertions exist in production test source; not rerun. | IMPLEMENTED WITH CONFIRMED DEFECT | Expose exact-vs-fallback status in the tile; integrate normalized form and verse-level punctuation deliberately. |
| 10 | Hebrew fallback separation | Exact and fallback statuses are stored distinctly. | SQL suppresses overlapping fallback rows; model retains status but tile hides it. | One test checks absence of fallback in Genesis 1:1; no fallback tile test. | IMPLEMENTED WITH CONFIRMED DEFECT | Test passages with fallback and make non-exact status visible. |
| 11 | Hebrew contextual gloss availability | No contextual gloss in 304,400 exact tokens. | Tile correctly shows `-`; details may substitute dictionary brief gloss. | Test source asserts missing fields in Exodus; not rerun. | DATA INCOMPLETE | Obtain licensed, source-documented contextual glosses only if available; do not generate from KJV alignment. |
| 12 | Hebrew morphology decoding | Hebrew dictionaries exist; composite `HC/Vpw3ms` is defined as a whole. | Splits composite and returns only matching fragments; display does not flag partial decode. | No dedicated composite-code test found. | IMPLEMENTED WITH CONFIRMED DEFECT | Preserve composite source code and prove complete ordered decoding. |
| 13 | Aramaic language identification | No separate Aramaic token layer; 4,901 source-7 Aramaic-dictionary-code matches are labeled Hebrew. | Reads `ow.language`; no record-level source-language mapping or book-boundary resolver. | No Aramaic identity test. | BLOCKED BY MISSING EVIDENCE | Obtain upstream record-level segmentation/mapping and qualified review before classification. |
| 14 | Aramaic morphology decoding | Aramaic definitions exist; the matching token rows are stored as Hebrew. | Decoder filters using `word.language`, so Aramaic-only codes are looked up as Hebrew. | No test. | IMPLEMENTED WITH CONFIRMED DEFECT | Resolve language identity first, then test language-specific decoding. |
| 15 | Strong's search | `study_strongs`, `strong_entry`, occurrences, and Greek lexicon present. | Search prioritizes morphology-token matches, then exact study catalog/occurrence search. | Prior H7225 and Greek lexicon tests; no Phase 3 run. | IMPLEMENTED WITH CONFIRMED DEFECT | Make search behavior explicit and test exact IDs, no-occurrence entries, and language distinctions. |
| 16 | Strong's identifier normalization | Greek study keys and zero-padded legacy keys coexist; 5,324 study keys lack normalized legacy rows. | Exact string joins/lookup; no zero-padding normalization. Extended inputs also not handled. | No key-normalization test found. | IMPLEMENTED WITH CONFIRMED DEFECT | Preserve original IDs while using an explicit normalized join key and coverage tests. |
| 17 | Strong's lexical definitions | `study_strongs` and `strong_entry` contain different coverage; Greek lexicon is separate. | Strong details query only `strong_entry`; general search may show same-key study definition. | Test H7225; no G3670 detail test. | PARTIALLY IMPLEMENTED | Show source and missing-definition state consistently without conflating catalogs. |
| 18 | Greek study lexicon | 10,965 detail rows cover 10,847 Greek Strong IDs. | Greek search/detail queries `study_lexicon_detail`, with source/version/license. | A Greek lexicon test exists; not rerun. | IMPLEMENTED BUT NOT VERIFIED | Verify current source lineage and representative UI records. |
| 19 | Hebrew lexicon | Hebrew/Aramaic legacy lexicon entries exist. | Search category filters Hebrew; word detail queries Hebrew and Aramaic together and model omits language. | Prior search test for `father`; no language-collision test. | IMPLEMENTED WITH CONFIRMED DEFECT | Preserve language in detail results and avoid cross-language unmarked matches. |
| 20 | Word occurrence retrieval | Alignment tables and occurrence tables exist. | Word study searches only aligned rows; excludes unaligned source tokens and current verse; max 100. | One repository test checks current verse excluded; none tests missing-link coverage. | IMPLEMENTED WITH CONFIRMED DEFECT | Decide whether to search source-token tables independently and report alignment coverage/counts. |
| 21 | Word-study detail | Multiple source and detail tables exist. | Bottom sheet presents source, morphology, lexicon, Strong, context and links; Gloss field conflates contextual/dictionary values. | Fake widget test plus repository test source; not rerun. | IMPLEMENTED WITH CONFIRMED DEFECT | Separate gloss types; test missing/multi-ID/error/navigation cases against production asset. |
| 22 | KJV alignment evidence | Alignment rows exist with method/confidence/source metadata; Phase 2 found structural consistency but not scholarly verification. | Links shown separately and confidence disclaimer is explicit. | Prior repository test asserts stored links only. | IMPLEMENTED BUT NOT VERIFIED | Qualified linguistic review, source mapping, and reproducible generation evidence. |
| 23 | Cross-references | Imported TSK and derived lexical-overlap relationships present. | `research_cross_reference` queried; labels distinguish lexical-overlap candidates from imported sources. | Prior integration test checks source/provenance; not rerun. | IMPLEMENTED BUT NOT VERIFIED | Independently validate source attribution, reference targets, and scholarly interpretation. |
| 24 | Topics / topical associations | `research_topic` and verse links exist. | Search joins topic, source, and KJV reference. | Prior integration test; not rerun. | IMPLEMENTED BUT NOT VERIFIED | Validate coverage, provenance, and association meaning. |
| 25 | Biblical geography | Place and verse-place data exist. | Coordinates/status/references are queried; `coordinate_precision_m` is omitted from SELECT. | Prior integration test checks place result, not precision. | IMPLEMENTED WITH CONFIRMED DEFECT | Include and test coordinate precision and status from actual records. |
| 26 | Scripture Explorer | KJV passage and chapter context exist. | Loads selected chapter and adjacent verses; no source provenance, original language, or research-table queries. | Fake repository CTA test only. | PARTIALLY IMPLEMENTED | Either describe as passage context or integrate genuine source-backed exploration. |
| 27 | Deep Research | Local Bible/research tables exist. | Aggregates search and category results; optional Eden AI is separate. | Repository test source checks database-backed results; widget tests use fakes. | IMPLEMENTED BUT NOT VERIFIED | Validate actual screen navigation, query coverage, ordering, latency, and source disclosures. |
| 28 | Study Tools | Search/research categories are wired to routes. | Reader panel navigates to search, Deep Research, and category screens. | Fake widget category tests. | IMPLEMENTED BUT NOT VERIFIED | Exercise production-backed category screens without modifying persistent state. |
| 29 | Runtime database identity | Asset A and B are hash-distinct; release/device identity unresolved. | Copy-if-absent; read-only open; schema probes but no hash/version/source check. | No runtime mismatch/device test. | IMPLEMENTED WITH CONFIRMED DEFECT | Capture release and installed DB identity; define mismatch/freshness behavior and test it. |
| 30 | User-facing scholarly accuracy | Data limitations documented in Phase 2; no independent corpus collation. | Some good disclosures; Aramaic, glossary, provenance, and verification signals remain ambiguous. | No device/manual scholarly UX review. | IMPLEMENTED WITH CONFIRMED DEFECT | Make data type/status and source limitations visible; obtain expert review before accuracy claims. |

### 16.1 Matrix-row source locators

The method-level locator index in Section 4.3 applies to the implementation behavior in each row. This compact index maps each row to the exact primary file(s):

| Matrix rows | Primary evidence files |
|---|---|
| 1–2 | `lib/features/bible/data/bible_repository.dart`; `lib/features/bible/domain/bible_reference_parser.dart`; `lib/features/bible/presentation/bible_reader_screen.dart`; `lib/app/router.dart`. |
| 3 | `lib/features/bible/data/bible_search_repository.dart`; `lib/features/bible/presentation/bible_search_screen.dart`. |
| 4–10, 12–25 | `lib/features/bible/data/bible_research_repository.dart`; `lib/features/bible/presentation/bible_reader_screen.dart`. Search rows 15–19 also use `lib/features/bible/presentation/deep_research_screen.dart`. |
| 11 | `lib/features/bible/data/bible_research_repository.dart`; `lib/features/bible/presentation/bible_reader_screen.dart`; production-data evidence in `EDEN_PHASE_2_BIBLICAL_DATA_INTEGRITY_AND_SCHOLARLY_ACCURACY_AUDIT.md`. |
| 13 | `lib/features/bible/data/bible_research_repository.dart`; `lib/features/bible/presentation/bible_reader_screen.dart`; source-language evidence in the Phase 2 report. |
| 26 | `lib/features/bible/presentation/scripture_explorer_screen.dart`; `lib/features/bible/data/bible_repository.dart`. |
| 27–28 | `lib/features/bible/presentation/deep_research_screen.dart`; `lib/features/bible/presentation/bible_reader_screen.dart`; `lib/features/bible/data/bible_research_repository.dart`; `lib/app/router.dart`. |
| 29 | `lib/core/constants/app_config.dart`; `pubspec.yaml`; `lib/core/database/eden_database_service.dart`; `android/app/src/main/kotlin/com/example/eden_bible/MainActivity.kt`. |
| 30 | `lib/features/bible/presentation/bible_reader_screen.dart`; `lib/features/bible/presentation/scripture_explorer_screen.dart`; `lib/features/eden_ai/presentation/eden_ai_screen.dart`; Phase 2 report. |

## 17. Prioritized defect and risk register

Application defects and source-data limitations are separated below. `DEFECT CONFIRMED` means the current code/data path directly establishes the behavior; it does not imply that every downstream user impact has occurred on an installed device.

| ID / priority | Status and exact implementation location | Evidence / user impact / data risk | Recommended resolution direction (not implemented) | Dependencies and closure validation |
|---|---|---|---|---|
| DB-01 / P0 | **DEFECT CONFIRMED in code; installed impact BLOCKED.** `EdenDatabaseService._ensureDatabaseAssetCopied`, `_validateUpdatedDatabase`. | Existing runtime file skips copying; no hash/version/source comparison. A stale but schema-compatible DB may silently persist; an invalid existing file may fail repeatedly. Risks wrong/missing Bible/research data. | Define identity manifest and mismatch policy; do not blindly replace user data. | Obtain release APK/AAB and installed copy; compare hashes/schema; test upgrade with preserved user DB and stale/incompatible Bible DB. |
| STR-01 / P1 | **DEFECT CONFIRMED.** `_loadStrongDetails`, `_attachStrongEntryDetails`, `_searchStrongs`. | Exact G-prefixed queries do not match zero-padded Greek `strong_entry` records. A Greek Strong dictionary section can say unavailable while a separate lexicon exists. | Add an explicit normalized lookup key while displaying/preserving raw source key; do not select arbitrary first records. | Test G3670/G3588/G2316, absent legacy IDs, language separation, and exact source result. |
| STR-02 / P1 | **DEFECT CONFIRMED.** `loadInterlinearChapter` Greek SELECT and `_InterlinearWordBuilder`; `_searchStrongs` exact-ID parser. | Romans 10:9 extended IDs G3754H/G3754G/G0846 are stored but neither extended field nor raw tag enters the model/UI/search. | Carry extended identity alongside base Strong tag; establish canonical-vs-extended display/search rules. | Production-row assertions for every extension type and search/navigation tests. |
| MOR-01 / P1 | **DEFECT CONFIRMED.** `_loadMorphologyDetails` and `_WordStudySheet`. | `HC/Vpw3ms` is split; only `HC` resolves, so verb information is omitted while a partial parse is rendered without warning. | Parse composite codes according to the source code grammar and retain ordered components/full definition. | Compare with source code definition; tests for composite, ordered multi-part, and unresolved portions. |
| MOR-02 / P1 | **DEFECT CONFIRMED for decoding.** `loadInterlinearChapter` language field and `_loadMorphologyDetails`. | Aramaic-code records have stored language Hebrew; decoder queries Hebrew definitions and omits Aramaic-only explanations. | Resolve source-language identity before language-aware decode; do not infer from book alone. | Licensed upstream language segmentation and qualified review, then per-language test vectors. |
| AR-01 / P1 | **SUSPECTED language-label error; identity BLOCKED.** `BibleInterlinearWord.language`, `_InterlinearWordTile`, `_WordStudySheet`. | 4,901 rows with Aramaic-dictionary-code matches are rendered with stored Hebrew label. The records may be Aramaic, but existing metadata cannot establish each one. | Display an explicit unresolved/source-language status until authoritative mapping exists. | Upstream record-level language annotations and review; no book-only reclassification. |
| WS-01 / P1 | **DEFECT CONFIRMED.** `_WordStudySheetState._buildDetails`. | Missing contextual gloss falls back to lexicon `brief_gloss` while still labeled `Gloss`. Users can mistake a dictionary gloss for verse-specific meaning. | Keep `Contextual source gloss` unavailable and display `Dictionary brief gloss` separately. | Widget tests for Greek gloss, missing Hebrew gloss, and lexicon-only data. |
| HB-01 / P2 | **DEFECT CONFIRMED.** Hebrew query, `BibleInterlinearWord.surfaceStatus`, `_InterlinearWordTile`. | Source-2 fallback phrases may appear as ordinary token tiles; only the detail sheet reveals `LEXEME_FALLBACK_NOT_EXACT_TOKEN`. | Show exact/fallback status at the tile or keep fallback out of exact-token presentation. | Test exact and fallback passages and verify positions/gloss remain distinct. |
| OCC-01 / P1 | **DEFECT CONFIRMED.** `findWordOccurrences`. | Inner join to alignment tables excludes all unaligned source-token occurrences; the empty state can imply no occurrences exist. | Search the original token/Strong corpus independently and label alignment availability separately. | Compare occurrence hits against source token rows, aligned and unaligned, for Greek/Hebrew. |
| SEARCH-01 / P2 | **DEFECT CONFIRMED.** `_ftsMatchQuery`. | Explicitly quoted phrases have quotes removed before FTS; phrase behavior is inconsistent. | Preserve/escape phrase syntax explicitly and define supported FTS operators. | Tests for quoted phrases, punctuation, operators, apostrophes, and LIKE fallback. |
| SEARCH-02 / P2 | **DEFECT CONFIRMED.** `BibleSearchScreen` result builder. | Result references/text are not interactive; users cannot open the result passage from Scripture Search. | Add a route action using parsed result book/chapter/verse. | Widget navigation test for exact result and range behavior. |
| SEARCH-03 / P2 | **DEFECT CONFIRMED as observability gap.** `_searchFts`. | Broad catch silently converts every FTS error to fallback. Index/query failures are hidden; no current false result proven. | Record or expose FTS failure while retaining a defined fallback policy. | Test valid fallback, malformed query, missing index, and database failure distinctly. |
| SEARCH-04 / P2 | **SUSPECTED.** `BibleSearchRepository.search` and `_searchFts`. | A valid FTS query that returns zero rows does not attempt LIKE. If an index is incomplete or stale, matching `bible_text` rows could be missed; current Database A checks did not demonstrate this. | Define whether LIKE is a correctness fallback or only an exception fallback; expose the distinction. | Compare zero-result FTS queries with normalized LIKE across a representative corpus and test index mismatch. |
| GEO-01 / P3 | **DEFECT CONFIRMED.** `_searchPlaces`. | `coordinate_precision_m` is read from the result map but absent from SELECT; UI always says unavailable. | Select and label the field only when present and preserve coordinate-status provenance. | Query known rows and assert coordinate precision in repository/UI output. |
| INT-01 / P2 | **DATA AVAILABLE, NOT INTEGRATED.** Interlinear model/query. | `normalized_form` and original-language verse text/punctuation are not modeled or selected. Users cannot inspect normalized form or verse-level Hebrew punctuation through Study Mode. | Decide whether normalized forms and source verse rendering are required; keep raw surface unchanged. | Source-specific format specification and widget/repository tests; do not normalize stored source data. |
| LEX-01 / P2 | **SUSPECTED.** `_loadLexiconDetails` Hebrew branch and `BibleWordLexiconDetail`. | Detail query searches both Hebrew and Aramaic without a language field; possible cross-language same-lemma entries may appear unmarked. Collision not proven. | Carry language/source identity and filter or label results explicitly. | Query actual lemma collisions; test distinct language records. |
| MOR-03 / P2 | **SUSPECTED.** `_searchMorphology` Greek `GROUP_CONCAT`. | Aggregated descriptions lack explicit component ordering; displayed order may not follow component order. | Use ordered component rows for display. | A database-backed multi-component ordering assertion. |
| AI-01 / P2 | **SUSPECTED presentation risk.** `LocalBibleContextRetriever`, `_ContextStrip`. | `verified=true` and a check icon mean exact agreement with local Bible text, not independent KJV/source certification. UI does not explain that scope. | Label as “matches local database text” rather than unqualified verification. | Review source UI/citation wording and test scope of verification. |
| GLOSS-02 / P2 | **SUSPECTED interpretation risk.** `_InterlinearWordTile`. | Literal `unknown` is displayed as a gloss without a placeholder/source-value note; Phase 2 could not establish whether it is valid data. | Preserve source value but annotate its documented semantics once the source specification is available. | Verify the upstream TAGNT gloss convention. |
| ALIGN-01 / P1 | **DATA LIMITATION; not an app-side linguistic correction.** Alignment tables and rendered KJV links. | John 3:16 positions 9/17 and Exodus 33:1 position 9 remain suspicious in Phase 2; stored confidence/method does not prove correctness. | Qualified linguistic review with source editions and transparent review provenance; do not auto-correct. | Compare exact source tokens, glosses, KJV targets, and generator/source archive. |
| DATA-01 / P1 | **DATA INCOMPLETE.** Exact OSHB source-7 rows. | No contextual English glosses in 304,400 exact Hebrew tokens; 5,930 also lack lemma/transliteration/Strong. | Obtain licensed, documented upstream data only if it supplies these fields; do not derive glosses from KJV. | Rights, edition, provenance, and qualified source review. |
| SRC-01 / P0 | **BLOCKED.** Release/runtime/source authority. | Current configured asset hash is known; no release or installed runtime DB and no canonical designation. Public production-data identity claims remain unsupported. | Establish signed release manifest and installed runtime hash/source lineage; preserve B. | Release engineering evidence and device copy; no database replacement assumed. |

### 17.1 Finding-to-file cross-reference

This locator table makes the exact application source for each register finding explicit; class and method names are in the finding itself.

| Finding IDs | Exact source file(s) |
|---|---|
| DB-01, SRC-01 | `lib/core/database/eden_database_service.dart`; `lib/core/constants/app_config.dart`; `pubspec.yaml`; Android copy path: `android/app/src/main/kotlin/com/example/eden_bible/MainActivity.kt`. |
| STR-01, STR-02, MOR-02, HB-01, OCC-01, GEO-01, INT-01, LEX-01, MOR-03 | `lib/features/bible/data/bible_research_repository.dart`. |
| MOR-01, WS-01, AR-01, GLOSS-02 | `lib/features/bible/presentation/bible_reader_screen.dart`; repository/model source: `lib/features/bible/data/bible_research_repository.dart`. |
| SEARCH-01, SEARCH-03, SEARCH-04 | `lib/features/bible/data/bible_search_repository.dart`. |
| SEARCH-02 | `lib/features/bible/presentation/bible_search_screen.dart`. |
| AI-01 | `lib/features/eden_ai/data/bible_context_retriever.dart`; `lib/features/eden_ai/domain/eden_ai_citation_evidence_verifier.dart`; `lib/features/eden_ai/presentation/eden_ai_screen.dart`. |
| ALIGN-01, DATA-01 | Database A tables `study_greek_word_complete`, `study_kjv_greek_alignment_corrected`, `original_word_occurrence`, and `original_morphology_code`; supporting source-layer and diagnostic evidence is in `EDEN_PHASE_2_BIBLICAL_DATA_INTEGRITY_AND_SCHOLARLY_ACCURACY_AUDIT.md`. |

## 18. Phase 4 readiness and safe sequencing

The findings support planning a future Phase 4 sequence, but do **not** authorize implementation or public claims of completeness. P0 database identity and record-level language evidence must be addressed before treating any runtime source as authoritative.

1. **Evidence gate:** Obtain release APK/AAB and, where possible, installed runtime database metadata/hash. Reconcile source archive, edition, license, import manifest, and Database A/B provenance. Preserve Database B.
2. **Language/source decision:** Obtain record-level Hebrew/Aramaic source segmentation and have qualified reviewers resolve ambiguous records, including the Daniel/Ezra and unexpected Genesis/Jeremiah cases. Do not classify by book boundaries alone.
3. **Application-only corrections:** Separately scope exact Strong key normalization, extended Strong fields, complete morphology decoding, contextual-vs-dictionary gloss presentation, visible fallback status, aligned-vs-unlinked occurrence search, Scripture Search navigation, FTS error reporting/phrase semantics, and place precision projection. These do not require editing biblical records.
4. **Data-model decision:** Decide whether normalized forms, source-position metadata, extended Strong identifiers, token-vs-verse punctuation, and explicit source-language identity should be represented in interlinear models. Preserve raw source fields and record the semantics before adding a schema.
5. **Source-data gap:** Hebrew contextual glosses and any distinct Aramaic token layer require licensed, documented upstream data if they are to be added. Do not generate Hebrew glosses from KJV alignments or invent Aramaic records.
6. **Scholarly review:** Review suspicious original-language/KJV alignments against the exact named editions. Maintain stored alignment, source gloss, and dictionary definition as distinct evidence types; confidence must not be treated as independent approval.
7. **UI disclosure:** Clarify source edition, data status, exact/fallback token status, local-database verification scope, and unsupported/ambiguous language records. Qualify Scripture Explorer provenance wording.
8. **Validation gates:** Add read-only production-database repository tests; widget navigation and labeling tests; exact key/extension, compound morphology, Aramaic identity, missing gloss/alignment, and fallback tests; and a runtime-mismatch test that never deletes user data. Device/performance tests should measure first search schema discovery and non-Android asset copying.

No implementation began during this audit.

## 19. Unresolved questions and unavailable evidence

- Which database hash is shipped in a production release or currently installed? No release artifact or installed runtime copy was available.
- Does any installed `eden_bible_research_3.0.db` differ from Database A? No device-level evidence exists.
- What are the authoritative upstream file hashes, source editions, language segmentation, and rights for each database layer? The existing source metadata alone does not establish record-by-record lineage.
- Are all 4,901 Aramaic-dictionary-code matches truly Aramaic tokens? The available `language='Hebrew'` field and morphology match do not independently settle that.
- Are the Greek/Hebrew alignments linguistically correct, including John 3:16 and Exodus 33:1? No qualified independent comparison was performed.
- What does TAGNT's `unknown` value and angle-bracket gloss notation mean in the exact source edition?
- Do same-lemma Hebrew/Aramaic lexicon collisions occur in actual queried detail results? The query can mix them, but no collision result was established.
- Does the app's `verified` source icon communicate only local-record match to users? No device UX review was run.
- Do users have an external entry point that sends a non-KJV translation to the Bible reader? The route/model accepts it; this audit did not exercise a live user flow.
- Are search/navigation and empty-state behaviors correct on device? Not runtime-tested.

## 20. Exact evidence commands and limitations

### 20.1 Worktree snapshot

Commands executed before application inspection:

```powershell
git status --porcelain=v2 --branch --untracked-files=all
git ls-files --others --ignored --exclude-standard
```

The status and ignored-path results are summarized in Section 2.1. No secret file contents were read or placed in this report.

### 20.2 Database identity

Commands executed separately:

```powershell
Get-Item -LiteralPath 'C:\Users\Personal\Desktop\Eden\assets\database\EDEN_BIBLE_FINAL_RESEARCH_1.0_compressed.db' | Select-Object FullName,Length
Get-FileHash -LiteralPath 'C:\Users\Personal\Desktop\Eden\assets\database\EDEN_BIBLE_FINAL_RESEARCH_1.0_compressed.db' -Algorithm SHA256
Get-Item -LiteralPath 'C:\Users\Personal\Desktop\Eden\EDEN_BIBLE_FINAL_RESEARCH_1.0.db' | Select-Object FullName,Length
Get-FileHash -LiteralPath 'C:\Users\Personal\Desktop\Eden\EDEN_BIBLE_FINAL_RESEARCH_1.0.db' -Algorithm SHA256
```

Observed lengths and hashes are recorded in Section 3.

### 20.3 Focused read-only production SQL

The existing temporary Dart runner opened Database A using `sqlite3.open(..., mode: OpenMode.readOnly, uri: true)`, attached Database B as `mode=ro`, and set `PRAGMA main.query_only=ON` and `PRAGMA legacy.query_only=ON`. The focused SQL read Romans 10:9 source/tag/extended fields; G3670/G3588/G2316/H1696/H3068 study and legacy keys; and source-7 morphology-code matches by book/language. The exact runner invocation was:

```powershell
dart --packages='.dart_tool\package_config.json' `
  'C:\Users\Personal\AppData\Local\Temp\eden_phase2_runner.dart' `
  'C:\Users\Personal\AppData\Local\Temp\eden_phase3_readonly.sql' `
  'C:\Users\Personal\AppData\Local\Temp\eden_phase3_readonly.out'
```

Observed result: exit code 0; output `RESULT=...\eden_phase3_readonly.out BYTES=6811`. The PowerShell readback rendered some non-ASCII Greek surface forms as mojibake; no such glyph readback is used as evidence in this report. ASCII Strong identifiers, extension fields, language values, and counts were readable. Correct UTF-8 token samples are referenced from Phase 2, whose database hash is still current.

### 20.4 Tests and commands not run

**No Flutter test command, `flutter analyze`, build, migration, import, or app/device command was executed in Phase 3.** Existing repository tests include temporary database copies and test-runner generated outputs; no state-changing test was deemed necessary to establish the code paths. Prior Phase 1 test results are historical evidence only, not Phase 3 validation.

## Conclusion

The app does consume real records from the current configured database and has useful distinctions in its main interlinear path: Greek source gloss is separate from KJV alignment, missing token alignments do not delete the source token, and stored confidence is disclosed as non-independent. Those are meaningful integrations, not proof of scholarly correctness.

The current implementation has 12 confirmed application defects, 6 suspected issues, and unresolved release/runtime identity and language provenance. Hebrew exact tokens have no contextual gloss in the database; Aramaic identity is not established by the available metadata; Greek extended Strong IDs and Greek legacy detail keys are not reliably presented; and word-level alignments remain structurally present but not independently verified. Scripture Search results cannot open passages, and selected research views are partial.

Phase 4 may be planned around the evidence gates and sequence in Section 18, but implementation and claims of a complete, verified interlinear Bible remain blocked pending the P0 runtime/source evidence and the identified data and scholarly reviews.
