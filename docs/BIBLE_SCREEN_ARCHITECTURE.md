# Bible Screen Architecture and Database Guide

This guide describes the Bible reader and its database-backed study tools as they are implemented in this repository. It is intended as a reference before making larger Bible-screen changes; it is not a schema migration plan or an independent validation of theological, linguistic, or licensing claims.

## At a glance

```text
Bible reader (/bible)
  ├─ book/chapter navigation and chapter text
  ├─ Study Mode (off by default)
  │    ├─ full KJV text remains visible
  │    ├─ Hebrew/Aramaic or Greek words appear in source order
  │    └─ source words and Strong's numbers open word-study cards
  ├─ long-press a verse
  │    ├─ Ask Eden AI
  │    ├─ Research this verse
  │    ├─ Bookmark / Highlight / Add note
  │    └─ (personal study data is stored separately)
  └─ Study tools
       ├─ Search Scripture
       └─ Research Scripture
            ├─ Strong's word study
            ├─ Hebrew lexicon
            ├─ Greek lexicon
            ├─ Morphology
            ├─ Cross references
            ├─ Biblical topics
            ├─ Biblical places
            └─ Study notes
```

The Bible reader and the research screen display records retrieved from the local database. The research cards identify their stored provenance; they do not themselves generate an interpretation. Eden AI is a separate route and request flow.

## 1. What the screen looks like and how it is operated

The main reader is [BibleReaderScreen](../lib/features/bible/presentation/bible_reader_screen.dart), routed at `/bible` by [router.dart](../lib/app/router.dart). It presents a centered reading column (up to 960 px wide), with a rounded reader toolbar above a scrollable chapter.

### Reader toolbar

- **Previous chapter / Next chapter** move through the database's ordered book-and-chapter locations. A horizontal swipe on the reading area also moves one chapter backward or forward.
- **Book** selects a book and opens its first available chapter.
- **Chapter** selects a chapter in the current book.
- **Decrease text size / Increase text size** update the saved reader font size, within the current UI bounds.
- **Open study tools / Close study tools** toggles the study panel.
- **Study Mode** is a separate switch. When enabled it keeps the complete KJV verse text and adds a source-order interlinear panel beneath each verse. Tapping a source word or Strong's number opens its stored word-study details; the full verse and nearby context remain available in the card.
- Verse numbers, line spacing, font style, and background palette are read from reader settings. The reader highlights a requested verse or passage when it is opened from a reference.

The reader loads the current chapter and keeps a small three-chapter future cache; after a chapter loads, it prefetches adjacent chapters. Chapter text is queried by book, chapter, and the repository's default translation, which currently prefers KJV.

### Study tools panel

When opened, this panel provides:

- **Search Scripture**: opens `/bible/search`.
- **Research Scripture**: opens `/bible/research`.
- **Research category chips**: open a category-specific research screen, such as Hebrew lexicon, Greek lexicon, or morphology.

There are no separate Greek-morphology and Hebrew-morphology buttons. The screen has one **Morphology** category, and the records actually available to its query are described below.

Study Mode is not the Study tools panel: the two controls can be used independently. If interlinear data is loading or unavailable, the KJV remains visible and the reader shows a loading, retry, or empty state. KJV words without a stored alignment are listed as having **no direct source-word link**; the reader does not invent source words for translator-supplied English.

### Long-pressing a verse

The verse action sheet offers:

- **Ask Eden AI**: opens `/eden-ai` with the verse reference as context.
- **Research this verse**: opens `/bible/explorer` with the selected book, chapter, and verse. The explorer can pass the verse to Eden AI using the separate “Prepare for Eden AI” flow.
- **Bookmark**: toggles a personal bookmark.
- **Highlight**: saves a personal highlight.
- **Add note**: opens a note dialog and saves the entered text as a personal note.

Bookmarks, highlights, notes, and reading progress are handled through [UserStudyRepository](../lib/features/study/data/user_study_repository.dart) and the writable user database. They are not written into the bundled Bible asset. The current complete Bible database does not include the former `study_verse_notes` research dataset.

