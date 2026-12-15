# Eden AI Four-Mode Implementation Blueprint

## Audit scope and evidence labels

This is a read-only forensic audit and proposed implementation blueprint for restructuring Eden AI into four main modes while retaining one shared engine. It describes the current workspace, not a clean or committed baseline. No existing source, test, database, configuration, or report file was edited for this task. The only project file created is this blueprint.

Findings use the requested labels:

- **VERIFIED IN CURRENT SOURCE**: directly inspected in the current workspace implementation, migration, or test source.
- **VERIFIED BY READ-ONLY DATABASE INSPECTION**: observed by running the existing database inventory test, which opens the bundled database with `readOnly: true` and performs read-only queries.
- **SNAPSHOT ONLY**: present in the pre-existing generated `schema_report.txt`, not freshly queried in this task.
- **NOT VERIFIED**: requires live service/database access, a query not included in the read-only inventory, or running application behavior.
- **PROPOSED DESIGN**: recommendation, not current functionality.

## 1. Executive summary

### Findings

1. **VERIFIED IN CURRENT SOURCE:** Eden AI currently exposes six values in `EdenAiMode`: `ask`, `study`, `research`, `compare`, `wordStudy`, and `deepStudy`. The screen displays all six in one dropdown. The client planner branches by mode, but every branch uses the same bounded context builder and local Bible retriever.
2. **VERIFIED IN CURRENT SOURCE:** all six modes use the same authenticated `/api/eden-ai/stream` gateway, the same provider/model configuration, the same prompt-construction path, and the same NDJSON token stream. Their principal differences are heuristic query choices and prompt instructions, not separate evidence systems.
3. **VERIFIED IN CURRENT SOURCE:** Compare's per-subject retrieval tags are written into `source`, but the context builder's scripture deduplication key ignores `source`. When the same verse is found for multiple subjects, the duplicate can lose its separate subject association. This is a concrete reason comparisons can reuse or blur evidence.
4. **VERIFIED IN CURRENT SOURCE:** Eden AI's Word Study path searches ordinary KJV text and does not call `BibleResearchRepository`. The separate repository does expose Strong's, lexicon, morphology, cross-reference, topic, place, and study-note searches.
5. **VERIFIED BY READ-ONLY DATABASE INSPECTION:** the bundled asset contains substantial research data, but its coverage is uneven. The database has 11,847 lexicon rows, of which 11,845 are Hebrew and 2 are Greek; the morphology table has 8,674 Hebrew/Aramaic records and no Greek records in the observed language distribution. A John 3:16 inventory join found 27 Strong-linked occurrences but zero entries satisfying the test's same-language, `VERIFIED` join. These results rule out treating table presence or total row counts as proof of complete verified lexical coverage.
6. **VERIFIED IN CURRENT SOURCE:** several checked-in Supabase table definitions and gateway persistence payloads disagree on names or required fields. **NOT VERIFIED:** whether the deployed database differs from those migrations. This is a compatibility risk to resolve before implementation; this report does not claim that production requests currently fail.
7. **PROPOSED DESIGN:** keep one shared engine, reduce the top-level modes to Ask, Study, Research, and Word Study; make Compare and Cross-Reference & Theme Analysis explicit Research operations; make Standard/Deep a depth setting; use typed evidence and output contracts; preserve provider, auth, streaming, conversation, incognito, citations, user-selected study context, and KJV behavior.

### Recommended order

First verify the database/persistence contracts and baseline the actual data coverage. Then introduce a versioned four-mode request contract and legacy mappings. Only after that should the Research operations and Word Study adapters be connected. Evidence validation, depth behavior, and visual refinements follow on the shared engine.

## 2. Current architecture and actual request flow

### Flutter-to-provider flow

```text
EdenAiScreen
  -> EdenAiMode dropdown / StudyContextControl
  -> EdenAiChatController.submit / _submitQuestion
  -> optional UserStudyRepository notes, bookmarks, highlights
  -> EdenAiModeWorkflowPlanner.plan
  -> AIContextBuilder.build (default maxItems: 8)
  -> LocalBibleContextRetriever
  -> BibleSearchRepository.search against the bundled, read-only Bible DB
  -> EdenAiRequest.toJson (mode, question, context, prior completed turns)
  -> EdenAiGatewayClient POST /api/eden-ai/stream with Supabase bearer token
  -> server auth, request validation, conversation/research persistence
  -> buildProviderMessages (one system prompt + previous messages + current question)
  -> configured OpenAI-compatible provider/model
  -> NDJSON started/conversation/research_step/token/completed/error events
  -> controller appends deltas to the current assistant message
  -> citation parse, supplied-context check, local DB resolution/verification
  -> chat UI
```

### Key current components

- [eden_ai_screen.dart](../lib/features/eden_ai/presentation/eden_ai_screen.dart): mode selector, chat UI, history/new-chat controls, incognito menu, user study-context controls, citation navigation. Research-step state is not rendered as a user-facing trail.
- [eden_ai_controller.dart](../lib/features/eden_ai/presentation/eden_ai_controller.dart): request state, context preparation, completed-turn history, retry, cancellation, stream consumption, citation checks and persistence.
- [eden_ai_models.dart](../lib/features/eden_ai/domain/eden_ai_models.dart): six-value `EdenAiMode`, `EdenAiContextItem`, `EdenAiRequest`, and JSON serialization.
- [eden_ai_mode_workflow.dart](../lib/features/eden_ai/domain/eden_ai_mode_workflow.dart): `EdenAiModeWorkflowPlanner`, intent heuristics, query selection, comparison subject parsing, word-target extraction, and evidence budgets.
- [ai_context_builder.dart](../lib/features/eden_ai/domain/ai_context_builder.dart): shared retrieval, context budgeting, deduplication, and internal research-trail generation.
- [bible_context_retriever.dart](../lib/features/eden_ai/data/bible_context_retriever.dart): `LocalBibleContextRetriever`, reference resolution, and evidence verification.
- [bible_search_repository.dart](../lib/features/bible/data/bible_search_repository.dart): normalized Bible search, reference handling, FTS, fallback search, and translation selection.
- [bible_research_repository.dart](../lib/features/bible/data/bible_research_repository.dart): standalone local database research operations; not injected into the Eden AI context builder.
- [eden_ai_gateway_client.dart](../lib/features/eden_ai/data/eden_ai_gateway_client.dart): HTTP request, NDJSON decoding, and active-request cancellation.
- [request.ts](../server/src/request.ts): `EdenRequest`, mode contracts, validation, and provider-message construction.
- [index.ts](../server/src/index.ts): authentication gate, rate limiter, persistence/provider orchestration, event streaming, and error handling.
- [provider.ts](../server/src/provider.ts): one OpenAI-compatible streaming request using configured model/base URL/key.
- [persistence.ts](../server/src/persistence.ts): Supabase conversation, message, citation, research, and usage operations.

### Existing guarantees and gaps

