# EDEN BIBLE — Second-Stage Database Forensic Validation

**Scope:** Read-only validation of the actual `eden_bible_complete.db` and comparison with the current Eden Bible repositories and Study Mode.

**Database inspected:** `tools/database_audit/eden_bible_complete.db`

**No implementation performed:** No source code, database, migrations, UI, dependencies, configuration, existing bundled asset, runtime database, or user database was changed. The only project change is this requested report.

## 1. Executive conclusion

The specified database exists and was inspected using a read-only SQLite connection. It is structurally healthy and contains the expected 66-book KJV text, the HGIB original-language tables, Strong's lexicon records, and explicit verse-coordinate mapping.

It is **not a drop-in replacement** for Eden Bible's current canonical database. The application directly expects normalized tables and keys (`book`, `chapter`, `verse`, `bible_text`, `translation`) plus extensive research-specific tables. The complete database instead has a compact schema with `BOOK_NAME`, `VERSE`, `VERSE_TEXT`, `INTERLINEAR_WORD`, `STRONGS_WORD`, `kjv_verse`, and an explicit map. The current service's validation would reject it, and current reader/search/Study Mode SQL would not run against it.

Recommended approach: retain the existing research database and personal data database; integrate this database as a second read-only source behind adapters that return existing app-facing models. Do not equate any HGIB and KJV IDs. Use `hgib_kjv_verse_map` for every HGIB-to-KJV verse relationship. Keep KJV text, HGIB verse text, and per-word English glosses separate.

**Readiness verdict: READY AFTER SPECIFIC FIXES.** The data is usable for a controlled integration after schema/identifier adapters, lifecycle support, and coverage tests are prepared. The app is not ready to point existing repositories at this file.

## 2. Inspection method and database inventory

The database was opened with SQLite's read-only mode. Queries used were `SELECT`, `PRAGMA`, and `EXPLAIN QUERY PLAN`; no schema-changing statements were executed.

| Property | Verified result |
|---|---|
| Exact path | `tools/database_audit/eden_bible_complete.db` |
| File size | 56,283,136 bytes (about 53.7 MiB) |
| SHA-256 | `dc787162d44783c6f234868407b28d9d65952551d960bf1f9359ce0678be6ed1` |
| SQLite library used for inspection | 3.53.4 (`SELECT sqlite_version()`) |
| SQLite file creator version | Not recorded as a database property; the runtime version above is the inspector's engine version |
| `PRAGMA user_version` | 0 |
| Metadata schema version | `schema_version = 1.0.0` in `eden_database_metadata` |
| `PRAGMA integrity_check` | `ok` |
| `PRAGMA foreign_key_check` | No rows |
| Tables | 9 |
| Views | 0 |
| Triggers | 0 |
| Explicit non-auto indexes | 6 |

### 2.1 Tables, columns, keys, and row counts

| Table | Rows | Columns and declared types | Primary/unique keys and foreign keys |
|---|---:|---|---|
| `BOOK_NAME` | 66 | `ID INTEGER NOT NULL`; `BOOK_NAME TEXT NOT NULL` | PK `ID`; no FK |
| `VERSE` | 31,103 | `ID INTEGER NOT NULL`; `BOOK_NUMBER INTEGER NOT NULL`; `CHAPTER_NUMBER INTEGER NOT NULL`; `VERSE_NUMBER INTEGER NOT NULL` | PK `ID`; no declared FK to `BOOK_NAME`; explicit coordinate index |
| `VERSE_TEXT` | 31,103 | `VERSE_ID INTEGER PRIMARY KEY`; `TEXT TEXT NOT NULL` | PK `VERSE_ID`; no declared FK to `VERSE` |
| `INTERLINEAR_WORD` | 448,105 | `ID INTEGER NOT NULL`; `VERSE_ID INTEGER NOT NULL`; `CONTEXTUAL_FORM TEXT NOT NULL`; `TRANSLITERATED_CONTEXTUAL_FORM TEXT NOT NULL`; `MORPHOLOGY_ID TEXT NOT NULL`; `STRONGS_WORD_ID TEXT NOT NULL`; `ENGLISH TEXT NOT NULL` | PK `ID`; FK `VERSE_ID -> VERSE.ID`; no Strong FK |
| `STRONGS_WORD` | 14,197 | `ID TEXT NOT NULL`; `LEXICAL_FORM TEXT NOT NULL`; `TRANSLITERATED_LEXICAL_FORM TEXT NOT NULL`; `PART_OF_SPEECH TEXT NOT NULL`; `PHONETIC_SPELLING TEXT NOT NULL`; `DEFINITION TEXT NOT NULL`; `ORIGIN TEXT NOT NULL`; `USAGE TEXT NOT NULL` | PK `ID`; no FK |
| `kjv_translation` | 1 | `translation_id TEXT NOT NULL`; `name TEXT NOT NULL`; `language TEXT NOT NULL`; `edition TEXT NOT NULL`; `source_url TEXT NOT NULL`; `source_format TEXT NOT NULL`; `source_note TEXT NOT NULL`; `license_note TEXT NOT NULL` | PK `translation_id`; not referenced by `kjv_verse` |
| `kjv_verse` | 31,102 | `kjv_verse_id INTEGER PRIMARY KEY`; `book_number INTEGER NOT NULL`; `book_code TEXT NOT NULL`; `book_name TEXT NOT NULL`; `chapter_number INTEGER NOT NULL`; `verse_number INTEGER NOT NULL`; `verse_text TEXT NOT NULL` | PK `kjv_verse_id`; unique `(book_number, chapter_number, verse_number)`; FK `book_number -> BOOK_NAME.ID`; checks chapter/verse > 0 and trimmed text nonempty |
| `hgib_kjv_verse_map` | 31,102 | `hgib_verse_id INTEGER PRIMARY KEY`; `kjv_verse_id INTEGER NOT NULL`; `mapping_method TEXT NOT NULL DEFAULT 'exact_book_chapter_verse'` | PK `hgib_verse_id`; unique `kjv_verse_id`; FKs to `VERSE.ID` and `kjv_verse.kjv_verse_id`, both RESTRICT |
| `eden_database_metadata` | 14 | `metadata_key TEXT PRIMARY KEY`; `metadata_value TEXT NOT NULL` | PK `metadata_key`; no FK |

