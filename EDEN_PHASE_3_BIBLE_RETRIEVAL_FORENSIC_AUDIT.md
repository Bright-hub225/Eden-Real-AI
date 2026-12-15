# Eden Bible Phase 3 — Bible Retrieval Forensic Audit

## 1. Scope and preservation

This audit records the retrieval implementation and configured packaged database before Phase 3 application-code edits.

| Item | Finding |
|---|---|
| Branch / HEAD | `main` / `d1cf4c95e8833156e0a2891a241a2c9b6acee252` |
| Initial worktree | 174 status entries: 89 tracked modifications, 85 untracked paths, 0 staged changes, 0 deletions. Existing work was left intact. |
| Configured database | `assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0_compressed.db` |
| Database access | Inspected read-only using Node's built-in SQLite driver; no schema or database records were changed. |
| Initial validation | `flutter analyze --no-pub` passed with no issues (242.3 seconds). Earlier Phase 4 report records 29 production-database repository tests and 24 Bible/search widget tests passing; those are prior results, not a fresh Phase 3 run. |
| Later validation blocker known at baseline | The earlier full Flutter run had two failures in the packaged-database diagnostics test: a two-minute timeout followed by a locked temporary SQLite directory during teardown. Backend Vitest remains Defender-blocked as documented in the Phase 2 validation report. |

No Phase 3 application files were modified before these findings were recorded.

## 2. Database identity and inventory

The configured asset is Database A from the Phase 1 authority audit. Its SHA-256 was rechecked as `7F3B48AA0BA1D759C19FF14843C3EC63D98ADA069480414877BC72C0C9371472`.

| Measure | Observed value |
|---|---:|
| File size | 777,097,216 bytes |
| SQLite `user_version` / `application_id` / `schema_version` | 2000 / 1162755662 / 194 |
| Tables / views / explicit indexes | 67 / 12 / 46 |
| Canonical books / chapters / verses | 66 / 1,189 / 31,102 |
| Translations | 1: KJV |
| KJV `bible_text` records | 31,102 |
| `bible_fts` / `sentence_fts` rows | 31,102 / 35,101 |
| English `word_occurrence` rows | 790,612 |
| Strong-linked occurrence rows | 374,069 |
| Original-language verses / occurrences | 54,113 / 660,250 |
| Hebrew exact-token / fallback rows | 304,400 / 227,196 |
| Greek `study_greek_word_complete` / corrected KJV alignment rows | 135,438 / 172,002 |
| Hebrew alignment rows | 524,135 |
| Stored topics / topic-to-verse associations | 10 / 4,781 |
| Research cross-reference rows | 651,869 |
| Study-facing cross-reference rows | 341,382 |

The database contains KJV text and stored derived or imported research layers. The asset name includes “compressed,” but the file is a normal SQLite database. This audit does not establish independent textual, lexical, theological, or scholarly correctness. The existing Phase 1 and Phase 2 data-integrity audits contain further provenance and source-license limitations.

### 2.1 Dataset relationships and quality boundaries

