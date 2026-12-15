# Eden AI Three-Mode Retrieval, Intelligence, and Capability Forensic Audit

**Audit date:** 2026-12-07  
**Repository:** `Bright-hub225/Eden-Real-AI`  
**Branch:** `main`  
**Scope:** ASK, STUDY, and RESEARCH only  
**Classification:** Read-only investigative audit

## 1. Executive Summary

Eden AI is not a single prompt with three labels. The current implementation contains real local Bible retrieval, lexical and research adapters, conversation context, external search, task planning, answer review, correction, and citation post-processing. However, the system’s intelligence is constrained most strongly by bounded, heuristic retrieval and by two very different evidence systems that are not equally available to every mode.

The most important findings are:

1. **The three modes do not share the same effective pipeline.** The Flutter workflow computes different retrieval budgets and research queries, and the server applies mode-specific prompts and workflow plans.
2. **Ask is genuinely conversational and has useful bounded Bible retrieval, but it is not consistently deep.** Ask deliberately limits ordinary answers, may skip Bible retrieval for ambiguous or casual questions, and limits non-deep context to small evidence budgets.
3. **Study is more substantial than Ask only because of deeper/default mode behavior and additional passage, research, concept, and whole-book/chapter-range paths.** It is still not a guaranteed scholarly investigation: some adapters are KJV-only or derived, and a large amount of the database is not routed into Eden AI.
4. **Research is the only mode with external search and optional model-assisted decomposition/gap analysis, but it remains bounded.** It has at most one task-planning call, one optional gap-analysis call, up to five external search queries, up to six final external results, and only one follow-up search round. It does not perform independent source synthesis across a large scholarly corpus.
5. **The packaged database is substantial, but Eden AI uses only selected portions of it.** The configured asset supplies complete Bible text plus selected Strong’s, lexicon, occurrence, cross-reference, and concept evidence, but many resources are unavailable, derived, licensing-limited, or not directly used.
6. **All modes use the same provider model and the same provider request parameters.** The server sends `model`, `messages`, `stream: true`, and usage options. It does not implement mode-specific temperature, top-p, response length, or provider routing.
7. **Answer quality has a shared post-generation mechanism.** Every answer can be reviewed, corrected, re-reviewed, and modified with evidence-gap disclosures. This improves enforceable format/citation behavior, but it consumes provider calls and may not add missing evidence.
8. **The exposed backend was not experimentally reachable.** The live `/health` endpoint returned HTTP 503 during this audit. The complete six-question live-model test could therefore not be executed honestly.

**Overall capability assessment:** the implementation is materially more capable than simple keyword prompting, but it is still closer to a bounded evidence assistant than to an open-ended biblical research system.

## 2. Repository Baseline

### 2.1 Baseline

- Repository root: `C:\Users\Personal\Desktop\Eden`
- Branch: `main`
- Tracking state: `main...origin/main`
- Target report before audit: **ABSENT**
- Existing work was not modified, staged, reset, stashed, cleaned, committed, or discarded.

The working tree contained:

- 201 staged entries
- 42 unstaged entries
- 21 untracked entries
- 230 distinct porcelain entries
- No tracked deleted files reported
- Existing modified/new work in 81 `lib` paths, 44 test paths, 27 docs paths, 22 server paths, and other areas

The Eden AI, server, database, documentation, and test areas were already heavily modified or newly added. Key existing staged/unstaged/untracked examples include:

- Eden AI context, workflow, controller, gateway, screen, and mode controls
- Server orchestration, request, source retrieval, answer review, provider, and tests
- Database asset and diagnostics
- Numerous forensic reports and implementation reports
- Untracked Eden AI diagram/document/original-language additions

This baseline is broad and mixed. The audit therefore reports the current working copies, not only committed `HEAD`.

### 2.2 Existing audit reports reviewed

The repository already contains multiple relevant reports, including:

- `EDEN_AI_MODE_AWARE_RETRIEVAL_IMPLEMENTATION_PLAN.md`
- `EDEN_FOUR_MODE_AI_INTELLIGENCE_FORENSIC_AUDIT.md`
- `EDEN_FOUR_MODE_UNIVERSAL_INTELLIGENCE_BASELINE.md`
- `EDEN_FOUR_MODE_UNIVERSAL_INTELLIGENCE_UPGRADE_REPORT.md`
- `docs/EDEN_AI_ARCHITECTURE.md`
- `docs/EDEN_AI_RESEARCH_FLOW.md`
- `EDEN_PHASE_2_INTELLIGENCE_ORCHESTRATION_IMPLEMENTATION_REPORT.md`
- `EDEN_PHASE_3_BIBLE_RETRIEVAL_FORENSIC_AUDIT.md`
- `docs/EDEN_DATABASE_CAPABILITY_MAP.md`
- `EDEN_BIBLE_MASTER_DATABASE_FORENSIC_INVENTORY.md`
- `EDEN_PHASE_2_BIBLICAL_DATA_INTEGRITY_AND_SCHOLARLY_ACCURACY_AUDIT.md`
- `docs/EDEN_BIBLE_STORAGE_FORENSIC_PHASE_3.md`

These reports were useful baseline evidence, but this report re-evaluates the current source and distinguishes evidence confirmed by source or tests from prior-report claims.

## 3. Existing Architecture Overview

### 3.1 Flutter submission and mode selection

The UI exposes only Ask, Study, and Research via `EdenAiModeControls` ([eden_ai_mode_controls.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_mode_controls.dart>:11)).