- **VERIFIED IN CURRENT SOURCE:** the controller sends only complete adjacent user/assistant turns to the next request, capped at 12 messages. A failed or partial assistant response is excluded. The gateway also limits history to 12 items, but validates individual roles/content rather than complete turn structure.
- **VERIFIED IN CURRENT SOURCE:** the server uses bearer-token verification against the Supabase issuer and `authenticated` audience. The app requires Supabase and gateway configuration before constructing the configured gateway.
- **VERIFIED IN CURRENT SOURCE:** the screen has a new-chat action, conversation history action, incognito toggle, private study-context checkboxes, loading/cancel/error states, and citation navigation. Preserve these behaviors.
- **VERIFIED IN CURRENT SOURCE:** the server request body is capped at 256 KB; provider concurrency is capped at two requests per user and request rate at 20 per minute in an in-memory limiter. This limiter is process-local, not a distributed quota.
- **VERIFIED IN CURRENT SOURCE:** the client emits a citation stream event type, but the controller derives citations from answer text and does not persist citation records in the local message schema. A message reload does not reconstruct the in-memory citation objects from that local record.
- **VERIFIED IN CURRENT SOURCE:** the separate Bible Deep Research screen's “Continue with Eden AI” action sends the last query as a route `context` parameter. Eden AI then performs its own context-builder retrieval; the screen does not hand its displayed research result objects directly to the AI.

## 3. Current six-mode implementation findings

| Current mode | Current planner operation | Current evidence and principal limit |
|---|---|---|
| Ask | One reference/topical search, at most three items. | Local Bible text only; concise-answer behavior is a prompt instruction. |
| Study | Reference/chapter plus up to two topic terms, within the shared eight-item builder budget. | Same local Bible search; does not automatically call stored commentary or lexical research operations. |
| Research | Up to three references, optional chapter expansion, and up to three topic terms. | Local Bible text only. No external publication, historical-source, or web adapter is present in this path. |
| Compare | Parses up to four references or heuristic textual subjects; allocates evidence per subject. | Same Bible retriever. Subject identity is embedded in a source string, not a typed evidence field; scripture deduplication omits that source string. |
| Word Study | Attempts to extract an English word/phrase; searches it in Bible text and may include a supplied reference. | Does not query Strong's, lexicon, or morphology data. A missing target is flagged for clarification but does not stop provider submission. |
| Deep Study | Study-like retrieval with up to four topic terms and up to two additional passages. | Same bounded local Bible search; breadth and answer outline are larger, but no verified cross-reference traversal occurs in the Eden AI path. |

### Why similar questions can yield similar conclusions

The model, system prompt foundation, KJV text store, retriever, evidence packet shape, and provider endpoint are shared. Short topical prompts often yield the same limited terms and the same ranked KJV passages. Mode-specific prompt structure can change organization, but it does not create independent evidence or enforce different reasoning steps. Research does not fetch historical sources; Word Study does not fetch lexical records; Deep Study does not traverse its available cross-reference repository.

The current planner is heuristic rather than task-semantic. Topic terms are extracted by stop-word/pattern filtering; compare subjects are split on a small set of separators; word targets are extracted with regular expressions. The `needsClarification` flag is added to internal trail text but the controller still calls the gateway. Thus the current behavior relies on the provider to ask for clarification.

### Existing test evidence

**VERIFIED IN CURRENT SOURCE:** `test/unit/ai_context_builder_test.dart` tests mode-specific query plans, comparison subjects, bounded Deep Study retrieval, and unavailable external-source disclosures. `test/unit/eden_ai_controller_test.dart` covers failure/history separation, retry, study context, and citation behavior. `server/src/request.test.ts` and `server/src/index.test.ts` exercise mode contracts and shared stream behavior. `server/src/persistence.test.ts` tests the persistence payload expectations using fakes.

These are useful unit tests but do not establish production Postgres compatibility, complete verified lexical coverage, or distinct real-world model outputs for all modes. Except for the targeted read-only database inventory described below, no tests/builds were run for this blueprint.

## 4. Proposed four-mode architecture

**PROPOSED DESIGN:** top-level modes should be exactly:

1. `ask`
2. `study`
3. `research`
4. `wordStudy`

Compare and Cross-Reference & Theme Analysis become explicit Research operations, not top-level modes. Deep Study becomes `depth: deep`, not a separate mode. Retain one gateway, one configured provider/model, one conversation/controller shell, one citation pipeline, and shared evidence infrastructure.

### Router sequence

```text
USER QUESTION + SELECTED MODE + OPTIONAL RESEARCH OPERATION + DEPTH
  -> Normalize/validate request and KJV constraint
  -> Route selected mode to a typed specialized operation
  -> Determine required inputs; return clarification before provider if missing
  -> Build a bounded evidence plan from the appropriate local adapters
  -> Retrieve and rank evidence with source/provenance metadata
  -> Validate context and preserve per-subject/per-claim boundaries
  -> Build the mode/depth prompt and typed output contract
  -> Provider stream
  -> Parse/validate final output and evidence IDs
  -> Verify references/quotes against local KJV and source records
  -> Stream/render validated sections, citations, uncertainty, and limitations
```

The selected mode must be authoritative. The router may detect a possible operation or missing input, but it should not silently switch modes based only on keywords.

## 5. Research operation design

### Research / Compare

**PROPOSED DESIGN:**

- `researchOperation = compare` requires two or more subject records. For each subject, create a separate evidence bucket with stable subject ID, query, retrieved KJV records, and coverage status.
- Do not merge subject labels into `EdenAiContextItem.source`. Keep a typed `subjectId`/`subjectLabel` on each evidence item through deduplication and output generation.
- Deduplicate identical verse text only within a subject bucket, or retain one shared source record with explicit links to every subject it supports.
- Define comparison dimensions only when supported by the question and evidence. If the task lacks an essential second subject or an adequate comparison basis, return a clarification result before provider invocation.
- Output: research question, subjects, comparison criteria, evidence per subject, similarities, differences, implications, limitations/alternatives.
- The model must not fill a weak evidence bucket using memory while representing that content as retrieved evidence.

### Research / Cross-Reference & Theme Analysis

**PROPOSED DESIGN:**

- `researchOperation = crossReferenceTheme` accepts a verse, passage, named topic, or explicit theme.
- For a verse, retrieve the anchor passage and adjacent context first. Query `research_cross_reference` only as a derived candidate set, preserving `reference_type`, score, shared Strong-linked terms, source, and note.
- The currently sampled cross-reference rows are `LEXICAL_STRONG_OVERLAP` and explicitly described as derived, not imported from a published cross-reference source. Label them as lexical-overlap candidates, not as verified quotations, allusions, or canonical cross-references.
- For a theme, search the 10 locally stored derived topics where applicable, then search KJV text and expose the method. Do not equate keyword matches with thematic development.
- Output: central passage/theme, primary text, related passages, relationship classification (quotation/allusion/shared wording/thematic/lexical candidate/interpretive), thematic development, synthesis, alternatives, and limits.
- Require the model to distinguish direct text from inferred connection; a lexical overlap alone must never establish authorial dependence or theological identity.

External research remains unavailable unless a real adapter is added. With no external adapter, the operation must state that its evidence is the local KJV and database records only.

