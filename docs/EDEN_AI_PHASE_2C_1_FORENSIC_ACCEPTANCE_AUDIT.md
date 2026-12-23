# Eden AI — Phase 2C.1 Forensic Acceptance Audit

## Scope and Repository State

This was a read-only audit of the existing Phase 2C.1 implementation. Source and database files were not modified. The requested [audit report](/C:/Users/Personal/Desktop/Eden/docs/EDEN_AI_PHASE_2C_1_FORENSIC_ACCEPTANCE_AUDIT.md) is the only report file added.

The repository retains pre-existing tracked modifications and untracked work. The Phase 2C.1 implementation is the same set of Dart, TypeScript and test changes inspected below.

## 1. Verified Implementation

### 1.1 Database and repository resources

The audit confirmed real runtime rows for:

- `G25`: surface form `Ἀγαπήσεις`, transliteration `Agapēseis`, lemma `ἀγαπάω`, transliteration `agapaó`, and compact Strong definition.
- `H7225`: lemma `רֵאשִׁית`, transliteration `reshith`, and compact Strong definition `beginning, chief`.
- The compact `STRONGS_WORD` IDs are lower-case in SQLite; repository code normalizes them to display IDs such as `G25` and `H7225`.

Existing repository behavior correctly:

- Loads compact interlinear chapters by verse with caching.
- Retrieves Strong entries from `STRONGS_WORD`.
- Returns stored morphology codes from `INTERLINEAR_WORD.MORPHOLOGY_ID`.
- Explicitly labels stored morphology codes as undecoded.
- Returns English alignment glosses and interlinear surface forms.
- Keeps uncertain H-prefixed language identity as uncertain rather than controlled Aramaic identity.

### 1.2 Pipeline path found

The traceable implementation path is:

1. SQLite: `INTERLINEAR_WORD`, `STRONGS_WORD`, `VERSE`, `kjv_verse` and mappings.
2. Flutter repository: `BibleResearchRepository`.
3. Existing lookup methods: `_searchStrongs`, `_searchLexicon`, `_searchMorphology`, `loadInterlinearChapter` and `loadWordStudyDetails`.
4. Structured evidence model:
   - `BibleOriginalLanguageEvidence`
   - `EdenAiOriginalLanguageEvidence`
5. AI conversion: `_researchItemToContext` in `ai_context_builder.dart`.
6. Evidence normalization: `EdenAiEvidenceNormalizer`.
7. Evidence evaluation: `EdenAiEvidenceEvaluator`.
8. Flutter JSON: `EdenAiRequest.toJson`.
9. Node parsing: `parseEdenRequest`.
10. Generation prompt: `buildProviderMessages`.
11. Review: `buildEvidenceLedger`, `buildReviewMessages` and `buildCorrectionMessages`.

The exact database test trace for G25 is implemented in `test/unit/bible_repository_test.dart` around the “Original-language evidence resolves Greek and reports unresolved IDs” test.

### 1.3 Evidence model integrity

The model supports:

- Optional surface form, original script, transliteration, lemma and Strong ID.
- Optional language, morphology code and lexical/gloss fields.
- Optional book, chapter, verse and immediate context.
- Explicit completeness and lookup-status enums.
- Source record IDs.

Missing values are optional and omitted from JSON. This prevents invented `null` fields from becoming string values in the Dart model.

## 2. Verified Test Coverage

### 2.1 Executed Phase 2C.1 tests

The implementation report documents 127 passing targeted Flutter tests and 15 passing native Node tests. The focused Phase 2C.1 Flutter tests also passed.

Phase 2C-specific test inventory:

- `bible_repository_test.dart`: “Strong search returns final linked records and their KJV occurrence”
  - Real database H7225 lookup, transliteration, references and occurrence count.
- `bible_repository_test.dart`: “Greek Strong search completes through the morphology query”
  - Real database G25 availability.
- `bible_repository_test.dart`: “Original-language evidence resolves Greek and reports unresolved IDs”
  - Real G25 repository lookup and constructed `G999999` unresolved lookup.