The selected mode is sent by `EdenAiController._submitQuestion`; it also chooses research option, depth, translation, attachments, conversation history, and prior context ([eden_ai_controller.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart>:572)).

The request model contains:

- Mode
- Study/research depth
- Research option
- Translation
- Previous messages
- User/assistant context
- Notes, bookmarks, highlights
- Attachments
- Diagram intent
- Retrieval failure flags

See [eden_ai_models.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_models.dart>:121).

### 3.2 Flutter context construction

`AiContextBuilder` is the central local retrieval orchestrator ([ai_context_builder.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart>:82)). It:

1. Creates a mode-workflow plan.
2. Adds existing memory and study context.
3. Retrieves translation-aware Scripture.
4. Retrieves bounded passage, chapter, or book context.
5. Retrieves local research records.
6. Retrieves lexical, Strong’s, occurrence, concept, and topic evidence on supported paths.
7. Resolves related Scripture references.
8. Deduplicates and merges context.
9. Enforces item and character budgets.
10. Returns a provider-ready request with failure and coverage status.

The core context limits are 16,000 characters total and 10,000 characters per item ([ai_context_builder.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart>:10)).

### 3.3 Server orchestration

The server parses and validates the request, creates a workflow plan, optionally performs task planning, optionally executes external search, optionally performs research gap analysis, creates the provider messages, streams the answer, reviews the answer, potentially corrects it, and persists usage/citations/research events ([index.ts](</C:/Users/Personal/Desktop/Eden/server/src/index.ts>:48)).

The gateway is OpenAI-compatible, but it does not expose or apply provider temperature or output controls ([provider.ts](</C:/Users/Personal/Desktop/Eden/server/src/provider.ts>:55)).

### 3.4 Database

The application config explicitly names `tools/database_audit/eden_bible_complete.db` as the packaged asset and copies it to a runtime content-addressed filename ([app_config.dart](</C:/Users/Personal/Desktop/Eden/lib/core/constants/app_config.dart>:3)).

The canonical asset and its `assets/database` copy both have the manifest SHA-256 `dc787162d44783c6f234868407b28d9d65952551d960bf1f9359ce0678be6ed1`, according to repository configuration and storage audit evidence.

The runtime filename is `eden_bible_complete_dc787162d44783c6f234868407b28d9d65952551d960bf1f9359ce0678be6ed1.db` ([eden_database_service.dart](</C:/Users/Personal/Desktop/Eden/lib/core/database/eden_database_service.dart>:17)).

Existing focused tests confirm:

- `BOOK_NAME`: 66
- `VERSE`: 31,103
- `VERSE_TEXT`: 31,103
- `INTERLINEAR_WORD`: 448,105
- `STRONGS_WORD`: 14,197
- `kjv_translation`: 1
- `kjv_verse`: 31,102
- `hgib_kjv_verse_map`: 31,102
- `eden_database_metadata`: 14
- Schema passes `integrity_check`
- No foreign-key check failures

Evidence: [bible_research_database_inventory_test.dart](</C:/Users/Personal/Desktop/Eden/test/unit/bible_research_database_inventory_test.dart>:17).

## 4. Complete Answer Retrieval Pipeline

1. **Submit:** `_submit()` trims the input and invokes `submit` ([eden_ai_screen.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_screen.dart>:348)).
2. **Mode:** `_submitQuestion` uses `requestMode ?? state.mode` ([eden_ai_controller.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart>:572)).
3. **Conversation context:** The controller collects up to 12 previous Eden AI messages plus optional long-term memory ([eden_ai_controller.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart>:657)).
4. **Study material:** Notes, bookmarks, highlights, and selected screen context are packaged as context ([eden_ai_controller.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart>:670)).
5. **Local planning:** `EdenAiModeWorkflowPlanner.plan` heuristically detects depth, references, biblical signal, lexical intent, current/historical intent, and writing intent ([eden_ai_mode_workflow.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart>:63)).
6. **Local retrieval:** `AiContextBuilder` executes query/research plans concurrently where possible ([ai_context_builder.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart>:150)).
7. **Server validation:** `parseEdenRequest` validates mode, question, depth, history, context, attachments, and 100 KB context limit ([request.ts](</C:/Users/Personal/Desktop/Eden/server/src/request.ts>:128)).
8. **Server task planning:** The server creates a heuristic/model-assisted workflow plan ([orchestration.ts](</C:/Users/Personal/Desktop/Eden/server/src/orchestration.ts>:213)).
9. **External retrieval:** Tavily is queried only for eligible modes/questions or Research universally ([source_retrieval.ts](</C:/Users/Personal/Desktop/Eden/server/src/source_retrieval.ts>:95)).
10. **Research gap analysis:** Deep/complex Research may make one provider-assisted follow-up search, subject to a 300-second workflow and provider-call budgets ([index.ts](</C:/Users/Personal/Desktop/Eden/server/src/index.ts>:218)).
11. **Prompt construction:** The server adds mode contract, depth, context, external sources, translation, identity, citation, and evidence rules ([request.ts](</C:/Users/Personal/Desktop/Eden/server/src/request.ts>:411)).
12. **Generation:** A single provider call generates the initial answer ([index.ts](</C:/Users/Personal/Desktop/Eden/server/src/index.ts>:393)).
13. **Answer review:** The server reviews claims against exact supplied evidence and can correct/re-review ([index.ts](</C:/Users/Personal/Desktop/Eden/server/src/index.ts>:410)).
14. **Streaming:** Tokens are streamed as NDJSON and parsed by Flutter ([eden_ai_gateway_client.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/data/eden_ai_gateway_client.dart>:23)).
15. **Citations:** Local citations are verified against supplied database records; external citations use exact `[S#]` IDs.
16. **Rendering:** Flutter appends/updates streamed answer and citation/source events in the conversation controller.

