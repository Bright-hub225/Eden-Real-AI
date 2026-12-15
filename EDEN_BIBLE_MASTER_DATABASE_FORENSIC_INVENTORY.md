# Eden Bible master database forensic inventory

## Executive findings

This is a read-only audit of the SQLite asset selected by the checked-out app. The report is based on direct queries against that asset, source inspection, and the focused test command listed below. No database or application file was edited for the audit; this report is the sole deliverable.

The configured asset is accessible, opens as SQLite, and passes `PRAGMA integrity_check`. The name containing `compressed` does not describe the file format: its header is `SQLite format 3\0`, and it is not a gzip stream. The app selects this packaged asset, not the differently sized root-level database. An installed-device copy was unavailable, so the precise database currently used by a deployed installation cannot be confirmed.

Core KJV structure is complete for the measured checks: 66 books, 1,189 chapters, 31,102 verses and 31,102 KJV text rows; duplicate references, blank text rows, missing text rows, and chapter verse-number gaps were not found. This is structural verification, not a whole-corpus comparison against an independently obtained KJV.

Greek source glosses are stored separately from KJV alignment relations. The complete STEPBible Greek layer has 135,438 tokens, 7,958 source references, and no null/empty gloss, lemma, transliteration, Strong number, or morphology code in the aggregate checks. The exact OSHB token layer has 304,400 Hebrew tokens and no English contextual glosses. The older Hebrew/Aramaic records have phrase text, but are marked as non-exact token fallbacks and cannot be treated as token glosses. No Aramaic word-token records were found.

The two alignment layers remain research evidence, not proof of correct translation alignment. Their stored methods and confidence values are metadata. A concrete example is John 3:16: Greek token 9 `τὸν` has the source gloss `the` but its stored KJV relation points to `God`; Greek token 17 `ὁ` has the source gloss `who` but points to `Son`. The UI data model keeps those concepts separate, so the questionable relation does not replace the source gloss.

## Scope and evidence

The direct database queries used the packaged asset in SQLite read-only mode. The service's `open()` method was not used for inventory because it can copy the asset into application documents and delete legacy runtime database files. Source reads were limited to the configured path, service/provider/repository files, directly related documentation, and the focused production-asset test.

Python was not available as a shell command in this environment (`python` was not recognized). That explains the failed Python invocation attempted during this audit; it does not imply database corruption. The same asset was opened and queried successfully with the project's Dart SQLite package. The exact command lines for the earlier three Python attempts are not retained in the available session history, so their individual failure causes cannot be reconstructed. The prior failures are not evidence of corruption.

## Database identity, runtime selection, and integrity

| Check | Result |
|---|---|
| App-configured asset | `assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0_compressed.db` in `pubspec.yaml` and `AppConfig.databaseAsset` |
| Configured asset size | 777,097,216 bytes |
| Configured asset SHA-256 | `7F3B48AA0BA1D759C19FF14843C3EC63D98ADA069480414877BC72C0C9371472` |
| Root-level sibling | `EDEN_BIBLE_FINAL_RESEARCH_1.0.db`, 417,484,800 bytes |
| Root-level sibling SHA-256 | `11991734DAB04A9F05B697CDE0A581CCFC6CEA60FC050D89E61CBF6C94E466D6` |
| Identity comparison | Different sizes and hashes; not the same database |
| SQLite signature | `SQLite format 3\0` |
| `user_version` / `application_id` | 2000 / 1162755662 |
| Page size / pages / free pages | 4096 / 189,721 / 0; page count times page size equals asset size |
| Integrity | `PRAGMA integrity_check` returned `ok` |
| Foreign-key check | `PRAGMA foreign_key_check` returned no rows |
| Object totals | 67 tables, 12 views, 46 indexes, 0 triggers (125 non-internal schema objects) |

`git ls-files` returned no tracked entry for either database file. The root-level database is ignored by `.gitignore`; the packaged `assets/` directory appears untracked in this worktree. This is a reproducibility/release concern: the presence of the asset in this workspace does not prove that a clean checkout or released package contains it.

`EdenDatabaseService` selects the packaged asset, copies it to `getApplicationDocumentsDirectory()/eden_bible_research_3.0.db` only if that runtime file is absent, opens it read-only, checks required KJV and alignment layers, and removes legacy 1.0/2.0 runtime database files after validation. If a 3.0 runtime copy already exists, the code does not compare its hash or version to the bundled asset. No installed Android/iOS application sandbox or runtime copy was available for comparison. The writable personal-study database is a separate `eden_user_data.db` managed by `UserDatabaseService`.

The root database and bundled asset are not equal despite existing project documentation asserting matching identity. `docs/database_schema.md`, `docs/EDEN_DATABASE_DOCUMENTATION.md`, `docs/EDEN_DATABASE_CAPABILITY_MAP.md`, `docs/BIBLE_SCREEN_ARCHITECTURE.md`, and `EDEN_BIBLE_SUBSYSTEM_FORENSIC_ARCHITECTURE_AUDIT.md` contain statements that conflict with the measured asset path, counts, file identity, or runtime-refresh behavior. These docs were not changed.

## Scripture and data-quality checks

### KJV core

The asset contains one translation row: KJV, edition “King James Version,” status “VERIFIED SOURCE IMPORT.” The following read-only checks returned zero:

- Duplicate `book.canonical_order`, chapter number within a book, or verse number within a chapter.
- Chapter verse sequences not beginning at 1 or with gaps.
- Null/blank `bible_text.text`, verses missing a text row, or extra text rows without a verse.

The canonical dimensions are 66 books, 1,189 chapters and 31,102 verses/text rows. The database's own validation table records PASS for books, chapters, verses, KJV texts, Strong links, Strong occurrences, original-language verse records, original-word records, foreign-key violations, and integrity. Those are imported validation records; the live read-only integrity and structural queries above were also run independently.

### Original-language and lexicon coverage

| Layer/source | Rows / coverage | Missing or limitation observed |
|---|---:|---|
| `original_language_verse`, UGNT | 7,957 verse records | No verse-text blanks; its verse-level transliteration column is empty |
| `original_language_verse`, OSHB source 2 | 23,145 verse records | No verse-text blanks; its verse-level transliteration column is empty |
| `original_language_verse`, OSHB source 7 | 23,011 verse records | No verse-text blanks; its verse-level transliteration column is empty |
| `original_word_occurrence`, UGNT | 128,654 Greek tokens | No lemma, Strong, or morphology gaps; all token transliterations absent; 6,330 `english_phrase` values empty |
| `original_word_occurrence`, OSHB source 2 | 227,196 Hebrew legacy/fallback records | Lemma, transliteration, Strong, and morphology populated; one phrase empty; rows are not exact surface-token records |
| `original_word_occurrence`, OSHB source 7 | 304,400 exact Hebrew tokens | `english_phrase` empty for all; 5,930 each lack lemma, transliteration, and Strong; morphology populated |
| Aramaic tokens | 0 found | Aramaic morphology-code definitions exist, but no Aramaic `original_word_occurrence` language partition was found |
| `study_greek_word_complete`, STEPBible_TAGNT | 135,438 tokens / 7,958 source verses | Aggregate coverage found no missing gloss, lemma, transliteration, Strong, morphology, or source-grammar values |
| `lexicon_entry`, Hebrew | 11,845 entries / 9,466 distinct lemmas | Dictionary definitions are populated; this is not a contextual token-gloss source |
| `lexicon_entry`, Greek | 2 entries | Legacy subset only |
| `study_lexicon_detail`, STEPBible_TBESG | 10,965 entries / 10,847 Strong numbers | CC BY 4.0 is stored; one entry has no brief gloss; dictionary content, not verse-context alignment |

The exact Hebrew tokens preserve their own surface form, lemma, transliteration, Strong number, morphology, source ID, and order. The exact OSHB source has no contextual English-gloss field populated. The legacy phrase values often span multiple English words or a whole phrase; e.g., legacy Exodus 33:1 position 6 stores “hence, thou and the people.” The Hebrew BDB-derived `lexicon_entry` layer contains dictionary definitions (and some duplicate lemma entries), not an exact contextual translation for each occurrence. Consequently, no reliable contextual Hebrew/Aramaic gloss dataset was established in this asset; a dedicated licensed, token-aligned source would be needed to supply one.