- `bible_repository_test.dart`: “Strong occurrence summaries count records”
  - Real G25 package occurrence counts.
- `bible_repository_test.dart`: Greek/Hebrew lexicon and exact lemma tests
  - Real G3056, H430 and H4428 records.
- `bible_repository_test.dart`: “lexicon and morphology searches return stored linked information”
  - Real stored morphology codes and unavailable decoded descriptions.
- `bible_repository_test.dart`: Hebrew uncertain-Aramaic-origin test
  - Real text-only Aramaic hints remain uncertain rather than controlled identity.
- `bible_repository_test.dart`: compact interlinear tests
  - Real G25/H7225 interlinear forms, transliteration, morphology and gloss behavior.
- `ai_context_builder_test.dart`: “structured original-language evidence preserves status and missing fields”
  - Constructed model object and JSON serialization.
- `ai_context_builder_test.dart`: “missing original-language evidence remains backward compatible”
  - Constructed ordinary scripture context.
- `phase2b.test.mjs`: “original-language evidence is serialized and bounded by lexical safeguards”
  - Constructed request and prompt-text assertions.

Additional existing server tests check original-language prompt safeguards and answer-review Study/Research guidance.

### 2.2 Coverage assessment

**PASS WITH KNOWN LIMITATIONS**

| Behaviour | Result |
|---|---|
| Greek evidence | Covered by real database tests |
| Hebrew evidence | Covered by real H7225/H430/H4428 tests |
| Unresolved Strong | New constructed G999999 test; real 10,146-row class is not targeted |
| Missing lexical definition | Not directly covered |
| Missing transliteration | Not directly covered |
| Missing lemma | Not directly covered |
| Missing database record | A normal no-match query is covered broadly, but not original-language evidence |
| Stored undecoded morphology | Covered by real database repository tests |
| Unsupported Aramaic claims | Covered by uncertain-language repository test and prompt tests |
| Similar glosses with different identities | Not directly covered |
| Evidence provenance | Existing evidence-envelope tests; no direct Phase 2C source-ID trace test |
| Flutter JSON serialization | Direct model test exists; full `EdenAiRequest.toJson` result is not asserted |
| Node parsing | Constructed native request probe verified parsing; no permanent Phase 2C Node test for field validation |
| Generation prompt field consumption | Native test only checks generic prompt guidance text, not actual structured field values |
| Answer review consumption | No Phase 2C test proves structured evidence reaches `buildEvidenceLedger` or correction payload |
| Fabricated claims | Prompt/review guidance exists; no end-to-end fabricated-answer rejection test |
| Backward compatibility | Ordinary context test and direct Node probe confirm absence of the field is not fatal |

## 3. Backend Consumption and Defects

### 3.1 JSON serialization

**PASS WITH KNOWN LIMITATIONS**

`EdenAiContextItem` serializes `originalLanguageEvidence` when present, and `EdenAiOriginalLanguageEvidence.toJson` preserves optional fields and status values.

No Flutter test executes a complete `EdenAiRequest.toJson` containing this evidence. The direct model test does not establish the complete request path.

### 3.2 Node request parsing

**PASS WITH KNOWN LIMITATIONS**

`parseEdenRequest` retains unknown `originalLanguageEvidence` data by spreading the context item. A direct probe confirmed that a structured G25 object remains on `r.context[0].originalLanguageEvidence`.

However, Node performs no dedicated validation or normalization for:

- Completeness values.
- Lookup-status values.
- Strong identifier format.
- Source record IDs.
- Book/chapter/verse consistency.
- Surface-form versus lemma separation.

Older requests remain accepted because the field is optional.

### 3.3 Generation prompt

**PARTIAL**

The generation prompt contains generic safeguards for original-language evidence, but `buildProviderMessages` does not explicitly serialize `originalLanguageEvidence` values into the retrieved-context block.

Direct local probe showed:

- The phrase `originalLanguageEvidence` appears because of generic study guidance.
- `G25` appeared in context content.
- The structured Greek lemma `ἀγαπάω` did not appear.

The actual prompt receives:

- Context `item.content`.
- Label and source metadata.
- Evidence-envelope metadata.

It does not receive a dedicated structured original-language block.

Consequently, structured status, source IDs and coordinate fields can be silently discarded by generation prompt assembly even though they survive request parsing.

### 3.4 Answer review and correction

**FAIL**

`buildEvidenceLedger` does not copy `item.originalLanguageEvidence` into `EvidenceRecord`.

`EvidenceRecord` has no `originalLanguageEvidence` field.

The review evidence payload contains source type, reference and text content, but not the structured:

- Lookup status.
- Completeness.
- Surface form.
- Lemma.
- Transliteration.
- Morphology code.
- Strong definition.
- Alignment gloss.
- Source record IDs.
- Verse coordinates.

Correction payloads receive only the generic ledger excerpt and a generic original-language correction sentence. The dedicated evidence object is therefore not available as structured correction evidence.

### 3.5 Dedicated Flutter method is not connected

**FAIL**

`BibleResearchRepository.loadOriginalLanguageEvidence` exists and passes a dedicated test, but no production call to this method was found.

The actual AI pipeline creates evidence through `_researchItemToContext`, not by calling `loadOriginalLanguageEvidence`.

This means the dedicated method does not establish the complete production pipeline.

## 4. Evidence Integrity Findings

### 4.1 Verified protections

- Lemmas come from database lexical fields or remain absent.
- `G999999` and other no-match Strong queries can return an unresolved status in the dedicated method.
- Morphology codes are not decoded.
- Aramaic is not inferred solely from H identifiers.
- The uncertain Hebrew/Aramaic field is preserved for H-prefixed records.
- The generation prompt states that glosses and Strong entries are not complete or decisive.
- Surface form is kept separate from lemma in the model.

### 4.2 Defects

#### Defect 1 — Structured evidence lost from generation prompt

`buildProviderMessages` does not render `originalLanguageEvidence`.

Impact: statuses and exact model fields are lost even though JSON parsing retains them.

Severity: Material.

#### Defect 2 — Structured evidence lost from answer review

`buildEvidenceLedger` and correction payload construction do not carry `originalLanguageEvidence`.

Impact: review cannot verify the structured IDs and statuses independently.

Severity: Material.

#### Defect 3 — Dedicated lookup is disconnected

The actual AI context builder never calls `loadOriginalLanguageEvidence`.

Impact: the strongest evidence implementation is tested in isolation, not exercised by Ask/Study/Research/Compare.

Severity: Material.

#### Defect 4 — Pipeline conversion omits some real fields

`_researchItemToContext`:

- Checks `Lexical form` but not `Lemma`.
- Checks `Original form` but not `reference.details['Original form']`.
- Does not derive compact `strongDefinition` from `item.description`.
- Does not derive `englishAlignmentGloss` consistently.
- Does not add immediate passage context from reference details to every real item.

Impact: real pipeline records may lose surface form or compact definition, even though the database and dedicated method contain it.

Severity: Material.

#### Defect 5 — Unresolved 10,146-row cases are not represented consistently

The dedicated method reports unresolved for a no-match Strong lookup.

The normal AI `_searchStrongs` path does not produce a structured unresolved evidence item for an unresolved ID; it commonly produces no matching research item and a separate status item.

Impact: these records do not receive the required status at the production AI context level.

Severity: Material.

#### Defect 6 — No Node runtime validation

The Node parser spreads `originalLanguageEvidence` without validating enums or identifiers.

Impact: malformed or defaulted external values could reach the prompt.

Severity: Limited, but should be corrected for contract reliability.

## 5. Regressions and Performance

### 5.1 Compatibility

**PASS WITH KNOWN LIMITATIONS**