## 2. Database asset and runtime lifecycle

The authoritative packaged asset is `tools/database_audit/eden_bible_complete.db`, configured by [AppConfig](../lib/core/constants/app_config.dart) and declared once in `pubspec.yaml`. Its pinned SHA-256 identifies the 56,283,136-byte database. [EdenDatabaseService](../lib/core/database/eden_database_service.dart):

1. Resolves an application-private runtime filename containing the expected SHA-256, so a prior database version cannot be reused by filename alone.
2. On Android, streams the asset to a staging file; other supported Flutter targets load the asset bundle bytes and write a staging file.
3. Verifies the staged file's SHA-256, opens it read-only, and validates SQLite integrity, foreign keys, schema columns, indexes, metadata, counts, and key verse mappings before installation.
4. Atomically renames a validated staging file into place. A mismatched existing file is preserved under a `.replaced-*` name; no old Bible runtime file is selected or deleted.
5. Rechecks the runtime file's hash and lightweight schema/metadata identity on later service initialization. Full data checks run only for a newly staged database or a runtime file that does not match the pinned identity.

Personal data remains separate in `eden_user_data.db`. The Bible database service does not open, migrate, or delete that file.

### Core Bible-text relations

The packaged database uses separate KJV and HGIB coordinate domains:

```text
BOOK_NAME.ID
  ├─ kjv_verse.book_number
  └─ VERSE.BOOK_NUMBER
       └─ hgib_kjv_verse_map (hgib_verse_id -> kjv_verse_id)

kjv_verse: KJV coordinates and verse_text
VERSE -> VERSE_TEXT: HGIB coordinates and source text
VERSE -> INTERLINEAR_WORD -> STRONGS_WORD: original-language records
```

HGIB verse IDs and KJV verse IDs must only be related through `hgib_kjv_verse_map`; numeric ID equality is not a valid join. KJV verse text is not interchangeable with HGIB `VERSE_TEXT.TEXT` or `INTERLINEAR_WORD.ENGLISH`.

**Phase 1 changes only the database asset lifecycle.** `BibleRepository`, `BibleSearchRepository`, and `BibleResearchRepository` still contain SQL for the former normalized/research schema, which is not present in this database. Bible reading, search, Study Mode, and research query migration remains required before those features can use the new schema.

Explicit database diagnostics can inventory schema and table counts; they are not run from ordinary widget rendering. A successful open, a table's presence, or a row's `VERIFIED` flag does not establish completeness, accuracy, source lineage, or redistribution rights.

## 3. Scripture search

The **Search Scripture** screen is [BibleSearchScreen](../lib/features/bible/presentation/bible_search_screen.dart), backed by [BibleSearchRepository](../lib/features/bible/data/bible_search_repository.dart).

1. The user submits a word, phrase, or reference.
2. The repository parses a reference first. A recognized reference reads the matching verse or verse range. The search repository accepts an optional translation argument, but this screen currently has no translation picker and uses the default, which prefers KJV.
3. For non-reference text in the packaged compact KJV database, the repository searches verse text in canonical book order and applies whole-word matching for word searches. Compatible normalized Bible databases use their word-occurrence and full-text indexes, with text matching and close-spelling fallback when needed.
5. The screen displays matching references and verse text, highlighting the typed phrase.
6. Results are collected across the full KJV verse set, shown 30 at a time, and can be expanded with **Show all**. Result filters show matching counts for all Scripture, each testament, and each book, so the first canonical book does not conceal later matches.
7. Recent searches are stored in the separate writable user database. The history view lets the user rerun a query or clear their history.

The search screen's result rows currently present the text and reference; they do not provide the research screen's clickable reference-card navigation.

## 4. Database-backed research screen

The research UI is [DeepResearchScreen](../lib/features/bible/presentation/deep_research_screen.dart). Its repository is [BibleResearchRepository](../lib/features/bible/data/bible_research_repository.dart).