The current Greek data source is declared as STEPBible_TAGNT, current version, CC BY 4.0. Its source-language gloss is directly stored in `study_greek_word_complete.gloss`. A `source_file` record/hash for that current layer was not found, so the catalog declaration is not independently tied to an imported archive checksum in this database.

### Alignment data and provenance limits

| Alignment table | Rows | Stored method/source | Confidence values |
|---|---:|---|---|
| `study_word_alignment` | 524,135 | `STRONG_NUMBER_AND_VERSE_ORDER`; source ID 7 | min 0.75, average 0.9398, max 0.98 |
| `study_kjv_greek_alignment_corrected` | 172,002 | `KJV_TR_STRONG_SEQUENCE_MULTISTRONG`; source ID 13 | 0.97 for min, average, and max |

The two methods are stored labels. The database describes the Greek source as TR-tagged STEPBible data and says KJV links were generated by matching Strong sequences. The repository code consumes the resulting relations but does not define the generation process. No alignment-generation script or independent per-token review record was found in the checked-out repository or the inspected database. The method names, confidence values, row-level “verified” statuses, and the name `corrected` are not proof of scholarly accuracy. Both layers remain available for research and audit; this report does not delete or rewrite any relationship.

Live edge checks found no alignment rows with a missing original-language token or missing KJV word. The alignments are not one-to-one: Hebrew/Aramaic links cover 208,694 distinct source tokens and 506,591 distinct KJV words; Greek links cover 116,907 distinct Greek tokens and 148,455 distinct KJV words. Counts do not establish that each linked KJV phrase is contextually correct.

## Representative word-level checks

The following token details are read directly from the production-selected bundled asset. Greek glosses are the `study_greek_word_complete.gloss` field. Hebrew “UI gloss” is `-` because no verified contextual gloss field is present in the exact OSHB rows. KJV relations are described separately and are not represented as glosses. Punctuation and brackets are preserved as stored.

### Exodus 33:1 — exact OSHB Hebrew

The exact OSHB layer has 23 contiguous token positions and no contextual English gloss. The repository's fallback-selection predicate prefers an exact source token over a legacy fallback token at the same verse/language/position, so the displayed rows retain these 23 positions with `-` rather than removing them or showing the legacy phrase.

| Pos. | Surface token | Lemma | Transliteration | Strong | Morphology | Contextual gloss |
|---:|---|---|---|---|---|---|
| 1 | וַיְדַבֵּ֨ר | דָבַר | dâbar | H1696 | HC/Vpw3ms | - |
| 2 | יְהוָ֤ה | יְהֹוָה | Yᵉhôvâh | H3068 | HNp | - |
| 3 | אֶל | אֵל | ʼêl | H413 | HR | - |
| 4 | מֹשֶׁה֙ | מֹשֶׁה | Môsheh | H4872 | HNp | - |
| 5 | לֵ֣ךְ | יָלַךְ | yâlak | H3212 | HVqv2ms | - |
| 6 | עֲלֵ֣ה | עָלָה | ʻâlâh | H5927 | HVqv2ms | - |
| 7 | מִזֶּ֔ה | זֶה | zeh | H2088 | HR/Pdxms | - |
| 8 | אַתָּ֣ה | אַתָּה | ʼattâh | H859 | HPp2ms | - |
| 9 | וְהָעָ֔ם | עַם | ʻam | H5971 | HC/Td/Ncmsa | - |
| 10 | אֲשֶׁ֥ר | אֲשֶׁר | ʼăsher | H834 | HTr | - |
| 11 | הֶֽעֱלִ֖יתָ | עָלָה | ʻâlâh | H5927 | HVhp2ms | - |
| 12 | מֵאֶ֣רֶץ | אֶרֶץ | ʼerets | H776 | HR/Ncbsc | - |
| 13 | מִצְרָ֑יִם | מִצְרַיִם | Mitsrayim | H4714 | HNp | - |
| 14 | אֶל | אֵל | ʼêl | H413 | HR | - |
| 15 | הָאָ֗רֶץ | אֶרֶץ | ʼerets | H776 | HTd/Ncbsa | - |
| 16 | אֲשֶׁ֣ר | אֲשֶׁר | ʼăsher | H834 | HTr | - |
| 17 | נִ֠שְׁבַּעְתִּי | שָׁבַע | shâbaʻ | H7650 | HVNp1cs | - |
| 18 | לְאַבְרָהָ֨ם | אַבְרָהָם | ʼAbrâhâm | H85 | HR/Np | - |
| 19 | לְיִצְחָ֤ק | יִצְחָק | Yitschâq | H3327 | HR/Np | - |
| 20 | וּֽלְיַעֲקֹב֙ | יַעֲקֹב | Yaʻăqôb | H3290 | HC/R/Np | - |
| 21 | לֵאמֹ֔ר | אָמַר | ʼâmar | H559 | HR/Vqc | - |
| 22 | לְזַרְעֲךָ֖ | זֶרַע | zeraʻ | H2233 | HR/Ncmsc/Sp2ms | - |
| 23 | אֶתְּנֶֽנָּה | נָתַן | nâthan | H5414 | HVqi1cs/Sp3fs | - |

The six exact OSHB tokens with no stored `study_word_alignment` rows are positions 3, 7, 8, 10, 14, and 16. They remain source tokens and have no KJV alignment. Position 9 has five stored KJV words (`hence`, `thou`, `and`, `the`, `people`) under `STRONG_NUMBER_AND_VERSE_ORDER`. This suspicious phrase mapping remains separately visible as alignment evidence; it is not used as the token gloss.

### John 3:16 — complete Greek source tokens

There are 26 STEPBible_TAGNT tokens in contiguous `word_position` order. The recorded gloss and original token remain intact even where a KJV link is absent or mismatched.

| Pos. | Surface token | Lemma | Transliteration | Strong | Morphology | Source gloss |
|---:|---|---|---|---|---|---|
| 1 | οὕτως | οὕτω, οὕτως | houtōs | G3779 | ADV | Thus |
| 2 | γὰρ | γάρ | gar | G1063 | CONJ | for |
| 3 | ἠγάπησεν | ἀγαπάω | ēgapēsen | G25 | V-AAI-3S | loved |
| 4 | ὁ | ὁ | ho | G3588 | T-NSM | \<the> |
| 5 | θεὸς | θεός | theos | G2316 | N-NSM-T | God |
| 6 | τὸν | ὁ | ton | G3588 | T-ASM | the |
| 7 | κόσμον, | κόσμος | kosmon | G2889 | N-ASM | world, |
| 8 | ὥστε | ὥστε | hōste | G5620 | CONJ | that |
| 9 | τὸν | ὁ | ton | G3588 | T-ASM | the |
| 10 | υἱὸν | υἱός | huion | G5207 | N-ASM | Son |
| 11 | αὐτοῦ | αὐτός | autou | G846 | P-GSM | of him |
| 12 | τὸν | ὁ | ton | G3588 | T-ASM | the |
| 13 | μονογενῆ | μονογενής | monogenē | G3439 | A-ASM | only begotten |
| 14 | ἔδωκεν, | δίδωμι | edōken | G1325 | V-AAI-3S | He gave, |
| 15 | ἵνα | ἵνα | ina | G2443 | CONJ | so that |
| 16 | πᾶς | πᾶς | pas | G3956 | A-NSM | everyone |
| 17 | ὁ | ὁ | ho | G3588 | T-NSM | who |
| 18 | πιστεύων | πιστεύω | pisteuōn | G4100 | V-PAP-NSM | is believing |
| 19 | εἰς | εἰς | eis | G1519 | PREP | in |
| 20 | αὐτὸν | αὐτός | auton | G846 | P-ASM | Him |
| 21 | μὴ | μή | mē | G3361 | PRT-N | not |
| 22 | ἀπόληται | ἀπολλύω | apolētai | G622 | V-2AMS-3S | may perish |
| 23 | ἀλλ᾽ | ἀλλά | all᾽ | G235 | CONJ | but |
| 24 | ἔχῃ | ἔχω | echē | G2192 | V-PAS-3S | may have |
| 25 | ζωὴν | ζωή | zōēn | G2222 | N-ASF | life |
| 26 | αἰώνιον. | αἰώνιος | aiōnion | G166 | A-ASF | eternal. |

## Appendix A — all tables and views