`BOOK_NAME`, `INTERLINEAR_WORD`, `STRONGS_WORD`, `VERSE`, `VERSE_TEXT`, `kjv_translation`, and `eden_database_metadata` use `WITHOUT ROWID` where declared in their table SQL. Mapping/KJV constraints are in addition to the key summaries above.

### 2.2 Explicit indexes

| Index | Table | Indexed columns |
|---|---|---|
| `INDEX_INTERLINEAR_WORD_STRONGS_WORD_ID` | `INTERLINEAR_WORD` | `STRONGS_WORD_ID` |
| `INDEX_INTERLINEAR_WORD_VERSE_ID` | `INTERLINEAR_WORD` | `VERSE_ID` |
| `INDEX_VERSE_BOOK_CHAPTER_VERSE` | `VERSE` | `BOOK_NUMBER, CHAPTER_NUMBER, VERSE_NUMBER` |
| `idx_hgib_map_kjv_verse` | `hgib_kjv_verse_map` | `kjv_verse_id` |
| `idx_kjv_verse_book_chapter` | `kjv_verse` | `book_number, chapter_number, verse_number` |
| `idx_kjv_verse_book_code` | `kjv_verse` | `book_code, chapter_number, verse_number` |

SQLite also has automatic primary-key/unique indexes. Query plans used the unique coordinate index for KJV verse selection, the explicit verse/Strong indexes for interlinear retrieval, and the HGIB mapping primary key for HGIB-to-KJV lookup. There is no full-text-search table or text index in this database.

Automatic SQLite key indexes and their columns:

| Automatic index | Table | Indexed columns |
|---|---|---|
| `sqlite_autoindex_BOOK_NAME_1` | `BOOK_NAME` | `ID` (primary key) |
| `sqlite_autoindex_INTERLINEAR_WORD_1` | `INTERLINEAR_WORD` | `ID` (primary key) |
| `sqlite_autoindex_STRONGS_WORD_1` | `STRONGS_WORD` | `ID` (primary key) |
| `sqlite_autoindex_VERSE_1` | `VERSE` | `ID` (primary key) |
| `sqlite_autoindex_VERSE_TEXT_1` | `VERSE_TEXT` | `VERSE_ID` (primary key) |
| `sqlite_autoindex_eden_database_metadata_1` | `eden_database_metadata` | `metadata_key` (primary key) |
| `sqlite_autoindex_hgib_kjv_verse_map_1` | `hgib_kjv_verse_map` | `kjv_verse_id` (unique) |
| `sqlite_autoindex_kjv_translation_1` | `kjv_translation` | `translation_id` (primary key) |
| `sqlite_autoindex_kjv_verse_1` | `kjv_verse` | `book_number, chapter_number, verse_number` (unique) |

Integer primary keys on rowid tables (`hgib_verse_id`, `kjv_verse_id`) are rowid aliases rather than separate `sqlite_autoindex` entries.

### 2.3 Metadata findings

`eden_database_metadata` identifies the database as “Eden Bible Combined Scripture and Interlinear Database,” records the HGIB source filename and KJV source archive, and states that KJV English is separate from HGIB `ENGLISH` glosses. It records counts of 31,103 HGIB verses, 31,102 KJV verses, 31,102 exact mappings, and one unmatched HGIB verse.

`kjv_translation` has one record: `eng-kjv2006`, name “King James (Authorized) Version,” English, “1769 standardized text; protocanon only,” USFM. Its license note says public domain outside the UK and warns that Crown Letters Patent restrictions may apply to UK printing/import; distribution obligations should be reviewed for target markets. This is the stored note, not legal advice.

## 3. KJV validation

### 3.1 Counts and canonical structure

| Check | Result |
|---|---:|
| `kjv_verse` rows | 31,102 |
| Distinct books | 66 |
| Distinct book/chapter coordinates | 1,189 |
| Distinct book/chapter/verse coordinates | 31,102 |
| Duplicate coordinates | 0 |
| Empty/whitespace-only `verse_text` | 0 |
| Missing chapter/verse sequence numbers | 0 |
| `book_name` disagreement with `BOOK_NAME.BOOK_NAME` for `book_number` | 0 |

`BOOK_NAME.ID` is populated from 1 through 66 in canonical Protestant order, Genesis through Revelation. `kjv_verse.book_number` has an FK to that ID. Every KJV chapter starts at verse 1 and has no numbering gaps under the tested `MIN(verse_number) = 1` and `MAX(verse_number) = COUNT(*)` check.

### 3.2 SQL used to retrieve the requested KJV passages

The representative query was:

```sql
SELECT book_name, chapter_number, verse_number, verse_text
FROM kjv_verse
WHERE (book_number=1 AND chapter_number=1 AND verse_number BETWEEN 1 AND 3)
   OR (book_number=19 AND chapter_number=23 AND verse_number BETWEEN 1 AND 6)
   OR (book_number=43 AND chapter_number=1 AND verse_number BETWEEN 1 AND 5)
   OR (book_number=43 AND chapter_number=3 AND verse_number=16)
   OR (book_number=45 AND chapter_number=10 AND verse_number BETWEEN 9 AND 10)
   OR (book_number=66 AND chapter_number=22 AND verse_number BETWEEN 20 AND 21)
ORDER BY book_number, chapter_number, verse_number;
```

Actual stored KJV text:

**Genesis 1:1–3**

- 1:1 — “In the beginning God created the heaven and the earth.”
- 1:2 — “And the earth was without form, and void; and darkness was upon the face of the deep. And the Spirit of God moved upon the face of the waters.”
- 1:3 — “And God said, Let there be light: and there was light.”

**Psalm 23:1–6** (`BOOK_NAME` stores the book as `Psalms`)

- 23:1 — “The LORD is my shepherd; I shall not want.”
- 23:2 — “He maketh me to lie down in green pastures: he leadeth me beside the still waters.”
- 23:3 — “He restoreth my soul: he leadeth me in the paths of righteousness for his name’s sake.”
- 23:4 — “Yea, though I walk through the valley of the shadow of death, I will fear no evil: for thou art with me; thy rod and thy staff they comfort me.”
- 23:5 — “Thou preparest a table before me in the presence of mine enemies: thou anointest my head with oil; my cup runneth over.”
- 23:6 — “Surely goodness and mercy shall follow me all the days of my life: and I will dwell in the house of the LORD for ever.”

**John 1:1–5**

- 1:1 — “In the beginning was the Word, and the Word was with God, and the Word was God.”
- 1:2 — “The same was in the beginning with God.”
- 1:3 — “All things were made by him; and without him was not any thing made that was made.”
- 1:4 — “In him was life; and the life was the light of men.”
- 1:5 — “And the light shineth in darkness; and the darkness comprehended it not.”

**John 3:16** — “For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life.”

**Romans 10:9–10**

- 10:9 — “That if thou shalt confess with thy mouth the Lord Jesus, and shalt believe in thine heart that God hath raised him from the dead, thou shalt be saved.”
- 10:10 — “For with the heart man believeth unto righteousness; and with the mouth confession is made unto salvation.”

**Revelation 22:20–21**

- 22:20 — “He which testifieth these things saith, Surely I come quickly. Amen. Even so, come, Lord Jesus.”
- 22:21 — “The grace of our Lord Jesus Christ be with you all. Amen.”

### 3.3 KJV text is not either HGIB English field

Actual Genesis 1:1 records differ:

- `kjv_verse.verse_text`: “In the beginning God created the heaven and the earth.”
- `VERSE_TEXT.TEXT`: “In the beginning God created the heavens and the earth.”
- `INTERLINEAR_WORD.ENGLISH` contains per-token glosses, for example “In the beginning,” “created,” and “God.”

Use `kjv_verse.verse_text` for KJV reading and KJV citations. Neither HGIB `VERSE_TEXT.TEXT` nor `INTERLINEAR_WORD.ENGLISH` is an interchangeable KJV source.

## 4. HGIB and KJV mapping validation

### 4.1 Counts and relationship checks

| Check | Result |
|---|---:|
| HGIB `VERSE` | 31,103 |
| HGIB `VERSE_TEXT` | 31,103 |
| `INTERLINEAR_WORD` | 448,105 |
| `STRONGS_WORD` | 14,197 |
| `kjv_verse` | 31,102 |
| Mapping rows | 31,102 |
| Mapped HGIB verses | 31,102 |
| Unmapped HGIB verses | 1 |
| Unmapped KJV verses | 0 |
| Duplicate mapping records | 0 |
| Mapping records with matching book/chapter/verse coordinates | 31,102 |
| Mapped rows whose numeric HGIB and KJV IDs differ | 429 |
| Invalid declared foreign-key references (`foreign_key_check`) | 0 |
| Invalid HGIB book/chapter/verse coordinates checked against `BOOK_NAME` | 0 |
| Orphan `VERSE_TEXT` references checked against `VERSE` | 0 |
| Orphan `INTERLINEAR_WORD.VERSE_ID` references checked against `VERSE` | 0 |

Every `hgib_kjv_verse_map.mapping_method` value is `exact_book_chapter_verse`. The map's primary/unique constraints enforce one mapping per HGIB ID and prohibit reuse of a KJV ID. The coordinate comparison confirmed all 31,102 stored mapping rows point to equal book/chapter/verse coordinates.

### 4.2 Identifiers are distinct and must not be inferred

These are different keys in different tables:

- `VERSE.ID` — HGIB verse ID.
- `VERSE_TEXT.VERSE_ID` — HGIB text row keyed to the HGIB verse ID by convention; the table declares no FK.
- `INTERLINEAR_WORD.VERSE_ID` — FK to HGIB `VERSE.ID`.
- `kjv_verse.kjv_verse_id` — KJV verse ID.
- `hgib_kjv_verse_map.hgib_verse_id` — FK to HGIB `VERSE.ID`.
- `hgib_kjv_verse_map.kjv_verse_id` — FK to KJV `kjv_verse.kjv_verse_id`.