## 5. ASK Mode Forensic Findings

### 5.1 Question understanding

**Classification: Implemented but partially heuristic.**

Ask detects:

- Explicit and attached references
- Biblical signals
- Casual conversation
- Writing versus evidence-based requests
- Current-information needs
- Historical evidence needs
- Lexical intent only in the Research mode’s code path
- Whether a question requires deep analysis

Evidence: [eden_ai_mode_workflow.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart>:63).

Ask does not maintain an explicit semantic intent graph. It uses regex and heuristic category inference, and the server uses a second heuristic/model task-understanding pass. This makes Ask good for predictable questions but brittle for indirect, metaphorical, or multi-part follow-ups.

### 5.2 Retrieval

Ask uses the same local Bible search adapter as Study and Research. It can retrieve:

- Exact verse references
- Surrounding passage context
- FTS or normalized text results
- Related topic/concept evidence
- English occurrences where supported

The Ask budget is intentionally small:

- Standard depth: 8 items
- Deep Ask: 14 requested items
- One or a few direct queries
- Max 16 context items and 16,000 characters overall
- Exact passage retrieval can be just one verse per reference unless range retrieval applies

Evidence: [eden_ai_mode_workflow.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart>:66), [ai_context_builder.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart>:333).

**Relevant information can be omitted** when:

- The question does not trigger biblical or explicit-evidence patterns
- A topic has no exact word match or is semantically distant
- Passage-range or chapter-range extraction is bounded
- Existing notes/bookmarks consume the evidence budget
- A deduplicated/character-truncated item is removed
- The 16-item or 16,000-character total is reached

Ask external search is triggered only for historical, current, source-backed, or strong evidence patterns; the default Ask implementation does not search casually or on ordinary biblical questions unless an evidence trigger is present ([source_retrieval.ts](</C:/Users/Personal/Desktop/Eden/server/src/source_retrieval.ts>:35)).

### 5.3 Answer generation

The Ask prompt explicitly favors direct, natural answers and matching the requested depth ([request.ts](</C:/Users/Personal/Desktop/Eden/server/src/request.ts>:62)). It is not inherently required to provide a fixed template.

The actual answer can still be shallow because:

- The evidence package may be small.
- Heuristic deep detection may classify a complex question as standard.
- Ask allows general biblical knowledge beyond supplied evidence.
- The answer review can correct format and unsupported citation claims but cannot supply missing passages.
- The provider receives no explicit mode-specific sampling or output parameters.

### 5.4 Conversational intelligence

**Partially implemented.** Ask includes the last 12 Eden AI messages in the request and a 4,000-character long-term memory summary, but there are limits:

- Follow-up resolution is prompt-assisted, not backed by a retrieval/session state machine.
- Memory is mainly frequent topic terms and the six latest user questions.
- A follow-up that omits a prior subject may depend on conversation context alone.
- Incognito mode disables long-term memory.
- Conversation state does not create subquestions or maintain a structured topic graph.

Evidence: [eden_ai_controller.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart>:657), [eden_ai_long_term_memory.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_long_term_memory.dart>:1).

## 6. STUDY Mode Forensic Findings

### 6.1 Workflow distinction

**Classification: Implemented, but substantially overlapping with Ask.**

Study differs from Ask in:

- Study automatically uses deep depth unless the question requests concision.
- It uses a contextual retrieval strategy.
- It can retrieve whole-book structure, chapter-range samples, deeper topic evidence, and local research records.
- It gets an explicitly study-oriented prompt and answer review criteria.

Evidence: [eden_ai_mode_workflow.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart>:63), [request.ts](</C:/Users/Personal/Desktop/Eden/server/src/request.ts>:62).

It does not have a separate backend Research-style evidence-gathering loop. The server workflow can only classify/plan and retrieve external sources; Study does not receive the Research gap-analysis stage.

### 6.2 Biblical depth capabilities

| Capability | Actual implementation |
|---|---|
| Immediate passage context | Implemented through exact passage/context retrieval |
| Chapter context | Implemented through bounded chapter-range sampling |
| Whole-book structure | Implemented for supported retrievers |
| Historical/cultural setting | Prompt-level only unless supplied external/local evidence |
| Biblical themes/connections | Implemented through bounded concept/topic/Strong-overlap data |
| Cross-references | Partial: derived lexical graph or Strong-overlap candidates, not published cross-reference authority |
| Hebrew/Greek | Partial through local Strong, lexicon, occurrence, and morphology adapters |
| Strong’s | Partial, context-dependent |
| Word occurrence | Partial exact-English and Strong-linked occurrences |
| Parallel passages | Partial/derived, not guaranteed |
| Geography/places | Available in schema/archive areas, but not a complete AI retrieval path |

Evidence: [ai_context_builder.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart>:390), [eden_ai_mode_workflow.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart>:388), [BIBLE_SCREEN_ARCHITECTURE.md](</C:/Users/Personal/Desktop/Eden/docs/BIBLE_SCREEN_ARCHITECTURE.md>:201).

### 6.3 Information limitations

The deep Study context can include up to 14 requested items and the range retrieval branch allows 12 context items. However:

- Study is bounded to 16 items and 16,000 characters.
- Exact evidence can be removed after item deduplication or character limits.
- The local research repository decides what categories are available.
- The context builder does not guarantee historical, geographical, doctrinal, or commentary coverage.
- The prompt instructs Study not to claim unavailable commentaries or original-language resources.
- External search is generally not used in a standard Study request unless the server heuristic identifies an eligible evidence need.

### 6.4 Study quality finding

**Not implemented as a guaranteed comprehensive study.** Study can genuinely retrieve and organize passage evidence, but it is not a systematic multi-pass biblical investigation. It can produce a predefined explanation structure, and it depends heavily on whether the heuristics identify the passage, concept, or lexical target and whether context remains below the budget.

## 7. RESEARCH Mode Forensic Findings

### 7.1 Architecture

**Classification: Implemented with bounded multi-stage capabilities.**

Research can include:

- Heuristic or model-assisted task decomposition
- Up to five external search queries
- Tavily search in advanced mode
- One optional evidence-gap/provider round
- A one-follow-up external search round
- Local Bible retrieval
- Local Strong’s/lexicon/occurrence retrieval
- Cross-reference, topic, concept, whole-book, and range retrieval
- Answer review and correction

Evidence: [source_retrieval.ts](</C:/Users/Personal/Desktop/Eden/server/src/source_retrieval.ts>:95), [orchestration.ts](</C:/Users/Personal/Desktop/Eden/server/src/orchestration.ts>:432), [index.ts](</C:/Users/Personal/Desktop/Eden/server/src/index.ts>:218).

However, the system is not an iterative long-running research engine:

- Search depth is fixed to one initial round plus one optional follow-up round.
- The gap analysis asks for at most one missing query.
- External results are capped at six.
- Final external excerpts are what the model receives, not full source documents.
- Raw content is explicitly excluded; only result content/excerpts are used.
- Provider planning output is capped at 5,000 characters.
- Gap output is capped at 1,200 characters.
- The overall workflow is capped at 300 seconds.

### 7.2 Research resources

Available and accessed to varying degrees:

- KJV/local Bible text
- Exact passages and chapter-range samples
- Strong’s records
- Hebrew/Greek lexicon
- Original-word occurrence summaries
- English occurrence summaries
- Derived lexical cross-reference records
- Derived topic/theme records
- Concept evidence
- Tavily external sources, if configured

Not reliably available as an integrated scholarly corpus:

- Commentaries
- A verified cross-reference editorial dataset
- A verified, licensed historical geography dataset
- Historical primary-source documents
- Academic journals
- Church-fathers source corpora
- Full web documents or primary-source archives
- Semantic/vector retrieval

### 7.3 Research depth

The prompt is substantially deeper than Ask and Study and asks for a thesis, scope, context, development, interpretations, limitations, and References ([request.ts](</C:/Users/Personal/Desktop/Eden/server/src/request.ts>:62)).

Depth is implemented as instruction plus evidence budget, not by a specialized research model or retrieval engine. The provider receives a bounded context and a small external source list. It can produce a substantial answer, but it cannot verify claims beyond the supplied excerpts.

### 7.4 Research limitations

Critical limitations include:

- External Tavily is missing or returns no sources if `TAVILY_API_KEY` is absent.
- Search is capped to 7 seconds by a request-local timeout.
- External search and provider planning share provider-call budgets.
- Search results are capped to six total sources.
- No full-text crawling or PDF analysis exists in the external-search path.
- Local research records and external sources are mixed into one context but remain differently verified.
- Cross-reference evidence is derived overlap rather than a published cross-reference source.
- Historical and geographic claims can only be as deep as the few external excerpts or model knowledge.
- The final answer has no guaranteed second evidence pass across all claims.

## 8. Database Capability and Accessibility

### 8.1 Existing data

The canonical database contains substantial schema coverage:

- Normalized canon, books, chapters, verses, text, translations
- KJV text and FTS search
- Original-language tables
- Strong’s entries and word links
- Lexicon entries
- Morphology and occurrence tables
- Derived and imported cross-reference tables
- Place/person/topic/verse-place research entities
- People, themes, places, and source metadata
- FTS indexes for Bible, sentence, Strong, and lexical search

The repository’s forensic database audit separately documents 67 tables, 12 views, 46 indexes, and no triggers in a prior inventory of the logical dataset; exact object counts should remain release-asset dependent ([EDEN_BIBLE_MASTER_DATABASE_FORENSIC_INVENTORY.md](</C:/Users/Personal/Desktop/Eden/EDEN_BIBLE_MASTER_DATABASE_FORENSIC_INVENTORY.md>:36)).

### 8.2 What Eden AI actually retrieves

Confirmed active Flutter paths include:

- Full-text/phrase/word and exact passage searches
- Bounded surrounding passage context
- KJV and selected-translation text lookup
- Whole-book structure samples
- Chapter-range samples
- Strong’s lookup
- Lexicon lookup
- Strong occurrence summaries
- English word/phrase occurrence summaries
- Derived cross-reference lookup
- Topic/theme/concept evidence

Evidence: [bible_context_retriever.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/data/bible_context_retriever.dart>:164), [ai_context_builder.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart>:390).

### 8.3 Retrieved but not fully utilized

- Original-language and morphology data are only used on explicit lexical paths.
- Cross-reference records are used only for the selected Research cross-reference option or related-reference resolution.
- Theme records are not used for every biblical question.
- People, places, events, and geography exist or are described but are not uniformly routed through the AI context builder.
- Historical/church source tables are not guaranteed as a complete source layer.

### 8.4 Available but inaccessible or unusable