Row counts are live counts from the configured asset. `COLUMNS` lists actual `PRAGMA table_info` columns with declared types, `NOT NULL`, primary-key ordinal, and FTS hidden markers where applicable. `FK` lists declared relationships; an empty referenced column means the FK uses the referenced table's primary key. `INDEX` lists index names, uniqueness, and indexed columns. FTS5 shadow tables are listed because they are real SQLite tables but are implementation-support objects rather than independent application datasets.

```text
table|android_metadata|rows=1|COLUMNS: locale TEXT|FK: |INDEX: 
table|bible_fts|rows=31102|COLUMNS: text_id ; verse_id ; book_name ; testament ; chapter_number ; verse_number ; text ; bible_fts  HIDDEN1; rank  HIDDEN1|FK: |INDEX: 
table|bible_fts_config|rows=1|COLUMNS: k  NOT NULL PK1; v |FK: |INDEX: sqlite_autoindex_bible_fts_config_1 UNIQUE(k)
table|bible_fts_content|rows=
The persisted corrected-alignment layer has no KJV link for token 4 `ὁ`; token 9 `τὸν` links to `God`; and token 17 `ὁ` links to `Son`. The source glosses remain `<the>`, `the`, and `who`, respectively. Those KJV words are independently retained as questionable comparison relationships, not substituted for the source gloss.

### Romans 10:9 — complete Greek source tokens

There are 21 complete Greek tokens with contiguous `word_position` values. The native `source_position` field has gaps because it retains positions from the source sequence while selecting the stored edition variant; the application ordering uses `word_position`.

| Pos. | Source pos. | Surface token | Lemma | Transliteration | Strong | Morphology | Source gloss |
|---:|---:|---|---|---|---|---|---|
| 1 | 1 | ὅτι | ὅτι | hoti | G3754 (ext. G3754H) | CONJ | for |
| 2 | 2 | ἐὰν | ἐάν | ean | G1437 | COND | if |
| 3 | 3 | ὁμολογήσῃς | ὁμολογέω | homologēsēs | G3670 | V-AAS-2S | you shall confess |
| 4 | 6 | ἐν | ἐν | en | G1722 | PREP | with |
| 5 | 7 | τῷ | ὁ | tō | G3588 | T-DSN | the |
| 6 | 8 | στόματί | στόμα | stomati | G4750 | N-DSN | mouth |
| 7 | 9 | σου | σύ | sou | G4771 | P-2GS | of you |
| 8 | 13 | καὶ | καί | kai | G2532 | CONJ | and |
| 9 | 14 | πιστεύσῃς | πιστεύω | pisteusēs | G4100 | V-AAS-2S | may believe |
| 10 | 15 | ἐν | ἐν | en | G1722 | PREP | in |
| 11 | 16 | τῇ | ὁ | tē | G3588 | T-DSF | the |
| 12 | 17 | καρδίᾳ | καρδία | kardia | G2588 | N-DSF | heart |
| 13 | 18 | σου | σύ | sou | G4771 | P-2GS | of you |
| 14 | 19 | ὅτι | ὅτι | hoti | G3754 (ext. G3754G) | CONJ | that |
| 15 | 20 | ὁ | ὁ | ho | G3588 | T-NSM | \<the> |
| 16 | 21 | θεὸς | θεός | theos | G2316 | N-NSM-T | God |
| 17 | 22 | αὐτὸν | αὐτός | auton | G846 | P-ASM | Him |
| 18 | 23 | ἤγειρεν | ἐγείρω | ēgeiren | G1453 | V-AAI-3S | raised |
| 19 | 24 | ἐκ | ἐκ | ek | G1537 | PREP | out from |
| 20 | 25 | νεκρῶν, | νεκρός | nekrōn | G3498 | A-GPM | [the] dead, |
| 21 | 26 | σωθήσῃ· | σῴζω | sōthēsē | G4982 | V-FPI-2S | you will be saved; |

Each token retains one ordered Strong tag in this passage. The schema also permits multiple tags per Greek token; the repository reads them from `study_greek_word_strong_complete` ordered by `tag_order`. The data and mapping for these samples are proven against the bundled asset, not against an external scholarly alignment reference.

## Application integration and behavior

| Concern | Observed implementation |
|---|---|
| Database access | `AppConfig.databaseAsset` names the bundled asset. `EdenDatabaseService` copies if absent and opens the runtime copy read-only. The provider shares this service with the Bible, search, and research repositories. |
| Bible text | `BibleRepository` joins `book`, `chapter`, `verse`, `bible_text`, and the selected translation. The asset contains one KJV translation. |
| Search | `BibleSearchRepository` detects the normalized schema, parses references, and queries `bible_fts` for text search, with a `LIKE` fallback on FTS errors. |
| Interlinear rows | `BibleResearchRepository.loadInterlinearChapter` queries exact Hebrew/Aramaic records from `original_word_occurrence` with `study_word_alignment`; Greek records come from `study_greek_word_complete` with `study_kjv_greek_alignment_corrected`. Both paths left-join alignment rows, so a missing English link does not remove a source token. |
| Hebrew fallback | A legacy `LEXEME_FALLBACK_NOT_EXACT_TOKEN` row is suppressed when an exact row exists for the same verse, language, and position. Exact OSHB rows remain even with no English gloss or KJV link. |
| Gloss selection | Greek `g.gloss` maps to the separate `originalLanguageGloss` field. Alignment `kjv_word` values are accumulated in `BibleWordAlignmentEvidence`; they do not overwrite that field. Missing/blank original glosses render `-` in the interlinear column. |
| Source order | Rows are ordered and then sorted by verse, language, and stored `word_position`; positions are not built from KJV order. Hebrew/Aramaic and Greek tokens are retained as source records. |
| Strong references | Greek Strong tags are read from `study_greek_word_strong_complete` in `tag_order`, supporting multiple references per token. The word-study detail flow queries Strong/lexicon data. |
| Morphology / lemma | Morphology code, lemma, transliteration, source reference, edition marker, and source metadata are separate fields on the word model. The word-study view exposes stored and decoded morphology where the code dictionary provides a description. |
| KJV comparison | Alignment evidence carries its method, confidence, source/version/license, and linked KJV words independently. Missing/unlinked KJV words are separately queried. Stored confidence and provenance are not validation. |
| UI | `BibleReaderScreen` requests chapter interlinear data when enabled, renders the source gloss with `-` fallback, shows morphology and token text, and routes source-word/Strong taps into the existing word-study detail sheet. |
| User data | Bookmarks, highlights, notes, and reading state use the separate writable user database; they are not stored in the canonical Bible asset. |

This inspection verifies the SQL, model, and UI code paths. The current task did not run a visual/manual screen session on a device, so exact rendered appearance across platforms remains unverified.

## 24-feature capability matrix

“Database evidence” records what exists in this asset; “application status” reflects inspected code rather than a promise of accuracy. Populated or linked rows alone do not prove scholarly correctness or license rights.

| # | Capability | Database evidence | Application status |
|---:|---|---|---|
| 1 | Canon and books | 1 canon, 66 books | Implemented; structural counts verified |
| 2 | KJV text | 31,102 verse/text rows, one KJV translation | Implemented; completeness checked structurally |
| 3 | Daily Scripture | KJV data available | Repository query implemented |
| 4 | Book/chapter lookup | 1,189 chapters | Implemented; repository ordering behavior is a separate concern |
| 5 | Reference search | Normalized book/chapter/verse relations | Implemented |
| 6 | Full-text search | `bible_fts` has 31,102 indexed rows | Implemented; no UI/performance benchmark in this audit |
| 7 | Word occurrence index | 790,612 English `word_occurrence` rows | Present; used for alignments and search |
| 8 | Sentence segmentation | 35,101 `sentence` rows and FTS index | Data present; separate sentence UI not established here |
| 9 | Hebrew source text/tokens | OSHB source records; 304,400 exact tokens plus 227,196 legacy records | Research/interlinear query implemented; exact tokens retain `-` gloss |
| 10 | Greek source text/tokens | UGNT plus 135,438 complete STEPBible tokens | Research/interlinear query implemented |
| 11 | Aramaic source tokens | No Aramaic word-occurrence rows found | Incomplete; morphology code dictionary is not token coverage |
| 12 | Hebrew-to-KJV alignment | 524,135 stored relations | Implemented as evidence; correctness unverified |
| 13 | Greek-to-KJV alignment | 172,002 stored relations | Implemented as evidence; problematic examples found |
| 14 | Greek token gloss | 135,438 nonblank `study_greek_word_complete.gloss` rows | Implemented separately from KJV words; sample-backed |
| 15 | Hebrew contextual token gloss | Exact OSHB gloss field is empty; legacy phrases are non-exact | Incomplete; no reliable contextual source established |
| 16 | Strong catalog | 19,521 `study_strongs`; 14,197 `strong_entry` | Search/detail code exists; source rights and accuracy need separate verification |
| 17 | Strong occurrences | 374,069 study occurrences; 318,993 KJV strong links | Data present; not proof of token mapping accuracy |
| 18 | Hebrew/Aramaic morphology | Morphology records/codes and exact OSHB tags are populated | Research display implemented; Aramaic token coverage absent |
| 19 | Greek morphology | 135,679 morphology components; Greek codes on complete tokens | Research/detail display implemented |
| 20 | Hebrew lexicon | 11,845 legacy dictionary entries | Research query implemented; dictionary content is not contextual gloss |
| 21 | Greek lexicon | 10,965 STEPBible detail rows | Research query implemented; one missing brief gloss |
| 22 | Cross references | 341,382 imported OpenBible TSK + 310,487 Eden-derived Strong-overlap records | Research query implemented; derived rows must remain labeled |
| 23 | Topics and geography | 10 topics / 4,781 associations; 40 places / 10,354 links | Research query paths exist; source/match confidence is not independent validation |
| 24 | Study notes and personal state | 6,959 bundled verse notes; separate user DB; canonical reading plans, bookmarks, highlights, notes, prayer tables empty | Bundled notes and user-study repositories exist; canonical empty tables do not provide those features' content |

## Provenance and licensing inventory

The 15 `research_source` records are catalog declarations. `source_file` records are a separate legacy import-provenance table. It has seven rows; paths are absolute historical workstation paths and are intentionally not reproduced here. Several file rows declare `LICENSE UNKNOWN - VERIFY BEFORE REDISTRIBUTION`, even when a related source catalog row states a license. Current STEPBible layers are declared in `research_source` but have no matching archive hash in `source_file`.

| Source ID | Short name | Declared data/license |
|---:|---|---|
| 1 | KJV | Bible text; Public Domain declared, but source-file license is unknown |
| 2 | OSHB | Hebrew/Aramaic text and morphology; text Public Domain, annotations CC BY 4.0 |
| 3 | UGNT | Greek text/morphology; CC BY-SA 4.0 |
| 4 | OPENBIBLE_XREF | Cross-reference data; CC BY |
| 5 | OPENBIBLE_GEO | Geography; CC BY 4.0, with OpenStreetMap ODbL portions |
| 6 | DERIVED_EDEN | Derived indexes/relationships |
| 7 | OSHB_2_2 | WLC-based Hebrew/Aramaic; text Public Domain, annotations CC BY 4.0 |
| 8 | OPENBIBLE_XREF_2026 | OpenBible cross references; CC BY 4.0 |
| 9 | STEPBible TVTMS | Versification resource; CC BY 4.0 |
| 10 | Matthew Henry Complete | External historical commentary link; declared public domain |
| 11 | Barnes Notes | External historical commentary link; declared public domain |
| 12 | Precept Austin | Copyrighted material; link only |
| 13 | STEPBible_TAGNT | Greek NT text/morphological tagging; CC BY 4.0 |
| 14 | STEPBible_TBESG | Greek brief lexicon; CC BY 4.0 |
| 15 | STEPBible_TEGMC | Greek morphology descriptions; CC BY 4.0 |

The seven `source_file` filenames are `bible_kjv_export_clean.csv`, `HebrewStrong.xml`, `strongsgreek.xml`, `BrownDriverBriggs.xml`, `greek_lexicon_structured.json`, `OSHB-v.2.2.zip`, and `cross-references.zip`. The first five are marked `LICENSE UNKNOWN - VERIFY BEFORE REDISTRIBUTION`; the OSHB archive says Hebrew text Public Domain / annotations CC BY 4.0; the cross-reference archive says CC BY 4.0. The KJV `translation`/`research_source` record declares Public Domain while its imported file record says license unknown. These conflicts require legal/source review; this report does not make a legal determination.

The database contains 5 import events and one completed import run with script name `build_canonical_database.py`; those events cover older Bible/Strong/lexicon imports. The event table does not document the generation of the two current alignment layers or the complete STEPBible Greek token import. `research_attribution` has 7 rows and is not a complete per-record lineage ledger.

## Test evidence and exact outcomes

### Commands run for this audit

| Command | Actual result | What it proves / does not prove |
|---|---|---|
| `flutter test test/unit/bible_research_database_inventory_test.dart` | Exit 0; 1 test passed | Opens the bundled asset read-only; checks schema-object presence, minimum population thresholds, and that Greek lexicon license rows include CC BY 4.0. It does not assert foreign-key relationships, passage tokens, alignment correctness, or UI appearance. |
| `flutter test test/widget/bible_reader_search_test.dart --plain-name 'Study Mode keeps the KJV visible and opens word study details'` | Exit 0; 1 widget test passed | Checks widget text/behavior for KJV visibility, source gloss, `-`, separate KJV-link text, unlinked English words, and opening word-study details. Its repository is fake data; it does not prove production database alignment or pixel-level appearance. |
| Read-only Dart SQLite inventory and passage queries (`eden_audit_queries.dart`, `eden_audit_targeted.dart`, `eden_strong_tags.dart`, in `%TEMP%`) | Completed successfully except for two corrected query drafts; final queries returned rows | Direct SQL evidence reported in this document. The drafts failed on invalid column names in the audit query, not on the database; corrected read-only queries succeeded. |
| `Get-FileHash ... -Algorithm SHA256` for both database files | Completed; hashes and sizes above | Confirms asset and root-level database are different files. |
| `PRAGMA integrity_check` / `PRAGMA foreign_key_check` on the configured asset | `ok` / zero rows | Confirms SQLite structural integrity and no reported FK violations for the queried asset. |

### Word-level alignment and John 3:16 coverage

The repository test file `test/unit/bible_repository_test.dart` contains a production-asset interlinear test, **“interlinear data preserves source order, status, and many-to-many links.”** It explicitly loads Genesis 1, John 3, Exodus 33, Romans 10, and Matthew 2; verifies the John 3:16 `loved` token's gloss/transliteration/lemma/morphology, all 26 token positions, and the distinct gloss/alignment behavior for tokens 4, 9, and 17. It also checks Exodus's 23 positions and six unlinked tokens, Romans's 21 ordered/nonblank-gloss tokens, and a multi-Strong Greek token.

That is a real SQLite-backed repository test, not only a fake. The exact command `flutter test test/unit/bible_repository_test.dart --plain-name 'interlinear data preserves source order, status, and many-to-many links'` completed with exit 0; **1 test passed** after 1 minute 12 seconds. The separately run database inventory test did not test John 3:16. The widget command above verifies visible widget text and actions with fake repository records; no visual-device or screenshot test was run in this audit.

The three evidence types therefore remain distinct:

1. **Database relationships:** the live SQL checks found alignment rows point to existing tokens/English words; this only proves referential presence.
2. **UI appearance:** source inspection shows the UI renders gloss or `-`; the inventory test does not verify pixels or a running screen.
3. **Actual word-level alignment:** the repository integration test asserts order and selected token-level records against the bundled asset, including John 3:16. It does not certify every relation in the 696,137 alignment rows or their scholarly correctness.

## Requirement-by-requirement status

| Requirement | Status | Evidence / limit |
|---|---|---|
| Identify the configured Bible asset and query it | **VERIFIED** | Manifest/AppConfig select the packaged `.db`; SQLite opened read-only and direct SQL returned actual records. |
| Establish SQLite integrity without inferring corruption from Python errors | **VERIFIED** | Header is SQLite; live integrity is `ok`; prior Python failures are not corruption evidence. This shell lacks a `python` command. |
| Prove the installed production runtime copy is identical | **BLOCKED** | No deployed device/runtime database was available; code does not hash an existing runtime copy. |
| Prove Bible structure is complete for the measured KJV model | **VERIFIED** | 66 books, 1,189 chapters, 31,102 verse/text rows, zero tested duplicates/gaps/blank or missing text rows. Independent whole-text comparison was not performed. |
| Prove all Greek source glosses survive separately from KJV links | **VERIFIED** for sampled records; **IMPLEMENTED BUT UNVERIFIED** corpus-wide behavior | Direct John 3:16 and Romans 10:9 data, source order, and code/model separation are established. Only selected passage relationships are asserted by the integration test. |
| Prove Hebrew tokens retain positions when contextual gloss is missing | **VERIFIED** for Exodus 33:1 | Exact OSHB rows 1–23 have no contextual gloss; direct query and repository test preserve all 23, with six no-link tokens. The UI code maps null/blank gloss to `-`. |
| Provide verified Hebrew/Aramaic contextual glosses | **INCOMPLETE** | No reliable exact-token contextual gloss field/dataset was found; legacy phrases are not exact-token glosses, and no Aramaic token rows were found. |
| Prove all Hebrew and Greek KJV relationships are correct | **INCOMPLETE** | Methods/confidences are not independent validation; John 3:16 and Exodus 33:1 show questionable mappings. |
| Verify source provenance and redistribution rights for every dataset | **INCOMPLETE** | Catalog declarations conflict with some source-file license statuses; current Greek source archive hashes/import events are absent. |
| Verify source-position order and token fields for representative passages | **VERIFIED** for Exodus 33:1, John 3:16, and Romans 10:9 | Live asset rows are contiguous in `word_position`, with token-associated Strong/morphology/transliteration/gloss; integration test asserts sample behavior. |
| Verify Strong popup and rendered morphology/gloss on a device | **IMPLEMENTED BUT UNVERIFIED** | Code path and widget tests exist; no device/visual session was run here. |
| Verify all 24 capability areas at product/quality level | **IMPLEMENTED BUT UNVERIFIED** / **INCOMPLETE** as listed in matrix | Data and code paths differ by feature; e.g. Aramaic tokens, Hebrew context glosses, and canonical personal-study tables are absent/empty. |
31102|COLUMNS: id INTEGER PK1; c0 ; c1 ; c2 ; c3 ; c4 ; c5 ; c6 |FK: |INDEX: 
table|bible_fts_data|rows=949|COLUMNS: id INTEGER PK1; block BLOB|FK: |INDEX: 
table|bible_fts_docsize|rows=31102|COLUMNS: id INTEGER PK1; sz BLOB|FK: |INDEX: 
table|bible_fts_idx|rows=1101|COLUMNS: segid  NOT NULL PK1; term  NOT NULL PK2; pgno |FK: |INDEX: sqlite_autoindex_bible_fts_idx_1 UNIQUE(segid,term)
table|bible_place|rows=40|COLUMNS: place_id INTEGER PK1; name TEXT NOT NULL; alternate_names TEXT; place_type TEXT NOT NULL; latitude REAL; longitude REAL; coordinate_precision_m REAL; coordinate_status TEXT NOT NULL; description TEXT; source_id INTEGER|FK: source_id->research_source.source_id|INDEX: sqlite_autoindex_bible_place_1 UNIQUE(name)
table|bible_strong_link|rows=318993|COLUMNS: link_id INTEGER PK1; text_id INTEGER; strong_number TEXT; source_id INTEGER; import_run_id INTEGER; verification_status TEXT|FK: import_run_id->import_run.; source_id->source_file.; text_id->bible_text.|INDEX: idx_strong_link_text(text_id,strong_number); idx_bible_strong_link_number(strong_number); idx_bible_strong_link_text(text_id); sqlite_autoindex_bible_strong_link_1 UNIQUE(text_id,strong_number)
table|bible_text|rows=31102|COLUMNS: text_id INTEGER PK1; verse_id INTEGER; translation_id INTEGER; text TEXT; strongs TEXT; verification_status TEXT; source_id INTEGER; import_run_id INTEGER; original_record_id TEXT|FK: import_run_id->import_run.; source_id->source_file.; translation_id->translation.; verse_id->verse.|INDEX: idx_bible_text_verse_translation(verse_id,translation_id); idx_bible_text_source(source_id); idx_bible_reference(translation_id,verse_id); sqlite_autoindex_bible_text_1 UNIQUE(verse_id,translation_id)
table|book|rows=66|COLUMNS: book_id INTEGER PK1; canon_id INTEGER; canonical_order INTEGER; osis_id TEXT; name TEXT; testament TEXT; osis_code TEXT|FK: canon_id->canon.|INDEX: sqlite_autoindex_book_2 UNIQUE(name); sqlite_autoindex_book_1 UNIQUE(osis_id)
table|canon|rows=1|COLUMNS: canon_id INTEGER PK1; name TEXT; description TEXT|FK: |INDEX: sqlite_autoindex_canon_1 UNIQUE(name)
table|chapter|rows=1189|COLUMNS: chapter_id INTEGER PK1; book_id INTEGER; chapter_number INTEGER|FK: book_id->book.|INDEX: idx_chapter_book_number(book_id,chapter_number); sqlite_autoindex_chapter_1 UNIQUE(book_id,chapter_number)
table|import_event|rows=5|COLUMNS: event_id INTEGER PK1; source_id INTEGER; import_run_id INTEGER; category TEXT; attempted INTEGER; imported INTEGER; rejected INTEGER; status TEXT|FK: import_run_id->import_run.; source_id->source_file.|INDEX: 
table|import_run|rows=1|COLUMNS: run_id INTEGER PK1; started_at TEXT; completed_at TEXT; status TEXT; script TEXT|FK: |INDEX: 
table|lexicon_entry|rows=11847|COLUMNS: lexicon_entry_id INTEGER PK1; language TEXT; lemma TEXT; transliteration TEXT; definition TEXT; scripture_references TEXT; raw_text TEXT; source_id INTEGER; import_run_id INTEGER; original_record_id TEXT; verification_status TEXT|FK: import_run_id->import_run.; source_id->source_file.|INDEX: idx_lexicon_language_lemma(language,lemma); idx_lexicon_lemma(lemma)
table|metadata|rows=58|COLUMNS: key TEXT PK1; value TEXT NOT NULL|FK: |INDEX: sqlite_autoindex_metadata_1 UNIQUE(key)
table|morphology_record|rows=8674|COLUMNS: morphology_id INTEGER PK1; language TEXT; strong_number TEXT; lemma TEXT; morphology_tag TEXT; surface_form TEXT; source_id INTEGER; import_run_id INTEGER; original_record_id TEXT; verification_status TEXT|FK: import_run_id->import_run.; source_id->source_file.|INDEX: idx_morph_strong(strong_number,language); idx_morphology_lemma(lemma); idx_morphology_strong_number(strong_number)
table|original_language_verse|rows=54113|COLUMNS: original_verse_id INTEGER PK1; verse_id INTEGER NOT NULL; language TEXT NOT NULL; source_id INTEGER NOT NULL; text TEXT NOT NULL; normalized_text TEXT; transliteration TEXT; word_count INTEGER NOT NULL; text_status TEXT NOT NULL|FK: source_id->research_source.source_id; verse_id->verse.verse_id|INDEX: sqlite_autoindex_original_language_verse_1 UNIQUE(verse_id,language,source_id)
table|original_morphology_code|rows=5130|COLUMNS: morphology_code TEXT PK1; language TEXT NOT NULL; description TEXT NOT NULL; source_id INTEGER NOT NULL; source_version TEXT NOT NULL|FK: source_id->research_source.source_id|INDEX: sqlite_autoindex_original_morphology_code_1 UNIQUE(morphology_code)
table|original_word_occurrence|rows=660250|COLUMNS: original_word_id INTEGER PK1; original_verse_id INTEGER NOT NULL; verse_id INTEGER NOT NULL; language TEXT NOT NULL; word_position INTEGER NOT NULL; surface_form TEXT NOT NULL; normalized_form TEXT; lemma TEXT; transliteration TEXT; strong_number TEXT; morphology_id INTEGER; morphology_tag TEXT; english_phrase TEXT; char_start INTEGER; char_end INTEGER; strong_link_status TEXT NOT NULL; surface_form_status TEXT NOT NULL; source_id INTEGER NOT NULL|FK: source_id->research_source.source_id; morphology_id->morphology_record.morphology_id; strong_number->study_strongs.strong_number; verse_id->verse.verse_id; original_verse_id->original_language_verse.original_verse_id|INDEX: idx_original_words_greek_verse(verse_id,language,word_position); idx_original_words_greek_strong(strong_number,verse_id); idx_ol_word_morph(morphology_id); idx_ol_word_lemma(lemma,language); idx_ol_word_strong(strong_number,language); idx_ol_word_verse_pos(verse_id,language,word_position); sqlite_autoindex_original_word_occurrence_1 UNIQUE(original_verse_id,word_position)
table|prayer_journal|rows=0|COLUMNS: prayer_id INTEGER PK1; title TEXT NOT NULL; body TEXT NOT NULL; answered INTEGER NOT NULL; created_at TEXT NOT NULL; answered_at TEXT|FK: |INDEX: 
table|reading_plan_days|rows=0|COLUMNS: plan_day_id INTEGER PK1; plan_id INTEGER NOT NULL; day_number INTEGER NOT NULL; reference_start TEXT; reference_end TEXT|FK: plan_id->reading_plans.plan_id|INDEX: sqlite_autoindex_reading_plan_days_1 UNIQUE(plan_id,day_number)
table|reading_plans|rows=0|COLUMNS: plan_id INTEGER PK1; name TEXT NOT NULL; description TEXT; created_at TEXT NOT NULL|FK: |INDEX: sqlite_autoindex_reading_plans_1 UNIQUE(name)
table|research_attribution|rows=7|COLUMNS: attribution_id INTEGER PK1; source_id INTEGER NOT NULL; component TEXT NOT NULL; attribution_text TEXT NOT NULL; license TEXT NOT NULL|FK: source_id->research_source.source_id|INDEX: sqlite_autoindex_research_attribution_1 UNIQUE(source_id,component)
table|research_cross_reference|rows=651869|COLUMNS: cross_reference_id INTEGER PK1; source_verse_id INTEGER NOT NULL; target_verse_id INTEGER NOT NULL; source_reference TEXT NOT NULL; target_reference TEXT NOT NULL; reference_type TEXT NOT NULL; strength_score REAL NOT NULL; shared_strong_count INTEGER NOT NULL; source_id INTEGER; note TEXT|FK: source_id->research_source.source_id; target_verse_id->verse.verse_id; source_verse_id->verse.verse_id|INDEX: idx_rx_target(target_verse_id); idx_rx_source(source_verse_id,strength_score); sqlite_autoindex_research_cross_reference_1 UNIQUE(source_verse_id,target_verse_id,reference_type)
table|research_data_dictionary|rows=21|COLUMNS: object_name TEXT PK1; object_type TEXT NOT NULL; purpose TEXT NOT NULL; mobile_use TEXT|FK: |INDEX: sqlite_autoindex_research_data_dictionary_1 UNIQUE(object_name)
table|research_source|rows=15|COLUMNS: source_id INTEGER PK1; short_name TEXT NOT NULL; title TEXT NOT NULL; version TEXT; language TEXT; data_type TEXT NOT NULL; license TEXT NOT NULL; attribution TEXT NOT NULL; source_url TEXT; citation TEXT; notes TEXT|FK: |INDEX: sqlite_autoindex_research_source_1 UNIQUE(short_name)
table|research_topic|rows=10|COLUMNS: topic_id INTEGER PK1; name TEXT NOT NULL; description TEXT; source_type TEXT NOT NULL; source_id INTEGER|FK: source_id->research_source.source_id|INDEX: sqlite_autoindex_research_topic_1 UNIQUE(name)
table|research_topic_verse|rows=4781|COLUMNS: topic_id INTEGER NOT NULL PK1; verse_id INTEGER NOT NULL PK2; relationship_type TEXT NOT NULL; confidence REAL NOT NULL|FK: verse_id->verse.verse_id; topic_id->research_topic.topic_id|INDEX: idx_rtv_verse(verse_id,topic_id); sqlite_autoindex_research_topic_verse_1 UNIQUE(topic_id,verse_id)
table|research_validation|rows=12|COLUMNS: validation_id INTEGER PK1; run_at TEXT NOT NULL; check_name TEXT NOT NULL; status TEXT NOT NULL; expected_count INTEGER; actual_count INTEGER; details TEXT|FK: |INDEX: 
table|sentence|rows=35101|COLUMNS: sentence_id INTEGER PK1; text_id INTEGER NOT NULL; verse_id INTEGER NOT NULL; sentence_position INTEGER NOT NULL; sentence_text TEXT NOT NULL; normalized_text TEXT NOT NULL; word_count INTEGER NOT NULL|FK: verse_id->verse.verse_id; text_id->bible_text.text_id|INDEX: idx_sentence_verse(verse_id); idx_sentence_text_position(text_id,sentence_position); sqlite_autoindex_sentence_1 UNIQUE(text_id,sentence_position)
table|sentence_fts|rows=35101|COLUMNS: sentence_id ; text_id ; verse_id ; book_name ; sentence_text ; sentence_fts  HIDDEN1; rank  HIDDEN1|FK: |INDEX: 
table|sentence_fts_config|rows=1|COLUMNS: k  NOT NULL PK1; v |FK: |INDEX: sqlite_autoindex_sentence_fts_config_1 UNIQUE(k)
table|sentence_fts_content|rows=35101|COLUMNS: id INTEGER PK1; c0 ; c1 ; c2 ; c3 ; c4 |FK: |INDEX: 
table|sentence_fts_data|rows=973|COLUMNS: id INTEGER PK1; block BLOB|FK: |INDEX: 
table|sentence_fts_docsize|rows=35101|COLUMNS: id INTEGER PK1; sz BLOB|FK: |INDEX: 
table|sentence_fts_idx|rows=1131|COLUMNS: segid  NOT NULL PK1; term  NOT NULL PK2; pgno |FK: |INDEX: sqlite_autoindex_sentence_fts_idx_1 UNIQUE(segid,term)
table|source_file|rows=7|COLUMNS: source_id INTEGER PK1; path TEXT; filename TEXT; sha256 TEXT; license_status TEXT; source_family TEXT; notes TEXT|FK: |INDEX: sqlite_autoindex_source_file_1 UNIQUE(path)
table|strong_entry|rows=14197|COLUMNS: strong_entry_id INTEGER PK1; strong_number TEXT; language TEXT; lemma TEXT; transliteration TEXT; pronunciation TEXT; definition TEXT; derivation TEXT; source_id INTEGER; import_run_id INTEGER; original_record_id TEXT; verification_status TEXT|FK: import_run_id->import_run.; source_id->source_file.|INDEX: idx_strong_language_number(language,strong_number); idx_strong_number(strong_number); sqlite_autoindex_strong_entry_1 UNIQUE(strong_number,language,source_id)
table|study_bookmarks|rows=0|COLUMNS: bookmark_id INTEGER PK1; verse_id INTEGER; label TEXT; created_at TEXT NOT NULL|FK: verse_id->verse.verse_id|INDEX: 
table|study_cross_references|rows=341382|COLUMNS: cross_reference_id INTEGER PK1; verse_id INTEGER NOT NULL; target_osis_ref TEXT NOT NULL; target_reference TEXT; reference_type TEXT; note TEXT|FK: verse_id->verse.verse_id|INDEX: idx_scxref_verse(verse_id)
table|study_greek_morphology_component_complete|rows=135679|COLUMNS: greek_word_id INTEGER NOT NULL PK1; morphology_code TEXT NOT NULL PK2; component_order INTEGER NOT NULL; source_id INTEGER NOT NULL PK3|FK: source_id->research_source.source_id; greek_word_id->study_greek_word_complete.greek_word_id|INDEX: sqlite_autoindex_study_greek_morphology_component_complete_1 UNIQUE(greek_word_id,morphology_code,source_id)
table|study_greek_verse_complete|rows=7958|COLUMNS: source_reference TEXT PK1; kjv_reference TEXT NOT NULL; kjv_verse_id INTEGER; text TEXT NOT NULL; token_count INTEGER NOT NULL; edition TEXT NOT NULL; source_id INTEGER NOT NULL; mapping_note TEXT NOT NULL|FK: source_id->research_source.source_id; kjv_verse_id->verse.verse_id|INDEX: sqlite_autoindex_study_greek_verse_complete_1 UNIQUE(source_reference)
table|study_greek_verse_map|rows=7958|COLUMNS: greek_source_reference TEXT PK1; kjv_reference TEXT NOT NULL; kjv_verse_id INTEGER; mapping_method TEXT NOT NULL; source_id INTEGER NOT NULL|FK: source_id->research_source.source_id; kjv_verse_id->verse.verse_id|INDEX: sqlite_autoindex_study_greek_verse_map_1 UNIQUE(greek_source_reference)
table|study_greek_word_complete|rows=135438|COLUMNS: greek_word_id INTEGER PK1; source_reference TEXT NOT NULL; book_order INTEGER NOT NULL; source_chapter INTEGER NOT NULL; source_verse INTEGER NOT NULL; word_position INTEGER NOT NULL; source_position INTEGER NOT NULL; surface_form TEXT NOT NULL; normalized_form TEXT NOT NULL; lemma TEXT; transliteration TEXT; strong_number TEXT; extended_strong_number TEXT; source_grammar TEXT; morphology_code TEXT; gloss TEXT; edition_marker TEXT NOT NULL; kjv_verse_id INTEGER; source_id INTEGER NOT NULL|FK: source_id->research_source.source_id; kjv_verse_id->verse.verse_id; source_reference->study_greek_verse_complete.source_reference|INDEX: idx_greek_complete_word_ref(source_reference,word_position); idx_greek_complete_word_strong(strong_number,kjv_verse_id); sqlite_autoindex_study_greek_word_complete_1 UNIQUE(source_reference,word_position,source_id)
table|study_greek_word_strong_complete|rows=135683|COLUMNS: greek_word_id INTEGER NOT NULL PK1; strong_number TEXT NOT NULL PK2; tag_order INTEGER NOT NULL; raw_strong_tag TEXT; source_id INTEGER NOT NULL PK3|FK: source_id->research_source.source_id; greek_word_id->study_greek_word_complete.greek_word_id|INDEX: sqlite_autoindex_study_greek_word_strong_complete_1 UNIQUE(greek_word_id,strong_number,source_id)
table|study_highlights|rows=0|COLUMNS: highlight_id INTEGER PK1; verse_id INTEGER NOT NULL; color TEXT NOT NULL; selected_text TEXT; start_offset INTEGER; end_offset INTEGER; created_at TEXT NOT NULL|FK: verse_id->verse.verse_id|INDEX: 
table|study_kjv_greek_alignment_corrected|rows=172002|COLUMNS: alignment_id INTEGER PK1; verse_id INTEGER NOT NULL; text_id INTEGER NOT NULL; english_word_occurrence_id INTEGER NOT NULL; greek_word_id INTEGER NOT NULL; strong_number TEXT NOT NULL; alignment_method TEXT NOT NULL; confidence REAL NOT NULL; source_id INTEGER NOT NULL|FK: source_id->research_source.source_id; greek_word_id->study_greek_word_complete.greek_word_id; english_word_occurrence_id->word_occurrence.occurrence_id; text_id->bible_text.text_id; verse_id->verse.verse_id|INDEX: idx_kjv_greek_alignment_corrected_verse(verse_id); sqlite_autoindex_study_kjv_greek_alignment_corrected_1 UNIQUE(english_word_occurrence_id,greek_word_id,strong_number,source_id)
table|study_lexicon_detail|rows=10965|COLUMNS: lexicon_detail_id INTEGER PK1; strong_number TEXT NOT NULL; entry_code TEXT NOT NULL; lemma TEXT; transliteration TEXT; lexical_category TEXT; brief_gloss TEXT; full_definition TEXT NOT NULL; source_id INTEGER NOT NULL; license TEXT NOT NULL|FK: source_id->research_source.source_id|INDEX: idx_study_lexicon_strong(strong_number); sqlite_autoindex_study_lexicon_detail_1 UNIQUE(strong_number,entry_code,source_id)
table|study_notes|rows=0|COLUMNS: study_note_id INTEGER PK1; verse_id INTEGER; title TEXT; body TEXT NOT NULL; created_at TEXT NOT NULL; updated_at TEXT NOT NULL|FK: verse_id->verse.verse_id|INDEX: 
table|study_resource_link|rows=2522|COLUMNS: resource_link_id INTEGER PK1; book_id INTEGER NOT NULL; chapter_number INTEGER; source_id INTEGER NOT NULL; url TEXT NOT NULL; link_title TEXT NOT NULL; resource_kind TEXT NOT NULL; access_mode TEXT NOT NULL; notes TEXT|FK: source_id->research_source.source_id; book_id->book.book_id|INDEX: sqlite_autoindex_study_resource_link_1 UNIQUE(book_id,chapter_number,source_id)
table|study_strong_occurrence|rows=374069|COLUMNS: occurrence_id INTEGER PK1; text_id INTEGER NOT NULL; verse_id INTEGER NOT NULL; occurrence_index INTEGER NOT NULL; strong_number TEXT NOT NULL; language TEXT NOT NULL; english_phrase TEXT NOT NULL; original_lemma TEXT; morphology TEXT; source_position TEXT; split_type TEXT; char_start INTEGER; char_end INTEGER; word_position_start INTEGER; word_position_end INTEGER|FK: strong_number->study_strongs.strong_number; verse_id->verse.verse_id; text_id->bible_text.text_id|INDEX: idx_strong_occ_strong(strong_number,verse_id); idx_strong_occ_verse_pos(verse_id,occurrence_index); idx_stso_lang(language); idx_stso_strong(strong_number); idx_stso_verse(verse_id,occurrence_index); idx_stso_text(text_id,occurrence_index)
table|study_strong_search|rows=374069|COLUMNS: strong_number ; english_phrase ; original_lemma ; morphology ; study_strong_search  HIDDEN1; rank  HIDDEN1|FK: |INDEX: 
table|study_strong_search_config|rows=1|COLUMNS: k  NOT NULL PK1; v |FK: |INDEX: sqlite_autoindex_study_strong_search_config_1 UNIQUE(k)
table|study_strong_search_data|rows=1830|COLUMNS: id INTEGER PK1; block BLOB|FK: |INDEX: 
table|study_strong_search_docsize|rows=374069|COLUMNS: id INTEGER PK1; sz BLOB|FK: |INDEX: 
table|study_strong_search_idx|rows=1126|COLUMNS: segid  NOT NULL PK1; term  NOT NULL PK2; pgno |FK: |INDEX: sqlite_autoindex_study_strong_search_idx_1 UNIQUE(segid,term)
table|study_strongs|rows=19521|COLUMNS: strong_number TEXT PK1; language TEXT NOT NULL; numeric_number INTEGER NOT NULL; occurrence_count INTEGER NOT NULL; original_lemma_forms TEXT; definition TEXT; transliteration TEXT; pronunciation TEXT; derivation TEXT; source_entry_id INTEGER|FK: |INDEX: sqlite_autoindex_study_strongs_1 UNIQUE(strong_number)
table|study_verse_notes|rows=6959|COLUMNS: note_id INTEGER PK1; verse_id INTEGER NOT NULL; note_type TEXT; catch_word TEXT; note_text TEXT NOT NULL; source_note_id INTEGER|FK: verse_id->verse.verse_id|INDEX: idx_stvn_verse(verse_id)
table|study_verse_versification_map|rows=8820|COLUMNS: source_reference TEXT NOT NULL PK1; target_osis_reference TEXT NOT NULL PK2; target_verse_id INTEGER; mapping_type TEXT NOT NULL; source_id INTEGER NOT NULL|FK: source_id->research_source.source_id; target_verse_id->verse.verse_id|INDEX: sqlite_autoindex_study_verse_versification_map_1 UNIQUE(source_reference,target_osis_reference)
table|study_word_alignment|rows=524135|COLUMNS: alignment_id INTEGER PK1; verse_id INTEGER NOT NULL; text_id INTEGER NOT NULL; english_word_occurrence_id INTEGER NOT NULL; original_word_id INTEGER NOT NULL; strong_number TEXT; alignment_method TEXT NOT NULL; confidence REAL NOT NULL; source_id INTEGER NOT NULL|FK: source_id->research_source.source_id; original_word_id->original_word_occurrence.original_word_id; english_word_occurrence_id->word_occurrence.occurrence_id; text_id->bible_text.text_id; verse_id->verse.verse_id|INDEX: idx_study_word_alignment_original(original_word_id); idx_study_word_alignment_english(english_word_occurrence_id); idx_study_word_alignment_verse(verse_id); sqlite_autoindex_study_word_alignment_1 UNIQUE(english_word_occurrence_id,original_word_id,source_id)
table|translation|rows=1|COLUMNS: translation_id INTEGER PK1; name TEXT; language TEXT; edition TEXT; status TEXT; source_id INTEGER|FK: source_id->source_file.|INDEX: sqlite_autoindex_translation_1 UNIQUE(name)
table|unresolved_record|rows=0|COLUMNS: unresolved_id INTEGER PK1; source_id INTEGER; import_run_id INTEGER; original_record_id TEXT; category TEXT; reason TEXT; raw_text TEXT; status TEXT|FK: import_run_id->import_run.; source_id->source_file.|INDEX: 
table|verse|rows=31102|COLUMNS: verse_id INTEGER PK1; chapter_id INTEGER; verse_number INTEGER|FK: chapter_id->chapter.|INDEX: idx_verse_chapter_number(chapter_id,verse_number); sqlite_autoindex_verse_1 UNIQUE(chapter_id,verse_number)
table|verse_place|rows=10354|COLUMNS: verse_place_id INTEGER PK1; verse_id INTEGER NOT NULL; place_id INTEGER NOT NULL; match_text TEXT; match_method TEXT NOT NULL; confidence REAL NOT NULL; note TEXT|FK: place_id->bible_place.place_id; verse_id->verse.verse_id|INDEX: idx_vp_place(place_id,verse_id); sqlite_autoindex_verse_place_1 UNIQUE(verse_id,place_id,match_method)
table|word_occurrence|rows=790612|COLUMNS: occurrence_id INTEGER PK1; text_id INTEGER NOT NULL; verse_id INTEGER NOT NULL; word_position INTEGER NOT NULL; surface_form TEXT NOT NULL; normalized_word TEXT NOT NULL; normalized_word_no_possessive TEXT; char_start INTEGER; char_end INTEGER|FK: verse_id->verse.verse_id; text_id->bible_text.text_id|INDEX: idx_word_occ_normalized(normalized_word,verse_id); idx_word_occurrence_text_position(text_id,word_position); idx_word_occurrence_word_verse(normalized_word,verse_id); idx_word_occurrence_word_text(normalized_word,text_id); sqlite_autoindex_word_occurrence_1 UNIQUE(text_id,word_position)
view|study_greek_word_lookup|rows=142719|COLUMNS: greek_word_id INTEGER; source_reference TEXT; word_position INTEGER; surface_form TEXT; lemma TEXT; transliteration TEXT; strong_number TEXT; extended_strong_number TEXT; morphology_code TEXT; morphology_description TEXT; gloss TEXT; entry_code TEXT; lexical_category TEXT; brief_gloss TEXT; full_definition TEXT|FK: |INDEX: 
view|study_nt_greek_interlinear|rows=172002|COLUMNS: verse_id INTEGER; book TEXT; chapter_number INTEGER; verse_number INTEGER; english_word_occurrence_id INTEGER; kjv_english_word TEXT; greek_word_id INTEGER; greek_source_reference TEXT; greek_word_position INTEGER; greek_word TEXT; lemma TEXT; transliteration TEXT; strong_number TEXT; extended_strong_number TEXT; morphology_code TEXT; morphology_description TEXT; gloss TEXT; linked_strong_number TEXT; alignment_method TEXT; confidence REAL|FK: |INDEX: 
view|v_cross_reference_graph|rows=651869|COLUMNS: cross_reference_id INTEGER; source_verse_id INTEGER; target_verse_id INTEGER; source_reference TEXT; target_reference TEXT; reference_type TEXT; strength_score REAL; shared_strong_count INTEGER; source_id INTEGER; note TEXT; reference TEXT; related_reference TEXT|FK: |INDEX: 
view|v_original_language_verse|rows=54113|COLUMNS: original_verse_id INTEGER; verse_id INTEGER; book_name TEXT; osis_code TEXT; chapter_number INTEGER; verse_number INTEGER; reference ; language TEXT; text TEXT; normalized_text TEXT; word_count INTEGER; text_status TEXT|FK: |INDEX: 
view|v_original_word_study|rows=660250|COLUMNS: original_word_id INTEGER; verse_id INTEGER; book_name TEXT; chapter_number INTEGER; verse_number INTEGER; reference ; language TEXT; word_position INTEGER; surface_form TEXT; normalized_form TEXT; lemma TEXT; transliteration TEXT; strong_number TEXT; strong_definition TEXT; strong_lemma TEXT; strong_transliteration TEXT; morphology_tag TEXT; morphology_lemma TEXT; english_phrase TEXT; strong_link_status TEXT; surface_form_status TEXT|FK: |INDEX: 
view|v_place_study|rows=10354|COLUMNS: verse_place_id INTEGER; verse_id INTEGER; book_name TEXT; chapter_number INTEGER; verse_number INTEGER; reference ; place TEXT; place_type TEXT; latitude REAL; longitude REAL; coordinate_precision_m REAL; coordinate_status TEXT; confidence REAL; match_method TEXT|FK: |INDEX: 
view|v_sentence|rows=35101|COLUMNS: sentence_id INTEGER; text_id INTEGER; verse_id INTEGER; sentence_position INTEGER; sentence_text TEXT; normalized_text TEXT; word_count INTEGER; reference ; book_name TEXT; chapter_number INTEGER; verse_number INTEGER|FK: |INDEX: 
view|v_strong_number_lookup|rows=19521|COLUMNS: strong_number TEXT; language TEXT; numeric_number INTEGER; occurrence_count INTEGER; original_lemma_forms TEXT; definition TEXT; transliteration TEXT; pronunciation TEXT; derivation TEXT|FK: |INDEX: 
view|v_strong_study|rows=374069|COLUMNS: occurrence_id INTEGER; text_id INTEGER; verse_id INTEGER; verse_number INTEGER; book_id INTEGER; book_name TEXT; osis_id TEXT; testament TEXT; chapter_number INTEGER; verse_text TEXT; occurrence_index INTEGER; strong_number TEXT; language TEXT; dictionary_lemma TEXT; transliteration TEXT; pronunciation TEXT; definition TEXT; derivation TEXT; english_phrase TEXT; original_lemma TEXT; morphology TEXT; source_position TEXT; split_type TEXT; char_start INTEGER; char_end INTEGER; word_position_start INTEGER; word_position_end INTEGER|FK: |INDEX: 
view|v_study_verse_notes|rows=6959|COLUMNS: note_id INTEGER; verse_id INTEGER; book_name TEXT; chapter_number INTEGER; verse_number INTEGER; verse_text TEXT; note_type TEXT; catch_word TEXT; note_text TEXT|FK: |INDEX: 
view|v_verse_reference|rows=31102|COLUMNS: verse_id INTEGER; text_id INTEGER; translation_id INTEGER; translation TEXT; book_id INTEGER; book_name TEXT; osis_id TEXT; testament TEXT; chapter_number INTEGER; verse_number INTEGER; reference ; text TEXT; strongs TEXT|FK: |INDEX: 
view|v_word_occurrence|rows=790612|COLUMNS: occurrence_id INTEGER; text_id INTEGER; verse_id INTEGER; word_position INTEGER; surface_form TEXT; normalized_word TEXT; normalized_word_no_possessive TEXT; reference ; book_name TEXT; chapter_number INTEGER; verse_number INTEGER; text TEXT|FK: |INDEX: 
```

## Sources inspected

- `pubspec.yaml`, `lib/core/constants/app_config.dart`, `lib/core/database/eden_database_service.dart`
- `lib/app/providers/database_providers.dart`
- `lib/features/bible/data/bible_repository.dart`, `lib/features/bible/data/bible_search_repository.dart`, `lib/features/bible/data/bible_research_repository.dart`
- `lib/features/bible/presentation/bible_reader_screen.dart`
- `lib/core/database/user_database_service.dart`
- `test/unit/bible_research_database_inventory_test.dart`, `test/unit/bible_repository_test.dart`, `test/widget/bible_reader_search_test.dart`
- Existing database/capability documentation under `docs/` and `EDEN_BIBLE_SUBSYSTEM_FORENSIC_ARCHITECTURE_AUDIT.md`