## 6. Standard/Deep depth setting

**PROPOSED DESIGN:** add `EdenAiDepth { standard, deep }`, default `standard`. Depth is orthogonal to mode and Research operation.

| Setting | Retrieval policy | Analysis/output policy |
|---|---|---|
| Standard | Retrieve the anchor/reference and a small set of high-relevance records. Use a smaller configurable evidence/token budget; avoid broad topical expansion. | Focused mode contract; include only material evidence, necessary distinctions, citations, and a concise uncertainty/limitations statement. |
| Deep | Expand surrounding passage context; add bounded, ranked cross-references or verified lexical records appropriate to the mode; retrieve alternative evidence when available. | More contextual analysis, competing interpretations when relevant, explicit evidence gaps and uncertainty; do not reward verbosity or claim exhaustiveness. |

Depth must change the plan and validated evidence, not merely append “be more detailed” to the prompt.

- **Ask:** standard retrieves a few directly relevant verses; deep may add a small set of supporting/alternative passages but keeps the direct answer first.
- **Study:** standard covers the passage and immediate context; deep expands literary context and supported links, then separates observation, interpretation, and application.
- **Research / Compare:** standard retrieves balanced evidence per subject; deep increases the bounded per-subject evidence budget and includes counterevidence/alternatives where available. Never let one subject consume the other subject's budget.
- **Research / Cross-Reference & Theme:** standard returns the strongest limited candidate relationships; deep traces more supported passages and classifies each relationship, with explicit method labels.
- **Word Study:** standard examines a few directly mapped occurrences; deep expands occurrence coverage and context, but only adds original-language/morphology claims when the exact joined record and verification status pass validation.

Use explicit per-mode Standard/Deep budgets and measured provider token limits. The present `AIContextBuilder` default is eight context items; increasing that limit alone is not a sufficient Deep implementation.

## 7. Functional differentiation matrix

| Requirement | Ask | Study | Research / Compare | Research / Cross-Reference & Theme | Word Study |
|---|---|---|---|---|---|
| Main intellectual task | Direct answer | Close reading and structured understanding | Compare independently evidenced subjects | Trace and classify passage/theme relationships | Investigate KJV word usage and verified lexical data |
| Required input | Question | Passage/subject, clarify if ambiguous | Two or more subjects; optional dimensions | Anchor passage/theme | Target word/phrase |
| Evidence buckets | Question-level | Passage plus immediate context | One bucket per subject | Anchor plus linked candidate relationships | Exact word/lemma plus occurrence references |
| Data adapters | KJV search | KJV search; optional user context | KJV search per subject | KJV search + topic/cross-reference candidates | KJV text + verified Strong's/lexicon/morphology joins |
| Standard/Deep effect | Bounded/relevant vs expanded support | Immediate vs wider context | Balanced vs broader subject coverage | Few best links vs wider classified links | Few vs more exact occurrences/verified fields |
| Mandatory safety | No unsupported citation | Separate text and interpretation | Clarify missing subject; no evidence blending | Label relationship method; no false allusion claims | No fabricated language/lemma/Strong's claims |
| Output | Direct answer, Scripture, explanation, qualification | Subject, context, observations, interpretation, support, application, limits | Question, subjects, criteria, evidence each, similarities/differences, synthesis, limits | Central theme/passage, primary evidence, related passages, connection type, development, synthesis, alternatives | Target, English occurrences, references, original-language data if verified, contextual observations, limitations |

## 8. Database capability and coverage assessment

### Bundled database and inspection method

- **VERIFIED IN CURRENT SOURCE:** `AppConfig.databaseAsset` points to `assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0.db`. `EdenDatabaseService.open()` resolves/copies the asset and opens the application database with `readOnly: true`.
- **VERIFIED BY READ-ONLY DATABASE INSPECTION:** the existing `test/unit/bible_research_database_inventory_test.dart` was run with `flutter test ... --reporter expanded`. It opens the bundled file using `OpenDatabaseOptions(readOnly: true)`, queries schema/counts/samples/selected joins, and completed with `All tests passed` in about three seconds. No database rows were changed.
- **SNAPSHOT ONLY:** the pre-existing `schema_report.txt` records `integrity_check = ok` and `user_version = 2000`; these values were not re-queried by the inventory test.
- The inventory test did not count the complete `bible_text`, `translation`, or `word_occurrence` tables. Do not infer their full row counts from the sampled joins below.

### Read-only inventory results

| Dataset/table | Observed coverage | What the observation does and does not establish |
|---|---:|---|
| `research_source` | 6 rows | Source catalog exists; it is not proof every record is complete or correctly licensed. |
| `bible_strong_link` | 318,993 rows | Strong link records exist. The test sample is marked `VERIFIED`; a full verification-status distribution was not queried. |
| `strong_entry` | 14,197 rows: 8,674 Hebrew/Aramaic, 5,523 Greek | Large lexical entry set; full verified/unverified distribution was not queried. |
| `study_strongs` | 14,089 rows: 8,674 Hebrew/Aramaic, 5,415 Greek | Separate normalized Strong's table; counts differ from `strong_entry`. |
| `study_strong_occurrence` | 374,069 rows | Occurrence records exist; exact language/verse joins are not uniformly verified by this count. |
| `lexicon_entry` | 11,847 rows: 11,845 Hebrew, 2 Greek | Greek lexicon coverage is extremely sparse in the observed database. |
| `morphology_record` | 8,674 rows, all in the observed distribution are Hebrew/Aramaic | No Greek morphology rows appeared in the inventory distribution. |
| `original_language_verse` | 31,102 rows | A sampled row is labeled `LEXEME_FALLBACK_FROM_STRONG_MORPHOLOGY`; row count does not mean every row is an original-source transcription. |
| `original_word_occurrence` | 355,850 rows: 227,196 Hebrew, 128,654 Greek | A sampled record is labeled `LEXEME_FALLBACK_NOT_EXACT_TOKEN`; exactness/status must be respected per record. |
| `research_cross_reference` | 310,487 rows | A sampled John 3:16 relationship is `LEXICAL_STRONG_OVERLAP`, explicitly derived and not a published cross-reference source. |
| `research_topic` | 10 rows | Topics are described in the sample as `DERIVED_STRONG_LEXICAL`. |
| `research_topic_verse` | 4,781 rows | Topic-to-verse associations exist; they are derived associations, not automatically authoritative topic annotations. |
| `bible_place` | 40 rows | Place records exist; sampled coordinate precision/status is approximate. |
| `verse_place` | 10,354 rows | KJV name-match rows exist; the method and confidence are stored and must be displayed as such. Some sampled places had zero linked references. |
| `study_verse_notes` | 6,959 rows | Stored notes exist; do not treat them as Bible text or verified commentary without source attribution. |
| `bible_text` / normalized Bible | No table-wide count from this inventory | A read-only join did verify Genesis 1:1 text, `In the beginning God created the heaven and the earth.`, joined to Strong's H7225. Full coverage/count was not queried. |
| `word_occurrence` | Not included in the executed inventory table list | **NOT VERIFIED** by this inspection. Do not assume it exists solely from a schema snapshot or source mention. |