- The canon, book, chapter, verse, translation, and Bible text tables provide normalized KJV passage retrieval. The verse/text records resolve through foreign keys.
- `word_occurrence` is keyed by text and token position and has indexes on normalized token and verse/text order. It supports exact English-token retrieval independently of original-language alignments.
- `original_word_occurrence` has 660,250 records: 128,654 Greek records, 227,196 Hebrew lexeme-fallback records, and 304,400 exact Hebrew source-token records. The exact Hebrew set contains 5,930 records marked `OSHB_NO_STRONG`; those are valid tokens without a Strong link, not missing occurrences. No Aramaic language partition was found in this table. The separate Strong occurrence table's combined `Hebrew/Aramaic` label does not prove record-level Aramaic token identity.
- `study_word_alignment` contains 524,135 many-to-many English/original-token alignments. Its uniqueness key includes English occurrence, original occurrence, and source. Alignments therefore are evidence links, not a one-to-one language translation. Greek links use the distinct corrected Greek alignment table.
- The 10 stored topic names are Covenant, Faith, Forgiveness, Grace, Holy Spirit, Kingdom of God, Love, Prayer, Salvation, and Wisdom. Each is marked `DERIVED_STRONG_LEXICAL`, all from source 6. All 4,781 topic links have the relationship type `KJV_LEXICAL_SEARCH` and stored confidence 0.9; they are derived lexical associations, not an independently reviewed or comprehensive doctrinal index. The `(topic_id, verse_id)` pairs are unique.
- `research_cross_reference` has 341,382 `OPENBIBLE_TSK` records from source 8 and 310,487 `LEXICAL_STRONG_OVERLAP` records from source 6. Source/target verse foreign-key checks returned zero missing endpoints. The `(source_verse_id, target_verse_id, reference_type)` key is unique, but 30,952 endpoint pairs occur under multiple relationship types and must not be collapsed in a way that loses provenance/type. The study-facing TSK table has the same 341,382-row count; it is not an independent corpus.
- The database includes `bible_fts`, `sentence_fts`, Strong, lexical, morphology, topic, geography, notes, and two cross-reference layers. A database feature's presence does not mean every user request already invokes it.

## 3. Existing retrieval architecture

The Flutter app opens the configured asset through the shared read-only `EdenDatabaseService`; Riverpod repositories share that service. The Bible database is client-side. Eden AI builds local context on the client and sends the resulting context to its gateway; the backend does not open this SQLite asset.

| Capability | Current implementation and actual behavior |
|---|---|
| Exact passage / chapter | `BibleReferenceParser` resolves a single `Book chapter[:verse[-verse]]` against discovered book/chapter locations. `BibleSearchRepository.search` joins normalized book/chapter/verse/text data and returns stored KJV text in verse order. |
| Scripture text search | `BibleSearchRepository` tries verse-level FTS5, normalized `LIKE`, then approximate matching. FTS uses `bm25`; results include a total and approximate-match metadata. |
| Topic retrieval | `BibleResearchRepository._searchTopics` searches only stored topic names/descriptions using substring `LIKE`, then joins topic-to-verse links and KJV text. |
| Deep research | `deepResearch` extracts up to three useful terms, searches KJV, then topics and places; explicit references additionally query cross-references, Strong records, and morphology. |
| Word / phrase search | The Scripture search screen supports “word” and “phrase” modes. FTS is used first; English `word_occurrence` exists in the database but is not the common search/result contract. |
| Original-language study | Interlinear chapter loading uses Hebrew/Aramaic-labeled source-token records plus Hebrew alignments, or Greek complete-token records plus corrected Greek alignments. It preserves source order, many-to-many alignments, and unlinked KJV words. Strong, lexicon, morphology, and original-language occurrence lookups use stored database records. |
| Cross-references | `_searchCrossReferences` resolves one input verse and queries outgoing `research_cross_reference` edges, ordered by stored strength and canonical target order, retaining the stored relation/source fields. |
| AI context | `EdenAiModeWorkflowPlanner` selects queries by mode using deterministic patterns. `AIContextBuilder` concurrently retrieves planned Scripture/research, attaches related Scripture references, limits the context, and preserves retrieval failure status. |
| Mode integration | Ask, Study, Research, and Word Study have different query-budget and retrieval decisions. However, the existing mode plan is not a typed multi-intent Bible retrieval plan; one initial reference and a small set of raw topic terms can dominate selection. |

Primary implementation paths include [EdenDatabaseService](./lib/core/database/eden_database_service.dart), [BibleRepository](./lib/features/bible/data/bible_repository.dart), [BibleSearchRepository](./lib/features/bible/data/bible_search_repository.dart), [BibleResearchRepository](./lib/features/bible/data/bible_research_repository.dart), [BibleReferenceParser](./lib/features/bible/domain/bible_reference_parser.dart), [EdenAiModeWorkflowPlanner](./lib/features/eden_ai/domain/eden_ai_mode_workflow.dart), [AIContextBuilder](./lib/features/eden_ai/domain/ai_context_builder.dart), and [LocalBibleContextRetriever](./lib/features/eden_ai/data/bible_context_retriever.dart).

