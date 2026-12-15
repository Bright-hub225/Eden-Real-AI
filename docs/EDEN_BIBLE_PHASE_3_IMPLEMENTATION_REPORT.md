# Eden Bible - Phase 3 HGIB Study Mode and Strong's Implementation Report

## Executive verdict

**PHASE 3 COMPLETE FOR THE COMPACT DATABASE STUDY FOUNDATION**

Phase 3 implementation is complete within the nine-table compact Bible
database boundary. The existing reader's Study Mode now uses HGIB data through
the explicit KJV-to-HGIB mapping table, preserves source token order, displays
stored English glosses and Strong's identifiers, and opens real Strong's
lexical records from `STRONGS_WORD`.

No alternate Bible database was introduced. No database schema was modified.
User database behavior remains unchanged.

## Inspection and database identity

- Branch: `main`
- HEAD: `d1cf4c95e8833156e0a2891a241a2c9b6acee252`
- Authoritative database:
  `tools/database_audit/eden_bible_complete.db`
- Size: 56,283,136 bytes
- SHA-256:
  `dc787162d44783c6f234868407b28d9d65952551d960bf1f9359ce0678be6ed1`
- SQLite integrity: `ok`
- Foreign key violations: none

The compact schema was confirmed with these tables:

- `BOOK_NAME`
- `VERSE`
- `VERSE_TEXT`
- `INTERLINEAR_WORD`
- `STRONGS_WORD`
- `kjv_translation`
- `kjv_verse`
- `hgib_kjv_verse_map`
- `eden_database_metadata`

## Retrieval strategy

The implemented compact path is:

1. Resolve the canonical KJV verse by
   `kjv_verse(book_name, chapter_number, verse_number)`.
2. Resolve `hgib_kjv_verse_id` through
   `hgib_kjv_verse_map.kjv_verse_id`.
3. Retrieve HGIB coordinates and text through `VERSE` and `VERSE_TEXT`.
4. Retrieve ordered source tokens through `INTERLINEAR_WORD.Verse_ID`.
5. Preserve token source order by ascending `INTERLINEAR_WORD.ID`.
6. Resolve Strong's entries case-insensitively through `STRONGS_WORD.ID`.

KJV and HGIB numeric IDs are never assumed to be equal. The mapping table is the
only relationship used.

## Interlinear implementation

`BibleResearchRepository.loadInterlinearChapter` now has a compact
`hgib_kjv_verse_map` branch.

Each compact token exposes:

- HGIB source token
- Transliterated contextual form
- Stored English gloss
- Stored morphology identifier
- Strong's identifier
- Source token position derived from ordered `INTERLINEAR_WORD.ID`

Missing or dash Strong's values remain non-clickable. Missing English glosses
are omitted or displayed as unavailable rather than fabricated.

The reader's interlinear card now:

- Keeps normal KJV text visible
- Displays the mapped HGIB verse text
- Displays the mapping method and HGIB verse ID
- Shows source tokens in ID/source order
- Uses RTL direction for Hebrew/Aramaic tokens and LTR for Greek
- Opens the existing word-study sheet for an original token
- Keeps Strong's identifiers as separate clickable actions

No artificial KJV-to-HGIB token alignment is created. The compact database does
not contain the separate alignment fields used by the old 777 MB research
schema, so alignment is represented honestly as unavailable rather than
invented.

## Strong's implementation

Compact Strong's lookup now uses `STRONGS_WORD` directly.

It supports:

- H/G/A Strong's identifiers
- Case-insensitive H/G/A lookup
- Lexical form
- Transliteration
- Part of speech
- Phonetic spelling
- Stored definition
- Stored origin and usage
- KJV verse occurrences linked through the HGIB mapping

The word-study sheet now shows the stored Strong's lexical entry instead of
silently relying on legacy research tables.

## Missing and unmapped data

Supported controlled states include:

- No KJV verse record
- No mapping row
- Missing HGIB verse text
- Missing interlinear tokens
- Missing Strong's token value
- Missing Strong's lexical record
- 3 John 1:15, which has no KJV verse record and no KJV mapping

These states return empty or unavailable values and do not crash the reader.

## Files changed

Implementation:

- `lib/features/bible/data/bible_research_repository.dart`
- `lib/features/bible/presentation/bible_reader_screen.dart`

Tests:

- `test/unit/bible_repository_test.dart`

Documentation:

- `docs/EDEN_BIBLE_PHASE_3_IMPLEMENTATION_REPORT.md`

Pre-existing worktree modifications and untracked files were preserved.

## Verification

Passed:

- Scoped Phase 3 analysis: no issues
- Full `flutter analyze`: no issues
- Compact HGIB interlinear test
- H7225 compact Strong's search
- G25 compact Strong's search
- KJV exact-reference and range tests
- Study Mode reader widget tests
- `git diff --check`

The repository suite currently reports:

- 38 passed
- 25 failed

The full suite currently reports:

- 292 passed
- 25 failed

The remaining failures are concentrated in legacy research expectations that
require tables absent from the compact database, including:

- `original_word_occurrence`
- `study_greek_word_complete`
- `study_lexicon_detail`
- `lexicon_entry`
- `study_strongs`
- `research_cross_reference`
- `research_topic`
- `chapter`
- `bible_text`
- `study_verse_notes`

These are outside the permitted compact Phase 3 data model and were not
fabricated or replaced with alternate data.

## Remaining limitations

Not added or claimed:

- Artificial KJV word alignment
- Independent lexical verification
- Complete morphology decoding not stored in the compact tables
- Greek/Hebrew lexicon tables outside `STRONGS_WORD`
- Legacy cross-reference, topic, place, or study-note capabilities
- Phase 4 or Phase 5 features

## Phase 4 readiness

Phase 3's HGIB and Strong's foundation is database-backed and separates KJV
text, HGIB text, source tokens, and Strong's records correctly. No Phase 4 or
Phase 5 work was started.