### Specific quality checks from the read-only test

- A Strong's H7225 sample successfully joined to Genesis 1:1 and returned a KJV verse and Hebrew/Aramaic entry.
- The test counted 27 `study_strong_occurrence` rows for John 3:16. A second query requiring a same-language join to `strong_entry` with `verification_status = VERIFIED` returned zero. The test's sample join rows for Greek Strong numbers had null `entry_language` and null verification status. This is a concrete coverage/join warning for that verse, not proof that every Greek mapping fails.
- The tested John 3:16 cross-reference sample returned targets such as John 3:15 and John 6:27, with `reference_type = LEXICAL_STRONG_OVERLAP` and notes stating it was derived from Strong-linked occurrences, not imported from a published cross-reference work.
- The test's five `source_file` records each report `LICENSE UNKNOWN - VERIFY BEFORE REDISTRIBUTION`. A separate `research_source` KJV sample says `Public Domain`. The conflicting provenance/licensing metadata needs review; this report makes no legal determination and does not include credentials or environment values.
- The standalone repository reflects these limits in part: the Greek lexicon category is labeled limited; cross-reference provenance says derived lexical Strong's overlap; place output preserves coordinate/match metadata; `_searchLexicon` filters to verified records; `_searchStrongs` can return an occurrence without a verified definition and labels that condition.

### Current connection status

| Capability | Exists in bundled data? | Standalone repository access? | Eden AI path access? |
|---|---|---|---|
| KJV verse text/reference search | Confirmed by sampled join; full table counts not queried | Yes, `BibleSearchRepository` | Yes, through `LocalBibleContextRetriever` |
| Strong's definitions/occurrences | Yes, counts above; coverage varies | Yes, `_searchStrongs` | No |
| Hebrew/Greek lexicon | Yes, but 2 Greek rows in inventory | Yes, language-specific search; verified filter | No |
| Morphology | Yes, but only Hebrew/Aramaic in observed distribution | Yes, verified KJV-linked query | No |
| Original-language verses/word occurrences | Yes, with fallback/not-exact status examples | Some database methods use linked records | No |
| Cross-references | Yes, sampled rows are derived lexical overlaps | Yes, verse-anchored `search('cross_references', ...)` | No |
| Topics | Yes, 10 derived topics and verse links | Yes | No |
| Places | Yes, records and verse-name matches | Yes | No |
| Stored study notes | Yes, 6,959 rows | Yes, by verse | No; user notes are a separate optional feature |
| User notes/bookmarks/highlights | Separate user database | `UserStudyRepository` | Yes, when the user explicitly enables each checkbox |

## 9. Evidence retrieval redesign

**PROPOSED DESIGN:**

1. Create a typed `EvidenceRecord` with stable `evidenceId`, source type, source ID, label/reference, exact content, translation, language, verification status, method/provenance, and optional subject ID.
2. Do not accept client `verified: true` as proof at the gateway. The client can assert a source label, but the verifier must establish the data using the local trusted repository or a signed/source-versioned evidence receipt.
3. Keep KJV as the only Bible translation exposed in Eden AI. Validate/normalize to KJV on both client and server; do not let an old preference or crafted request select another translation silently.
4. Retrieve an anchor passage first; add context and secondary evidence only from the mode's explicit plan. Retain search scores and exact match method. A lexical keyword match should not be represented as semantic relevance.
5. Use deterministic ranking components: exact reference match, same-book/immediate context, exact English token/phrase, verified lexicon/Strong join, verified relation type, source verification, and mode-specific relevance. Store the reason for inclusion for internal QA; do not expose a step-by-step hidden reasoning trace.
6. For Compare, preserve separate subject buckets through ranking, deduplication, prompt creation, and output. Shared verse evidence can reference multiple subjects explicitly rather than being assigned to whichever query first returned it.
7. For Cross-Reference & Theme, rank derived links as candidate connections and retain their actual method. Do not use the relationship score as a theological truth score.
8. For Word Study, search exact KJV forms and exact aligned verse positions; then join Strong's, lexicon, original-word, and morphology records by language, Strong number, verse/text ID, and status. If the join is missing, ambiguous, fallback-derived, or unverified, omit the claim or mark it unavailable.
9. Keep failure distinct from “no evidence found.” The current builder marks retrieval exceptions as `bibleRetrievalFailed`; preserve that distinction in the new typed result and user-facing limitation.
10. Bound context by both item count and total text/token budget. Deep should expand only from ranked, valid adapters, not increase all limits without measuring provider latency/cost.

## 10. Theological accuracy and citation safeguards

The current backend system prompt already asks the model to distinguish Scripture, interpretation, inference, and uncertainty; not invent quotations or references; treat user notes as unverified; and state when external/current sources were not accessed. This is a useful baseline, but the final answer is free text and has no enforced claim taxonomy or evidence-ID contract.

**PROPOSED DESIGN:** classify each answer claim as one of:

- `scripture_quote`: exact KJV text from a supplied verified verse record.
- `textual_observation`: an observation tied to one or more exact passages.
- `historical_claim`: requires an identified historical source and method; model memory is not a citation.
- `linguistic_claim`: requires a joined, language-matched verified lexicon/morphology record.
- `theological_synthesis`: an inference across passages, labeled as synthesis rather than a direct quotation.
- `interpretive_conclusion`: a reading with its supporting context, relevant alternatives, and uncertainty.
- `application`: a present-day implication, explicitly distinct from original textual meaning.

Every displayed citation should refer to a verified evidence ID; if none exists, show the limitation instead of turning a model-generated reference into verified evidence. The current citation parser/local verifier is valuable for KJV verse text, but does not validate historical authorship, a theological inference, or the accuracy of a Greek semantic claim.

### Required handling of the specified examples

This audit does not decide the theological questions or impose a preferred conclusion. It specifies what evidence would be required and what must not be conflated.

1. **“All New Testament writings were composed by eyewitnesses or close associates.”** Treat author attribution, internal textual claims, and modern historical conclusions as different claim classes. The KJV database alone cannot establish that blanket historical claim. Require a cited, actual historical-source adapter for the external claim; otherwise disclose that it was not independently researched and avoid the universal assertion.
2. **Father, Son, and Holy Spirit / Trinity.** Present the relevant supplied passages as primary evidence and label “Trinity” as a theological synthesis or doctrinal formulation, not as a word quoted from a verse unless the actual text contains it. Provide interpretive alternatives where material without asserting that one tradition is the only possible reading.
3. **`Kyrios` in relation to Jesus and the divine name.** Require verified Greek forms, context, and lexical/source records. Do not infer that every occurrence of `kyrios` has the same referent or meaning, or equate it with the divine name without a supported linguistic and contextual argument. The inspected local Greek lexicon coverage is only two entries; a targeted `Kyrios` entry/coverage query was **NOT VERIFIED**.
4. **Proverbs 8 and Christ as the Word.** Distinguish the literary/contextual reading of Proverbs 8 from a later Christian typological or theological connection to Christ/John 1. A cross-reference or shared-theme candidate is not proof that the texts identify the same person. Label the connection and provide the interpretive rationale and alternatives.
5. **Speaker identification in Revelation 1:8, 1:17, and 22:13.** Analyze each verse with its immediate literary context and explicit speaker cues. Do not assume the same speaker solely because titles or first-person phrases resemble each other. State where attribution is debated or underdetermined by the supplied context.