## 4. Verified weaknesses and limitations

1. **No typed retrieval-intent plan.** Existing mode plans carry Bible queries and research-category queries but not a structured list of exact passage, topic/doctrine, occurrence, Strong/lexical, cross-reference, context, and comparison intents with their evidence requirements.
2. **Multiple passages are not a first-class search operation.** The AI workflow can extract multiple references in some modes, but the repository parser/search handles one reference at a time. Ask's first exact reference can take precedence over other relevant references or the accompanying concept.
3. **Reference validation is incomplete at the repository boundary.** The parser checks book/chapter existence and numeric ordering but has no database verse-bound information. A range that extends past the last verse can return only the existing subset from `search`; citation resolution may later reject it, but the raw retrieval result is incomplete rather than an explicit error. Invalid reference-shaped text can also proceed into text/fuzzy search.
4. **Passage context is implicit and budget-driven.** Study may add a chapter query, but it does not select a paragraph/context window based on retrieval intent. The query's result limit can return only the beginning of a chapter; relevant preceding/following passages are not a typed context decision.
5. **Topic coverage is sparse and explicitly derived.** Only 10 stored concepts exist, all from one Strong-lexical derivation. Searching the table by `LIKE` does not provide broad doctrine/topic coverage, synonym types, contradictions, or independent semantic evidence.
6. **KJV word occurrence is not separated from approximate text search.** Exact token records and indexes exist, but the general phrase/word search path can fall back to substring `LIKE` and approximate matches. Such results must not be represented as exact whole-word occurrences or complete occurrence counts.
7. **Occurrence completeness is not exposed as a common retrieval result.** Strong-linked counts describe rows in a particular packaged dataset; exact source-token rows, unlinked English words, and KJV token counts have different coverage and must remain distinct.
8. **Cross-reference coverage is one-directional in the app query.** The repository queries source-to-target edges for a single verse. It does not expose an inbound edge as a distinct direction, nor does the result package retain multiple retrieval paths/coverage. Existing TSK and algorithmic Strong-overlap relationships must remain visibly distinct.
9. **Ranking and deduplication are inconsistent across retrieval paths.** FTS uses BM25 and cross-references use stored strength; topic rows are canonical-reference ordered; deep research concatenates term results. Deduplication can merge equal-title topic records while retaining only the first item-level metadata. There is no common, explainable relevance ordering or coverage report.
10. **Failure and no-match semantics differ.** Search may return approximate candidates after no exact text match. Topic search with no matching topic is not the same as no relevant Scripture. Research query failures are tracked at the AI context layer, but no shared package explains which requested evidence types were unavailable or skipped.
11. **No semantic embedding index exists.** The available defensible baseline is deterministic reference parsing, exact FTS/whole-token search, the small derived topic layer, actual Strong/lexical records, explicit related-term expansion, and stored cross-references. These do not amount to unconstrained semantic understanding.
12. **No user-facing relation categories beyond stored data are available.** TSK and lexical-overlap labels can be preserved; quotation, fulfillment, doctrinal, typological, or narrative categories must not be invented from topical similarity.

## 5. Initial performance observations

Representative queries were measured read-only against the packaged asset using Node's built-in SQLite driver on this Windows workstation. This is a one-run local database measurement, not an Android-device or cold-start benchmark.

| Query path | Observed plan | One-run elapsed time |
|---|---|---:|
| Exact John 3:16–18 passage join | Uses book-name, chapter, verse-range, and Bible-text indexes | <1 ms (reported 0 ms) |
| Exact English occurrence `normalized_word='love'` | Uses `idx_word_occ_normalized` | <1 ms |
| Strong occurrence `G26` | Uses `idx_strong_occ_strong` | 1 ms |
| Outgoing cross-reference lookup | Uses `idx_rx_source` | 1 ms |
| Phrase/full-text FTS | FTS5 virtual-table match, BM25 ordering | 4 ms |
| Stored topic name/description lookup | Scans a 10-row `research_topic` table | <1 ms |
| `PRAGMA quick_check` over the 777 MB packaged asset | Full SQLite quick-check | 47.9 s |
| Streaming SHA-256 of the packaged asset | Sequential file read | 4.3 s |