- Semantic embeddings are not used.
- Published cross-reference authority is not established.
- Lexicon and original-language source licenses/source lineage remain under review.
- Some geographic/people/topic data is either empty, not verified, or lacks an adapter.
- Some Strong and lexicon relationships are partial or source-limited.
- A database record is only text evidence, not independent verification of a claim.

### 8.5 The no-substitution rule

The application does not silently substitute a selected unavailable translation ([ai_context_builder.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart>:186)). This protects accuracy but can make an answer shallow when the selected translation is unavailable, even though KJV records exist.

## 9. Prompt and Model Orchestration

### 9.1 Prompt differentiation

The three prompts are differentiated in purpose, method, structure, evidence, citations, and uncertainty ([request.ts](</C:/Users/Personal/Desktop/Eden/server/src/request.ts>:62)).

Ask: natural, concise, and flexible.  
Study: structured and context-centered.  
Research: substantial, professional, and evidence-led.

### 9.2 Shared restrictions

Every mode shares:

- Identity/disclosure policy
- Untrusted context policy
- Citation rules
- Evidence uncertainty instructions
- The prohibition on inventing exact biblical wording
- The 12-message history limit
- Server context limits

### 9.3 Model/provider

The server uses one `OPENAI_MODEL` and one `OPENAI_BASE_URL` for all provider calls ([config.ts](</C:/Users/Personal/Desktop/Eden/server/src/config.ts>:10)).

The provider call sends no temperature, top-p, seed, mode-specific max output tokens, or stop sequence ([provider.ts](</C:/Users/Personal/Desktop/Eden/server/src/provider.ts>:55)).

The provider timeout is 120 seconds; the complete workflow timeout is 300 seconds ([provider.ts](</C:/Users/Personal/Desktop/Eden/server/src/provider.ts>:1), [index.ts](</C:/Users/Personal/Desktop/Eden/server/src/index.ts>:38)).

### 9.4 Prompt/depth mismatch

Ask, Study, and Research can all receive `standard` or `deep` depth. The prompt may encourage deep answers for Study/Research, but the final provider output is still influenced by model behavior and the evidence package.

The answer-review process can be a second source of shallowness:

- It may demand exact evidence for ordinary interpretation.
- It can regenerate or append a limitation instead of retrieving missing evidence.
- It has up to 20 claims and 8 deficiencies, but not a mandate to undertake another retrieval pass.

## 10. Controlled Test Results

### 10.1 Executed tests

The focused audit test set passed:

- 61 tests passed
- Eden AI context-builder tests passed
- Eden AI lexical retrieval tests passed
- Eden AI model serialization tests passed
- Packaged database inventory test passed
- `integrity_check` and foreign-key check passed in the database test

Command:

`flutter test test/unit/bible_research_database_inventory_test.dart test/unit/eden_ai_lexical_retrieval_test.dart test/unit/eden_ai_models_test.dart test/unit/ai_context_builder_test.dart`

### 10.2 Live endpoint

The live shared endpoint `https://eden-ai-backend.onrender.com/health` returned HTTP 503 during the audit. This establishes backend availability failure at the time of testing, not evidence of a model-response defect.

No authentication/configured live question endpoint was executed. The complete Ask/Study/Research test set was therefore **not verified**.

### 10.3 Noah test matrix

| Test | Static retrieval expectation | Experiment |
|---|---|---|
| 1. Noah | All modes: biblical/person/topic retrieval where references/topics are recognized; Ask may use a small result set. | Not executed |
| 2. Ark/covenant explanation | Study/Research should retain Genesis 6–9 and concept evidence; Ask may use a direct or deep passage package. | Not executed |
| 3. Genesis 6–9 | Range retrieval is implemented and bounded in the Flutter builder; Research may receive the largest range budget. | Not executed |
| 4. Covenant/Strong H1285 | Research lexical workflow has explicit Hebrew lexicon/Strong/occurrence follow-ups, but Test 4 requires the explicit covenant/Strong intent to survive intent parsing. | Not executed |
| 5. Flood connections | Cross-reference or theme option/derived Strong-overlap paths can add related evidence, but they do not guarantee a scholarly cross-reference dataset. | Not executed |
| 6. Theological investigation | Study/Research prompts support context, interpretation, and limits; evidence completeness depends on local concept/lexical/passage data and external sources. | Not executed |

No live answer quality, omitted passage, unsupported claim, or citation accuracy should be inferred from static code alone.

## 11. Comparative Capability Matrix