- Existing context-item fields remain optional/backward-compatible.
- Existing evidence normalization and evaluation continue to copy optional evidence.
- Ordinary Bible reading paths remain unchanged.
- Existing chapter cache behavior remains in place.
- Existing Strong and interlinear repository methods are reused.

No widget or ordinary reader test failure was observed in the Phase 2C.1 targeted Flutter suite.

### 5.2 Query efficiency

**PARTIAL**

Existing repository optimizations remain:

- Interlinear chapter cache with 32 entries.
- Compact Strong lexicon cache.
- Targeted indexed Strong, verse and mapping queries.

The new `_researchItemToContext` conversion performs no additional database queries.
The dedicated `loadOriginalLanguageEvidence` method can perform Strong and morphology lookups, but it is not called by the AI pipeline.

No normal AI request now performs an automatic lexical lookup for ordinary text because existing mode planning still gates lexical research. Thus no ordinary-reader regression was identified.

### 5.3 Measurements

Measured:

- 127 targeted Flutter tests in approximately 2 minutes 21 seconds.
- 15 native Node tests in 772 ms.
- Dart analysis no issues.
- Focused Flutter G25/unresolved test approximately 6 seconds including setup.

Not measured:

- Production retrieval latency for G25 and H7225.
- Serialization overhead of one structured evidence object.
- End-to-end provider latency.
- Live answer quality.
- Aggregate overhead across the 10,146 unresolved interlinear rows.
- Full corpus query cost.

The implementation report’s timings are test timings, not production performance measurements.

## 6. Unverified Claims

- Live Flutter-to-gateway transmission of `originalLanguageEvidence`.
- Live provider generation quality for Greek/Hebrew word studies.
- Correct model use of exact lemma, transliteration and source-ID fields.
- Real answer-review use of structured evidence.
- Similar-English-gloss comparison behavior.
- Live 10,146-row unresolved handling.
- Production query latency.
- End-to-end Ask/Study/Research/Compare answer accuracy.
- Independent lexical/theological review.

## 7. MVP Blockers

Before public completion, targeted corrections are required for:

1. Wire `loadOriginalLanguageEvidence` or equivalent retrieval into `_researchItemToContext`.
2. Render `originalLanguageEvidence` explicitly in the generation prompt.
3. Carry `originalLanguageEvidence` into `EvidenceRecord`, review evidence and correction payloads.
4. Represent unresolved and missing database records structurally in production.
5. Add direct tests for missing lemma, transliteration, lexical entry and database failure.
6. Add a real-similarity test for two original words with similar English glosses.
7. Add Node validation for the new evidence contract.

Live provider verification remains a separate blocker and was already known to be unavailable.

## 8. Improvements Safely Deferred

- A dedicated academic Greek/Hebrew lexicon.
- Decoded morphology database.
- Controlled Aramaic dataset.
- Comprehensive occurrence tables.
- Vector search or second AI pipeline.
- Public deployment or Supabase changes.

## 9. Final Verdict

### Verified implementation: PARTIAL

The model, Flutter repository method, JSON serialization and generic safeguards are present. The production generation and review integration is incomplete.

### Verified test coverage: PASS WITH KNOWN LIMITATIONS

Real Greek, Hebrew and morphology behavior has database coverage. New structured evidence and Node tests are partly mock-only or guard-only.

### Unverified claims: NOT VERIFIED

Live gateway and provider behavior remain unverified.

### Defects or missing integration: FAIL

The implementation is missing structured evidence consumption in generation/review and does not wire the dedicated repository method into the AI pipeline.

### MVP blockers: PARTIAL / TARGETED CORRECTION REQUIRED

Public MVP release would have inaccurate integration claims unless the structured evidence is actually supplied to prompt and review.

## Final Recommendation

**Return to Phase 2C.1 for targeted corrections.**

The existing MVP direction and safeguards are credible, and a full academic lexicon is not required. Before proceeding to Phase 2C.2, correct the production integration gaps above, add the missing real-behavior tests, and verify the generation/review payloads locally.