- On the general **Deep research** screen, the user can search for a verse, word, topic, or place. The repository combines KJV search with applicable local research lookups.
- On a category screen, the query is sent to that category's specific database lookup.
- Result cards show the record's title, description, available fields, and provenance. Reference rows on a card open the Bible reader at that verse.
- The general deep-research view offers **Continue with Eden AI** after a query. It passes the query/context to Eden AI; it does not hand the visible research-card objects directly to the chat screen. Eden AI performs its own context-building and retrieval.

### Category-to-query map

| UI category | Typical query | Tables and behavior |
|---|---|---|
| Strong's word study | `H7225`, `G26`, a verse reference, a word, or part of a definition | Uses the final Hebrew/Aramaic `study_word_alignment` + `original_word_occurrence` and Greek `study_kjv_greek_alignment_corrected` + `study_greek_word_complete` layers. Strong's definitions and derivations come from `strong_entry`; the legacy occurrence tables are only a fallback when no final-layer result matches. Stored status, method, confidence, and source are displayed as metadata, not independent verification. |
| Hebrew lexicon | Hebrew lemma, transliteration, or definition term | Searches the stored `lexicon_entry` records and reports the row's database status plus its `source_file` license status. The word-study card keeps surface form distinct from lemma and joins relevant Hebrew lexicon entries by lemma. |
| Greek lexicon | Greek lemma, transliteration, Strong's number, category, gloss, or definition term | Searches the populated final `study_lexicon_detail` table and joins `research_source` for version, attribution, and license. It does not rely on the two legacy Greek `lexicon_entry` rows. |
| Morphology | Verse reference, Strong's number, lemma, surface form, or morphology tag | Hebrew/Aramaic uses `original_word_occurrence` with `study_word_alignment`; Greek uses `study_greek_word_complete`, `study_kjv_greek_alignment_corrected`, and `study_greek_morphology_component_complete`. `original_morphology_code` supplies decoded descriptions where a code mapping exists. |
| Cross references | Verse reference | Reads outgoing `research_cross_reference` rows and joins `research_source`. `OPENBIBLE_TSK` references retain their source metadata; `LEXICAL_STRONG_OVERLAP` rows are labeled as derived candidates with stored method and score, not as authoritative references. |
| Biblical topics | Topic name or description term | Searches `research_topic`, joins its source metadata, and returns associated KJV verses through `research_topic_verse`. Stored/derived association types remain visible. |
| Biblical places | Place name or alternate name | Searches `bible_place`, joins `research_source`, and returns stored location metadata and KJV name-match references from `verse_place`, including match method and confidence. |
| Study notes | Verse reference | Reads bundled `study_verse_notes` records for that verse and joins them to KJV text. It does not read the user's personal notes from the writable user database. |

General deep research adds KJV search results. For a recognized verse reference it also queries cross references, Strong's, and morphology. For a non-reference query it searches topic and place records; when the question looks like a short word-study query, it also searches Strong's and both lexicon categories.

## 5. Interlinear Study Mode and word-study data

Study Mode is separate from the Study tools panel and is off by default. It leaves the reader's complete KJV text unchanged and adds an interlinear panel under each KJV verse. It queries:

- **Hebrew/Aramaic:** `study_word_alignment` joined to `original_word_occurrence`, plus `word_occurrence` for the English tokens and `research_source`/`source_file` for provenance.
- **Greek:** `study_kjv_greek_alignment_corrected` joined to `study_greek_word_complete`, plus English `word_occurrence` tokens and `research_source`.
- **KJV words without a final-layer alignment:** `word_occurrence` rows for the chapter for which neither final alignment table has an `english_word_occurrence_id`.

The reader sorts original-language tokens by their stored `word_position`. It retains one-to-many and many-to-one alignments: each source word lists every linked KJV token and its method, stored confidence, source, version, and license. These values describe the stored relationship; a `VERIFIED`-like status or high confidence is not an independent linguistic verification.

