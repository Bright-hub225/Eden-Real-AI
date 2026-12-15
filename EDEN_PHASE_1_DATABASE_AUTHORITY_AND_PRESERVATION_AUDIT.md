# EDEN Bible — Phase 1 Database Authority and Preservation Audit

## Executive finding

Two different, structurally valid SQLite databases are present in the workspace:

- **Database A** is the asset selected by the current working-tree Flutter configuration and embedded in the current debug APK. It is the larger, more recently enriched candidate.
- **Database B** is the ignored root-level database. It contains the same measured core KJV and several shared datasets, but lacks the newer original-language, Greek-study, and research additions in A.

The current working tree therefore identifies A as the **operational candidate**, not as a proven canonical production source. There is no release APK/AAB or installed production copy available to establish which database ships to users. The tracked Git revision does not contain either database, and the current source selection and asset are uncommitted/untracked. In addition, the existing debug and profile APKs contain different database candidates. **Final production authority is BLOCKED pending release provenance and source-lineage verification.**

No database, application source, test, or existing documentation was changed for this audit. The sole intentional project deliverable is this report.

## 1. Scope and preservation record

This was a read-only comparison of the two database files, current worktree configuration, existing build outputs, relevant documentation, and prior production-backed interlinear test evidence.

| Item | Recorded state |
|---|---|
| Repository | `C:\Users\Personal\Desktop\Eden` |
| Branch / HEAD | `main` / `d1cf4c95e8833156e0a2891a241a2c9b6acee252` |
| Worktree at audit start | Numerous pre-existing modified and untracked paths; no staged changes. They were preserved. |
| Requested report before audit | Did not exist |
| Database access | SQLite read-only; both files passed integrity and foreign-key checks |
| Build outputs | Inspected as existing ZIP/APK files; no build or extraction was performed |
| Tests in this comparison phase | None run |

Audit scripts and output files created by the investigation remain in the system temporary directory; they were not cleaned. The prior [master database inventory](EDEN_BIBLE_MASTER_DATABASE_FORENSIC_INVENTORY.md) is pre-existing untracked work and was not edited.

## 2. Database identity and actual use

| | Database A — configured asset | Database B — root-level file |
|---|---|---|
| Path | `assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0_compressed.db` | `EDEN_BIBLE_FINAL_RESEARCH_1.0.db` |
| Bytes | 777,097,216 | 417,484,800 |
| SHA-256 | `7F3B48AA0BA1D759C19FF14843C3EC63D98ADA069480414877BC72C0C9371472` | `11991734DAB04A9F05B697CDE0A581CCFC6CEA60FC050D89E61CBF6C94E466D6` |
| SQLite header | `SQLite format 3` | `SQLite format 3` |
| `user_version` / `application_id` | 2000 / 1162755662 | 2000 / 1162755662 |
| `schema_version` | 194 | 127 |
| Pages × page size | 189,721 × 4,096 = 777,097,216 | 101,925 × 4,096 = 417,484,800 |
| Integrity / foreign keys | `integrity_check: ok`; 0 FK violations | `integrity_check: ok`; 0 FK violations |

The word `compressed` in A's filename does not indicate a compressed database file; the file itself is SQLite. The files are not duplicates: both their sizes and hashes differ.