## 11. Proposed router and specialized-operation architecture

**PROPOSED DESIGN:**

```text
EdenAiMode: ask | study | research | wordStudy
EdenAiResearchOperation (required only for Research):
  compare | crossReferenceTheme
EdenAiDepth:
  standard | deep
```

Components:

- `EdenAiRequestRouter`: validates the selected mode/operation/depth and determines required structured inputs.
- `EdenAiOperationPlan`: contains typed clarification requirements, retrieval adapters, per-adapter limits, evidence buckets, depth policy, output schema, and citation rules.
- `BibleEvidenceAdapter`: wraps KJV reference/text search.
- `ResearchCrossReferenceAdapter`: reads the derived cross-reference/topic tables and preserves provenance/method.
- `WordStudyEvidenceAdapter`: performs exact occurrence and verified lexical/morphology joins.
- `UserStudyContextAdapter`: adds user notes/bookmarks/highlights only when each option is enabled and marks them as user material.
- `EvidenceRanker` and `EvidenceValidator`: rank candidates and reject unsupported/ambiguous joins.
- `EdenAiPromptBuilder`: injects the selected typed contract and evidence packet into the existing provider request.
- `EdenAiOutputValidator`: checks required sections/claim types/evidence IDs before declaring completion.
- `EdenAiCitationVerifier`: verifies quote and reference coverage against supplied evidence and KJV database.

Avoid one class per mode if it only wraps the same behavior. Share transport, auth, persistence, search primitives, and common validators; specialize only the operation plan, evidence adapter composition, and output contract.

## 12. Proposed request and response contracts

### Request v2

**PROPOSED DESIGN** (illustrative schema, not implemented):

```json
{
  "contractVersion": 2,
  "mode": "research",
  "researchOperation": "compare",
  "depth": "standard",
  "question": "Compare the supplied subjects",
  "subjects": [
    { "subjectId": "a", "label": "Subject A", "reference": "..." },
    { "subjectId": "b", "label": "Subject B", "reference": "..." }
  ],
  "translation": "KJV",
  "conversationId": "...",
  "incognito": false,
  "previousMessages": [],
  "context": []
}
```

Validation rules:

- `mode` must be one of the four main modes.
- `researchOperation` is required only when `mode == research`, and is either `compare` or `crossReferenceTheme`.
- `depth` is always `standard` or `deep`, defaulting to `standard`.
- `translation` is fixed to KJV; reject or safely normalize non-KJV requests.
- `compare` needs at least two normalized subjects. Missing/ambiguous subjects return a typed clarification without provider generation.
- `wordStudy` needs a resolvable word/phrase or a typed clarification response.
- Prior messages must form complete ordered user/assistant pairs and remain size-bounded.
- Preserve `conversationId`, `incognito`, and explicit opt-in user study context.

### Response and stream

Preserve the current NDJSON transport and provider streaming where possible. Add a request correlation ID and a typed final result. Suggested final result:

```json
{
  "type": "result",
  "requestId": "...",
  "contractVersion": 2,
  "mode": "research",
  "researchOperation": "compare",
  "depth": "standard",
  "sections": [
    { "id": "evidence_a", "title": "Evidence for Subject A", "text": "...", "evidenceIds": ["..."] }
  ],
  "claims": [
    { "text": "...", "claimType": "textual_observation", "evidenceIds": ["..."] }
  ],
  "limitations": ["..."],
  "clarificationRequired": false
}
```

Stream token deltas may continue for responsiveness, but the client must not mark an answer complete until the final contract validates. For clarification, emit a typed clarification result and normal terminal event without calling the provider. Citation payloads should reference evidence IDs; the client then verifies the exact KJV text locally before rendering as verified.

### Version and stored-history compatibility

The Flutter client and gateway may deploy at different times. Introduce a versioned parser that accepts the current six-mode contract during a bounded transition. Map legacy `compare` to `research/compare`, `deepStudy` to `study/deep`, and `wordStudy` to `wordStudy/standard`. Preserve legacy `research` requests under the v1 Research prompt semantics until old clients are retired; do not silently choose one of the new Research operations for a request that did not specify one. Preserve legacy labels for historical messages. Do not silently map unknown persisted modes to Ask.

`EdenAiConversationRepository._conversationFromRow` currently falls back to `EdenAiMode.ask` for an unrecognized stored mode. Changing the enum without a compatibility mapper would relabel existing `compare`/`deepStudy` conversations. Keep the local database readable and preserve per-message mode/operation metadata in the new contract.

## 13. Existing functionality preservation checklist

| Existing behavior | Preserve in four-mode redesign |
|---|---|
| Supabase auth and user identity | Keep token verification and owner-scoped persistence; do not move provider secrets to Flutter. |
| Existing gateway and configured provider/model | Keep `/api/eden-ai/stream`, configured OpenAI-compatible provider/model, and environment-based secrets. Do not replace the provider to create mode differentiation. |
| Streaming | Retain token streaming and started/completed/error semantics; add request IDs and validated final-result semantics compatibly. |
| Conversations/history | Preserve create/list/open/rename/delete, completed-turn history, per-message role/content, and mode metadata. Add legacy mode migration/read mapping. |
| Incognito | Keep incognito requests out of durable conversation/research storage as intended; test all new operations and depth values under incognito. |
| Research history | Preserve durable research-session/event meaning after aligning schema. Do not store user-facing private notes in telemetry inadvertently. |
| Citations | Preserve tap-to-open navigation and exact KJV verification; store/reload citation data or deterministically reconstruct it from validated evidence. |
| User study context | Keep notes/bookmarks/highlights opt-in individually and mark all as user-supplied, not verified Scripture. |
| KJV-only behavior | Keep search and citations bound to KJV. The current screen has no translation selector; verify migration/preferences cannot re-enable another translation. |
| Bible reader and local database | Do not alter reader navigation, local read-only database behavior, or existing research UI when adding AI adapters. |
| Visual design | Keep the current chat layout and selector/composer; add only compact Research-operation and depth controls consistent with the existing design. |
| Internal research trail | Keep hidden from the chat UI as requested; store only necessary, privacy-reviewed event telemetry. |

## 14. Backend, database, migration, and compatibility assessment

### Source-to-migration differences

**VERIFIED IN CURRENT SOURCE:** the persistence source and checked-in migrations disagree in several places:

| Operation | `server/src/persistence.ts` expects | Checked-in migration defines |
|---|---|---|
| New conversation | inserts `is_incognito` | `ai_conversations.incognito` |
| Message ordering | selects/inserts `sequence_number` | `ai_messages` has no `sequence_number` column |
| Research event | inserts into `research_session_items` with payload fields including metadata/reference/title/source; does not send `item_key` | `research_session_items.item_key` is `NOT NULL`; later migration separately creates `research_events` |
| Usage event | writes `event_type`, `model_name`, `total_tokens`, `success`, `error_code`, `metadata` | table defines `model`, token fields, `latency_ms`, required `status`; phase migration adds `provider`/`error_message` |
| Citation | writes `citation_type`, `source`, `metadata`, `reference`, and `conversation_id` | `ai_citations` requires `source_type`, `source_label`, `content`; does not define the extra fields shown |

Relevant files: [persistence.ts](../server/src/persistence.ts), [202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql), [202609070002_eden_ai_phase1.sql](../supabase/migrations/202609070002_eden_ai_phase1.sql), [persistence.test.ts](../server/src/persistence.test.ts).

**NOT VERIFIED:** the current deployed Supabase schema and applied migration history. These are potential compatibility defects if the deployed schema matches only the checked-in migrations. Do not infer a live runtime failure from this source comparison alone. Before release, inspect the live schema through an authorized, read-only schema query and run persistence integration tests against a disposable database initialized by all migrations.

The persistence unit test exercises mocked query shapes; the gateway stream tests use an injected persistence fake. They do not prove migration compatibility. Several tests assert the server's current payload, so tests and migrations must be reconciled together rather than treating either as the sole runtime truth.

### Other compatibility risks

- `EdenAiMode` is serialized by enum `.name`; server mode validation uses the keys of `EDEN_MODE_CONTRACTS`. Both sides must ship compatible request versions.
- Local conversations store a mode string; a new four-value enum needs a backward-compatible decoder for old rows.
- Removing Compare/Deep Study from the top-level enum requires mapping old conversations and preserving old per-message request modes for retry/history.
- Server `ai_conversations.mode` is set when the conversation is created; message metadata currently stores request mode. Keep the per-message operation/depth in metadata so mode changes inside a conversation do not erase meaning.
- Existing user conversation schema does not store a typed `researchOperation` or `depth`; add backward-compatible metadata or schema migration before relying on them for display/retry.
- KJV-only needs enforcement at both request validation and repository selection, not just removal of a screen selector.
- The provider accepts generic messages and streams text; typed response validation must be added without breaking providers that support only the current OpenAI-compatible streaming interface.

## 15. Performance and security considerations

- Keep all local database access read-only. Reuse the existing `EdenDatabaseService` and providers rather than opening a database per evidence adapter.
- Do not scan hundreds of thousands of cross-reference/occurrence rows per query. Anchor by verse/term, use appropriate indexes, cap results, and measure SQLite query plans and latency on representative devices.
- Compare requires balanced per-subject budgets; Deep should have explicit maximum item, character/token, and wall-clock budgets.
- Greek lexicon/morphology coverage is too sparse to promise complete Greek analysis. Return `not available` rather than broadening to unverified data.
- Preserve server-side request size/history limits and add validation for operation, depth, subjects, evidence IDs, and sequence of history messages.
- Existing rate limiting is per process; assess deployment scale before relying on it as an account-wide quota. Keep authentication, owner checks, and abuse limits at the gateway.
- Do not place API keys or service-role credentials in generated reports, app requests, client logs, or analytics. This audit did not inspect or disclose environment values.
- User notes/highlights are private content sent to the configured provider only when opted in. Preserve the controls, delimit those records as untrusted user data, and define retention/redaction rules for server logs and conversation persistence.
- Treat retrieved text and lexical records as data, not prompt instructions. Use clear delimiters and validate every model-returned evidence ID.
- Keep provider/model configuration unchanged unless a separate user decision is made. Do not claim a provider's output is fact-checked because it streamed successfully.
- Review source licensing/attribution for the database records marked unknown before redistributing assets or presenting sourced research metadata.

## 16. Prioritized implementation phases

### Phase 1 - Current architecture and data-contract verification

- **Objective:** verify deployed schema versus migrations; baseline read-only database coverage/status; document legacy conversation/request contracts; settle KJV invariant.
- **Likely files:** `server/src/persistence.ts`, `server/src/persistence.test.ts`, existing/new migration files under `supabase/migrations/`, `server/src/index.test.ts`, `lib/features/eden_ai/data/eden_ai_conversation_repository.dart`, `lib/features/eden_ai/domain/eden_ai_models.dart`, database inventory test.
- **Dependencies:** none; this phase gates all later work.
- **Expected behavior:** one canonical persistence contract; migration-backed persistence tests; recorded per-table verified/unverified counts and license review follow-up.
- **Risks:** deployed schema may contain undocumented changes; migrations must be additive and must not rewrite user conversations destructively.
- **Tests:** disposable Postgres initialized from all migrations; CRUD for conversations/messages/research/usage/citations; read-only SQLite join/status/count checks; KJV selection tests.
- **Completion criteria:** deployment schema is confirmed without exposing secrets; all payload columns and required constraints match migrations; data gaps and status populations are known or explicitly recorded as unknown.

### Phase 2 - Four-mode router and mode-contract restructuring

- **Objective:** add four top-level modes, Research operation, depth field, clarification result, and a versioned compatibility layer.
- **Likely files:** `lib/features/eden_ai/domain/eden_ai_models.dart`, `lib/features/eden_ai/domain/eden_ai_mode_workflow.dart`, `lib/features/eden_ai/domain/ai_context_builder.dart`, `lib/features/eden_ai/presentation/eden_ai_controller.dart`, `lib/features/eden_ai/presentation/eden_ai_screen.dart`, `lib/features/eden_ai/data/eden_ai_conversation_repository.dart`, `server/src/request.ts`, related model/controller/context/request tests.
- **Dependencies:** Phase 1 contract baseline.
- **Expected behavior:** only Ask/Study/Research/Word Study as main modes; Compare and Cross-Reference & Theme selected inside Research; Standard/Deep available without a new engine.
- **Risks:** old enum names, saved chats, retry semantics, old clients, and mixed client/backend deploys.
- **Tests:** v1/v2 parse/serialize compatibility; legacy mode display/retry mapping; invalid operation-depth combinations; missing required input returns clarification before provider call.
- **Completion criteria:** client and server agree on the versioned schema; old conversations remain readable; no unknown old mode silently becomes Ask.

### Phase 3 - Specialized Research operations

- **Objective:** implement genuinely separate evidence plans for Compare and Cross-Reference & Theme Analysis.
- **Likely files:** `lib/features/eden_ai/domain/eden_ai_mode_workflow.dart`, `lib/features/eden_ai/domain/ai_context_builder.dart`, `lib/features/bible/data/bible_research_repository.dart`, a focused Eden AI research adapter under `lib/features/eden_ai/data/`, `server/src/request.ts`, `test/unit/ai_context_builder_test.dart`, new focused research-adapter tests, `server/src/request.test.ts`.
- **Dependencies:** Phase 2 operation contract; Phase 1 DB method/coverage validation.
- **Expected behavior:** evidence stays in subject buckets; compare asks for missing subjects; cross-reference operation labels lexical overlap candidates accurately and traces supported theme links.
- **Risks:** derived relation data may be mistaken for editorial/canonical references; wide queries may be slow; duplicate verses may erase subject provenance if the current dedup key is reused.
- **Tests:** overlapping passage across compare subjects; missing side; multi-reference query; derived cross-reference labels/scores; no relation; incomplete database link; no model invocation on clarification.
- **Completion criteria:** output identifies which evidence supports which subject/connection; no unsupported relation is presented as fact.

