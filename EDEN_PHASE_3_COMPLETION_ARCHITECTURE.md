# Eden Bible Phase 3 Completion — Architecture

## Status and boundaries

This is an incremental extension of the existing Phase 3 implementation and packaged KJV SQLite asset. It does not replace the database or claim a validated semantic-search capability. The original, pre-edit forensic baseline is recorded in [EDEN_PHASE_3_COMPLETION_FORENSIC_AUDIT.md](./EDEN_PHASE_3_COMPLETION_FORENSIC_AUDIT.md).

## Retrieval flow

1. `BibleReferenceParser` and `BibleRetrievalPlanner` identify explicit passages, book requests, chapter ranges, topic/doctrine intents, and lexical targets. Query and result budgets remain bounded.
2. `EdenAiModeWorkflowPlanner` routes requests by intent and mode. Ordinary writing tasks bypass Bible retrieval. Word Study remains lexical-target driven and does not run the topical concept-expansion path.
3. `BibleSearchRepository` reads actual packaged Bible rows for exact references, phrase/word search, bounded verse context, and ordered book/range samples. Book and range sampling returns counts and completeness metadata; sampled verses are in canonical book/chapter/verse order.
4. `BibleResearchRepository.searchConceptEvidence` adds a bounded, KJV-only evidence layer: curated phrase and word query hints, sparse stored topic records, nearby passage context, and stored cross-reference edges. It reuses existing repository APIs and does not create database records.
5. For whole-book Study and Research requests, the repository returns a complete chapter/verse-count index and then retrieves bounded, evenly distributed chapter-section excerpts under the remaining item budget. Ask retains its existing bounded book sample. The provider receives processed/omitted chapter coverage and representative verse evidence; no section summary is synthesized or substituted for the source text.
6. `AIContextBuilder` selects retrieval depth by mode (focused Ask, Study, or Research), applies item/character ceilings, merges duplicate evidence while preserving methods/classifications, and includes explicit partial-coverage/failure notices.
7. `EdenAiContextItem` carries retrieval method and classification in the serialized request. The server validates these optional fields and includes them in the provider context header so the model can distinguish evidence selection methods.

## Topic and concept retrieval

The concept catalogue supplies finite, authored search expressions for eight requested concept families: justification by faith; grace and salvation; holiness and sanctification; transformation into Christ's image; faith and works; the Holy Spirit's work; the kingdom of God; and redemption and reconciliation.

Each expression has a classification, relationship description, and reason. Direct phrases, English lexical matches, and related wording are kept distinct. These expressions are query hints, not verified synonyms or stored topic relationships. The result retains exact verse text and query evidence. Sparse database topic rows, adjacent context, and stored relations are added only as their actual sources permit. The method is lexical/phrase/topic/cross-reference retrieval, not semantic similarity.

No comprehensive alias ontology, theological entailment engine, embedding index, or external vector service is present.

## Retrieval classification and provenance

Each provider context item can include:

- `exact`: explicit passage/reference lookup.
- `phrase`: phrase/full-text matching.
- `lexical`: exact English word occurrence search.
- `relatedConcept`: where a query expression explicitly declares related wording; not proof of synonymy. The current catalogue does not assert verified aliases.
- `contextual`: adjacent passage context or bounded book/range sample.
- `crossReference`: evidence reached through a stored directed edge.

The retrieval method is separately retained (for example, exact passage lookup, KJV phrase search, stored topic record match, or stored edge). Existing provenance and stored direction/type remain present in research records. No confidence score is invented.

## Cross-reference handling

The existing query reads both incoming and outgoing stored edges and retains the original source passage, target passage, direction relative to the queried anchor, stored type, source metadata, and available counts/scores. Same endpoints with different stored types are not collapsed. Actual stored types include `OPENBIBLE_TSK` and `LEXICAL_STRONG_OVERLAP`; the latter remains explicitly a derived lexical-overlap candidate. No unsupported quotation, fulfilment, parallel, typological, or doctrinal category is inferred, and reverse edges are not fabricated.

## Book and range coverage

Whole-book retrieval uses a bounded canonical sample from the real database. Small books may fit completely; larger books are sampled across the ordered rows. Chapter-range retrieval validates the requested range against database coverage and samples across represented chapters. Both paths pass verse boundaries, totals, selected translation, retrieval method, and a complete/partial coverage notice downstream.

For Study and Research whole-book requests, the structural index covers every chapter with its database verse count, while detailed verse text is sampled from only a bounded set of chapters. The context labels these separately and names omitted chapters. This is representative section sampling, not complete chapter text, chapter-by-chapter synthesis, chronological analysis, or proof that every sampled extract supports a whole-book claim. If a request cannot fit the local context budget, the model receives a coverage limitation rather than an exhaustive claim.

The section query can be bounded by `maxSections`; it selects evenly distributed chapters in canonical order and samples bounded verse offsets within each. The provider context records how many chapters were represented and omitted. No intermediate model summaries, accumulated section summaries, synthesis pass, or token-budget accounting has been implemented.

## Context and provider budgets

Flutter applies a 16,000-character total and 10,000-character per-item ceiling, plus mode-specific item/query limits. The backend retains its independent request ceilings (16 context items, 12,000 characters per item, and 100,000 UTF-8 bytes total). Character and byte ceilings are not token budgets; the provider's remaining token capacity is not measured by this implementation.

External web research remains distinct from local Bible database evidence.

## Mode behavior

| Mode | Retrieval policy |
|---|---|
| Ask | Focused passage/context and concept depth; no broad concept expansion for ordinary non-biblical or writing requests. |
| Study | More contextual and topical evidence, bounded book/range coverage, and coverage disclosures. |
| Research | Broadest configured local concept/cross-reference depth with source and direction metadata; external web evidence remains separate. |
| Word Study | Existing Strong's, lexicon, morphology, occurrence, and alignment paths; explicit translation selection is respected, no automatic KJV substitution, and concept expansion is not triggered as a lexical substitute. |

These policies share repositories but differ in planner depth and query budgets. They do not turn the model into a database lookup engine: local rows are evidence supplied to the model for explanation.

## Verified extension and remaining boundary

The actual packaged-database tests verify the Genesis chapter/verse index, bounded chapter selection, whole-book coverage disclosure, selected conceptual queries, and stored lexical-overlap provenance. The source schema only supports generic imported `OPENBIBLE_TSK` references and algorithmically derived `LEXICAL_STRONG_OVERLAP` edges. The application does not upgrade these records into quotation, prophecy/fulfilment, typology, doctrinal, or other unsupported scholarly relations. The authored concept catalogue remains conceptual/lexical retrieval; no embedding model, vector store, or semantic similarity mechanism exists.