Measured example: HGIB Jude 1:1 is `VERSE.ID = 30675`, mapped to KJV Jude 1:1 `kjv_verse_id = 30674`. HGIB 3 John 1:15 is `VERSE.ID = 30674` and has **no KJV mapping**. Thus, the same integer `30674` denotes different coordinates in the two key spaces. Never join these tables by numeric ID equality.

### 4.3 Explicit check of 3 John 1:15

The read-only query joined `VERSE` to `BOOK_NAME`, `VERSE_TEXT`, `INTERLINEAR_WORD`, and left-joined `hgib_kjv_verse_map`. It returned:

- HGIB ID: `30674`
- Coordinate: 3 John 1:15
- HGIB `VERSE_TEXT.TEXT`: “Peace to you. The friends here send you greetings. Greet each of our friends there by name.”
- Interlinear rows: 11
- `kjv_verse_id`: `NULL`

The KJV has 14 verses in 3 John; this HGIB verse remains unmapped. The database itself provides no verified KJV mapping, so none should be invented.

### 4.4 Mapping coverage by book

Every book has complete coordinate coverage except 3 John:

- 65 books: all HGIB verses mapped.
- 3 John: 14 of 15 HGIB verse coordinates mapped; 1 unmapped (1:15).
- KJV: all 31,102 verses mapped to an HGIB coordinate.

This is verse-coordinate coverage only, not word alignment or proof that the two source texts have identical wording.

## 5. Interlinear, Strong's, morphology, and word occurrence findings

### 5.1 Actual retrieval query and data shape

Representative records were retrieved with this join pattern:

```sql
SELECT v.ID, b.BOOK_NAME, v.CHAPTER_NUMBER, v.VERSE_NUMBER,
       m.kjv_verse_id, k.verse_text,
       i.ID AS word_id, i.CONTEXTUAL_FORM,
       i.TRANSLITERATED_CONTEXTUAL_FORM, i.MORPHOLOGY_ID,
       i.STRONGS_WORD_ID, i.ENGLISH,
       s.LEXICAL_FORM, s.PART_OF_SPEECH
FROM VERSE v
JOIN BOOK_NAME b ON b.ID = v.BOOK_NUMBER
LEFT JOIN hgib_kjv_verse_map m ON m.hgib_verse_id = v.ID
LEFT JOIN kjv_verse k ON k.kjv_verse_id = m.kjv_verse_id
LEFT JOIN INTERLINEAR_WORD i ON i.VERSE_ID = v.ID
LEFT JOIN STRONGS_WORD s ON s.ID = i.STRONGS_WORD_ID
WHERE v.BOOK_NUMBER = ? AND v.CHAPTER_NUMBER = ? AND v.VERSE_NUMBER = ?
ORDER BY i.ID;
```

`INTERLINEAR_WORD.ID` is the available ordering field; the table has no `WORD_POSITION`. In the five sampled passages, ascending IDs produced the observed source-token order. For all verses, grouped ID ranges were contiguous (no per-verse gaps), but callers should treat ID ordering as the stored order rather than assuming a separately guaranteed position column.

### 5.2 Representative rows

The following samples were checked from Genesis 1:1, Psalm 23:1, John 1:1, John 3:16, and Romans 10:9.

| Passage | Example original word | Transliteration | Morphology code | Strong ID | HGIB English gloss |
|---|---|---|---|---|---|
| Genesis 1:1 | `בְּרֵאשִׁ֖ית` | `bə·rê·šîṯ` | `Prep-b \| N-fs` | `h7225` | `In the beginning` |
| Genesis 1:1 | `בָּרָ֣א` | `bā·rā` | `V-Qal-P-3ms` | `h1254` | `created` |
| Psalm 23:1 | `יְהוָ֥ה` | `yāh·weh` | `N-proper-ms` | `h3068` | `Yahweh [is]` |
| John 1:1 | `Λόγος` | `Logos` | `N-NMS` | `g3056` | `Word` |
| John 1:1 | `ἦν` | `ēn` | `V-IIA-3S` | `g1510` | `was` |
| John 3:16 | `ἠγάπησεν` | `ēgapēsen` | `V-AIA-3S` | `g25` | `loved` |
| Romans 10:9 | `ὁμολογήσῃς` | `homologēsēs` | `V-ASA-2S` | `g3670` | `you confess` |

**Important Psalm 23:1 observation:** The six HGIB records for this coordinate include `מִזְמ֥וֹר` (“A Psalm”) and `לְדָוִ֑ד` (“of David”), then the words corresponding to “The LORD is my shepherd; I shall not want.” KJV Psalm 23:1 starts with “The LORD …” and does not include that superscription in its verse text. Exact verse-coordinate mapping therefore does not imply word-for-word alignment. The complete database has no word-alignment table.

### 5.3 Strong references and definitions

- `INTERLINEAR_WORD.STRONGS_WORD_ID` values use lowercase prefixes (`h` and `g`).
- `STRONGS_WORD.ID` uses the same lowercase identifier convention.
- `INTERLINEAR_WORD` has no explicit language column; the language is apparent from a real Strong identifier's `h`/`g` prefix, but rows with `-` cannot be classified from that field alone.
- There are 5,523 Greek and 8,674 Hebrew Strong entries (14,197 total).
- `STRONGS_WORD` has lexical form, transliteration, part of speech, phonetic spelling, definition, origin, and usage. All inspected definitions are populated; the table has no source/provenance or licensing column per Strong row.
- `INTERLINEAR_WORD.STRONGS_WORD_ID` does not declare an FK. A read-only join found 437,959 of 448,105 token records linked to a matching Strong entry; the remaining 10,146 all store the literal `-` sentinel (one unique unmatched value), not a missing lexicon row.
- Indexed Strong occurrence lookup works for linked IDs. Examples: `g25` appears in 143 tokens / 110 verses; `g3056` in 332 / 319; `h430` in 2,597 / 2,244; `h7225` in 51 / 49.