| Capability | ASK | STUDY | RESEARCH |
|---|---|---|---|
| Question understanding | **Partially implemented**; heuristic depth/reference/task detection | **Partially implemented**; Study prompt plus shared heuristics | **Implemented but defective** in edge cases; model planning exists but may fall back heuristically |
| Intent recognition | **Partially implemented** | **Partially implemented** | **Partially implemented**; model-assisted planning can improve it, with heuristic fallback |
| Contextual retrieval | **Partially implemented** | **Fully implemented** for standard passage/range support | **Fully implemented** for local bounded evidence plus external search |
| Multi-passage retrieval | **Partially implemented** | **Implemented but defective** if range/sample budget truncates coverage | **Implemented but defective** if context budgets or search results are insufficient |
| Cross-reference retrieval | **Not implemented** as a dedicated Ask path | **Partially implemented** through derived/option-aware research data | **Partially implemented** through lexical overlap records |
| Original-language retrieval | **Not implemented** by default | **Partially implemented** on shared lexical paths | **Partially implemented** / strongest of the three where intent is recognized |
| Historical research | **Partially implemented** through Tavily triggers | **Partially implemented**; external search is not guaranteed | **Partially implemented** through external search and optional gap follow-up |
| Theological analysis | **Implemented but shallow by default** | **Fully implemented** as a prompt and context goal | **Fully implemented** as a prompt and context goal, subject to evidence |
| Multi-stage retrieval | **Not implemented** | **Partially implemented** for bounded staged Scripture/research retrieval | **Implemented but bounded** |
| Conversational continuity | **Fully implemented** within 12-message and memory limits | **Fully implemented** within 12-message and memory limits | **Fully implemented** within 12-message and memory limits |
| Evidence utilization | **Implemented but defective** if evidence is omitted or heuristics skip it | **Implemented but defective** if context budget or adapter coverage truncates evidence | **Implemented but defective** if external/local sources are sparse or contradicted |
| Answer completeness | **Implemented but defective** for complex/multi-part questions | **Implemented but defective** for comprehensive study | **Implemented but defective** for full scholarly investigation |
| Answer depth | **Partially implemented** | **Implemented** with stronger default depth | **Implemented** with substantial prompt, but model/evidence dependent |
| Citation quality | **Partially implemented**: local labels and external exact IDs | **Partially implemented**: Bible refs plus external IDs | **Implemented but defective** if fewer/more than required sources or live evidence is insufficient |
| Response flexibility | **Fully implemented** for ordinary language and formats | **Fully implemented** within Study contract | **Fully implemented** within Research contract |

## 12. Root-Cause Analysis

### 12.1 Shared shallowness from bounded context

- **Limitation:** General and complex answers can omit relevant evidence.
- **Modes:** All.
- **Evidence:** [ai_context_builder.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart>:10), [request.ts](</C:/Users/Personal/Desktop/Eden/server/src/request.ts>:128).
- **Cause:** 16-item/16,000-character Flutter context, 100 KB server context, per-item limits, and existing-context reservation.
- **Impact:** The model receives a partial evidence package rather than a complete database result set.
- **Origin:** Flutter/database/context assembly.
- **Severity:** **High**.

### 12.2 Heuristic classification can misinterpret user intent

- **Limitation:** Rigid topic/biblical/lexical/current-information behavior.
- **Modes:** All.
- **Evidence:** [eden_ai_mode_workflow.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart>:63), [orchestration.ts](</C:/Users/Personal/Desktop/Eden/server/src/orchestration.ts>:650).
- **Cause:** Regex-heavy, word-count-based, and heuristic task category inference.
- **Impact:** Implicit, indirect, or multi-part questions may trigger the wrong retrieval strategy.
- **Origin:** Flutter and backend planning.
- **Severity:** **High**.

### 12.3 Ask can underretrieve ordinary Bible questions

- **Limitation:** Generic or incomplete Ask responses.
- **Modes:** Ask.
- **Evidence:** [eden_ai_mode_workflow.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart>:220).
- **Cause:** Ask uses 3-item retrieval by default, 6 for deep, and only adds broad passage context according to heuristics.
- **Impact:** Simple and factual answers may be sufficient, but complex Ask questions may receive shallow evidence.
- **Origin:** Flutter mode workflow.
- **Severity:** **High**.

### 12.4 Study is more prompt/depth-heavy than structurally distinct

- **Limitation:** Study can resemble expanded Ask rather than structured biblical scholarship.
- **Modes:** Study.
- **Evidence:** [eden_ai_mode_workflow.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart>:233), [orchestration.ts](</C:/Users/Personal/Desktop/Eden/server/src/orchestration.ts>:213).
- **Cause:** Shared Flutter pipeline and server path with only deeper/default budgets and prompts.
- **Impact:** Study depth depends on heuristically surfaced evidence rather than guaranteed staged analysis.
- **Origin:** Flutter plus backend workflow.
- **Severity:** **High**.

### 12.5 Research uses a small, bounded external-search envelope

- **Limitation:** Research does not provide comprehensive scholarship.
- **Modes:** Research.
- **Evidence:** [source_retrieval.ts](</C:/Users/Personal/Desktop/Eden/server/src/source_retrieval.ts>:23), [index.ts](</C:/Users/Personal/Desktop/Eden/server/src/index.ts>:218).
- **Cause:** Max 5 queries, 6 results, 7-second lookup, one follow-up round, excerpts only.
- **Impact:** Limited source diversity and no full-document scholarly research.
- **Origin:** Backend/search service.
- **Severity:** **Critical** for research claims.

### 12.6 External research may be unavailable

- **Limitation:** The live app may disclose “external search not configured.”
- **Modes:** Research/Ask/Study when eligible.
- **Evidence:** [source_retrieval.ts](</C:/Users/Personal/Desktop/Eden/server/src/source_retrieval.ts>:95), [request.ts](</C:/Users/Personal/Desktop/Eden/server/src/request.ts>:411).
- **Cause:** Tavily is optional and absent in environment/configuration.
- **Impact:** Research may fall back to local data and model knowledge.
- **Origin:** Backend configuration.
- **Severity:** **Critical** if key absent.

### 12.7 Cross-reference implementation is derived, not editorial

- **Limitation:** Related-passage results may be misinterpreted as authoritative cross-references.
- **Modes:** Study/Research.
- **Evidence:** [eden_ai_mode_workflow.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart>:291), [ai_context_builder.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart>:822).
- **Cause:** Research cross-reference uses stored lexical Strong’s-overlap records.
- **Impact:** Results may overlap by vocabulary but not demonstrate authorial connection or canonical teaching.
- **Origin:** Database/research adapter.
- **Severity:** **High**.