The query plan supports using the existing indexes; no database index or schema change is justified by this measurement. The independent prior full-Flutter test run timed out during the packaged-database diagnostic after two minutes; diagnostics run both a database check and a full-file hash and inspect schema metadata. That test limitation is recorded separately from these SQLite-driver measurements.

## 6. Proposed implementation architecture

1. Add a deterministic typed `BibleRetrievalPlan` that can hold multiple intents, parsed references, topic/word/Strong targets, context requirements, required datasets, query/result budgets, ranking inputs, and deduplication rules. Keep mode planning as a policy layer that selects which planned evidence is necessary.
2. Extend reference handling to parse and validate multiple same- and cross-book references against actual locations and actual verse boundaries. Preserve input order and original query text. Explicit invalid references must fail clearly and never turn into fuzzy Scripture matches.
3. Reuse the packaged database and its indexes: exact passage joins; FTS/whole-word occurrence queries; the small derived topic index; actual Strong, morphology, lexicon, and alignment records; and stored cross-reference relations.
4. Add a structured evidence package with primary passage evidence, contextual expansion, related-topic candidates, word occurrences, lexical evidence, cross-reference direction/type/source, ranking explanation, result coverage, and explicit limitations. Preserve exact KJV text and relation provenance; mark topical/lexical associations as secondary evidence.
5. Rank using deterministic signals available from the source: exact reference/token/phrase, stored relation type/source, exact topic association, contextual match, and canonical ordering as a stable tie-break. Do not equate frequency or stored confidence with scholarly authority.
6. Deduplicate identical verse evidence while retaining all distinct retrieval paths and relation metadata. Bound query count, result count, context expansion, and occurrence pagination.
7. Integrate the same retrieval foundation through the existing AI context builder, with mode-sensitive policy: Ask stays focused, Study adds context/topic/cross-references, Research composes multiple evidence types, and Word Study requires lexical records only for lexical requests.
8. Do not change the Bible asset, translation policy, database schema, unrelated UI, or server provider logic unless a traced client/gateway contract requires it.

## 7. Acceptance tests proposed from the baseline

- Parse all canonical book names and supported aliases against actual database locations; validate individual verses, short/long ranges, invalid books, invalid chapters/verses, and out-of-range ends.
- Retrieve `Genesis 1:1`, `John 3:16`, `Romans 8:28–39`, a complete chapter, and multiple separated passages in user order with exact stored KJV text and verse boundaries.
- Reject invalid reference-shaped input without returning fuzzy or approximate alternative passages.
- Verify contextual expansion returns requested context only within a bounded window and remains reference ordered.
- Test actual database retrieval for all supported stored topics, explicitly classify their derived lexical relationship, and distinguish unsupported concepts from empty exact-text results.
- Test exact English word occurrences (`love` versus `lovely` / `beloved`), phrase hits, counts, book distribution, pagination, and actual Strong/Greek/Hebrew evidence without inventing alignments.
- Test cross-reference source type, direction, duplicate endpoint pairs, target resolution, no-reference behavior, and preservation of TSK versus lexical-overlap provenance.
- Test compound passage+topic+cross-reference and comparison plans, plus ordinary writing/no-Bible-retrieval behavior, in Ask, Study, Research, and Word Study.
- Test ranking and deduplication on database-backed candidates; assert exact/relevant passages rather than merely non-empty output.
- Measure representative query plans/timings against the actual packaged database; do not infer device performance from this local run.

## 8. Status

This is the pre-implementation forensic audit. Existing exact passage, FTS, original-language, Strong, topic, cross-reference, and AI-context paths are real and already use the configured packaged database. They do not yet constitute the requested comprehensive, typed, multi-intent retrieval engine. Phase 3 implementation and acceptance validation remain in progress; this audit is not a completion claim.