**Case compatibility:** This database's `g25`, `h7225` identifiers do not match an uppercase exact lookup such as `G25`/`H7225`. Existing Eden lookup paths normalize user identifiers to uppercase and expect normalized `study_strongs`/`strong_entry` tables. An adapter must normalize at the boundary, for example compare canonicalized values or lower-case the query, while preserving the UI's displayed Strong format. No data correction is implied.

### 5.4 Morphology and lexicon limits

- `MORPHOLOGY_ID` is populated with codes such as `Prep-b | N-fs`, `V-Qal-P-3ms`, and `N-NMS`.
- The complete database has no morphology-code dictionary table, morphology descriptions, language-specific parser table, or source metadata for decoding those codes.
- `STRONGS_WORD` provides definition/origin/usage and can support a Strong-based word detail adapter.
- There is no separate lexicon-entry table with sense IDs, alternate lexica, or per-definition source/provenance. Do not represent `STRONGS_WORD.DEFINITION` as a fully sourced multi-lexicon entry.
- The database supports token occurrence retrieval through the indexed `INTERLINEAR_WORD.STRONGS_WORD_ID` relationship for linked tokens, but the 10,146 `-` records have no Strong key.
- No direct word-to-KJV-token relationship is present. `hgib_kjv_verse_map` only maps verses.

## 6. Comparison with Eden Bible's actual implementation

### 6.1 Database service and providers

