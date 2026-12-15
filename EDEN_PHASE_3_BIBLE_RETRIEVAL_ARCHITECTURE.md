# Eden Bible Phase 3 — Retrieval Architecture

## Status

This document describes the Phase 3 retrieval foundation currently implemented. It is an incremental extension of the existing Flutter app and packaged KJV SQLite asset, not a replacement database or a claim that every requested Phase 3 capability is complete.

## Retrieval flow

1. **Request planning** — `BibleRetrievalPlanner` deterministically extracts references, Strong's identifiers, quoted phrases, occurrence targets, topic terms, and retrieval intents. It emits a bounded `BibleRetrievalPlan` containing evidence tasks, source requirements, context needs, result limits, ranking signals, and deduplication intent.
2. **Mode policy** — `EdenAiModeWorkflowPlanner` continues to determine each AI mode's focused retrieval behavior and budget. It carries the typed Bible plan alongside its existing mode-specific queries; the plan does not override all existing mode policy.
3. **Reference parsing and validation** — `BibleReferenceParser` recognizes common canonical names, abbreviations, dot notation, Roman-number book prefixes, verse ranges, and multiple references. `BibleSearchRepository` validates requested verse boundaries against rows in the actual database before returning explicit passages.
4. **Database retrieval** — Existing repositories use the configured packaged database read-only. Scripture retrieval preserves the stored KJV verse text and verse boundaries. Word and phrase occurrence queries use the English occurrence data where available. Strong, lexicon, morphology, topic, and cross-reference queries continue to use their existing database-backed paths.
5. **Context assembly** — `AIContextBuilder` requests translation-aware Scripture, bounded verse-centered context when appropriate, and typed English word/phrase summaries for occurrence tasks. It builds `BibleEvidencePackage` with primary Scripture, related Scripture, research records, unique-reference counts, and coverage warnings; retrieval failures are represented rather than converted to fabricated evidence.
6. **Provider handoff** — The resulting context is passed through the existing AI request/gateway flow. Database evidence informs generation; the model is not treated as the source of stored verse text or lexical records.

## Data and integrity boundaries

- The configured asset remains `assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0_compressed.db`. Phase 3 did not modify or recreate it.
- The asset contains KJV text only. Exact English occurrence retrieval requires an explicitly selected translation and does not silently substitute KJV when none is selected.
- English token occurrences and Strong/original-language occurrences are separate evidence types. A shared English word does not establish a Greek or Hebrew lemma.
- Cross-reference edges retain their stored source, target, type, and direction. Imported TSK relationships remain distinguishable from derived Strong-overlap relationships.
- Topic records are sparse and derived from Strong-linked associations; they are not a complete doctrinal or semantic index.
- Counts and result pages describe the rows in the relevant packaged dataset. Completeness beyond that dataset has not been independently certified.

## Ranking and deduplication

Ranking remains source-aware rather than pretending that unlike evidence can share one validated numeric score. Exact passage results are preferred for explicit references; topic matches expose match type; stored cross-reference relations retain their source/type and stronger direct stored relationships precede lexical-overlap candidates. Canonical reference order is used where relevant for stable output. Scripture duplicates are merged by reference while preserving distinct retrieval paths/provenance in the evidence package.

## Bounded behavior

The planner clamps query and result budgets. Occurrence summaries are limited to a small page, context windows are bounded, and reference expansion is limited by the existing mode plan. Whole-book retrieval is available as a paginated repository operation but is not yet a complete AI-mode workflow.

## Deliberate non-goals and remaining work

This implementation does not add embeddings, external search, a second Bible database, new Bible translations, or invented relationships. Comprehensive concept ontologies, robust semantic/doctrinal retrieval, relation-category classification, full-book AI workflows, and a single cross-source calibrated ranking model remain future work. See the acceptance matrix and implementation report for specific capability status.