The interlinear gloss and KJV alignment are separate values. Greek `study_greek_word_complete.gloss` is the token-level source gloss and is shown above the token; the KJV links remain available as comparison metadata and never replace that gloss. No contextual Hebrew/Aramaic gloss is currently verified in the exact OSHB token layer: its `english_phrase` values are null, while legacy phrase records are not treated as exact-token glosses. Hebrew/Aramaic therefore shows `-` unless a verified gloss source is added. Dictionary definitions are available in the lexicon/word-study flow, but are not presented as contextual interlinear glosses.

The Hebrew/Aramaic table contains both exact OSHB tokens and `LEXEME_FALLBACK_NOT_EXACT_TOKEN` records. When an exact token exists at the same language/verse/position, Study Mode displays that exact record rather than a duplicate fallback record. Fallback-only records remain visibly labeled and retain their `source_file` provenance; they are never presented as exact surface forms. The data query for KJV tokens without a final direct alignment remains intact, but Study Mode no longer displays a separate list of those tokens. The KJV verse itself is never shortened or rewritten.

Greek tokens come from the complete Greek word table in `source_position`/`word_position` order. Its source status is not a field in that table, so the card says that the status is unavailable rather than inferring it. The user can tap the source word or a Strong's number to open a card with separate surface form, transliteration, lemma, gloss, morphology, available lexicon definitions, and adjacent KJV context. Strong's dictionary-record and source/alignment-provenance panels are not shown in this detail card; their underlying data remains unchanged. The card provides a search of other linked occurrences when a Strong's number or lemma is present. Missing details are explicitly shown as unavailable.

### Study categories

- **Strong's word study:** prefers occurrences from the final Hebrew/Aramaic and Greek alignment layers. It attaches `strong_entry` definitions and derivations with the stored status/source. The older `study_strongs` and `study_strong_occurrence` tables remain a fallback when a final-layer search has no result.
- **Hebrew lexicon:** searches the stored Hebrew `lexicon_entry` rows; the word-study card matches lexicon entries by the dictionary lemma. Their stored status is displayed but not treated as independent verification.
- **Greek lexicon:** searches `study_lexicon_detail` (10,965 rows in this asset), not the legacy two-row Greek subset in `lexicon_entry`. It joins the associated `research_source` metadata. The inspected final lexicon rows are G-prefixed and store `CC BY 4.0`.
- **Morphology:** uses `original_word_occurrence` plus `study_word_alignment` for Hebrew/Aramaic and `study_greek_word_complete` plus `study_greek_morphology_component_complete` for Greek. `original_morphology_code` provides descriptions for recognized codes; unknown codes remain visible as raw codes with an unavailable-description message.
- **Cross references:** reads `research_cross_reference` and `research_source`. This asset contains both `OPENBIBLE_TSK` references and `LEXICAL_STRONG_OVERLAP` associations. The latter are labeled as derived candidates with stored method/score and are not represented as a published or authoritative cross-reference collection.

### Updated asset inventory

The supplied database and bundled compressed asset were compared by SHA-256 and match. Counts below were read from that asset:

| Table/view | Rows observed | Notes |
|---|---:|---|
| `book` / `chapter` / `verse` / `bible_text` | 66 / 1,189 / 31,102 / 31,102 | One KJV translation |
| `word_occurrence` | 790,612 | English token positions |
| `study_word_alignment` | 524,135 | Hebrew/Aramaic-to-KJV links |
| `original_word_occurrence` | 660,250 | 531,596 Hebrew/Aramaic and 128,654 Greek |
| `study_kjv_greek_alignment_corrected` | 172,002 | Final Greek-to-KJV alignment |
| `study_greek_word_complete` | 135,438 | Complete Greek source-word layer |
| `study_greek_word_strong_complete` | 135,683 | Greek word-to-Strong records |
| `study_greek_morphology_component_complete` | 135,679 | Greek morphology components |
| `study_nt_greek_interlinear` | 172,002 | Populated view over the final Greek layer |
| `study_lexicon_detail` | 10,965 | Greek lexicon detail |
| `original_morphology_code` | 5,130 | 2,958 Hebrew, 1,649 Greek, 523 Aramaic |
| `lexicon_entry` / `strong_entry` | 11,847 / 14,197 | Legacy records remain available |
| `morphology_record` / `study_strong_occurrence` | 8,674 / 374,069 | Legacy records remain available |
| `research_cross_reference` | 651,869 | 310,487 lexical-overlap candidates; 341,382 OpenBible TSK |
| `research_topic` / `research_topic_verse` | 10 / 4,781 | Stored topic associations |

