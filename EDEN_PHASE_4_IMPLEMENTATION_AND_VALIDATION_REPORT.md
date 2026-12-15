# EDEN BIBLE - Phase 4 Implementation and Validation Report

## 1. Preservation and baseline

- HEAD: `d1cf4c95e8833156e0a2891a241a2c9b6acee252`
- Branch: `main`
- Final status remained dirty with existing tracked and untracked project work.
- No database file was modified or deleted.
- Database A:
  `assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0_compressed.db`
  SHA-256 `7F3B48AA0BA1D759C19FF14843C3EC63D98ADA069480414877BC72C0C9371472`
- Database B:
  `EDEN_BIBLE_FINAL_RESEARCH_1.0.db`
  SHA-256 `11991734DAB04A9F05B697CDE0A581CCFC6CEA60FC050D89E61CBF6C94E466D6`

## 2. Implemented corrections

### Strong identifiers

- Added a model that preserves the original Strong identifier, base identifier,
  extended identifier, raw tag, and tag order.
- Added language-aware normalization for legacy dictionary lookup.
- Greek and Hebrew identifiers remain separate.
- Extended identifiers are not silently collapsed into base identifiers.
- Lookup returns unavailable states instead of arbitrary duplicate selection.
- Current files include production-tested Romans 10:9 and Matthew 2:9 cases.

### Morphology

- Hebrew morphology lookup tries an exact full-code definition first.
- Composite components are preserved in source component order.
- Partial versus complete resolution is represented.
- The original morphology tag remains visible.
- Greek component rows are retrieved in deterministic component order.

### Contextual gloss and fallback data

- The detail sheet distinguishes contextual source gloss, dictionary brief
  gloss, dictionary definition, and stored KJV alignment.
- Missing source glosses are labeled unavailable.
- Fallback source rows are visibly labeled
  `Legacy lexeme fallback · not exact-token text`.
- Literal `unknown` source glosses are preserved and labeled unresolved.
- KJV alignment is not used as a contextual gloss fallback.

### Occurrences

- Occurrence retrieval starts from source-token rows and left-joins alignment
  data.
- It preserves exact/fallback match status and alignment availability.
- It de-duplicates by verse and exposes truncation/status details.
- A SQL argument-order defect that prevented current-verse exclusion was fixed
  and verified by the targeted production interlinear test.

### Search and navigation

- Quoted-phrase normalization and FTS error classification remain implemented.
- Search result cards open the exact result verse through the existing Bible
  reference navigation helper and preserve KJV behavior.
- Missing verses report unavailable passages.
- A valid FTS zero result is not replaced with a blanket LIKE fallback.

### Geography, lexicon, and disclosures

- Place precision is separately projected and missing precision is not converted
  to zero.
- Lexicon language is carried from `lexicon_entry.language` where available.
- Eden AI disclosure distinguishes a local text match from independent
  scholarly verification.
- Scripture Explorer now describes the displayed text as passage context.

## 3. Automated validation

### Commands executed

```powershell
dart format lib/features/bible/data/bible_research_repository.dart `
  lib/features/bible/data/bible_search_repository.dart `
  lib/features/bible/presentation/bible_reader_screen.dart `
  lib/features/bible/presentation/bible_search_screen.dart `
  lib/features/bible/presentation/scripture_explorer_screen.dart `
  lib/features/eden_ai/presentation/eden_ai_screen.dart `
  test/unit/bible_repository_test.dart `
  test/widget/bible_reader_search_test.dart `
  test/widget/scripture_explorer_test.dart

flutter analyze

flutter test test/widget/bible_reader_search_test.dart test/widget/scripture_explorer_test.dart

flutter test test/unit/bible_repository_test.dart

flutter test test/unit/bible_repository_test.dart --plain-name "interlinear data preserves source order, status, and many-to-many links"

flutter test test/unit/bible_repository_test.dart --plain-name "Strong search returns final linked records and their KJV occurrence"
```

### Results

- `dart format`: completed successfully; 9 files processed.
- `flutter analyze`: **No issues found**.
- Widget suite:
  `bible_reader_search_test.dart` and `scripture_explorer_test.dart`,
  **24 tests passed**.
- Production database suite:
  `test/unit/bible_repository_test.dart`, **29 tests passed**.
- Targeted interlinear production test: **passed**.
- Targeted Strong and KJV-occurrence production test: **passed**.

The production suite copied the configured packaged asset to a temporary test
location and queried it read-only through the repository. It verifies real
interlinear rows, source order, Strong links, morphology, gloss fields,
alignment metadata, Exodus, John, Romans, Matthew, and the related navigation
and search behavior. It does not independently establish scholarly accuracy.

## 4. Requirements status

