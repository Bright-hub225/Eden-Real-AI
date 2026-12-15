# EDEN Bible — Phase 2 Biblical Data Integrity and Scholarly Accuracy Audit

## 1. Executive summary

**Overall finding: Database A has a strong internal structural foundation, but the available evidence does not establish that its biblical and research data are independently textually or linguistically verified. The app can preserve and display source tokens and alignment evidence; it must not be described as a fully verified interlinear or complete original-language research corpus.**

Database A is the configured asset in the current working tree. It is not formally established as the canonical production database. Its byte size and SHA-256 match the Phase 1 findings exactly, and Database B remains a materially different, structurally valid database. No release artifact or installed production copy resolves which database is authoritative.

Key findings:

- **KJV:** The configured asset has 66 books, 1,189 chapters, and 31,102 verses with one KJV text row per verse. Internal references have no duplicates, gaps within recorded chapter numbering, blank text, orphan text, or invalid translation links. FTS has one matching entry per KJV text row and representative word and phrase searches return the underlying text. No independent KJV reference corpus was found locally, so these checks do **not** certify the complete text against an independent edition or establish that no terminal verses are missing from a chapter.
- **Greek:** The STEPBible TAGNT layer has 135,438 nonblank Greek token records across 7,958 source references; word positions are contiguous, token attributes are populated, and all 1,115 morphology codes used by the layer resolve to Greek definitions. The separate UGNT layer has 128,654 records and lacks transliteration on every record. These are different source layers and must not be merged as if they were one edition. One TAGNT gloss is the value `unknown`; 5,652 glosses contain angle-bracket notation, which is not independently explained by the local metadata.
- **Hebrew:** The exact OSHB layer has 304,400 tokens in 23,011 source verses, continuous word positions, and no blank surface forms. It has no contextual English gloss for any token. A total of 5,930 exact tokens also lack lemma, transliteration, and Strong’s number. Unicode analysis found all 304,400 surface forms already NFC, with Hebrew-script, combining-mark, vowel-point, and cantillation content present; the audit did not normalize or rewrite any data.
- **Aramaic:** No separately labeled Aramaic token or verse layer was found. However, 4,901 exact-layer token records use morphology codes that match the Aramaic morphology dictionary: 3,655 in Daniel, 1,229 in Ezra, 2 in Genesis, and 15 in Jeremiah. The underlying word records still say `language='Hebrew'`, and the app consequently labels them as Hebrew and does not resolve their Aramaic morphology codes through its language-filtered decoder. Aramaic capability is **partial and ambiguously represented**, not complete and not absent.
- **Strong’s and lexicons:** The principal counts are confirmed: 19,521 `study_strongs`, 14,197 `strong_entry`, 374,069 `study_strong_occurrence`, and 318,993 `bible_strong_link` rows. Declared occurrence counts match occurrence rows; no Greek source Strong tag is missing from `study_strongs`. A key-format incompatibility exists: 5,523 Greek `strong_entry` identifiers are stored as zero-padded numeric strings such as `00001`, while the repository queries `G1`; the numeric normalization maps those 5,523 records, but the app’s exact-key Strong detail query does not. A further 5,324 Greek study Strong IDs have no corresponding legacy `strong_entry` after normalization. The Greek study lexicon is separately populated and covers 10,847 Strong IDs.
- **Morphology:** All 1,115 Greek morphology codes used in the complete Greek layer have a Greek definition. A Hebrew composite-code issue is confirmed: the stored code `HC/Vpw3ms` has a complete definition, but the app splits the code at `/` and looks up fragments, so it can return the conjunction description while omitting the verb description. Aramaic-tagged tokens are similarly looked up as Hebrew and their Aramaic-only definitions are not found.
- **Alignments:** 524,135 Hebrew/other and 172,002 Greek alignment rows are internally referentially consistent: source token, KJV word, verse, and Strong associations all resolve to records in the same verse. This is structural evidence, not proof of linguistic correctness. The methods are algorithmic (`STRONG_NUMBER_AND_VERSE_ORDER` and `KJV_TR_STRONG_SEQUENCE_MULTISTRONG`); the stored confidence scores are not independent review. Exodus 33:1 position 9 has KJV links “hence / thou / and / the / people” although its exact Hebrew token is conjunction + article + “people”; “hence / thou” are more consistent with the preceding exact tokens. This is demonstrably inconsistent at the stored token-boundary level and needs scholarly review. John 3:16 positions 9 and 17 also have suspicious KJV associations. Romans 10:9 has 21 contiguous `word_position` values but gaps in `source_position` that the local provenance does not explain.
- **Application:** The interlinear repository left-joins alignments, keeps source tokens when alignments are absent, sorts tokens by source position, keeps KJV links separate from Greek glosses, and renders missing gloss/transliteration as `-`. The detail sheet labels a dictionary gloss as generic “Gloss” when no contextual source gloss exists, which can conflate different data types. The source layer’s Aramaic-coded records are represented as Hebrew. Alignment confidence is explicitly described in the UI as stored metadata, not independent verification.
- **Tests:** No Flutter tests were run for this Phase 2 audit. Phase 1 records prior successful commands, including a production-asset repository integration test that checks all 26 ordered tokens in John 3:16 and the stored values/links for positions 4, 9, and 17. That test proves what the database-backed repository returns; it does not prove that the alignments are linguistically correct. The prior widget test used fake repository data and is not a production-data or visual-device verification.

**Release/feature conclusion:** KJV reading and internal search are structurally supported. The claim “complete, independently verified interlinear research” is unverified and should not be made. A complete Aramaic research capability is unsupported by the present language model. Hebrew contextual glosses are absent from the exact token layer. Several alignment and lookup limitations should be resolved or clearly disclosed before the affected research features are presented as complete.

## 2. Scope and read-only guarantees

This audit followed the Phase 1 authority and preservation findings and the earlier master database inventory. It inspected the configured Database A first, compared relevant facts with Database B, queried records and schema, and traced the existing Dart repository and UI.

**Read-only measures used:**

- Database A was opened with SQLite read-only access. Database B was attached read-only. The query runner set `PRAGMA query_only=ON`.
- Queries were `SELECT`, metadata inspection, or read-only integrity checks. No import, migration, repair, rebuild, delete, insert, schema change, or application test that could mutate the database was run.
- No application source, configuration, test, database, or pre-existing documentation file was changed.
- No external corpus or dataset was downloaded or substituted.
- The requested report path was absent before creation. This report is the only project file created by this Phase 2 work.
- The Git worktree already contained numerous unrelated modified and untracked paths at audit start. They were preserved; no files were staged or committed.