- [`AppConfig`](../lib/core/constants/app_config.dart#L3) declares the old compressed asset and its SHA-256; `pubspec.yaml` also declares only that asset.
- [`EdenDatabaseService`](../lib/core/database/eden_database_service.dart#L14) uses runtime file `eden_bible_research_3.0.db` and opens the canonical DB read-only.
- [`EdenDatabaseService._validateUpdatedDatabase`](../lib/core/database/eden_database_service.dart#L356) requires `bible_text` joined to `translation`, `study_word_alignment`, and `study_kjv_greek_alignment_corrected`. None exists in the complete DB; current service validation will fail.
- [`database_providers.dart`](../lib/app/providers/database_providers.dart#L7) registers one shared `EdenDatabaseService` for all three Bible repositories. Repositories share this connection, but there is currently no second Bible-database provider.
- [`UserDatabaseService`](../lib/core/database/user_database_service.dart#L5) separately opens writable `eden_user_data.db` at schema version 7. User bookmarks/highlights/notes/progress/history are not stored in the canonical Bible asset.

### 6.2 Column- and identifier-level compatibility

| Existing app contract | Actual complete DB | Adapter transformation / consequence |
|---|---|---|
| `book.book_id`, `book.name`, `book.canonical_order` | `BOOK_NAME.ID`, `BOOK_NAME.BOOK_NAME`; KJV `book_number` | Map by canonical book coordinate/name; do not treat HGIB numeric book IDs as globally portable |
| `chapter.chapter_id`, `chapter.book_id`, `chapter.chapter_number` | No chapter table; `VERSE` and `kjv_verse` each store `BOOK_NUMBER` and `CHAPTER_NUMBER` | Derive chapter locations by distinct grouped coordinate; no chapter row ID exists |
| `verse.verse_id`, `verse.chapter_id`, `verse.verse_number` | HGIB `VERSE.ID/BOOK_NUMBER/CHAPTER_NUMBER/VERSE_NUMBER`; KJV has `kjv_verse_id/book_number/chapter_number/verse_number` | Keep separate row identities and map by coordinates or explicit mapping table |
| `bible_text.verse_id`, `translation_id`, `text` | KJV text is `kjv_verse.verse_text`; HGIB `VERSE_TEXT.TEXT` is separate; no shared translation FK | Map KJV path to `kjv_verse`; expose HGIB verse text only as separately labeled source data |
| `translation.translation_id/name` | `kjv_translation.translation_id/name` | Adapter can expose one KJV translation; no per-verse translation FK exists |
| App `BibleVerse(book, chapter, verse, text)` | KJV has all display coordinates/text columns | Model can be reused after mapping KJV coordinates; avoid adding DB IDs to this presentation model |
| App `BibleLocation(book, chapter)` | Derivable from `kjv_verse` or `VERSE` | Reuse after grouped coordinate construction |
| `original_word_occurrence.original_word_id`, `verse_id`, `word_position`, language, form, lemma, gloss | `INTERLINEAR_WORD.ID`, `VERSE_ID`, context form, transliteration, morphology, Strong, English gloss | Map most fields; derive language from identifier prefix; `ID` is available order but no explicit word-position; lemma from linked Strong row |
| Greek `study_greek_word_complete` and tag tables | Same `INTERLINEAR_WORD` table carries Greek forms and `STRONGS_WORD_ID` | New unified query needed; no extended Strong tag table |
| `study_word_alignment` / corrected Greek alignment | No equivalent word-alignment table | Existing KJV-aligned-word UI cannot be populated from the verse map alone |
| `strong_entry.strong_number` uppercase-friendly and `language` | `STRONGS_WORD.ID` lowercase `g...`/`h...` | Normalize Strong identifiers and map definition fields; avoid case-sensitive uppercase equality |
| `original_morphology_code` descriptions | Only raw `MORPHOLOGY_ID` strings | Requires an additional verified morphology dictionary or app-side sourced decoder; table alone is insufficient for parsed explanation |
| `lexicon_entry`/`study_lexicon_detail` | `STRONGS_WORD` with one lexical form/definition/origin/usage | Can reuse Strong detail presentation with field mapping; richer lexicon model/source labels require extension or external data |
| `word_occurrence` / `study_strong_occurrence` with KJV reference joins | Indexed `INTERLINEAR_WORD` by Strong ID and HGIB verse | Occurrence search can return HGIB coordinate then crosswalk; cannot infer KJV token positions or alignment |
| `research_cross_reference`, topic/place/notes datasets | No corresponding tables/views | Retain current research DB or add separately verified datasets |

### 6.3 Current search SQL assumptions

[`BibleSearchRepository._hasNormalizedBibleSchema`](../lib/features/bible/data/bible_search_repository.dart#L1376) requires `book`, `chapter`, `verse`, `bible_text`, and `translation` with specific columns. It compares discovered names to these identifiers; actual complete DB names do not satisfy the required names. Normalized search SQL then joins `bible_text` and `translation`; no `kjv_verse` branch exists. The new DB has no FTS table, so full-text word/phrase search needs an adapter and a search strategy/index if parity is required.

### 6.4 Current Study Mode SQL assumptions

[`BibleResearchRepository._loadInterlinearChapter`](../lib/features/bible/data/bible_research_repository.dart#L794) first resolves normalized `verse`/`chapter`/`book`, then separately queries `original_word_occurrence` for Hebrew and `study_greek_word_complete` plus `study_kjv_greek_alignment_corrected` for Greek. The complete DB has none of those names. It instead has a single `INTERLINEAR_WORD` table and the explicit verse map.

Current [`BibleInterlinearWord`](../lib/features/bible/data/bible_research_repository.dart#L139) requires integer `verseId`, `verseNumber`, `position`, language, surface form, Strong numbers, alignments, and source metadata. A complete-DB adapter could map form/transliteration/Strong/gloss and compute coordinate context, but must decide how to represent:

- HGIB verse ID separately from KJV verse ID.
- Missing Strong sentinel.
- Lack of an explicit word position.
- Lack of word alignment evidence.
- Lack of source/version/license per interlinear row.
- Lack of morphology-code descriptions.

The current UI's interlinear switch and word-study sheet are in [`bible_reader_screen.dart`](../lib/features/bible/presentation/bible_reader_screen.dart#L380) and [`_WordStudySheet`](../lib/features/bible/presentation/bible_reader_screen.dart#L1630). Reusing them requires the adapter to satisfy the existing model contract or a narrowly scoped model extension; the screen should not query either raw schema directly.

### 6.5 Current Strong and word-study SQL assumptions

[`BibleResearchRepository._searchStrongs`](../lib/features/bible/data/bible_research_repository.dart#L1447) and `_loadStrongDetails` use `study_strongs`, `study_strong_occurrence`, and `strong_entry` with normalized language/Strong columns. `_loadLexiconDetails` queries `study_lexicon_detail` or `lexicon_entry`; `_loadMorphologyDetails` queries `original_morphology_code` or Greek morphology-component tables. None of these tables exist in the complete DB. Existing detail models are reusable only after field conversion; usage and morphology details may need extensions or a separate verified source.

### 6.6 Eden AI

[`LocalBibleContextRetriever`](../lib/features/eden_ai/data/bible_context_retriever.dart#L145) delegates Scripture search and translation catalog access to `BibleSearchRepository`. [`AIContextBuilder`](../lib/features/eden_ai/domain/ai_context_builder.dart#L569) can request passage Strong/morphology evidence through `BibleResearchRepository`. The new DB can supply KJV passages and linked HGIB/Strong evidence through additional adapters, but does not contain the current topic/cross-reference/research sources. Keeping the current research DB is necessary if those answer capabilities are to remain.

## 7. Feature preservation matrix

Statuses below describe support from **this complete database**, not whether the current separate research database may continue to provide the feature.

| Feature | Status | Evidence / qualification |
|---|---|---|
| Normal KJV Bible reading | Supported through an adapter | `kjv_verse` has 31,102 complete, nonempty KJV records |
| Book/chapter navigation | Supported through an adapter | 66 canonical books and 1,189 chapters; derive locations because no chapter table |
| Bible search | Requires additional data/adapter | No FTS or text-search index; direct normalized search SQL is incompatible |
| Daily verse | Supported through an adapter | KJV verse coordinates/text are sufficient; existing current query expects normalized joins |
| Study Mode | Supported through an adapter, partial parity | One interlinear table covers sample passages; existing SQL requires absent derived tables |
| Hebrew interlinear | Supported through an adapter | Hebrew forms, transliteration, raw morphology, Strong IDs and gloss fields observed |
| Greek interlinear | Supported through an adapter | Greek forms, transliteration, raw morphology, Strong IDs and gloss fields observed |
| Strong's lookup | Supported through an adapter | 14,197 entries and indexed occurrence links; IDs lowercase and some tokens use `-` |
| Word Study | Supported through an adapter, partial | Strong dictionary has definitions/origin/usage; no word alignment or sourced morphology decoder |
| Morphology | Requires additional data for decoded explanations | Raw codes exist; morphology dictionary/description table does not |
| Lexicon | Supported through adapter with limited scope | Strong lexical form and definitions exist; no alternate lexicon/source-per-entry structure |
| Word occurrence search | Supported through adapter for linked tokens | Strong ID index; map HGIB coordinate to KJV; no word-to-KJV-token alignment |
| Cross-references | Requires additional data | No cross-reference table/view in this DB; current research DB has separate sources |
| Deep Research | Requires additional data | New DB is Scripture/interlinear, not a deep research corpus |
| Scripture Explorer | Supported through an adapter | KJV chapter retrieval can populate current app-facing verse models |
| Eden AI Bible context/citations | Supported through adapters, partial | Local KJV and Strong evidence available; current research sources must remain available |
| Bookmarks | Directly compatible at coordinate level | User DB stores book name/chapter/verse, not canonical DB IDs; validate names remain stable |
| Highlights | Directly compatible at coordinate level | User DB stores book name/chapter/verse/color; do not migrate or overwrite user DB |
| Notes | Directly compatible at coordinate level | User DB is separate; keep unchanged |
| Reading progress/history | Directly compatible at coordinate level | User DB stores book/chapter/verse strings/integers, not foreign keys into Bible DB |
| Offline operation | Supported through an adapter | Bible and interlinear data are local; AI gateway/network features remain distinct |

## 8. Lifecycle, performance, and production risks

### 8.1 Existing asset lifecycle

Current declarations in [`pubspec.yaml`](../pubspec.yaml) and [`AppConfig`](../lib/core/constants/app_config.dart#L3) package only `assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0_compressed.db`. The inspected complete database is under `tools/database_audit/` and is not declared as a Flutter asset.

`EdenDatabaseService`:

1. Resolves `getApplicationDocumentsDirectory()/eden_bible_research_3.0.db`.
2. Skips copying when that runtime file already exists.
3. On Android, calls `MainActivity`'s streaming asset copier. The Kotlin copier writes a `.partial` file, syncs, checks SHA-256, then renames.
4. On non-Android, loads the whole packaged asset into memory, writes a `.partial` file, then renames.
5. Opens the runtime file read-only.
6. Checks required normalized/research tables.
7. Removes runtime files named `eden_bible_research_1.0.db` and `eden_bible_research_2.0.db` after validation.

Therefore the existing service cannot simply be pointed at the complete DB: asset declaration/hash, runtime identity, validation requirements, SQL contracts, and legacy-file cleanup all need explicit design. Existing runtime-file handling and cleanup must not touch the new DB or `eden_user_data.db`.

### 8.2 Copy and recovery characteristics

- The Android copy path has atomic installation and expected-hash verification for a newly copied asset in [`MainActivity.kt`](../android/app/src/main/kotlin/com/example/eden_bible/MainActivity.kt#L15).
- Existing runtime files are not hash-compared to the packaged asset before reuse.
- An existing runtime DB that fails current validation is not removed or replaced automatically; later opens can encounter it again.
- On the non-Android path, asset bytes are buffered in memory before writing.
- Complete DB size is about 53.7 MiB, substantially smaller than the current 777,097,216-byte packaged asset, but actual Android first-launch copy time, install footprint, and device behavior were not measured.
- The database opens read-only; do not introduce app writes into this data file.

### 8.3 Query performance evidence

`EXPLAIN QUERY PLAN` selected:

- Unique `(book_number, chapter_number, verse_number)` index for KJV coordinate lookup.
- `INDEX_INTERLINEAR_WORD_VERSE_ID` for verse interlinear reads.
- `INDEX_INTERLINEAR_WORD_STRONGS_WORD_ID` for Strong occurrence reads.
- HGIB map primary key for `hgib_verse_id` lookup.

These are appropriate for chapter, verse, map and Strong-link access. Full-text KJV search has no FTS/index in this database; substring search over 31,102 `verse_text` rows would require scanning absent additional search structures. No on-device latency or Android memory profiling was performed.

## 9. Integration risks and prerequisites

| Risk | Severity | Required evidence/action before implementation |
|---|---|---|
| Identifier collision across HGIB/KJV key spaces | Critical | Enforce explicit map joins; add tests including HGIB 3 John 1:15 and Jude 1:1 ID example |
| Current service rejects complete schema | Critical | Design a dedicated complete-DB service/adapter or capability-aware service before wiring |
| Current Study Mode SQL references absent tables | Critical | Add repository adapter with per-passage tests before switching reader mode |
| No word alignment or explicit word position | High | Confirm acceptable Study UI behavior; do not fabricate KJV word links |
| 10,146 unlinked `-` Strong token values | High | Preserve as unlinked; test graceful display and occurrence exclusion |
| Raw morphology codes lack decoder | High | Obtain/approve a verifiable morphology decoder before displaying interpretations |
| Full-text search unsupported directly | High | Choose and validate FTS/index strategy or clearly preserve existing search DB path |
| Existing research features not in complete DB | High | Keep current research database active for cross-references, topics and research categories |
| Existing runtime DB hash/recovery gap | High | Design unique runtime path and explicit identity/recovery policy; do not overwrite existing database |
| KJV distribution note | Medium | Confirm legal/distribution obligations for intended markets |
| Existing personal data | Low if kept separate | Preserve `eden_user_data.db`; test saved coordinates and never delete it |
| Blank HGIB `VERSE_TEXT.TEXT` | Medium | 16 whitespace-only records observed; do not use that field as KJV or as a complete display fallback |

## 10. Recommended adapter architecture

Keep the existing user database untouched and retain the existing research database for capabilities not present in the new file. Introduce a separate read-only complete-database service and repository boundary rather than changing existing screens to issue raw SQL.

Recommended flow:

```mermaid
flowchart LR
  Reader[Existing Bible reader / Study Mode] --> Providers[Riverpod repositories]
  Providers --> Facade[App-facing Bible and Study adapters]
  Facade --> CurrentDB[(Existing research DB<br/>cross-references, topics, other research)]
  Facade --> CompleteDB[(eden_bible_complete.db<br/>KJV, HGIB, Strong)]
  Facade --> Models[Existing BibleVerse / BibleLocation / Study models]
  Models --> UI[Existing UI]
  Study[Bookmarks, highlights, notes, progress] --> UserDB[(eden_user_data.db<br/>writable, unchanged)]
```

Specific boundaries:

1. **Dedicated asset/runtime identity:** declare the exact asset, hash it, use a unique runtime filename, open read-only, validate the actual schema, and make installation atomic. Do not reuse the existing filename or remove any existing database as a side effect.
2. **KJV repository adapter:** query `kjv_verse` for KJV text; derive chapter locations from grouped book/chapter coordinates; expose the existing `BibleVerse` and `BibleLocation` models.
3. **HGIB coordinate adapter:** query `VERSE` by book/chapter/verse, then use `hgib_kjv_verse_map` when KJV context is required. Never infer that IDs match.
4. **Interlinear adapter:** load `INTERLINEAR_WORD` by HGIB verse ID ordered by `ID`; map the observed data fields; derive language from Strong prefix while preserving the raw identifier; represent `-` as unlinked; do not claim a word alignment.
5. **Strong adapter:** convert app input/output Strong identifiers and lowercase database keys; use `STRONGS_WORD` definitions; use indexed occurrence search only for real linked IDs.
6. **Morphology/lexicon source policy:** expose raw codes as raw codes. Add a verified external dictionary source only if approved; do not silently decode from undocumented assumptions.
7. **Search adapter:** add/test a translation-aware KJV search strategy. No current FTS parity can be inferred from this database.
8. **Research source composition:** retain `BibleResearchRepository` backed by the existing research DB for cross-references, topics, places and other current tables; coordinate-join data across separate database connections only via canonical coordinates or explicit complete-DB mapping.
9. **Personal data:** continue storing records in `eden_user_data.db` by canonical book name/chapter/verse. Do not introduce foreign keys from it to either Bible DB.

## 11. Phased implementation plan (recommendation only)

1. **Freeze and inventory:** retain this SHA-256 and read-only inventory as the baseline; recheck it when the production copy is obtained.
2. **Adapter contract:** document models for KJV verse, HGIB verse, mapping, interlinear token, Strong record, missing Strong, and unavailable morphology/alignment.
3. **Database lifecycle:** add isolated asset identity, runtime path, read-only open, integrity/schema checks, atomic copy and failed-copy handling without touching legacy or user files.
4. **KJV read/navigation:** implement an adapter and repository tests for all books/chapters, sample passages, KJV-only translation behavior, navigation and daily verse.
5. **Mapping tests:** assert 31,102 exact mapped coordinates, zero duplicate mappings, 429 non-equal numeric IDs, and no fabricated mapping for 3 John 1:15.
6. **Interlinear and Strong:** test Genesis 1:1, Psalm 23:1, John 1:1, John 3:16, and Romans 10:9; test order, lowercase Strong lookup, unlinked `-`, occurrence counts, and lexical fields.
7. **Morphology and alignment UX contract:** explicitly decide how to render raw morphology, missing definitions, and the absence of word alignment before replacing existing behavior.
8. **Search and research composition:** add KJV search as a separate capability while preserving existing cross-reference/deep research retrieval from the current DB.
9. **Personal-data regression:** verify existing bookmarks, highlights, notes, progress, history, and saved AI context without modifying the user DB schema.
10. **Production performance:** test actual Android asset packaging, first copy, database open, chapter read, interlinear chapter switch, Strong occurrence retrieval, search, storage use, and offline behavior on representative devices.

## 12. Test and execution record

- Actual requested DB path was checked first and exists.
- Read-only inventory and data-validation SQL was executed against that exact file.
- `PRAGMA integrity_check` returned `ok`.
- `PRAGMA foreign_key_check` returned no violations.
- KJV coordinate, duplicate, text-emptiness, ordering, and sequence checks were executed.
- Mapping counts, coordinate equality, duplicate-map checks, per-book coverage, and 3 John 1:15 were executed.
- Interlinear/Strong samples, reference coverage, and query plans were executed.
- No Flutter test suite, app integration test, Android build, or device performance test was run as part of this second-stage database validation.

## 13. Final readiness verdict

### READY AFTER SPECIFIC FIXES

The database is valid and materially useful: it contains all 31,102 KJV passages, 448,105 original-language interlinear rows, 14,197 Strong entries, and a complete explicit map for every corresponding KJV verse, with the single unmatched HGIB 3 John 1:15 preserved correctly.

Integration is not ready as a direct replacement. Current app services and queries depend on a different normalized schema, derived alignment/morphology/research tables are absent, KJV and HGIB IDs can collide numerically, and a significant subset of interlinear tokens is explicitly unlinked from Strong data. Proceed only after the actual mapping/adapter contracts, lifecycle isolation, morphology/alignment behavior, retained research-database role, and regression tests are approved.

No integration work was started. Wait for explicit approval before implementation.