### 12.8 Historical, geographical, and scholarly resources are incomplete

- **Limitation:** Deep historical/contextual answers rely on external search or general model knowledge.
- **Modes:** All, especially Study/Research.
- **Evidence:** [BIBLE_SCREEN_ARCHITECTURE.md](</C:/Users/Personal/Desktop/Eden/docs/BIBLE_SCREEN_ARCHITECTURE.md>:195), [EDEN_DATABASE_CAPABILITY_MAP.md](</C:/Users/Personal/Desktop/Eden/docs/EDEN_DATABASE_CAPABILITY_MAP.md>:1).
- **Cause:** Geography/people/topic adapters are partial, and no complete commentary/primary-source corpus is guaranteed.
- **Impact:** The database may not deliver the historical and academic depth expected of Research.
- **Origin:** Database coverage and retrieval architecture.
- **Severity:** **High**.

### 12.9 Lexical and original-language coverage is path-dependent

- **Limitation:** Covenant/Strong/Greek/Hebrew investigations may fail or be shallow.
- **Modes:** Research strongest; Study partial; Ask not direct.
- **Evidence:** [eden_ai_mode_workflow.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart>:788), [ai_context_builder.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart>:390).
- **Cause:** Research only activates lexical retrieval on explicit target/Strong/script patterns.
- **Impact:** Ordinary language such “meaning of covenant” may not trigger a Strong/lemma package unless the parser recognizes it.
- **Origin:** Flutter intent and database access.
- **Severity:** **High**.

### 12.10 All modes use the same provider generation configuration

- **Limitation:** Mode-specific generation style is prompt-only.
- **Modes:** All.
- **Evidence:** [provider.ts](</C:/Users/Personal/Desktop/Eden/server/src/provider.ts>:120).
- **Cause:** No mode-specific model, temperature, top-p, response budget, or stop parameters.
- **Impact:** Model output quality is not tuned per mode; only instructions and evidence differ.
- **Origin:** Backend provider.
- **Severity:** **Medium**.

### 12.11 Review/correction may rewrite but not retrieve

- **Limitation:** A review can reduce unsupported claims but cannot fill missing evidence.
- **Modes:** All.
- **Evidence:** [index.ts](</C:/Users/Personal/Desktop/Eden/server/src/index.ts>:410), [answer_review.ts](</C:/Users/Personal/Desktop/Eden/server/src/answer_review.ts>:489).
- **Cause:** Correction receives the existing evidence package, not an additional retrieval tool.
- **Impact:** Missing passages, history, or sources remain missing after correction.
- **Origin:** Backend orchestration.
- **Severity:** **Medium**.

### 12.12 Provider-call and time budgets can truncate planning/research

- **Limitation:** Complex requests may lose planning or follow-up due to provider cost/time.
- **Modes:** Research and complex Study/Ask.
- **Evidence:** [orchestration.ts](</C:/Users/Personal/Desktop/Eden/server/src/orchestration.ts>:213), [provider.ts](</C:/Users/Personal/Desktop/Eden/server/src/provider.ts>:1).
- **Cause:** Maximum provider calls, 300-second workflow, 120-second provider, 7-second search.
- **Impact:** Planning/follow-up/answer review can fall back or abort.
- **Origin:** Backend orchestration.
- **Severity:** **Medium/High**.

### 12.13 Live backend availability

- **Limitation:** A 503 health response prevents live answer verification.
- **Modes:** All.
- **Evidence:** Live probe 2026-12-07.
- **Cause:** Runtime deployment state or cold availability unknown.
- **Impact:** The UI cannot receive answers even if code and database are correct.
- **Origin:** Deployment/backend infrastructure.
- **Severity:** **Critical operationally**.

## 13. Severity-Ranked Limitations

### Critical

1. Research external retrieval can be unavailable or absent, reducing it to local evidence/model knowledge.
2. Live backend health was 503 during the audit.
3. Research evidence envelope (5 queries, 6 sources, one follow-up) is too small for a professional comprehensive research claim.

### High

1. Heuristic intent detection and regex-based lexical/biblical classification.
2. 16-item/16,000-character local context budget and server limits.
3. Ask’s standard 3-item evidence budget.
4. Study is not structurally/sequentially distinct enough from Ask.
5. Cross-reference evidence is derived lexical overlap, not a published reference system.
6. Historical, geographical, and scholarly data is incomplete or not guaranteed.
7. Lexical intent is fragile and highly pattern-dependent.
8. Provider-call/time budgets can interrupt planning or follow-up.

### Medium

1. No mode-specific provider parameters.
2. Answer review/correction cannot create missing evidence.
3. Long-term memory is summary/topic-based rather than structured.
4. Translation availability can make otherwise relevant local KJV evidence unavailable.

### Low

1. Some prompts are verbose and may consume context.
2. Status/trail events do not expose exact retrieved passage provenance in every UI view.

## 14. Evidence with Exact File/Line References