The exact database identity, queries and their limitations, plus prior test commands and results, are recorded in [Section 20](#20-evidence-commands-and-test-boundaries).

## 3. Database identity and audit target

| | Database A — primary audit target | Database B — comparison |
|---|---|---|
| Path | `assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0_compressed.db` | `EDEN_BIBLE_FINAL_RESEARCH_1.0.db` |
| Size | 777,097,216 bytes | 417,484,800 bytes |
| SHA-256 | `7F3B48AA0BA1D759C19FF14843C3EC63D98ADA069480414877BC72C0C9371472` | `11991734DAB04A9F05B697CDE0A581CCFC6CEA60FC050D89E61CBF6C94E466D6` |
| SQLite version fields | `user_version=2000`, `application_id=1162755662`, `schema_version=194` | `user_version=2000`, `application_id=1162755662`, `schema_version=127` |
| SQLite integrity | Phase 1: `integrity_check=ok`, zero FK violations | Phase 1: `integrity_check=ok`, zero FK violations |
| Status | **Operational candidate in the current working tree; not approved canonical** | **Different, valid database; must be preserved** |

The hashes and file sizes match Phase 1 exactly. The word “compressed” in Database A’s filename does not mean that it is not SQLite; it opens as a SQLite database. Phase 1 found that the current worktree config selects A, but found no release APK/AAB or installed production runtime copy to establish production authority. Existing local debug and profile APKs had embedded different candidates. The current [app configuration](lib/core/constants/app_config.dart#L3) and [pubspec asset declaration](pubspec.yaml#L33) establish only what this worktree selects.

Phase 1 compared the files and found:

- Both contain the same measured core KJV rows and several shared datasets.
- A has 67 tables and 12 views; B has 56 tables and 10 views. A’s added study tables include the exact OSHB layer, complete Greek study layer, morphology-code table, Greek/KJV alignment, Hebrew/KJV alignment, lexicon detail, and resource-link tables. A also adds the `study_greek_word_lookup` and `study_nt_greek_interlinear` views.
- A adds 23,011 source-7 OSHB verse records and 304,400 exact OSHB tokens.
- A contains 341,382 additional `OPENBIBLE_TSK` references; B’s 310,487 `LEXICAL_STRONG_OVERLAP` references are shared with A.
- A has 19,521 `study_strongs` rows versus B’s 14,089. A adds 5,432 Strong keys; many shared Strong definitions and transliterations also differ.
- Phase 1 found no B-only primary keys in the shared primary-key comparisons. That does not make B redundant: it is a separate valid asset with distinct hash, metadata state, and a different set of research capabilities. It must not be overwritten or discarded based on this audit.

**Status — CONFLICTING / BLOCKED:** A is the correct primary audit target because it is the current configured asset. Neither A nor B can be called the formally canonical production database without release provenance, source archive lineage, and production-copy evidence. Phase 1’s unresolved authority and licensing limitations still apply.

## 4. KJV integrity results

### 4.1 Canonical structure

**Status — VERIFIED internally.** Database A contains one canon, 66 books, 1,189 chapters, 31,102 verse rows, 31,102 KJV `bible_text` rows, and one KJV translation. The 39 Old Testament books occupy canonical order 1–39 and the 27 New Testament books 40–66. Every recorded book/chapter/verse reference is unique. The audit found no invalid book/chapter/verse ranges, chapter-number gaps, missing text rows, blank KJV text, orphan text, or invalid translation relationship. The table’s imported status is not independent textual proof.

Observed chapter counts by book:

| Old Testament | Chapters | Old Testament | Chapters |
|---|---:|---|---:|
| Genesis | 50 | Exodus | 40 |
| Leviticus | 27 | Numbers | 36 |
| Deuteronomy | 34 | Joshua | 24 |
| Judges | 21 | Ruth | 4 |
| 1 Samuel | 31 | 2 Samuel | 24 |
| 1 Kings | 22 | 2 Kings | 25 |
| 1 Chronicles | 29 | 2 Chronicles | 36 |
| Ezra | 10 | Nehemiah | 13 |
| Esther | 10 | Job | 42 |
| Psalms | 150 | Proverbs | 31 |
| Ecclesiastes | 12 | Song of Solomon | 8 |
| Isaiah | 66 | Jeremiah | 52 |
| Lamentations | 5 | Ezekiel | 48 |
| Daniel | 12 | Hosea | 14 |
| Joel | 3 | Amos | 9 |
| Obadiah | 1 | Jonah | 4 |
| Micah | 7 | Nahum | 3 |
| Habakkuk | 3 | Zephaniah | 3 |
| Haggai | 2 | Zechariah | 14 |
| Malachi | 4 | | |

| New Testament | Chapters | New Testament | Chapters |
|---|---:|---|---:|
| Matthew | 28 | Mark | 16 |
| Luke | 24 | John | 21 |
| Acts | 28 | Romans | 16 |
| 1 Corinthians | 16 | 2 Corinthians | 13 |
| Galatians | 6 | Ephesians | 6 |
| Philippians | 4 | Colossians | 4 |
| 1 Thessalonians | 5 | 2 Thessalonians | 3 |
| 1 Timothy | 6 | 2 Timothy | 4 |
| Titus | 3 | Philemon | 1 |
| Hebrews | 13 | James | 5 |
| 1 Peter | 5 | 2 Peter | 3 |
| 1 John | 5 | 2 John | 1 |
| 3 John | 1 | Jude | 1 |
| Revelation | 22 | | |

The observed per-book counts match the familiar 66-book Protestant canon counts. This check is internal to the asset plus the stated canon; it is not a verse-by-verse comparison to an independent canon file.

### 4.2 Verse completeness and text rows

**Status — PARTIALLY VERIFIED.** Every stored chapter’s verse numbers are unique and contiguous from its first verse, and their total is 31,102. The text table has exactly one KJV row per stored verse. There is no independent local expected-verse-count vector for all 1,189 chapters. Therefore the audit cannot rule out a missing terminal verse if a chapter’s stored sequence remains contiguous, nor independently certify every chapter’s expected terminal verse number.

### 4.3 Independent text verification

**Status — UNVERIFIED.** No independent KJV reference corpus was available locally in the repository or documented resources inspected for this audit. No external corpus was fetched or substituted. The database’s `translation` row is labelled “King James Version” and “VERIFIED SOURCE IMPORT”; those are database metadata values, not independent certification. The complete text cannot be certified against a particular KJV edition or variant profile.

### 4.4 FTS validation

**Status — VERIFIED for internal correspondence and representative search.** The FTS index has 31,102 rows and 31,102 distinct source text IDs against 31,102 KJV text rows. Direct comparison found no missing indexed texts and no extra or mismatched indexed text. Representative searches returned:

- `shepherd`: 42 hits.
- Phrase `"the Lord is my shepherd"`: one hit, Psalms 23:1, whose underlying text is “The Lord is my shepherd; I shall not want.”
- `God,`: 3,892 hits, the same count as the word query `God`; punctuation is not a reliable searchable distinction in this tokenizer.

These are functional index checks, not independent proofreading of the KJV text. No index was rebuilt.

## 5. Greek source data audit

### 5.1 Distinct sources and coverage

**Status — VERIFIED for records in A; UNVERIFIED for independent source fidelity.** The two Greek layers are distinct:

| Layer | Declared source / edition | Rows | Source references | Notes |
|---|---|---:|---:|---|
| `original_word_occurrence`, source 3 | UGNT, Greek | 128,654 tokens | 7,957 | No blank surface or normalized forms; all 128,654 transliterations absent; 6,330 legacy `english_phrase` values absent. |
| `study_greek_word_complete`, source 13 | STEPBible TAGNT, declared `current`, CC BY 4.0 | 135,438 tokens | 7,958 | Separate complete token layer with its own verse map, Strong tags, morphology components, gloss, and alignment tables. |

The TAGNT layer spans 27 New Testament books. Its edition markers are stored as `K`, `KO`, `NK`, `NKO`, `k`, and `ko`; the local metadata does not independently explain these marker semantics. The separate UGNT and TAGNT layers are not interchangeable. No source archive hash or independent edition collation was available to establish which source text each row exactly reproduces.

The TAGNT source map contains 7,958 source references, all with a valid KJV target ID, mapping to 7,924 distinct KJV verses. Multiple source/edition references therefore share some KJV targets; the IDs are structurally valid, but the source-to-KJV versification decisions were not independently reviewed.

### 5.2 Greek token integrity

**Status — VERIFIED for internal token structure.**

- 135,438 tokens have nonblank surface form, normalized form, lemma, transliteration, Strong number, extended Strong number, source grammar, morphology code, and gloss.
- There are 7,958 source references. Every reference starts at word position 1, positions are contiguous, per-verse token counts agree with the token rows, and no duplicate token positions were found.
- 135,683 Strong-tag rows cover all 135,438 tokens. There are 241 tokens with multiple Strong tags, at most three tags per token; tag order is unique. Every Greek tag ID exists in `study_strongs`.
- The scalar `study_greek_word_complete.strong_number` is present in that token’s ordered tag list for all 135,438 tokens. It is not always the first ordered tag: 241 multi-tag tokens have a different first tag. For example, `κἀγὼ` in Matthew 2:8 has ordered tags `G2532|G1473` and scalar `G1473`. This is not by itself a missing association; applications must use the ordered tag table when all morpheme-level Strong tags are needed.
- 135,679 morphology-component rows cover the Greek tokens. All 1,115 distinct used codes have a Greek definition; component order is unique.
- Some `source_position` values are not contiguous even when `word_position` is. The origin and intended semantics of those positions are not explained by the locally available source materials.

The `study_greek_word_lookup` view returns 142,719 rows for 135,438 tokens; 2,341 tokens have multiple view rows because its Strong-key lexicon join is one-to-many. It must not be treated as a one-row-per-token canonical lookup without deduplication. The application’s chapter repository uses the complete table and separately gathers ordered Strong tags rather than relying on this view.

### 5.3 Greek gloss integrity

**Status — PARTIALLY VERIFIED.** The earlier inventory’s “135,438 populated glosses” claim is confirmed as non-null/nonblank: the audit found no null, empty, whitespace-only, or replacement-character glosses in the 135,438 TAGNT rows. A conservative placeholder scan flagged one value, `unknown`, at Galatians 1:22 position 3 (`ἀγνοούμενος`, lemma `ἀγνοέω`, G50). “Unknown” may be a valid lexical gloss in context and is not treated as proven missing data. 5,652 gloss values contain angle brackets (for example `<the>`); these appear as source notation in records, but the local metadata does not define the notation. They were not stripped or interpreted as HTML.

The app gets its Greek interlinear gloss from `study_greek_word_complete.gloss`, not from a KJV alignment. Greek surface, lemma, transliteration, morphology, source gloss, Strong tags, and KJV alignment remain distinct fields. The database provides internal evidence that these fields are associated by token ID, but no external source comparison proves every gloss or lemma is the right upstream record.

### 5.4 Representative Greek records

The following samples are direct records from the TAGNT complete layer. KJV-linked words are listed separately from the source gloss; method/confidence are stored alignment metadata, not independent review.

| Passage / position | Greek surface | Lemma | Strong | Morphology | Source gloss | Stored KJV link |
|---|---|---|---|---|---|---|
| Matthew 1:1, 1 | Βίβλος | βίβλος | G976 | N-NSF | `[The] book` | The / book |
| Matthew 1:1, 2 | γενέσεως | γένεσις | G1078 | N-GSF | of `[the] genealogy` | of / the / generation |
| John 1:1, 4 | ὁ | ὁ | G3588 | T-NSM | the | the / Word |
| John 1:1, 5 | λόγος, | λόγος | G3056 | N-NSM | Word, | the / Word |
| Romans 8:1, 1 | Οὐδὲν | οὐδείς | G3762 | A-NSN | No | no |
| Romans 8:1, 5 | τοῖς | ὁ | G3588 | T-DPM | to those | to / them / which / are |

These examples demonstrate that source gloss and KJV alignment are separately stored. They do not prove the quality of every alignment or that a multiword KJV link is the best scholarly mapping.

## 6. Greek gloss integrity and passage investigations

### 6.1 John 3:16

**Status — VERIFIED against the production candidate’s records; alignment accuracy is SUSPICIOUS / UNVERIFIED.** The verse has 26 ordered Greek tokens in the production-backed repository test and in the database. The requested positions are:

| Position | Surface | Lemma | Strong | Morphology | Source gloss | Stored KJV link | Assessment |
|---:|---|---|---|---|---|---|---|
| 4 | ὁ | ὁ | G3588 | T-NSM | `<the>` | None | Missing alignment; token remains present. Not evidence of a wrong neighboring assignment. |
| 9 | τὸν | ὁ | G3588 | T-ASM | the | God | **Suspicious.** The article token is attached to “God”; the stored gloss, token position, and neighboring Greek sequence warrant review. Not independently declared incorrect solely by English comparison. |
| 17 | ὁ | ὁ | G3588 | T-NSM | who | Son | **Suspicious / requires review.** The source gloss and KJV target differ in form and scope; a context-sensitive phrase alignment may be possible, but no independent review record establishes it. |

The other source tokens are not dropped to force these mappings: the app loads the Greek token layer and left-joins alignment rows. The source glosses `<the>`, `the`, and `who` are not replaced with the linked KJV words in the interlinear tile.

### 6.2 Romans 10:9

**Status — VERIFIED for token order and stored fields; source-position semantics UNVERIFIED.** There are 21 records with continuous `word_position` 1–21. `source_position` is `1,2,3,6,7,8,9,13,14,15,16,17,18,19,20,21,22,23,24,25,26`, leaving source-position gaps 4–5 and 10–12. Those gaps are not gaps in the displayed 21-token sequence. No local source archive or mapping note explains whether they represent source-edition alternatives, omitted source records, or another indexing convention.

| `word_position` | `source_position` | Surface | Strong | Morphology | Source gloss |
|---:|---:|---|---|---|---|
| 1 | 1 | ὅτι | G3754 / G3754H | CONJ | for |
| 2 | 2 | ἐὰν | G1437 | COND | if |
| 3 | 3 | ὁμολογήσῃς | G3670 | V-AAS-2S | you shall confess |
| 4 | 6 | ἐν | G1722 | PREP | with |
| 5 | 7 | τῷ | G3588 | T-DSN | the |
| 6 | 8 | στόματί | G4750 | N-DSN | mouth |
| 7 | 9 | σου | G4771 | P-2GS | of you |
| 8 | 13 | καὶ | G2532 | CONJ | and |
| 9 | 14 | πιστεύσῃς | G4100 | V-AAS-2S | may believe |
| 10 | 15 | ἐν | G1722 | PREP | in |
| 11 | 16 | τῇ | G3588 | T-DSF | the |
| 12 | 17 | καρδίᾳ | G2588 | N-DSF | heart |
| 13 | 18 | σου | G4771 | P-2GS | of you |
| 14 | 19 | ὅτι | G3754 / G3754G | CONJ | that |
| 15 | 20 | ὁ | G3588 | T-NSM | `<the>` |
| 16 | 21 | θεὸς | G2316 | N-NSM-T | God |
| 17 | 22 | αὐτὸν | G846 / G0846 | P-ASM | Him |
| 18 | 23 | ἤγειρεν | G1453 | V-AAI-3S | raised |
| 19 | 24 | ἐκ | G1537 | PREP | out from |
| 20 | 25 | νεκρῶν, | G3498 | A-GPM | `[the] dead,` |
| 21 | 26 | σωθήσῃ· | G4982 | V-FPI-2S | you will be saved; |

The records preserve extended Strong forms including G3754H, G3754G, and G0846. No conclusion that the `source_position` gaps are an error is made without the source edition’s specification.

## 7. Hebrew source data audit

### 7.1 Exact-token layer

**Status — VERIFIED for internal OSHB-token structure; UNVERIFIED for independent OSHB/WLC fidelity.** Source 7 is declared OSHB 2.2 / WLC-based and is explicitly described as an exact-token layer, separate from the fallback records. It contains:

- 304,400 exact surface-token rows in 23,011 source verses, across the Old Testament.
- No blank surface forms, no duplicate positions, and no discontinuous word-position sequences. Each source verse has the same number of token rows as its stored verse word count.
- No invalid or null source/KJV verse relationships in the exact layer; one source verse does not map to multiple KJV targets.
- 5,930 tokens without lemma, transliteration, and Strong’s number. The other 298,470 have those fields. Morphology tags are present.
- No contextual English `english_phrase` for any of the 304,400 exact Hebrew tokens.

The source metadata says the Hebrew text is public domain and the annotations CC BY 4.0. That is declared provenance/licensing metadata, not a local copy of the upstream archive or independent verification of every token.

### 7.2 Unicode, vowel points, and RTL

**Status — VERIFIED for the stored token strings inspected.** A read-only pass over all 304,400 exact surface forms found:

- 304,400 tokens containing Hebrew-script code points and RTL-range code points.
- 303,139 tokens containing combining marks.
- 247,009 cantillation-mark code points and 1,034,206 vowel-point code points across the corpus.
- Zero token strings differing from their NFC-normalized form and zero Unicode format-control characters.
- The verse-level OSHB text for Exodus 33:1 (23 words) retains maqaf separators and the final sof pasuq. The exact-token surface strings contained zero of the tested Hebrew punctuation code points (maqaf, paseq, sof pasuq, geresh, gershayim). Thus punctuation is present in the verse-text layer but is not attached to the token surface strings in this sample; punctuation preservation at token boundaries is not established.

The audit did not strip diacritics, normalize stored values, or alter text. This establishes properties of the current stored strings, not fidelity against a specific external OSHB archive.

### 7.3 Legacy/fallback Hebrew records

**Status — VERIFIED as a distinct, non-exact layer.** Source 2 has 227,196 Hebrew rows, all tagged `LEXEME_FALLBACK_NOT_EXACT_TOKEN`. They are not exact source-token forms and must not be conflated with source 7. One row lacks its `english_phrase`; 425 lack source offsets. Their legacy phrases can span multiple English words and are not uniformly defensible as token-specific contextual glosses. The app’s repository filters fallback records where an exact token exists.

### 7.4 Representative Hebrew passages

The records show preserved original-script forms, vowel/cantillation marks, lemma, transliteration, Strong number, and morphology where supplied. `english_phrase` is null for these exact tokens.

| Passage | Token count | Direct record examples |
|---|---:|---|
| Genesis 1:1 | 7 | Position 1 `בְּרֵאשִׁ֖ית` / lemma `רֵאשִׁית` / H7225 / HR/Ncfsa; position 2 `בָּרָ֣א` / H1254 / HVqp3ms; position 3 `אֱלֹהִ֑ים` / H430 / HNcmpa. |
| Psalms 23:1 | 6 | Position 3 `יְהוָ֥ה` / H3068 / HNp; position 4 `רֹ֝עִ֗י` / H7462 / HVqrmsc/Sp1cs; position 6 `אֶחְסָֽר` / H2637 / HVqi1cs. |
| Isaiah 53:5 | 11 | Position 1 `וְהוּא֙` / H1931; position 10 `נִרְפָּא` / H7495; position 11 `לָֽנוּ` has no stored lemma, transliteration, or Strong number. |
| Daniel 2:4 | 13 | Positions 5–13 have Aramaic morphology-coded forms in this combined OSHB layer; see [Section 9](#9-aramaic-coverage-assessment). |

These are source records, not generated contextual meanings. Exact Hebrew surface tokens are present even when contextual English glosses and some lexical metadata are absent.

## 8. Hebrew contextual gloss assessment

**Status — VERIFIED: no exact-token contextual glosses are stored in the source-7 layer.** The 304,400 source-7 records have no direct English phrase. The field is not silently filled from the KJV alignment by the repository: the Hebrew query selects exact original token, transliteration, lemma, Strong number, and morphology, but does not select a KJV word as an original-language gloss. The UI renders a missing gloss as `-`. A missing KJV alignment remains a separate state; it does not remove the Hebrew token or shift neighboring token positions.

The other English-language fields have different meanings:

| Field/data | What it is | What it is not |
|---|---|---|
| Source-7 English phrase | Absent for all 304,400 exact Hebrew tokens | Not a hidden KJV-derived gloss |
| Source-2 `english_phrase` | Legacy/fallback phrase on 227,196 non-exact rows; one is missing | Not consistently a one-token contextual gloss |
| Hebrew `lexicon_entry.definition` | Dictionary definitions, 11,845 entries / 9,466 distinct lemmas | Not a verse-specific contextual translation |
| `study_word_alignment` KJV words | A separate stored alignment relationship | Not a source-language gloss or independent translation |

The UI detail sheet can fall back to a lexicon brief gloss when `originalLanguageGloss` is absent, then labels it simply “Gloss.” The interlinear tile remains honest (`-`), but the detail label can blur the distinction between contextual gloss and dictionary brief gloss. No replacement meanings were generated during this audit.

## 9. Aramaic coverage assessment

**Capability status — PARTIALLY SUPPORTED; not a separate, complete Aramaic token corpus.**

No separate `language='Aramaic'` verse/token layer was found in the original-language verse and word tables. Source metadata describes the OSHB corpus as “Hebrew/Aramaic,” and `original_word_occurrence` labels these exact tokens `Hebrew`. The Aramaic morphology dictionary has 523 nonblank definitions, but a code dictionary alone is not an Aramaic text corpus.

There are, nevertheless, actual Aramaic-coded tokens inside the exact OSHB layer: an exact match of the full token morphology tag to the Aramaic morphology dictionary finds 4,901 token rows:

| Book | Exact tokens with full morphology tag matching an Aramaic definition | Distinct verses |
|---|---:|---:|
| Daniel | 3,655 | 196 |
| Ezra | 1,229 | 67 |
| Genesis | 2 | 1 |
| Jeremiah | 15 | 1 |

The Daniel 2:4 sample contains positions 5–13 with Aramaic morphology codes including `ANcmsd/Td`, `AR/Ncmpa`, `AVqv2ms`, `AC/Ncmsd/Td`, and `AVpi1cp`. Their Strong IDs retain `H` prefixes and the token records still say `language='Hebrew'`. The small Genesis and Jeremiah matches are recorded as code matches, not independently reclassified as Aramaic text by this audit.

The application query permits both Hebrew and Aramaic labels, but the actual records are labeled Hebrew. The UI therefore renders an Aramaic-script segment as “Hebrew word study.” Its morphology loader splits `ANcmsd/Td` into fragments and searches definitions for language Hebrew; the full code exists only in the Aramaic dictionary. The application does not currently establish a distinct, correctly decoded Aramaic capability from these records.

**Capability statement:** Aramaic morphology definitions exist; Aramaic-coded token data are embedded in a combined Hebrew/Aramaic source; separately labeled Aramaic token text, lexicon linkage, Strong classification, source lineage, and correct UI decoding are not established. Do not relabel Hebrew rows wholesale as Aramaic and do not claim complete Aramaic interlinear support.

## 10. Strong’s catalog and occurrence audit

### 10.1 Catalog relationships and counts

**Status — VERIFIED for measured internal counts and occurrence relationships.**

| Table | Rows | Finding |
|---|---:|---|
| `study_strongs` | 19,521 | 10,847 Greek; 8,674 Hebrew/Aramaic |
| `strong_entry` | 14,197 | 5,523 Greek numeric-string IDs; 8,674 Hebrew/Aramaic IDs |
| `study_strong_occurrence` | 374,069 | 144,802 Greek rows; 229,267 Hebrew/Aramaic rows |
| `bible_strong_link` | 318,993 | KJV Strong-linked rows |
| Greek token Strong-tag rows | 135,683 | 135,438 tokens; 241 have multiple tags |

No duplicate `study_strongs` IDs or duplicate Strong-entry/language/source keys were found. Declared `study_strongs.occurrence_count` agrees with actual `study_strong_occurrence` counts. No occurrence row lacked a `study_strongs` catalog record. All Greek token Strong IDs joined to the study catalog; no orphan Greek tag IDs were found.

Greek study IDs use the `G` prefix and Hebrew/Aramaic IDs use `H`; the study catalog and occurrence language classifications have no detected prefix/language mismatch. The Greek legacy `strong_entry` numeric-only representation is a separate format incompatibility described below.

There are 5,432 `study_strongs` Greek catalog rows with zero `study_strong_occurrence` records. Twenty-eight of those IDs nevertheless occur in the Greek source-token tag table. These zero counts are catalog-versus-KJV-occurrence distinctions, not proof that the entries are invalid; their expected use and occurrence semantics are not documented by an independent source. No Hebrew/Aramaic catalog row was in the zero-occurrence group.

`bible_strong_link` has 318,993 rows; all resolve to both a `study_strongs` ID and a KJV text row. `study_strong_search` is an FTS5 external-content index over 374,069 occurrence rows. A `confess` FTS query returns 28 hits, while direct SQL filtering `strong_number='G3670'` returns 26 rows. The FTS schema declares `strong_number` `UNINDEXED`, so `MATCH 'G3670'` is not a Strong-ID search. The current repository search path queries `study_strongs` directly and does not rely on that FTS ID lookup.

### 10.2 Greek Strong key-format incompatibility

**Status — VERIFIED data/code incompatibility.** `study_strongs` represents Greek identifiers as `G1`, `G2`, and so on. The 5,523 Greek `strong_entry` records instead store zero-padded numeric strings such as `00001`, with `language='Greek'`. Converting those numeric strings to `G` plus the integer maps all 5,523 to a `study_strongs` key. However, the application’s `_loadStrongDetails` queries `strong_entry.strong_number IN ('G…')` with exact strings, so it returns no Greek `strong_entry` detail rows for those numeric IDs. After numeric normalization, 5,324 of the 10,847 Greek `study_strongs` IDs still have no corresponding `strong_entry` row.

The `_searchStrongs` path uses `study_strongs` and can fall back to its definition/transliteration. The separate word-study detail pane loads Strong dictionary rows from `strong_entry`; therefore a Greek user can receive a populated lexicon section while the Strong dictionary section reports unavailable. Hebrew/Aramaic H-number keys are stored in matching `H…` form.

### 10.3 Representative Strong records

These values are catalog/database evidence, not independent validation of lexicographical accuracy.

| Strong | Catalog definition | Lemma / transliteration | Pronunciation / derivation | Occurrences / distinct verses |
|---|---|---|---|---:|
| G3670 | to confess/profess | Greek lexicon: `ὁμολογέω` / `homologeō` | `study_strongs` pronunciation and derivation absent | 26 / 20 |
| G3588 | the/this/who | `ὁ` / `ho` | `study_strongs` pronunciation and derivation absent | 20,969 / 7,052 |
| G2316 | God | `θεός` / `theos` | `study_strongs` pronunciation and derivation absent | 1,362 / 1,172 |
| H1696 | speak / related senses | `דָבַר` / `dâbar` | pronunciation `daw-bar'`; derivation `1696` in `study_strongs` | 1,143 / 1,050 |
| H3068 | self-existent/Eternal; Jehovah | `יְהֹוָה` / `Yᵉhôvâh` | pronunciation `yeh-ho-vaw'`; derivation `3068` | 6,519 / 5,521 |

The Greek `study_strongs` catalog has one missing definition and 105 missing transliterations; all 10,847 Greek rows lack pronunciation and derivation fields. The Hebrew/Aramaic `study_strongs` catalog has one missing definition and no missing transliteration, pronunciation, or derivation fields. These gaps are field availability observations, not proof that every populated definition is reliable.

For the legacy `strong_entry` rows, all 5,523 Greek records have a definition but lack transliteration, pronunciation, and derivation. Of the 8,674 Hebrew/Aramaic records, one definition is missing, none lack transliteration or pronunciation, and all lack derivation. Thus populated fields differ by table and source; they should not be presented as one uniform catalog.

Selected `study_strong_occurrence` records demonstrate passage navigation and also show why that table must not be conflated with the complete-token alignment table:

| Strong | Passage | Stored English phrase | Stored morphology | KJV word positions |
|---|---|---|---|---|
| G3670 | Romans 10:9 | `thou shalt confess` | V-AAS-2S | 3–5 |
| G2316 | John 3:16 | `God` | N-NSM | 2 |
| G3588 | John 3:16 | `God`; `the world`; `Son`; two rows have blank phrase | T-NSM / T-ASM | 2; 5–6; 13; two rows have no word positions |
| H1696 | Exodus 33:1 | `said` | TH8762 | 4 |
| H3068 | Exodus 33:1 | `And the Lord` | Not supplied | 1–3 |

These are KJV occurrence rows with source-position/morphology metadata, not necessarily a one-row-per-exact-token model. For example, the G3588 occurrence table’s John 3:16 rows and their source positions do not match one-for-one with the `study_kjv_greek_alignment_corrected` positions reported in [Section 6.1](#61-john-316). The discrepancy is unverified, not confirmation of either alignment. Occurrence rows link to KJV verse/text records, and repository searches can navigate to those verses. The audit establishes data-level availability; it did not run the app search UI for each of the five examples.

## 11. Morphology integrity

**Status — PARTIALLY VERIFIED.**

| Language dictionary | Definition rows / codes | Evidence |
|---|---:|---|
| Greek | 1,649 definitions; 1,115 distinct codes used by the complete Greek layer | All 1,115 used codes resolve to Greek definitions; ordered Greek component rows are present. |
| Hebrew | 2,958 definitions | Sample exact definitions exist; app fragment splitting can omit composite meanings. |
| Aramaic | 523 definitions | Exact Aramaic token tags exist in the combined layer, but app language filtering prevents proper lookup. |
| Legacy `morphology_record` | 8,674 rows, 52 distinct tags, language `Hebrew/Aramaic` | A combined legacy morphology resource, not a separately validated Aramaic decoder. |

**Confirmed Hebrew decoder mismatch:** `HC/Vpw3ms` is stored with the full description “Hebrew: Conjunction; Verb piel sequential imperfect third person masculine singular.” The repository splits on `/` and queries `HC` and `Vpw3ms` separately; the dictionary has `HC` (“Hebrew: Conjunction”) but no standalone `Vpw3ms`. The app can therefore display only the conjunction and omit the verb information even though the complete source code and full description are stored.

**Confirmed Aramaic decoder mismatch:** `ANcmsd/Td` has an Aramaic definition (“Noun common masculine singular determined; Particle definite article”). The source token’s language is Hebrew, and the repository queries the Hebrew definitions after splitting the code. No Hebrew `ANcmsd` or `Td` component definition resolves the Aramaic record.

Greek morphology is handled through the separate ordered `study_greek_morphology_component_complete` table and a Greek-language join. Unknown or absent descriptions are rendered as unavailable rather than being inferred. No morphology codes or descriptions were changed.

## 12. Lexicon integrity

**Status — PARTIALLY VERIFIED.**

- Hebrew `lexicon_entry`: 11,845 entries, 9,466 distinct lemmas, no blank definitions in the inspected records. Repeated lemma records can have different definitions (for example `כֵּן` has eight records and seven distinct definitions); they may represent homographs/senses and must not be merged or treated as corruption without source-specific evidence.
- Greek legacy `lexicon_entry`: two records. It is not the app’s principal Greek lexicon.
- `study_lexicon_detail`: 10,965 Greek detail rows, 10,847 distinct Strong numbers, 10,690 entry codes. One brief gloss is missing; no full definition is blank. The source is declared as source 14 with CC BY 4.0 metadata. Several Strong IDs have multiple detail rows, which explains the lookup-view fanout.
- The Greek detail table includes G3670 (`ὁμολογέω`, `homologeō`, “to confess/profess”), G3588 (`ὁ`, `ho`, “the/this/who”), and G2316 (`θεός`, `theos`, “God”). The full definitions are dictionary explanations, not verse-specific contextual glosses.
- H1696 and H3068 have `strong_entry` definitions, lemmas, transliterations, and pronunciations. Their status label “VERIFIED” is a stored field and does not establish independent lexical review.
- Hebrew lexicon definitions are keyed by lemma and source metadata rather than being exact contextual glosses on each source token. Greek and Hebrew dictionary rows should remain distinct.

The repository queries Hebrew lexicon entries by lemma and Greek details by Strong number. A correct-looking lemma, gloss, license label, source status, or Strong ID does not independently establish a correct dictionary sense or source edition.

## 13. Hebrew/KJV alignment audit

**Status — STRUCTURALLY VERIFIED; LINGUISTICALLY UNVERIFIED except where a local token-boundary inconsistency is demonstrable.**

The table has 524,135 rows, all using `STRONG_NUMBER_AND_VERSE_ORDER` from source 7. Confidence ranges from 0.75 to 0.98 (average 0.9398). Every row resolves to an existing Hebrew token and KJV word; source token, KJV word, and alignment verse IDs agree; the alignment Strong number matches the source token Strong number. No foreign-key, missing-endpoint, or cross-verse mismatches were found.

This is a many-to-many relation: 208,694 distinct Hebrew source tokens link to 506,591 distinct KJV words. 166,739 source tokens link to multiple KJV words; 16,058 KJV words link to multiple source tokens. Those counts describe relation cardinality, not linguistic quality. No alignment-generation script or independent review ledger was found in the inspected repository. The name `STRONG_NUMBER_AND_VERSE_ORDER`, the confidence value, and a source row do not prove scholarly verification.

### Exodus 33:1

The exact layer has 23 continuous Hebrew positions. Positions 3, 7, 8, 10, 14, and 16 have no `study_word_alignment` row. They remain visible exact tokens. Position 9 is:

- Surface: `וְהָעָ֔ם`
- Lemma: `עַם`
- Strong: H5971
- Morphology: `HC/Td/Ncmsa` (conjunction + definite article + common masculine singular noun)
- Contextual English gloss: none stored
- KJV links: `hence`, `thou`, `and`, `the`, `people`
- Method/source/confidence: `STRONG_NUMBER_AND_VERSE_ORDER`, source 7, 0.98

The six exact tokens with no alignment are position 3 `אֶל` (H413, HR), 7 `מִזֶּ֔ה` (H2088, HR/Pdxms), 8 `אַתָּ֣ה` (H859, HPp2ms), 10 `אֲשֶׁ֥ר` (H834, HTr), 14 `אֶל` (H413, HR), and 16 `אֲשֶׁ֣ר` (H834, HTr). None has a direct KJV alignment row; all remain in source order.

**Classification — DEMONSTRABLY INCONSISTENT at the stored token-boundary level / requires scholarly review.** “And the people” is consistent with the stored conjunction/article/noun token. “Hence” and “thou” are the adjacent KJV words corresponding more plausibly to the preceding exact Hebrew tokens at positions 7 (`מִזֶּ֔ה`) and 8 (`אַתָּ֣ה`). The record therefore appears to attach neighboring English words to position 9. This audit records the discrepancy; it does not edit or automatically reassign links.

## 14. Greek/KJV alignment audit

**Status — STRUCTURALLY VERIFIED; LINGUISTICALLY UNVERIFIED except for suspicious passage-level cases.**

The `study_kjv_greek_alignment_corrected` table has 172,002 rows, all marked `KJV_TR_STRONG_SEQUENCE_MULTISTRONG`, source 13, with confidence exactly 0.97. Every row resolves to a Greek token and KJV word; source token and KJV word belong to the same verse; the alignment Strong number is present in the token’s ordered Strong-tag table. No missing endpoints, source/English verse mismatches, or Strong-not-on-token cases were found.

The relation links 116,907 distinct Greek tokens to 148,455 distinct KJV words. 41,841 Greek tokens map to multiple KJV words, and 23,025 KJV words map to multiple Greek tokens. This shows many-to-many structure, not incorrectness. The algorithm name and uniform 0.97 score do not demonstrate independent scholarly review. The SQL view `study_nt_greek_interlinear` uses an inner join, so it omits Greek tokens with no alignment; the current repository uses a left join and preserves them.

### Alignment quality classifications

| Classification | Evidence and example |
|---|---|
| Structurally valid | All inspected table endpoints, verse IDs, and Strong links resolve; no cross-verse mismatches. |
| Linguistically plausible but unverified | Simple local associations such as Matthew 1:1 “Ἰησοῦ” / Jesus or John 1:1 “ἦν” / was are plausible from stored gloss and KJV phrase; no independent scholarly validation was performed. |
| Requires scholarly review | Romans 10:9 `source_position` gaps; broad many-to-many links; any review of uniform 0.97 mappings. |
| Suspicious | John 3:16 position 9 `τὸν` / G3588 / gloss “the” linked to “God”; position 17 `ὁ` / G3588 / gloss “who” linked to “Son”. |
| Demonstrably inconsistent with source record | No Greek record was promoted to this category based solely on a surface-level comparison. |
| Missing alignment | John 3:16 position 4 has no alignment; the source token is retained. 18,531 Greek tokens in the complete layer have no direct KJV alignment row (135,438 total minus 116,907 aligned tokens). |

**Database-wide coverage:** 18,531 Greek tokens and 95,706 exact Hebrew tokens have no direct alignment row, based on the distinct aligned-token counts. Lack of a direct link is not necessarily a data error, but the UI must not imply complete word-by-word coverage.

The data generator was not located in the inspected repository search. Both alignment method labels describe algorithmic procedures; confidence scores and `corrected` table naming are not evidence of independent scholarly review.

## 15. Cross-reference and additional research data

**Status — PARTIALLY VERIFIED.**

| Dataset | Observed records | Internal checks and limitations |
|---|---:|---|
| `research_cross_reference` — `LEXICAL_STRONG_OVERLAP`, source 6 | 310,487 | Derived from Strong overlap; not an independently sourced theological cross-reference. `strength_score` and `shared_strong_count` must not be presented as scholarly confidence. |
| `research_cross_reference` — `OPENBIBLE_TSK`, source 8 | 341,382 | Imported-source label differs from derived lexical graph. References commonly use OSIS/range notation such as `1Sam.2.1-1Sam.2.10`; the stored target verse ID resolves to the range’s starting verse. |
| Topics | 10 topics / 4,781 verse links | No missing topic or verse references found. |
| Geography | 40 places / 10,354 links | No invalid coordinates or out-of-range stored scores found. Coordinate truth was not compared to an independent gazetteer. |
| Sentences | 35,101 | No blank sentences, no missing text relation, no verse mismatch; every sentence string is an exact substring of its linked KJV `bible_text`. |
| `sentence_fts` | 35,101 | 35,101 distinct sentence IDs; no missing or mismatched sentence/text/verse links. A `shepherd` query returns sentence records. |
| Study resource links | 2,522 | No missing book, invalid chapter association, or blank URL. URL reachability/licensing was not checked externally. |
| Study verse notes | 6,959 | Count verified; no claim is made here that every note is independently sourced or fact-checked. |

No duplicate `research_cross_reference` rows with the same source, target, and relationship type were found; the table also declares that combination unique. A literal comparison against the canonical `Book chapter:verse` display string flags all 341,382 TSK source and target labels because the imported data uses OSIS-style abbreviations and ranges. The underlying verse IDs resolve. There are 45 TSK records whose stored target verse ID equals the source verse ID; their target labels are multi-verse ranges beginning at that verse (for example `1Sam.2.1` to `1Sam.2.1-1Sam.2.10`), so these are not proven conceptual self-references; they reflect range-to-start-verse representation. The audit did not parse every range label against an independent reference specification.

The KJV text associated with sentence records is verified internally by exact substring match. Cross-reference source labels, target ranges, confidence/strength-score semantics, geographic coordinates, and external resource URL behavior remain only partially verified.

## 16. Application data representation

The code observations below are code-path inspection, not a fresh device/UI run.

### Retrieval and token alignment

- [`loadInterlinearChapter`](lib/features/bible/data/bible_research_repository.dart#L363) retrieves KJV verse IDs, exact Hebrew/Aramaic rows from `original_word_occurrence`, and Greek rows from `study_greek_word_complete`.
- Both language queries `LEFT JOIN` their alignment tables. A missing KJV link therefore does not remove a source token. Hebrew exact records are preferred over fallback records. Greek gloss comes from `g.gloss`.
- Results are grouped by source language and source-word ID, alignment rows are accumulated separately, and words are sorted by verse, language, and `word_position`. Greek Strong tags are collected in `tag_order`. KJV words are not assigned to a neighboring source gloss.
- KJV words without any alignment are collected separately. This preserves the distinction between missing source token, missing alignment, and an English KJV word with no stored source link.

### Missing gloss and UI

- The Hebrew query does not retrieve a KJV-derived gloss. The interlinear model’s `originalLanguageGloss` is nullable.
- [`_InterlinearWordTile`](lib/features/bible/presentation/bible_reader_screen.dart#L1400) displays `-` for a null or blank source gloss and separately displays the original surface form, transliteration (also `-` if absent), lemma, morphology tag, and Strong buttons.
- The KJV relation is rendered separately as `KJV link: ...` rather than substituted for the source gloss. No direct source-language words in a verse produce the message “No direct source-language word links are available for this verse.”
- The main interlinear feature therefore preserves missing-gloss token positions and does not silently assign a neighboring KJV word as a gloss. The database-backed John/Exodus test evidence is in [Section 20](#20-evidence-commands-and-test-boundaries).

### Morphology and lexicon rendering

- [`_loadMorphologyDetails`](lib/features/bible/data/bible_research_repository.dart#L642) loads Greek ordered morphology components and joins descriptions with language `Greek`. Hebrew/Aramaic tags are split on `/` and queried by `word.language`; this loses composite Hebrew descriptions and cannot resolve Aramaic-only codes on rows labeled Hebrew.
- [`_loadLexiconDetails`](lib/features/bible/data/bible_research_repository.dart#L697) uses Greek `study_lexicon_detail` by Strong number or lemma and Hebrew/Aramaic `lexicon_entry` by lemma.
- In the word-study sheet, if `originalLanguageGloss` is absent, `selectedGloss` falls back to the first nonempty lexicon brief gloss. The display label is still “Gloss,” not “Dictionary gloss.” This can conflate contextual gloss with dictionary content in the detail view even though the interlinear tile displays `-`.
- The detail sheet separately renders lemma, Strong number, stored morphology tag/decoded descriptions, lexicon definition, and alignment/provenance fields. Unavailable morphology and lexicon data are presented as unavailable rather than being synthesized.

### Strong’s references and confidence

- Strong buttons call the existing word-study callback with the selected Strong ID; the sheet loads word-study details.
- [`_loadStrongDetails`](lib/features/bible/data/bible_research_repository.dart#L785) queries `strong_entry` by exact Strong string. This is compatible with H IDs but not the zero-padded Greek numeric keys described in [Section 10](#10-strongs-catalog-and-occurrence-audit). The Greek search path can fall back to `study_strongs`, but the detail section can report no Strong dictionary record.
- Alignment details show method, stored confidence, source, version, and license. The UI explicitly says stored confidence is not independent verification. This is appropriate disclosure, but it does not resolve the data quality issue.
- The UI’s language label follows the stored word language; Aramaic-coded OSHB rows therefore appear as Hebrew.

**UI assessment:** Missing glosses and missing direct alignments are represented separately in the main interlinear tile, and source order is preserved. Dictionary fallback labeling and Aramaic language representation are misleading limitations. Error-vs-empty behavior was not runtime-tested in this phase.

## 17. Scholarly reliability risk register

Severity describes the impact if users rely on the affected feature as complete or authoritative. Likelihood describes the chance that the limitation is encountered in ordinary feature use; `Unknown` means record-level scholarly correctness cannot be estimated from available evidence. “Release block” refers to the affected research claim/feature, not basic Bible reading.

### R1 — KJV structure versus independent text authority

- **Severity / likelihood:** Medium / Unknown.
- **Evidence classification:** Direct database query for structure/FTS; independent text comparison UNVERIFIED. Evidence: internal checks pass, but no independent KJV corpus is available.
- **Affected data/feature:** KJV text, search, citation and verse completeness.
- **Impact:** A structurally complete database could still contain transcription, edition, or terminal-verse differences.
- **Biblical accuracy / scholarly reliability:** Accuracy beyond internal references is unverified; scholarly certification is blocked.
- **Release block:** Blocks a claim of independently certified KJV text; does not block basic reading/search.
- **Future action:** Compare against a legally usable, explicitly named KJV edition; report exact verse-level differences without normalization that hides punctuation/spelling variants.

### R2 — Database authority, source lineage, and release selection

- **Severity / likelihood:** High / Unknown.
- **Evidence classification:** Direct file/hash/schema and Phase 1 packaging inspection; production authority BLOCKED. Evidence: A and B differ, and no release artifact/runtime copy establishes authority.
- **Affected data/feature:** All asset-dependent research features and release reproducibility.
- **Impact:** Audits and app behavior may refer to a different asset from a distributed build.
- **Biblical accuracy / scholarly reliability:** Both are affected by unresolved source lineage and differing content.
- **Release block:** Blocks a claim that A is the approved canonical production database.
- **Future action:** Name the authority, preserve both candidates, record source archive hashes/licenses, and verify the actual release artifact/runtime copy.

### R3 — Greek upstream edition and source fidelity

- **Severity / likelihood:** High / Unknown.
- **Evidence classification:** Direct database coverage plus source metadata; upstream fidelity UNVERIFIED. Evidence: UGNT and STEPBible TAGNT are separate layers with different coverage/fields and no available source archive hash or independent collation.
- **Affected data/feature:** Greek text, gloss, Strong and morphology study.
- **Impact:** Users may mistake distinct editions or variant layers for one definitive Greek text.
- **Biblical accuracy / scholarly reliability:** Internal structure is strong; source fidelity and edition equivalence are unverified.
- **Release block:** Blocks “complete, edition-verified Greek interlinear” claims.
- **Future action:** Preserve separate edition identity and compare each source to its exact upstream edition under appropriate license.

### R4 — Greek source gloss annotation

- **Severity / likelihood:** Medium / Medium.
- **Evidence classification:** Direct database field query; gloss semantics PARTIALLY VERIFIED. Evidence: 135,438 nonblank glosses, one `unknown`, and 5,652 angle-bracket values with undocumented local notation.
- **Affected data/feature:** Greek gloss display and word study.
- **Impact:** Users may misread source notation or treat a contextual gloss as a lexical definition.
- **Biblical accuracy / scholarly reliability:** No direct proof of wrong glosses; markup semantics and independent accuracy are unresolved.
- **Release block:** Blocks a claim that every gloss is independently reviewed; not a block to displaying sourced glosses with provenance.
- **Future action:** Obtain source-format documentation and preserve the original gloss separately from rendered/normalized display.

### R5 — Missing Hebrew contextual glosses and metadata

- **Severity / likelihood:** High / High.
- **Evidence classification:** Direct database field query; missing data VERIFIED. Evidence: all 304,400 exact Hebrew tokens lack contextual English glosses; 5,930 lack lemma, transliteration, and Strong.
- **Affected data/feature:** Hebrew interlinear and word study.
- **Impact:** Users see `-` for each contextual gloss and may lack lexical lookup metadata for some tokens.
- **Biblical accuracy / scholarly reliability:** Honest missing-data display is preferable to fabrication; feature completeness is not met.
- **Release block:** Blocks a claim of complete Hebrew contextual interlinear glossing.
- **Future action:** Keep blanks explicit; if adding a sourced gloss layer in future, record source/edition and token-level provenance separately from KJV alignment and dictionary definition.

### R6 — Aramaic token/language ambiguity

- **Severity / likelihood:** High / High in claimed Aramaic usage.
- **Evidence classification:** Direct database joins plus code inspection; language representation PARTIALLY VERIFIED. Evidence: 4,901 exact tokens match Aramaic morphology definitions, but underlying records say Hebrew and app decodes by stored language.
- **Affected data/feature:** Daniel/Ezra Aramaic word study, morphology and language labels.
- **Impact:** Aramaic tokens may be presented as Hebrew and morphology as unavailable.
- **Biblical accuracy / scholarly reliability:** Language classification and independent Aramaic support are not complete.
- **Release block:** Blocks a claim of complete separately supported Aramaic research.
- **Future action:** Establish a source-backed Aramaic language classification and token/lexicon/morphology model, or clearly limit the advertised capability.

### R7 — Strong detail Greek key mismatch

- **Severity / likelihood:** High / High for Greek Strong dictionary detail.
- **Evidence classification:** Direct database key comparison plus code inspection; incompatibility VERIFIED. Evidence: `strong_entry` uses `00001`-style IDs while app queries `G1` exactly; 5,523 normalized matches are inaccessible by that query and 5,324 additional Greek IDs lack legacy entries.
- **Affected data/feature:** Greek Strong dictionary detail panel and search provenance.
- **Impact:** Greek detail can say the Strong definition is unavailable despite catalog or lexicon records existing.
- **Biblical accuracy / scholarly reliability:** Definitions may still be available through `study_strongs`/Greek lexicon, but the data source path is inconsistent.
- **Release block:** Blocks claims that Greek Strong detail lookup consistently exposes all catalog entries.
- **Future action:** Align identifiers with source metadata while preserving original keys, and test every requested Strong example against repository and UI.

### R8 — Zero-occurrence Strong catalog entries

- **Severity / likelihood:** Medium / Medium.
- **Evidence classification:** Direct database count and tag join; semantics UNVERIFIED. Evidence: 5,432 Greek catalog entries have zero `study_strong_occurrence`; 28 appear in Greek token tags despite zero KJV occurrence rows.
- **Affected data/feature:** Strong search, navigation, occurrence counts.
- **Impact:** Catalog-only entries can return no navigable KJV occurrence; source-token appearance and KJV occurrence counts may differ.
- **Biblical accuracy / scholarly reliability:** Not necessarily an error, but expected semantics are undocumented.
- **Release block:** Blocks an unqualified claim that every catalog row has a KJV occurrence.
- **Future action:** Mark catalog-only entries distinctly and explain whether counts cover KJV words, source tokens, or both.

### R9 — Hebrew and Aramaic morphology decoding

- **Severity / likelihood:** High / Medium.
- **Evidence classification:** Direct definition lookup plus code inspection; decoder mismatch VERIFIED. Evidence: `HC/Vpw3ms` composite description is truncated by app splitting, and Aramaic morphology is searched under Hebrew.
- **Affected data/feature:** Morphology in Hebrew, Ezra, and Daniel word-study panels.
- **Impact:** Grammatical information can be incomplete or unavailable despite a stored code definition.
- **Biblical accuracy / scholarly reliability:** Decoded presentation can omit or misrepresent source-provided parsing.
- **Release block:** Blocks a claim of complete morphology decoding for affected codes/languages.
- **Future action:** Validate decoder behavior against stored composite source codes and language-specific dictionaries, including examples and unknown-code handling.

### R10 — Hebrew/KJV algorithmic alignment

- **Severity / likelihood:** High / High for word-level research.
- **Evidence classification:** Direct source-token, morphology, and alignment query; local boundary inconsistency demonstrated, wider accuracy UNVERIFIED. Evidence: Exodus 33:1 position 9 links “hence / thou” in addition to “and / the / people”; six positions lack direct alignments; method is Strong-number-and-order.
- **Affected data/feature:** Hebrew interlinear alignment.
- **Impact:** Users can infer a token-level translation relationship that crosses neighboring token boundaries.
- **Biblical accuracy / scholarly reliability:** One local token-boundary inconsistency is demonstrable; remaining links are not independently validated.
- **Release block:** Blocks a claim that Hebrew alignments are scholarly verified or uniformly accurate.
- **Future action:** Review the full verse and neighboring source tokens; retain algorithm provenance and confidence as metadata, not validation.

### R11 — Greek/KJV alignment

- **Severity / likelihood:** High / Medium.
- **Evidence classification:** Direct database alignment query and prior production-backed repository test; scholarly correctness UNVERIFIED. Evidence: John 3:16 positions 9 and 17 are suspicious, all rows share the algorithm label and 0.97 confidence, and 18,531 tokens lack links.
- **Affected data/feature:** Greek interlinear and KJV word navigation.
- **Impact:** Uniform confidence may be mistaken for certainty; the view may omit unaligned tokens.
- **Biblical accuracy / scholarly reliability:** Structural integrity is verified; independent linguistic correctness is not.
- **Release block:** Blocks a claim of complete scholarly-verified Greek/KJV alignment.
- **Future action:** Review suspicious passages and sample all alignment classes; keep unaligned tokens visible and distinguish confidence from review status.

### R12 — One-to-many lookup and display surfaces

- **Severity / likelihood:** Medium / Medium.
- **Evidence classification:** Direct view and token/tag query; cardinality VERIFIED. Evidence: `study_greek_word_lookup` has 142,719 rows for 135,438 tokens due lexicon fanout; an unqualified scalar Strong field omits first component tags on 241 multi-tag tokens.
- **Affected data/feature:** Direct view consumers and future integrations.
- **Impact:** Duplicate token rows or omitted compound tags can distort output if a view is assumed one row per token.
- **Biblical accuracy / scholarly reliability:** Current repository uses ordered tags, but the SQL view’s shape remains a hazard.
- **Release block:** Blocks treating the view as a one-row-per-token canonical source without deduplication.
- **Future action:** Document cardinality and test view consumers against multi-lexicon and multi-Strong cases.

### R13 — Cross-reference semantics and range representation

- **Severity / likelihood:** Medium / Medium.
- **Evidence classification:** Direct database/source metadata and code inspection; foreign keys VERIFIED, range semantics PARTIALLY VERIFIED. Evidence: 310,487 lexical Strong-overlap relationships are algorithmically derived; 341,382 TSK rows use OSIS/range labels but store a single starting target verse ID. 45 target IDs equal the source start verse, while target labels extend to a range.
- **Affected data/feature:** Cross-reference browsing and interpretation.
- **Impact:** Derived lexical similarity may be misconstrued as theological relation; range links may navigate only to the starting verse.
- **Biblical accuracy / scholarly reliability:** Foreign keys are valid and duplicate edges were not found; source semantics and full range behavior are not independently verified.
- **Release block:** Blocks describing Strong-overlap relations as independently sourced theological cross-references.
- **Future action:** Preserve source type, distinguish derived from imported data, and represent range targets explicitly.

### R14 — Lexicon/contextual gloss conflation

- **Severity / likelihood:** Medium / Medium.
- **Evidence classification:** Direct application-code inspection; UI behavior implemented, semantic labeling limitation VERIFIED. Evidence: the detail sheet falls back to a dictionary brief gloss but labels it “Gloss.”
- **Affected data/feature:** Hebrew and Greek word-study sheet when a contextual gloss is missing.
- **Impact:** Users may treat a dictionary entry as the specific meaning in the verse.
- **Biblical accuracy / scholarly reliability:** Interlinear tile still shows `-`; detail label is ambiguous.
- **Release block:** Blocks an unqualified claim that the detail-sheet “Gloss” is always contextual.
- **Future action:** Keep dictionary brief gloss and contextual source gloss visibly distinct and retain source attribution.

### R15 — Source attribution, rights, and independent verification

- **Severity / likelihood:** High / Unknown.
- **Evidence classification:** Phase 1 source/metadata inspection; external provenance and legal status UNVERIFIED. Evidence: source metadata is present for several layers, but imported-source archive/license lineage is incomplete and no source archive hash exists for the current Greek study source. Database status labels are not external verification.
- **Affected data/feature:** All research datasets and public redistribution.
- **Impact:** Users cannot reproduce every source row or independently assess edition/licensing claims from the current assets alone.
- **Biblical accuracy / scholarly reliability:** Independent scholarly and legal assurance is not established.
- **Release block:** Blocks claims of fully sourced/cleared research datasets until provenance and rights are verified.
- **Future action:** Preserve source archives, hashes, editions, license texts, and transformation scripts in a reproducible manifest.

### R16 — Hebrew token punctuation representation

- **Severity / likelihood:** Medium / Medium in token-level Hebrew display.
- **Evidence classification:** Direct Unicode scan and verse-text query; verse-level marks VERIFIED, token attachment PARTIALLY VERIFIED. Evidence: Exodus 33:1 verse text contains maqaf and sof pasuq, while no tested Hebrew punctuation code point occurs in the exact token surface forms.
- **Affected data/feature:** OSHB verse and token display.
- **Impact:** A token-only display may omit punctuation that is retained in the verse-level text or may not show how punctuation attaches to adjacent words.
- **Biblical accuracy / scholarly reliability:** Does not demonstrate an incorrect word form; it limits claims that token surfaces preserve full punctuation.
- **Release block:** Blocks a claim that the exact-token surface layer alone preserves all Hebrew punctuation.
- **Future action:** Compare verse-level text and tokenization against the named OSHB source specification and document punctuation/maqaf attachment behavior.

## 18. Prioritized recommendations and acceptance criteria

These are future audit/remediation actions only. None were performed in this phase.

### P0 — Establish the authority and source lineage

- **Dependency:** None.
- **Action:** Formally identify the release database; retain A and B until the decision is supported. Preserve hashes, upstream archives, edition identifiers, licensing, transformation scripts, and release asset hashes.
- **Acceptance:** The release asset hash is reproducible and matches an approved manifest; A/B differences are accounted for; source and license lineage is independently reviewable.

### P1 — Validate text and alignment claims

- **Dependency:** P0 source/edition identification.
- **Action:** Compare KJV, TAGNT, UGNT, OSHB, morphology, and alignments against the exact named upstream editions. Review Exodus 33:1 and John 3:16 token by token; document Romans 10:9 source-position semantics; sample additional books and multiword links.
- **Acceptance:** Differences and unresolved cases are recorded at verse/token level; alignment status distinguishes generated, reviewed, and unreviewed data; no confidence score is described as scholarly validation.

### P1 — Correct representation of missing and language-specific data

- **Dependency:** P0 source and schema mapping.
- **Action:** Preserve missing Hebrew glosses as missing; separate contextual gloss from dictionary gloss; establish explicit Aramaic language tagging and morphology/Strong/lexicon linkage, or state the capability is not supported.
- **Acceptance:** Tests prove exact source tokens remain ordered when glosses/alignment are absent; UI labels contextual and dictionary fields separately; Aramaic records are not presented as Hebrew.

### P1 — Reconcile Strong and morphology lookup keys

- **Dependency:** P0 catalog/source key definition.
- **Action:** Resolve zero-padded Greek Strong IDs without losing source values; audit Greek IDs absent from legacy `strong_entry`; retain ordered multi-Strong tags; verify composite morphology and language filtering.
- **Acceptance:** Repository queries for G3670, G3588, G2316, H1696, and H3068 return expected source, lexicon, dictionary, occurrence, and navigation data; composite morphology descriptions match stored source-code definitions.

### P2 — Document research relation semantics

- **Dependency:** Source-identity and alignment review.
- **Action:** Document that `LEXICAL_STRONG_OVERLAP` is derived, define score fields, represent multi-verse TSK targets as ranges, and preserve provenance.
- **Acceptance:** UI and API distinguish imported references from algorithmically derived relationships; range targets navigate to the complete range or explicitly disclose start-only navigation.

### P2 — Add evidence-focused tests after any future implementation

- **Dependency:** The relevant data/model decisions above.
- **Action:** Retain production-asset integrity tests, add focused record-level tests for missing gloss and token order, morphology decoding, Greek Strong key lookup, and suspicious alignment status; keep widget tests separate from production-data tests.
- **Acceptance:** Test reports state whether they validate database relationships, UI appearance, actual database-backed word alignment, or independent scholarly accuracy. No local test alone is described as independent linguistic verification.

## 19. Overall evidence status

| Requirement area | Status | What is established | What remains unestablished |
|---|---|---|---|
| Database A identity and access | VERIFIED / CONFLICTING authority | Exact path, size, hash, SQLite read-only access | Official production/canonical designation |
| KJV structure and internal FTS | VERIFIED internally | Counts, relationships, index population and representative searches | Independent edition/text certification; every expected terminal verse |
| Greek token integrity | VERIFIED internally | Coverage, contiguous word positions, fields, Strong/morph joins | Exact upstream source fidelity and independent linguistic review |
| Greek glosses | PARTIALLY VERIFIED | No blanks; one `unknown`; source notation retained | Gloss semantics/accuracy for every record |
| Hebrew token integrity | VERIFIED internally with punctuation caveat | 304,400 exact tokens, positions, Unicode and source fields; verse text has punctuation not attached to token surfaces in the sample | Independent OSHB archive comparison and corpus-wide punctuation attachment |
| Hebrew contextual glosses | VERIFIED absent | All 304,400 exact tokens lack contextual gloss | Complete Hebrew contextual interlinear feature |
| Aramaic data | PARTIALLY SUPPORTED | 4,901 exact rows match Aramaic morphology definitions | Separate language-labeled corpus and correct app decoding |
| Strong’s records | PARTIALLY VERIFIED | Counts, occurrence totals, catalogs, examples | Greek exact-key detail lookup and independent lexicon verification |
| Morphology | PARTIALLY VERIFIED | All used Greek codes resolve | Complete Hebrew composite and Aramaic language-aware decoding |
| Lexicons | PARTIALLY VERIFIED | Entry counts, definitions, examples and source metadata | Independent lexical authority and contextual gloss equivalence |
| Alignments | STRUCTURALLY VERIFIED; SCHOLARLY ACCURACY UNVERIFIED | Same-verse relationships, endpoint and Strong consistency | Independent token-level correctness; source-generation reproducibility |
| Cross-references/research data | PARTIALLY VERIFIED | Counts, source distinctions, FK validity, sentence substring match | Full range semantics, external-source validation, coordinate/URL verification |
| App representation | IMPLEMENTED with noted limitations | Token preservation, `-`, separate KJV links, stored-confidence warning | Runtime/device validation; Greek Strong detail, Aramaic labeling and gloss-label issues |
| Tests | PRIOR TEST EVIDENCE only | Prior production-backed repository assertions include John 3:16 | Tests rerun for Phase 2; independent scholarly alignment test |

## 20. Evidence, commands, and test boundaries

### 20.1 Database query method

The read-only Dart SQLite runner used in this audit opened Database A with `OpenMode.readOnly`, attached Database B with a read-only URI where required, and set `PRAGMA query_only=ON`. Query files were created under the system temporary directory, not in the project. The command pattern was:

```powershell
dart --packages='.dart_tool\package_config.json' `
  'C:\Users\Personal\AppData\Local\Temp\eden_phase2_runner.dart' `
  'C:\Users\Personal\AppData\Local\Temp\eden_phase2_kjv_core.sql' `
  'C:\Users\Personal\AppData\Local\Temp\eden_phase2_kjv_core.out'
```

The same runner pattern completed with exit code 0 for the focused KJV book-count, Greek, Hebrew, lexicon, alignment, research, FTS, Strong-normalization, Aramaic-tag, Unicode-export, cross-reference, and research-edge query batches. These SQL result files were temporary audit outputs, not project changes. Initial draft statements with incorrect quoting/column names failed and were replaced by focused corrected statements; no finding in this report relies on a failed statement. Longer broad exploratory batches that did not complete were excluded from evidence.

Hebrew Unicode analysis used a read-only Dart export of the exact source-7 surface forms followed by .NET Unicode normalization/category checks. The output was 304,400 tokens, zero NFC differences, 304,400 Hebrew-script/RTL-range tokens, 303,139 tokens with combining marks, 247,009 cantillation-mark code points, 1,034,206 vowel-point code points, and zero format controls. The `python` executable was not available (`python` was not recognized); this command failure was an environment limitation, not a database-open or corruption result.

The database identity commands were run separately for each asset:

```powershell
Get-Item -LiteralPath 'C:\Users\Personal\Desktop\Eden\assets\database\EDEN_BIBLE_FINAL_RESEARCH_1.0_compressed.db' | Select-Object FullName,Length
Get-FileHash -LiteralPath 'C:\Users\Personal\Desktop\Eden\assets\database\EDEN_BIBLE_FINAL_RESEARCH_1.0_compressed.db' -Algorithm SHA256
Get-Item -LiteralPath 'C:\Users\Personal\Desktop\Eden\EDEN_BIBLE_FINAL_RESEARCH_1.0.db' | Select-Object FullName,Length
Get-FileHash -LiteralPath 'C:\Users\Personal\Desktop\Eden\EDEN_BIBLE_FINAL_RESEARCH_1.0.db' -Algorithm SHA256
```

Their results are the exact sizes and hashes in [Section 3](#3-database-identity-and-audit-target).

### 20.2 Prior tests and actual results

No Flutter test command was run in Phase 2. The following exact commands and results are **prior Phase 1 evidence** recorded in [EDEN_PHASE_1_DATABASE_AUTHORITY_AND_PRESERVATION_AUDIT.md](EDEN_PHASE_1_DATABASE_AUTHORITY_AND_PRESERVATION_AUDIT.md#L115), not reruns for this report:

| Exact command | Recorded result | What it verifies / does not verify |
|---|---|---|
| `flutter test test/unit/bible_research_database_inventory_test.dart` | Exit 0; 1 test passed | Opens the configured asset read-only; checks schema/population thresholds and Greek lexicon license rows. Not a word-alignment correctness or UI test. |
| `flutter test test/unit/bible_repository_test.dart --plain-name 'interlinear data preserves source order, status, and many-to-many links'` | Exit 0; 1 test passed; recorded duration 1m12s | Uses the production asset. Checks Genesis 1:1 Hebrew token/status/link behavior; John 3:16’s 26 ordered positions, source glosses and stored links at positions 4/9/17; Exodus 33:1 token positions and six unaligned tokens; Romans 10:9 token count. It tests what the database-backed repository returns, not whether alignments are independently scholarly-correct. |
| `flutter test test/widget/bible_reader_search_test.dart --plain-name 'Study Mode keeps the KJV visible and opens word study details'` | Exit 0; 1 widget test passed | Checks widget text/actions with fake repository data. Not a production database alignment test, visual device test, or scholarly verification. |

**John 3:16 test conclusion:** Yes. A prior production-asset repository test explicitly checked 26 ordered tokens, positions 4/9/17, glosses `<the>`, `the`, `who`, and stored alignments (none, `God`, and `Son`, respectively). This verifies database-backed word-level behavior as stored; it does **not** establish that the “God” or “Son” links are linguistically correct.

### 20.3 Evidence boundaries

- Foreign-key validity, same-verse joins, record counts, source fields, and order are structural evidence only.
- Stored “VERIFIED” status, source name, method label, and confidence score are not independent scholarly review.
- The database’s own English gloss, Strong entry, morphology description, or KJV link cannot independently certify its corresponding source record.
- No external KJV/Greek/Hebrew/Aramaic corpus was used. Source-fidelity and scholarly comparisons requiring one remain unverified.
- No build, migration, import, test that rewrites databases, UI device session, or release-runtime inspection was performed in this phase.

## 21. Conclusion

Database A is a useful, internally consistent candidate asset with substantial KJV, Greek, Hebrew, lexicon, morphology, and alignment data. It is not established as the canonical production database, and the audit did not establish independent textual or scholarly correctness of the complete corpus.

The strongest verified outcomes are internal KJV structure/FTS, exact Greek and Hebrew token order, source-preserving missing-gloss behavior, and referential integrity of the alignment tables. The strongest unresolved or adverse outcomes are absent Hebrew contextual glosses, ambiguous Aramaic language representation, Greek Strong detail key incompatibility, Hebrew/Aramaic morphology decoding limitations, and suspicious alignment assignments—especially Exodus 33:1 position 9 and John 3:16 positions 9 and 17.

The appropriate public description is therefore **“interlinear and word-study data are present, with documented source and alignment limitations,”** not “fully complete” or “independently verified.” No Phase 3 work was started.