### Phase 4 - Genuine Word Study integration

- **Objective:** connect KJV occurrences to verified Strong's, lexicon, and morphology records only where the joins and language coverage support them.
- **Likely files:** `lib/app/providers/eden_ai_providers.dart`, `lib/features/eden_ai/domain/eden_ai_models.dart`, `lib/features/eden_ai/domain/ai_context_builder.dart`, a new word-study adapter under `lib/features/eden_ai/data/`, `lib/features/bible/data/bible_research_repository.dart`, and relevant citation/evidence tests.
- **Dependencies:** Phase 1 coverage and provenance review; Phase 2 typed mode contract.
- **Expected behavior:** exact word target and KJV occurrence retrieval; original-language fields shown only for verified joined records; explicit absence for unsupported Greek lexicon/morphology.
- **Risks:** currently sparse Greek lexicon, no Greek morphology in observed distribution, fallback-transcribed original-language rows, inconsistent Strong joins, unknown source licensing.
- **Tests:** verified Hebrew mapping; valid/absent Greek mapping; wrong-language Strong entry; `LEXEME_FALLBACK_*` status; exact occurrence without verified definition; no target clarification.
- **Completion criteria:** every displayed lexical field carries its own source/status and exact aligned verse; unverified/fallback data cannot be labeled verified.

### Phase 5 - Evidence ranking, contextual validation, and citation correctness

- **Objective:** preserve provenance and relation types, rank evidence by task, enforce context coverage, and make verified citations durable.
- **Likely files:** `lib/features/bible/data/bible_search_repository.dart`, `lib/features/eden_ai/data/bible_context_retriever.dart`, `lib/features/eden_ai/domain/eden_ai_citation_evidence_verifier.dart`, `lib/features/eden_ai/domain/eden_ai_citation_parser.dart`, `lib/features/eden_ai/presentation/eden_ai_controller.dart`, `server/src/request.ts`, `server/src/persistence.ts`, migrations and citation tests.
- **Dependencies:** Phases 1-4 evidence contract.
- **Expected behavior:** citations reference evidence IDs; exact KJV quoted text and complete verse range are verified; interpretations and historical/linguistic claims are separately labeled; persisted citation records reload consistently.
- **Risks:** citation-table migration mismatch; chapter/range citations may exceed supplied evidence; score calibration may hide relevant counterevidence.
- **Tests:** range completeness, wrong translation, quote mismatch, unsupported evidence ID, citation reload, source-status handling, balanced ranking and dedup.
- **Completion criteria:** no citation is marked verified solely because the model generated it; persistence schema integration passes.

### Phase 6 - Standard/Deep depth control

- **Objective:** make depth alter bounded retrieval and analysis, not only prose length.
- **Likely files:** `lib/features/eden_ai/domain/eden_ai_models.dart`, `eden_ai_mode_workflow.dart`, `ai_context_builder.dart`, `eden_ai_controller.dart`, `eden_ai_screen.dart`, `server/src/request.ts`, planner/prompt tests.
- **Dependencies:** Phase 2 contract; best completed after Phases 3-5 so expanded evidence uses validated adapters.
- **Expected behavior:** Standard is focused; Deep expands context/alternatives using validated evidence within explicit budgets.
- **Risks:** provider token/cost/latency growth; excessive retrieval duplication; conflating Deep with exhaustive research.
- **Tests:** per-mode budget assertions, deterministic ranking, token/latency ceilings, same query Standard vs Deep showing justified evidence-set differences rather than only longer text.
- **Completion criteria:** each mode has documented Standard/Deep retrieval and output rules; no Deep answer claims completeness solely due to length.

### Phase 7 - UI refinement, regression, and acceptance

- **Objective:** expose four modes, Research operation, and depth setting within the existing visual design; run regression and acceptance coverage.
- **Likely files:** `lib/features/eden_ai/presentation/eden_ai_screen.dart`, `eden_ai_controller.dart`, `eden_ai_conversation_repository.dart`, `lib/app/router.dart` only if route arguments change, `test/widget/` Eden AI tests, controller/model/context tests, server request/index/persistence tests, updated related docs.
- **Dependencies:** Phases 1-6.
- **Expected behavior:** preserve chat, new chat, history, incognito, user-context checkboxes, KJV citations, reader navigation, loading/cancel/error/retry, and hidden research-step trace.
- **Risks:** visual regressions, mode changes during active streams, stale route context, history labels, platform-specific layout.
- **Tests:** widget selectors and operation/depth controls; accessibility labels; request-in-flight mode switching; history/retry mapping; incognito; citation navigation; repeated-question isolation; all modes/operations end to end using a deterministic provider fake.
- **Completion criteria:** acceptance matrix passes without altering existing Bible reader behavior or exposing internal research steps.

### Safe implementation order

Run Phase 1 first. Phase 2 is the shared dependency. Phases 3 and 4 can proceed independently after the router and database contracts are settled. Phase 5 should validate both adapter outputs before rollout. Phase 6 uses only validated evidence and is followed by Phase 7. No phase should remove old request handling until the versioned compatibility window and persisted-history mapper are tested.

## 17. Required tests and acceptance criteria

### Contract and routing

- Exact accepted values: four modes, two Research operations, two depth settings; reject missing/invalid operation for Research and operation on unrelated modes unless explicitly defined.
- `compare` with 0/1 subjects returns clarification and makes zero provider calls; two or more subjects retain distinct evidence buckets.
- Cross-reference operation distinguishes direct quote, shared lexical candidate, thematic similarity, and interpretive connection.
- `wordStudy` without a target clarifies; each language claim has a matching verified evidence ID.
- Legacy `compare`, `deepStudy`, `wordStudy`, and `research` records/requests round-trip with explicit mappings, not accidental enum fallback.

### Evidence and theology

- Same question in each main mode uses different measurable operation plans and source sets where appropriate; do not require doctrinal conclusions to differ artificially.
- Historical/authorship claims cannot be labeled as searched without retrieved external source records.
- `Kyrios`, Proverbs 8, Revelation speaker attribution, and Trinity responses separate textual evidence from linguistic/historical/theological synthesis and expose uncertainty/alternatives.
- Exact quotation and citation ranges match KJV rows; incomplete ranges and wrong translations remain unverified.
- Fallback morphology/original-word rows and missing Strong joins never become verified lexical assertions.

### Streaming, history, privacy, and performance