| Requirement | Status | Evidence |
|---|---|---|
| STR-01 Greek Strong normalization | VERIFIED | Production H7225/H3068 paths and normalized G3670/G3588/G2316 lookup code are implemented; targeted Strong test passes. G6031/G2316 missing-entry behavior remains intentionally unavailable rather than guessed. |
| STR-02 Extended Strong identifiers | IMPLEMENTED BUT UNVERIFIED | Model/query code preserves base, extended, raw tag, and tag order. Production interlinear test covers Matthew 2:9; Romans 10:9 is covered by production data and repository code, but this report does not claim broad scholarly equivalence. |
| MOR-01 Composite Hebrew morphology | VERIFIED | Production `HC/Vpw3ms` exact definition lookup is implemented and exact/partial rules are coded. |
| MOR-02 Aramaic morphology routing | BLOCKED | Source-level language identity remains insufficient; no Aramaic relabeling or language-specific routing was added. |
| MOR-03 Greek morphology ordering | IMPLEMENTED BUT UNVERIFIED | Query uses ordered component rows in component order. A real multi-component Greek row is required for deeper visual verification. |
| WS-01 Source/dictionary gloss separation | VERIFIED | Widget tests show contextual source, dictionary brief, dictionary definition, and stored alignment remain separate. |
| HB-01 Fallback status visibility | VERIFIED | Fallback and exact-status distinctions are visible in the tile/detail sheet and covered by widget tests. |
| OCC-01 Source occurrence retrieval | VERIFIED | Production repository test passes after fixing SQL argument order; source rows and de-duplicated unique verses are retrieved without requiring alignment. |
| SEARCH-01 Quoted phrase semantics | IMPLEMENTED BUT UNVERIFIED | Code validates and normalizes explicit quoted phrases. Unit/widget coverage for malformed and embedded quotes is incomplete. |
| SEARCH-02 Search result navigation | VERIFIED | Widget test taps John 3:17 and verifies exact chapter, verse, and highlight. Unavailable verse test passes. |
| SEARCH-03 FTS observability | IMPLEMENTED BUT UNVERIFIED | Missing-index and database-error distinctions are coded. Focused failure-injection tests for every SQL branch remain incomplete. |
| SEARCH-04 LIKE fallback on valid FTS zero result | VERIFIED AS NOT REQUIRED | FTS phrase comparisons matched LIKE for representative phrases; `shepherd` differed, supporting FTS semantics rather than blanket LIKE fallback. |
| GEO-01 Coordinate precision | VERIFIED | Repository field is implemented and widget tests cover stored/unavailable precision. |
| LEX-01 Lexicon language identity | VERIFIED | `lexicon_entry.language` is projected where available; unresolved entries are not inferred. |
| GLOSS-02 Literal `unknown` | VERIFIED | The tile/detail preserves `unknown` and presents unresolved interpretation status. |
| AI-01 Local verification disclosure | VERIFIED | Eden AI widget test verifies the local-match disclosure and absence of independent scholarly-certification language. |
| Scripture Explorer wording | VERIFIED | Widget test verifies passage-context wording and absence of the provenance claim. |
| Database runtime identity policy | BLOCKED | No release APK/AAB or installed runtime DB was available. No replacement/freshness policy was implemented. |
| Aramaic identity | BLOCKED | Requires upstream record-level OSHB/archive evidence. |
| Hebrew contextual gloss coverage | BLOCKED | No licensed exact-token contextual source was available. |
| Alignment validation | BLOCKED | Existing mappings remain unchanged; independent scholarly review remains required. |

## 5. Runtime database identity proposal

The current service uses copy-if-absent behavior for
`eden_bible_research_3.0.db`. Missing runtime DBs are populated from the
bundled asset; existing valid or stale databases are not compared by source
identity or hash; incompatible databases are not safely replaced.

Future work should add a release manifest containing packaged asset hash,
database logical name, format/schema version, source archive and license
metadata, build identifier, and compatibility range. A stale database should
be backed up before a validated interrupted-copy upgrade. Refresh must not
modify or delete the separate `eden_user_data.db`.

Required evidence remains:

- Actual release APK/AAB containing the configured asset
- Installed runtime database and hash
- Runtime copy lifecycle logs
- Release build manifest
- Authoritative database-A/B source identity
- Schema migration compatibility policy

## 6. Evidence still required for blocked scholarly work

### Aramaic identity

Require exact OSHB upstream release/archive, archive checksum, record-level
language segmentation, source-to-token mapping, import manifest, licensing and
redistribution terms, and qualified reviewer findings. Book boundaries alone
must not determine token language.

### Hebrew contextual glosses

A suitable licensed source must provide exact OSHB-token identity, contextual
gloss per token, edition/source/archive version, license, and a documented
mapping from source token records to this database.

### Alignment review

Review records must include exact source edition, exact original token,
exact KJV target word(s), alignment method, existing confidence, independent
reviewer decision and qualifications where authorized, review date, rationale,
and unresolved disagreement. Stored confidence must remain metadata, not
independent verification.