- UI mode selector: [eden_ai_mode_controls.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_mode_controls.dart>:11)
- Submission: [eden_ai_screen.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_screen.dart>:348)
- Controller submission: [eden_ai_controller.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart>:572)
- Conversation history limit: [eden_ai_controller.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart>:657)
- Request serialization/history limit: [eden_ai_models.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_models.dart>:121)
- Mode workflow: [eden_ai_mode_workflow.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart>:63)
- Ask/Study/Research switch: [eden_ai_mode_workflow.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart>:220)
- Local context limits: [ai_context_builder.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart>:10)
- Chapter/range retrieval: [ai_context_builder.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart>:333)
- Context deduplication/budget: [ai_context_builder.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart>:758)
- Canonical database path/hash: [app_config.dart](</C:/Users/Personal/Desktop/Eden/lib/core/constants/app_config.dart>:3)
- Runtime database filename: [eden_database_service.dart](</C:/Users/Personal/Desktop/Eden/lib/core/database/eden_database_service.dart>:17)
- Bible retriever: [bible_context_retriever.dart](</C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/data/bible_context_retriever.dart>:164)
- Server request contracts: [request.ts](</C:/Users/Personal/Desktop/Eden/server/src/request.ts>:62)
- Context and history validation: [request.ts](</C:/Users/Personal/Desktop/Eden/server/src/request.ts>:128)
- Prompt construction: [request.ts](</C:/Users/Personal/Desktop/Eden/server/src/request.ts>:411)
- Server workflow plan: [orchestration.ts](</C:/Users/Personal/Desktop/Eden/server/src/orchestration.ts>:213)
- Task planning and gap analysis: [orchestration.ts](</C:/Users/Personal/Desktop/Eden/server/src/orchestration.ts>:432)
- Server answer pipeline: [index.ts](</C:/Users/Personal/Desktop/Eden/server/src/index.ts>:48)
- Answer review/correction: [index.ts](</C:/Users/Personal/Desktop/Eden/server/src/index.ts>:410)
- External source trigger and results: [source_retrieval.ts](</C:/Users/Personal/Desktop/Eden/server/src/source_retrieval.ts>:35)
- External retrieval implementation: [source_retrieval.ts](</C:/Users/Personal/Desktop/Eden/server/src/source_retrieval.ts>:95)
- Provider model/messages/stream: [provider.ts](</C:/Users/Personal/Desktop/Eden/server/src/provider.ts>:55)
- Answer review correction prompt: [answer_review.ts](</C:/Users/Personal/Desktop/Eden/server/src/answer_review.ts>:489)
- Database inventory test: [bible_research_database_inventory_test.dart](</C:/Users/Personal/Desktop/Eden/test/unit/bible_research_database_inventory_test.dart>:17)
- Database capability map: [EDEN_DATABASE_CAPABILITY_MAP.md](</C:/Users/Personal/Desktop/Eden/docs/EDEN_DATABASE_CAPABILITY_MAP.md>:1)
- Bible/AI architecture: [docs/EDEN_AI_ARCHITECTURE.md](</C:/Users/Personal/Desktop/Eden/docs/EDEN_AI_ARCHITECTURE.md>:14)

## 15. Unverified Areas and Missing Evidence

- Live answers for the six Noah test questions
- Live provider/model identity
- Live `OPENAI_MODEL` and provider base URL values
- Live Tavily configuration and source availability
- Live model sampling behavior not visible in code
- Runtime context counts and omissions for real questions
- Runtime exact Bible records retrieved for Genesis 6–9
- Runtime Strong H1285 records and lexicon response for covenant
- Runtime external-source quality and citations
- Backend deployment reason for HTTP 503
- Production current state of all database research records
- Independent scholarly accuracy of the derived cross-reference graph
- Licensing and redistribution status of lexical/original-language resources

## 16. Improvement Opportunities Requiring Further Architectural Discussion

The following are discussion areas only. No implementation was performed.

1. Replace or supplement regex-only intent classification with structured task interpretation and confidence reporting.
2. Define a formal retrieval contract for each mode so evidence budgets and passage coverage are predictable.
3. Increase or dynamically allocate context based on question complexity and explicit evidence needs.
4. Separate Ask, Study, and Research retrieval plans into mode-specific evidence pipelines rather than one shared heuristic switch.
5. Make Study a staged passage-study workflow: immediate context, chapter context, themes, cross-texts, language, and limits.
6. Make Research iterative and evidence-led: subquestion decomposition, source provenance, reconciliation, conflict analysis, and completeness gaps.
7. Distinguish published cross-references, Strong-overlap associations, and thematic connections with explicit provenance.
8. Integrate only licensed, verified historical/geographical/primary-source datasets and expose source coverage.
9. Use lexicon, Strong, occurrence, morphology, and alignment resources in a mode-aware but provably complete lexical workflow.
10. Add mode-specific provider sampling and output budgets only after evaluating whether prompts or missing evidence are the dominant failure.
11. Add a real follow-up retrieval capability to answer-review/correction rather than allowing correction to operate on stale evidence.
12. Measure live answer quality with same-question Ask/Study/Research test runs, recording retrieved context and citations.

## 17. Final Findings

Eden AI is not merely returning model text after receiving no evidence. It has functioning local Scripture search, translation-aware retrieval, a substantial packaged database, lexical adapters, external search, context assembly, conversation continuity, and citation/review mechanisms.

However, the observed user experience is technically explainable:

- Ask is optimized for conversational brevity and has intentionally small evidence budgets.
- Study shares most of the same workflow and relies on heuristics plus prompt instructions.
- Research is bounded to a few search rounds and source excerpts, not a full scholarly research subsystem.
- Cross-references and research data are frequently derived or unverified rather than authoritative.
- Historical, lexical, and geographical resources are unevenly accessible.
- All modes share provider generation configuration.
- Answer review checks and rewrites evidence but does not automatically expand retrieval.

The strongest conclusion is that the primary quality limitations originate across multiple layers: heuristic intent, bounded retrieval, incomplete database routing, derived research resources, shared provider configuration, and small external-search/follow-up budgets. The model is not the only cause, and changing it alone would not repair the architecture.