The current working tree sets `AppConfig.databaseAsset` to A in [app_config.dart](lib/core/constants/app_config.dart#L3), and [pubspec.yaml](pubspec.yaml#L33) declares that asset. The current [EdenDatabaseService](lib/core/database/eden_database_service.dart#L13) copies that asset to its runtime path and opens it read-only. Thus A is the database selected by the **current worktree**, not a proven selection in the committed revision or in every released app.

### Existing APK evidence

The database entry was read and hashed directly from each existing APK ZIP archive without extracting it:

| Existing artifact | APK timestamp (UTC) | Embedded DB entry | Uncompressed bytes | Entry SHA-256 |
|---|---|---|---:|---|
| `build/app/outputs/apk/debug/app-debug.apk` | 2026-11-25 14:48 | `.../EDEN_BIBLE_FINAL_RESEARCH_1.0_compressed.db` | 777,097,216 | A's hash |
| `build/app/outputs/flutter-apk/app-debug.apk` | 2026-11-25 14:49 | `.../EDEN_BIBLE_FINAL_RESEARCH_1.0_compressed.db` | 777,097,216 | A's hash |
| `build/app/outputs/apk/profile/app-profile.apk` | 2026-11-19 21:19 | `.../EDEN_BIBLE_FINAL_RESEARCH_1.0.db` | 417,484,800 | B's hash |
| `build/app/outputs/flutter-apk/app-profile.apk` | 2026-11-19 21:19 | `.../EDEN_BIBLE_FINAL_RESEARCH_1.0.db` | 417,484,800 | B's hash |

These are debug/profile artifacts, not release evidence. No release APK or AAB was found under `build/app/outputs`. The profile artifact is older and may be stale, but the reason for the mismatch is not established. The APKs prove that local build outputs have contained both database candidates; they do not prove which candidate is installed or distributed to users.

## 3. Structural and record comparison

| Measure | A | B | Finding |
|---|---:|---:|---|
| Tables / views / named indexes / triggers | 67 / 12 / 46 / 0 | 56 / 10 / 37 / 0 | A has 11 tables, 2 views, and 9 indexes absent from B; no uniquely named table, view, or index was found only in B. |
| Core canon / books / chapters / verses / KJV text | 1 / 66 / 1,189 / 31,102 / 31,102 | Same | Common primary-keyed core rows match. |
| `word_occurrence` / `sentence` | 790,612 / 35,101 | Same | Common-row hashes match. |
| `study_strong_occurrence` / `strong_entry` / `lexicon_entry` / `morphology_record` | 374,069 / 14,197 / 11,847 / 8,674 | Same | Common-row hashes match. |
| `original_language_verse` | 54,113 | 31,102 | A adds 23,011 source-7 OSHB verse records. |
| `original_word_occurrence` | 660,250 | 355,850 | A adds 304,400 source-7 exact OSHB Hebrew token records; older shared records match. |
| `research_cross_reference` | 651,869 | 310,487 | A has 341,382 additional rows. |
| `study_cross_references` | 341,382 | 0 | A contains a populated study-facing table absent from B. |
| `study_strongs` | 19,521 | 14,089 | A adds 5,432 Strong-number keys; 14,088 shared-key definitions and 5,415 shared-key transliterations differ. |
| `metadata` | 58 | 44 | A adds 14 keys and has 5 conflicting values for shared keys. |

The A-only research/study tables are `original_morphology_code`, `study_greek_morphology_component_complete`, `study_greek_verse_complete`, `study_greek_verse_map`, `study_greek_word_complete`, `study_greek_word_strong_complete`, `study_kjv_greek_alignment_corrected`, `study_lexicon_detail`, `study_resource_link`, `study_verse_versification_map`, and `study_word_alignment`. A also adds `study_greek_word_lookup` and `study_nt_greek_interlinear` views.

The 341,382 A-only cross-reference rows are identified in its source distribution as `OPENBIBLE_TSK` from source 8; the 310,487 shared older rows are `LEXICAL_STRONG_OVERLAP` from source 6. The counts in `study_cross_references` and the A TSK source subset both equal 341,382. This comparison established matching counts, not a row-by-row identity proof between those relations. The TSK additions are distinct from the algorithmically derived lexical-overlap graph.

The comparison hashed common primary-key records for the listed shared datasets. No B-only primary keys were found in the common primary-key tables. Shared table/view DDL and columns showed no differences. FTS virtual/shadow tables were compared by schema and row counts, not by a deterministic row-content hash; source `bible_text` rows match, and the FTS row counts match. Therefore, exact equality of internal FTS index representation is not claimed.

### Data provenance and authority limits

A's metadata and source catalog describe the newer layers as OSHB v2.2, STEPBible TAGNT/TBESG/TEGMC, and OpenBible TSK. Those records document declared provenance, not independent validation of every row. The database's `source_file` inventory has older imported-file/license warnings, and the current Greek study source is not tied to an imported-archive hash in that inventory. The prior [forensic inventory](EDEN_BIBLE_MASTER_DATABASE_FORENSIC_INVENTORY.md) details the source and licensing discrepancies.

The most visible metadata disagreements concern exact Hebrew availability, Greek-source status, cross-reference status, redistribution/licensing status, and production status. A describes complete/new research layers; B's metadata describes a smaller older data state. Neither database's metadata, size, row counts, confidence fields, or “verified” labels independently establish scholarly accuracy, rights to redistribute, or canonical authority.

## 4. Git, release packaging, and preservation risks

- `git ls-files` found neither database tracked.
- A is inside the untracked `assets/` directory and is not ignored by the current exact-path ignore rules. B is untracked and ignored by `.gitignore:51`.
- The current source change selecting A and the `pubspec.yaml` asset declaration are themselves unstaged worktree changes. A clean checkout at the recorded HEAD is not proven to contain either database or to reproduce the current debug artifact.
- Two existing debug APKs embed A; two older profile APKs embed B. There is no release artifact here to resolve production selection.
- No `.github/workflows` files or release pipeline were found in the inspected workspace paths. This does not rule out an external build/release system.
- No database source archive, signed release manifest, deployed application sandbox, or installed runtime database was available for this comparison.

### Runtime-copy behavior

The current [EdenDatabaseService](lib/core/database/eden_database_service.dart#L29) copies A only if `eden_bible_research_3.0.db` does not already exist. It opens the result read-only and checks for KJV text, `study_word_alignment`, and `study_kjv_greek_alignment_corrected`; after validation it deletes runtime files named `eden_bible_research_1.0.db` and `eden_bible_research_2.0.db`. It does not hash or compare an existing 3.0 file with the bundled asset. Consequently, a retained 3.0 runtime copy can remain stale after an asset change. If a copied file fails validation, the service closes it but does not remove it; the next open can skip copying because that file still exists.

The Android copy path in [MainActivity.kt](android/app/src/main/kotlin/com/example/eden_bible/MainActivity.kt#L60) streams to a `.partial` file, syncs and renames it, and surfaces copy errors. The non-Android Dart path writes a `.partial` file but loads the whole asset into memory first. Neither path verifies the copied file against an expected hash. The writable personal-study database is separate as [UserDatabaseService](lib/core/database/user_database_service.dart#L5)'s `eden_user_data.db`; the Bible service's named legacy-file deletion does not target that filename. Actual user-device preservation was not tested.

## 5. Documentation drift observed

These existing documents were not edited:

| Document | Claim / discrepancy against current evidence |
|---|---|
| [database_schema.md](docs/database_schema.md#L3) | Calls the root-level B file canonical, while the current working-tree app selects A. The intended source-of-truth distinction is unresolved. |
| [EDEN_DATABASE_DOCUMENTATION.md](docs/EDEN_DATABASE_DOCUMENTATION.md#L5) and [EDEN_AI_FOUR_MODE_IMPLEMENTATION_BLUEPRINT.md](docs/EDEN_AI_FOUR_MODE_IMPLEMENTATION_BLUEPRINT.md#L194) | Refer to the old uncompressed asset path, not the current configured compressed-named asset. |
| [EDEN_BIBLE_SUBSYSTEM_FORENSIC_ARCHITECTURE_AUDIT.md](EDEN_BIBLE_SUBSYSTEM_FORENSIC_ARCHITECTURE_AUDIT.md#L43) | Reports a 417,484,800-byte bundled asset and says it matches the root file. Current A is 777,097,216 bytes and has a different hash from B. |
| [EDEN_DATABASE_CAPABILITY_MAP.md](docs/EDEN_DATABASE_CAPABILITY_MAP.md#L1) | Says a versioned runtime file picks up the bundled DB after app upgrade; current code only copies when the runtime file is absent. Its cross-reference description/counts also describe the older state rather than A's separate TSK layer. |
| [BIBLE_SCREEN_ARCHITECTURE.md](docs/BIBLE_SCREEN_ARCHITECTURE.md#L76) | Names the current asset correctly but says its hash matches the “user-supplied database.” That statement cannot establish identity with B; if it refers to A, the reference is ambiguous. |
| [EDEN_AI_PERSISTENCE_REPAIR_PLAN.md](docs/EDEN_AI_PERSISTENCE_REPAIR_PLAN.md#L235), [EDEN_AI_SIX_MODE_FORENSIC_AUDIT.md](docs/EDEN_AI_SIX_MODE_FORENSIC_AUDIT.md#L34), and [EDEN_PROJECT_AUDIT.md](docs/EDEN_PROJECT_AUDIT.md#L25) | Also refer to the old asset path. |

These documents are existing tracked or untracked worktree content; no attempt was made to reconcile them in this phase.

## 6. Tests and verification evidence

No test suite was run as part of this database comparison. Both databases were opened read-only; `PRAGMA integrity_check` returned `ok` for each, and `PRAGMA foreign_key_check` returned no rows. The comparison used schema inspection, primary-key/common-column comparisons, SHA-256 hashes, and direct inspection of existing APK ZIP entries.

The following exact test commands and results are recorded in the prior production-backed inventory. They are **prior evidence**, not tests rerun for this phase:

| Exact command | Recorded result | Evidence boundary |
|---|---|---|
| `flutter test test/unit/bible_research_database_inventory_test.dart` | Exit 0; 1 test passed | Opens the configured production asset read-only and checks schema/population thresholds and Greek lexicon license rows. Not an alignment-correctness or UI test. |
| `flutter test test/unit/bible_repository_test.dart --plain-name 'interlinear data preserves source order, status, and many-to-many links'` | Exit 0; 1 test passed (recorded duration 1m12s) | Production-asset repository integration test covers Exodus 33:1, John 3:16 (26 ordered tokens and positions 4/9/17), Romans 10:9 (21 tokens), and selected relationship behavior. Does not validate every stored link or scholarly correctness. |
| `flutter test test/widget/bible_reader_search_test.dart --plain-name 'Study Mode keeps the KJV visible and opens word study details'` | Exit 0; 1 widget test passed | Checks widget text and actions using fake repository data. Does not prove production database alignment or device rendering. |

The previous audit could not reconstruct the exact three earlier Python command lines; the shell lacked a `python` command. That limitation does not imply database corruption: Dart's SQLite package successfully opened both files read-only, and the integrity checks above passed. During this comparison, an initial SQLite `ATTACH` URI form and some draft inspection scripts also failed; corrected read-only forms/scripts completed. Those were inspection-command errors, not evidence of database damage.

## 7. Requirement classifications

| Requirement | Status | Evidence |
|---|---|---|
| Establish existence, location, identity, and SQLite accessibility of both candidates | **VERIFIED** | Both exact paths exist; sizes, hashes, SQLite headers, integrity and FK checks were obtained. |
| Establish which candidate current source/configuration selects | **VERIFIED** (current worktree only) | `AppConfig`, `pubspec.yaml`, service code, and current debug APK point to/hash-match A. |
| Compare core Bible records and major source additions | **VERIFIED** for compared tables/keys | Core records and named shared datasets match; A's additional rows and `study_strongs` differences are measured. FTS internal content and TSK-to-study row-level identity were not fully hashed. |
| Establish the database in the production release | **BLOCKED** | No release APK/AAB, installed copy, or release manifest is available; local debug and profile artifacts differ. |
| Declare a final canonical database based on provenance and correctness | **BLOCKED** | A is the operational candidate, but it is untracked and source provenance/license lineage is incomplete; B has no evidence of superior authority. |
| Establish clean-checkout/build reproducibility | **INCOMPLETE** | Neither database is tracked; A is untracked and B ignored. No reproducible release pipeline was established. |
| Establish safe freshness of an existing runtime Bible copy | **IMPLEMENTED BUT UNVERIFIED** | Copy-if-absent, read-only open, and validation are present, but no hash/version refresh is performed and no installed runtime was available. |
| Establish personal user-data preservation on deployed devices | **IMPLEMENTED BUT UNVERIFIED** | User data uses a separate DB filename, but no deployed-device upgrade was exercised. |
| Reconcile conflicting database documentation | **INCOMPLETE** | Multiple existing documents disagree with current asset path, identity, counts, or runtime-refresh behavior; preserved unchanged. |

## 8. Phase 1 recommendation and stop point

1. **For read-only Phase 2 investigation only, use A as the provisional operational candidate** because it is selected by the current working tree, matches the current debug APK, and contains the additional study/research datasets. This is not a declaration that A is the official production source.
2. **Preserve B as a separate historical candidate.** Do not overwrite, delete, rename, or merge either database on the basis of this comparison.
3. Before designating a canonical release input, obtain the authoritative source archive/build provenance and the actual release APK/AAB or installed runtime copy; resolve source-file licensing and archive-hash gaps; then reconcile the workspace asset tracking/build process and runtime freshness policy.
4. No schema migration or database modification was necessary for Phase 1.

Phase 1 is complete as a comparison report. No Phase 2 changes are authorized by this report; proceed only after the user explicitly approves the next phase.