- Interleaved or delayed streams cannot append to another request; cancellation aborts only its owner.
- Failed/partial turns are excluded from future history; server rejects dangling or out-of-order history pairs.
- New chat clears conversation state; incognito avoids durable conversation/research writes; enabled user notes are the only user context sent.
- All provider requests stay within configured context/token/time budgets; Deep queries are capped and representative SQLite query plans/latencies are measured.
- Gateway behavior is tested for auth failure, validation error, rate limit, provider error before/after headers, persistence failure, and output-validation failure.

### Database/backend compatibility

- Initialize a disposable database with checked-in migrations and run each actual `SupabasePersistence` operation. Confirm every selected/inserted/required column.
- Keep the bundled database read-only during inspection and tests. Add a reproducible status/count query or inventory test for languages, verification statuses, source IDs, and successful/failed joins.
- Test API v1/v2 deployment skew; no secret values in client code or test output.

## 18. Unverified items and limitations

- **NOT VERIFIED:** deployed Supabase schema and applied migrations. Static source/migration differences are risks, not proof of live runtime failure.
- **NOT VERIFIED:** live AI outputs, provider quality, latency, current model settings, real-user behavior, and whether server deployment has undocumented schema migrations.
- **NOT VERIFIED:** full counts for `bible_text`, `translation`, and `word_occurrence`; global verification-status distributions for Strong's/lexicon/original-language records; complete Greek mapping coverage; targeted `Kyrios` entries.
- **NOT VERIFIED:** integrity check during this task. `schema_report.txt` is a prior snapshot only.
- **NOT VERIFIED:** legal status of all bundled source files. Database metadata says five source files have unknown license status; consult the applicable sources/legal review before redistribution.
- **VERIFIED BY READ-ONLY DATABASE INSPECTION:** the targeted database inventory test passed and read only; no source tests/builds or live service tests were run.
- **VERIFIED IN CURRENT SOURCE:** Git branch was `main`; immediately before creating this report, `git status --porcelain --untracked-files=all` showed 54 modified and 19 untracked existing entries (73 total). These files were left untouched. Ownership/baseline is unknown.

### Existing worktree entries observed before this report was created

**Modified (54):**

`analysis_options.yaml`; `android/app/build.gradle.kts`; `android/app/src/main/kotlin/com/example/eden_bible/MainActivity.kt`; `android/gradle.properties`; `docs/AI_GATEWAY_SETUP.md`; `docs/EDEN_AI_ARCHITECTURE.md`; `docs/EDEN_AI_DATA_FLOW.md`; `docs/EDEN_AI_RESEARCH_FLOW.md`; `docs/EDEN_DATABASE_CAPABILITY_MAP.md`; `lib/app/navigation/eden_shell.dart`; `lib/app/providers/authentication_providers.dart`; `lib/app/providers/database_providers.dart`; `lib/app/router.dart`; `lib/core/database/eden_database_service.dart`; `lib/features/authentication/presentation/authentication_screen.dart`; `lib/features/bible/data/bible_repository.dart`; `lib/features/bible/data/bible_search_repository.dart`; `lib/features/bible/domain/bible_reference_parser.dart`; `lib/features/bible/presentation/bible_reader_screen.dart`; `lib/features/bible/presentation/deep_research_screen.dart`; `lib/features/bible/presentation/scripture_explorer_screen.dart`; `lib/features/eden_ai/data/bible_context_retriever.dart`; `lib/features/eden_ai/domain/ai_context_builder.dart`; `lib/features/eden_ai/domain/eden_ai_citation_parser.dart`; `lib/features/eden_ai/domain/eden_ai_models.dart`; `lib/features/eden_ai/presentation/eden_ai_controller.dart`; `lib/features/eden_ai/presentation/eden_ai_screen.dart`; `lib/features/home/data/home_activity_service.dart`; `lib/features/home/presentation/home_screen.dart`; `lib/features/home/presentation/widgets/home_widgets.dart`; `lib/features/settings/application/settings_controller.dart`; `lib/features/settings/data/settings_repository.dart`; `lib/features/settings/domain/settings_keys.dart`; `lib/features/settings/domain/settings_state.dart`; `lib/features/settings/presentation/settings_screen.dart`; `pubspec.lock`; `server/src/config.ts`; `server/src/index.test.ts`; `server/src/index.ts`; `server/src/provider.test.ts`; `server/src/provider.ts`; `server/src/request.test.ts`; `server/src/request.ts`; `test/unit/ai_context_builder_test.dart`; `test/unit/bible_reference_parser_test.dart`; `test/unit/bible_repository_test.dart`; `test/unit/eden_ai_citation_parser_test.dart`; `test/unit/eden_ai_controller_test.dart`; `test/unit/eden_ai_models_test.dart`; `test/unit/settings_test.dart`; `test/widget/bible_reader_search_test.dart`; `test/widget/home_test.dart`; `test/widget/navigation_test.dart`; `test/widget/settings_test.dart`.

**Untracked (19):**

`EDEN_AI_MODE_AWARE_RETRIEVAL_IMPLEMENTATION_PLAN.md`; `EDEN_AI_MODE_IMPLEMENTATION_PLAN.md`; `EDEN_BIBLE_DIAGNOSTICS_ARCHITECTURE_FIX.md`; `EDEN_BIBLE_POST_FIX_VERIFICATION.md`; `EDEN_BIBLE_SUBSYSTEM_FORENSIC_ARCHITECTURE_AUDIT.md`; `docs/EDEN_AI_SIX_MODE_FORENSIC_AUDIT.md`; `lib/features/authentication/domain/authentication_error_diagnostics.dart`; `lib/features/bible/data/bible_research_repository.dart`; `lib/features/bible/presentation/bible_reference_navigation.dart`; `lib/features/eden_ai/domain/eden_ai_citation_evidence_verifier.dart`; `lib/features/eden_ai/domain/eden_ai_mode_workflow.dart`; `lib/features/eden_ai/presentation/eden_ai_markdown.dart`; `server/src/config.test.ts`; `test/unit/authentication_error_diagnostics_test.dart`; `test/unit/bible_research_database_inventory_test.dart`; `test/unit/eden_ai_citation_evidence_verifier_test.dart`; `test/unit/eden_ai_markdown_test.dart`; `test/unit/home_activity_service_test.dart`; `test/widget/authentication_screen_test.dart`.

The target path for this blueprint did not exist in the pre-creation check. No listed existing entry was edited, reverted, or cleaned during this audit.

## 19. Recommended first implementation task

Begin with a bounded **Phase 1 persistence/data-contract verification** task:

1. Have the deployment owner confirm the live Supabase schema and applied migration history using read-only inspection.
2. In a disposable Postgres instance created from checked-in migrations, execute the existing gateway persistence operations and record exact mismatches.
3. Reconcile one canonical schema through additive migrations and update persistence tests to run against that schema rather than only mocks.
4. Produce a read-only SQLite coverage report for KJV text, per-language lexical/morphology counts, verification statuses, source IDs/licenses, and representative verse-to-Strong/lexicon joins, including the John 3:16 gap observed here.
5. Only after that baseline, implement the four-mode request contract and legacy mode mapping.

This task creates no new AI engine, changes no visual design, and avoids building mode behavior on database relationships whose deployment compatibility or evidence quality is unknown.