## 6. Provenance, verification, and AI handoff cautions

### Treat labels as database metadata, not independent validation

The user confirmed the right to bundle the supplied database. The database's own `source_file.license_status` still contains `LICENSE UNKNOWN - VERIFY BEFORE REDISTRIBUTION` for some legacy imports. Those values are preserved as stored metadata; they are not a determination of the user's rights. Row-level `VERIFIED` labels also do not independently establish linguistic accuracy or source lineage.

`research_cross_reference` contains both imported `OPENBIBLE_TSK` references and derived `LEXICAL_STRONG_OVERLAP` candidates. Topic and place associations also preserve their stored source/match methods. Display these distinctions as data provenance, not as definitive claims of quotation, allusion, theological connection, or geographic certainty.

Study Mode uses the final word-level alignment layers rather than substituting `original_language_verse` text. It retains Hebrew fallback status/provenance and does not infer a Greek exactness status where the complete Greek table does not supply one.

### Eden AI uses a separate retrieval path

Current source wiring passes `BibleResearchRepository` into `AIContextBuilder` in [eden_ai_providers.dart](../lib/app/providers/eden_ai_providers.dart). The builder can run planner-selected research queries and, for explicit lexical questions in Research, follow Strong-linked lemmas with lexicon searches. Research records are converted into AI context items with `verified: false`; they are not promoted to verified Bible quotations merely because the underlying card has a provenance label.

This current source behavior differs from statements in the older [database capability map](EDEN_DATABASE_CAPABILITY_MAP.md) and [four-mode blueprint](EDEN_AI_FOUR_MODE_IMPLEMENTATION_BLUEPRINT.md) that say the research adapter is not enabled/injected into Eden AI. Re-check the current provider and builder code when changing the AI path; treat those older statements as documentation drift.

## 7. Known limitations to account for before major changes

1. **Alignment is not one-to-one.** Preserve every stored mapping and its method/confidence; do not imply that a `VERIFIED` status or numeric confidence is independent validation.
2. **Some Hebrew/Aramaic records are fallback forms.** Exact records are preferred at duplicate positions; fallback-only records remain labeled with their source.
3. **Some original morphology codes may not have a decoded description.** Keep the raw code and say the description is unavailable.
4. **Some KJV words have no direct source-word link.** Keep the complete KJV and show the no-link state rather than inventing a source word.
5. **Cross-reference rows have different origins.** Keep `OPENBIBLE_TSK` separate from derived lexical-overlap candidates; preserve method, source, and stored score.
6. **The database's legacy license metadata remains incomplete.** The user confirmed bundling rights, but database source labels still display their stored license status.
7. **Personal notes and bundled study notes are different stores.** Keep user-owned records in `eden_user_data.db` and identify bundled `study_verse_notes` separately.
8. **The direct research screen displays records; Eden AI builds its own context.** Sending exactly the visible research cards into chat requires a separate context-handoff change.

## 8. Inventory verification

The table counts above were inspected read-only. The inventory test checks for populated final layers and their expected schema without modifying the database:

```text
flutter test test/unit/bible_research_database_inventory_test.dart --reporter expanded
```

Result: **passed** for the current asset. Re-run the inventory after replacing or rebuilding the database.
