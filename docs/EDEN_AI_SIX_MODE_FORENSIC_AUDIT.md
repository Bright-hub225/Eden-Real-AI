ations before in# Eden AI Six-Mode Forensic Audit

## Scope and evidence standard

This is a static, source-based audit of the six Eden AI modes: Ask, Study, Research, Compare, Word Study, and Deep Study. It covers the Flutter UI and request lifecycle, mode planning, local Bible retrieval, provider prompts and streaming, conversation/history handling, database capabilities, persistence contracts, tests, and a proposed target design.

No application source, tests, configuration, database, or dependency files were changed for this audit. No test, build, migration, or database-inventory command was run. Existing source and tests were read; test files were treated as evidence of intended behavior, not as proof that the behavior passes. The only project-file change permitted by the audit brief is this report.

Evidence labels:

- **Verified in source**: directly present in the workspace implementation or migration.
- **Snapshot only**: present in a pre-existing generated schema report, not freshly queried.
- **Not verified**: requires running the app, querying a live service/database, executing tests, or inspecting unavailable Git history.

## Executive summary

Eden AI has six selectable modes and six corresponding server prompt contracts, but it does not have six independent AI engines or six complete evidence workflows. Every mode shares one client request path, one local Bible search/retrieval subsystem, one authenticated gateway endpoint, one configured OpenAI-compatible provider/model, and one streaming response path. Mode differentiation is primarily a heuristic retrieval-query planner plus different instructions in the provider system prompt.

The distinctions that do exist are meaningful but narrow:

- Ask uses a short topical or reference search.
- Study and Deep Study use the same local Bible search with different query breadth.
- Research searches the local Bible text only; it does not run an external-source research process.
- Compare parses a limited set of textual comparison forms and allocates local Bible search results to subjects.
- Word Study searches ordinary English KJV text; it does not connect to the app's separate Strong's, lexicon, or morphology repository.

The standalone Bible research repository has materially richer local data operations than the Eden AI context builder uses. Consequently, the current product labels imply more retrieval capability than the AI path actually supplies.

Most importantly, checked-in Supabase migrations and `server/src/persistence.ts` describe incompatible database columns. If the deployed database was created only from the checked-in migrations, ordinary non-incognito chat persistence is likely to fail before provider generation, and usage persistence is likely to turn an otherwise successful generation into a failed request. The live Supabase schema was not accessible, so deployed impact is unverified and should be confirmed before treating this as a production incident.

## 1. Repository and inspection status

- The client is a Flutter app with a Node/TypeScript Eden AI gateway.
- The bundled Bible asset configured by the app is `assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0.db`; [eden_database_service.dart](../lib/core/database/eden_database_service.dart) opens the packaged database read-only.
- A pre-existing [schema_report.txt](../schema_report.txt) reports `integrity_check = ok` and `user_version = 2000`. This is a stored snapshot, not a fresh database check. It does not provide table row counts.
- [bible_research_database_inventory_test.dart](../test/unit/bible_research_database_inventory_test.dart) contains read-only queries for schema, row counts, samples, and selected joins. It was inspected but not run.
- Two existing feature-audit documents were considered, but their conclusions conflict with current source in places; current source and migrations were treated as primary evidence.
- `.git/HEAD` identifies `main`. A final `git status` check showed a non-clean worktree with numerous existing modified and untracked app, server, test, and documentation files. This audit added only this report and did not alter or revert those other entries. Their ownership and baseline are unknown; recent commits were not inspected.
- Live provider behavior, live Supabase schema, real-user output quality, current external sources, and the actual response to any sample question were not tested.

## 2. Current architecture and request call chain

### Shared end-to-end path

```text
EdenAiScreen mode dropdown
  -> EdenAiChatController.setMode / submit
  -> optional user study context (notes, bookmarks, highlights)
  -> EdenAiModeWorkflowPlanner.plan
  -> AIContextBuilder
  -> LocalBibleContextRetriever
  -> BibleSearchRepository (local bundled Bible)
  -> EdenAiRequest (mode, question, bounded evidence, completed history)
  -> EdenAiGatewayClient POST /api/eden-ai/stream (Supabase bearer token)
  -> server authentication and request validation
  -> Supabase conversation/research persistence
  -> buildProviderMessages (mode contract + history + current question)
  -> one configured OpenAI-compatible provider/model
  -> NDJSON tokens/events
  -> controller updates the matching assistant message
  -> citation parse, supplied-context check, and local Bible verification
  -> assistant message rendered in EdenAiScreen
```

Primary implementation locations: [eden_ai_screen.dart](../lib/features/eden_ai/presentation/eden_ai_screen.dart) (mode selector and message UI), [eden_ai_controller.dart](../lib/features/eden_ai/presentation/eden_ai_controller.dart) (submission, history, stream events, citation completion), [eden_ai_mode_workflow.dart](../lib/features/eden_ai/domain/eden_ai_mode_workflow.dart) (heuristic plan), [ai_context_builder.dart](../lib/features/eden_ai/domain/ai_context_builder.dart) (shared evidence assembly), [bible_context_retriever.dart](../lib/features/eden_ai/data/bible_context_retriever.dart) and [bible_search_repository.dart](../lib/features/bible/data/bible_search_repository.dart) (local retrieval), [eden_ai_gateway_client.dart](../lib/features/eden_ai/data/eden_ai_gateway_client.dart) (client HTTP/NDJSON), [request.ts](../server/src/request.ts) (validation and prompt contracts), and [index.ts](../server/src/index.ts) (gateway lifecycle).

### Request separation and conversation safety

**Verified in source:** each `streamRequest` call has its own HTTP response stream, and each token delta is appended to the assistant message created for that submission. The controller builds prior history from complete adjacent user/assistant turns only, caps it at 12 messages, and excludes the in-progress current prompt. A failed or partial assistant turn is therefore excluded from future model history. This directly guards against sending an earlier failed user question without its successful assistant response.

The protection is client-side. The server validates that each prior-history item has an allowed role and bounded content, but it does not validate that the history consists of complete alternating user/assistant pairs. It also does not attach a request ID to individual stream events. The HTTP stream itself provides connection-level separation in normal operation, but backend validation and event-level correlation would make the contract more robust.

On failure, the controller retains any partial assistant text and marks the message failed. It does not mark that message complete or include it in subsequent history. This is compatible with strict request separation, though the UI should continue to make failed partial text unambiguously distinct from a completed answer.

## 3. Mode-by-mode findings

Each mode uses the shared path above. The mode selector is a single dropdown; it does not switch to a different engine or a separate evidence service.

### Ask

- **Planner:** For a Bible-signaled question, uses a detected reference or joins extracted topical terms with `OR`; caps its retrieval budget at three items.
- **Evidence:** Local Bible search only. Non-biblical questions can proceed with no local retrieval.
- **Prompt contract:** Direct answer first, relevant evidence when available, then interpretation and limits. It forbids unsupported references, quotations, historical claims, and scholarly consensus.
- **Limit:** This is the closest mode to a simple answer path. It still uses the shared model and can rely on model knowledge where the prompt permits it; retrieval does not itself prove the answer.
- **Source:** [eden_ai_mode_workflow.dart](../lib/features/eden_ai/domain/eden_ai_mode_workflow.dart); [request.ts](../server/src/request.ts).

### Study

- **Planner:** Searches an exact reference, a chapter when a verse reference is present, and up to two topical terms within the shared evidence budget.
- **Evidence:** The same local Bible corpus as Ask. The app can optionally add selected user notes, bookmarks, and highlights when their respective controls are enabled.
- **Prompt contract:** Subject/context, observations, explanation, implications/application, evidence/limitations; theological conclusions and applications are to be distinguished from direct quotation.
- **Limit:** No separate commentary or study-note adapter is wired into the AI builder. The app's standalone stored study notes are not the same thing as user-created notes and are not automatically included.
- **Source:** [eden_ai_mode_workflow.dart](../lib/features/eden_ai/domain/eden_ai_mode_workflow.dart); [request.ts](../server/src/request.ts); [eden_ai_controller.dart](../lib/features/eden_ai/presentation/eden_ai_controller.dart).

### Research

- **Planner:** Searches up to three detected references, optionally expands a verse reference to its chapter, then searches up to three topical terms.
- **Evidence:** Local Bible text only. The context builder explicitly records that external research is unavailable and was not searched.
- **Prompt contract:** Research question, available evidence, findings, interpretation, limitations/unanswered questions. It explicitly prohibits representing model memory as source gathering or calling the result a complete scholarly literature review when external sources were not supplied.
- **Limit:** There is no web, publication, commentary, historical-source, or other external research adapter in this AI request path. “Research” is currently a structured synthesis of local Bible retrieval and model reasoning, not source-backed external research.
- **Important distinction:** The app has a separate local Bible research feature/repository. Selecting Eden AI's Research mode does not turn that entire repository or an external research engine into AI context.
- **Source:** [eden_ai_mode_workflow.dart](../lib/features/eden_ai/domain/eden_ai_mode_workflow.dart); [ai_context_builder.dart](../lib/features/eden_ai/domain/ai_context_builder.dart); [request.ts](../server/src/request.ts); [bible_research_repository.dart](../lib/features/bible/data/bible_research_repository.dart).

### Compare

- **Planner:** Extracts up to four references or splits a small set of separators such as “versus,” “vs,” “and,” and “with” into subjects. A leading “compare X to Y” form is normalized; “compared to” is not normalized by the current parser. It allocates a local Bible search budget to those subjects and tags results with the comparison subject.
- **Clarification:** If fewer than two subjects are identified, the planner sets `needsClarification`; it does not stop submission. The flag is added to the research trail, and the same provider request is still sent. The prompt tells the model to ask for clarification, but this is not a deterministic client-side gate.
- **Prompt contract:** Names subjects and a comparison basis; assesses evidence for each; then similarities, differences, conclusion, and limits.
- **Limit:** Parsing is heuristic and not a structured two-subject form. Non-Bible comparison subjects may produce no local evidence. There is no independent evidence store for each side beyond the same Bible search.
- **Source:** [eden_ai_mode_workflow.dart](../lib/features/eden_ai/domain/eden_ai_mode_workflow.dart); [ai_context_builder.dart](../lib/features/eden_ai/domain/ai_context_builder.dart); [request.ts](../server/src/request.ts).

### Word Study

- **Planner:** Attempts to extract a quoted or prompted English target. If found, searches the target as ordinary Bible text; if a Bible reference is present, it may also retrieve that reference.
- **Evidence:** The mode does not query the separate `BibleResearchRepository` for Strong's data, lexicon entries, morphology, or original-language occurrences. The context builder states that verified lexical/original-language resources are unavailable in this path.
- **Clarification:** If no word target is extracted, the planner flags clarification but the request still reaches the provider. The prompt requests clarification and forbids invented etymology, Strong's numbers, pronunciations, morphology, or definitions.
- **Limit:** At present this is an English KJV occurrence search with careful limits, not a lexical study workflow.
- **Source:** [eden_ai_mode_workflow.dart](../lib/features/eden_ai/domain/eden_ai_mode_workflow.dart); [ai_context_builder.dart](../lib/features/eden_ai/domain/ai_context_builder.dart); [request.ts](../server/src/request.ts); [bible_research_repository.dart](../lib/features/bible/data/bible_research_repository.dart).

### Deep Study

- **Planner:** Uses the same passage/topic strategy as Study, with up to four topic terms and up to two additional detected passages.
- **Evidence:** Still bounded to the same local Bible search path and shared evidence budget. It does not traverse verified cross-reference edges or query the standalone lexical/research tables.
- **Prompt contract:** Scope/context, observations, explanation, supported connections, alternatives, implications, and uncertainty.
- **Limit:** “Deep” currently means a broader heuristic search plus a more comprehensive answer structure. It does not have an independent, multi-stage, source-expanding research workflow.
- **Source:** [eden_ai_mode_workflow.dart](../lib/features/eden_ai/domain/eden_ai_mode_workflow.dart); [ai_context_builder.dart](../lib/features/eden_ai/domain/ai_context_builder.dart); [request.ts](../server/src/request.ts).

### Mode capability matrix

| Capability | Ask | Study | Research | Compare | Word Study | Deep Study |
|---|---|---|---|---|---|---|
| Distinct server prompt contract | Yes | Yes | Yes | Yes | Yes | Yes |
| Distinct heuristic query strategy | Yes | Yes | Yes | Yes | Yes | Yes |
| Separate model/provider | No | No | No | No | No | No |
| Separate retrieval backend | No | No | No | No | No | No |
| Bundled local Bible retrieval | Yes, up to 3 | Yes | Yes | Yes | Yes | Yes |
| External/current research source adapter | No | No | No | No | No | No |
| Strong's/lexicon/morphology connected to AI | No | No | No | No | No | No |
| Clarification is enforced before provider call | Not applicable | Not applicable | Not applicable | No | No | Not applicable |
| Mode-specific answer organization | Prompt-guided | Prompt-guided | Prompt-guided | Prompt-guided | Prompt-guided | Prompt-guided |

“Distinct heuristic strategy” does not mean independently verified mode behavior. It means the planner has a mode branch that changes query selection or budget.

## 4. Retrieval, evidence, and database audit

### AI-connected evidence path

`AIContextBuilder` defaults to an eight-item budget, keeps a small number of supplied context items, fits query limits to the remaining budget, retrieves in parallel, and deduplicates results. Its only injected retriever is `LocalBibleContextRetriever`, constructed from `BibleSearchRepository`. The default translation is resolved through the local translation table; the current Eden AI screen does not expose a translation selector, consistent with the KJV-only app requirement.

The local Bible search supports reference resolution, full-text search when available, and normalized-text fallback. `LocalBibleContextRetriever` can resolve references and verify that cited wording matches local Bible evidence. The controller first extracts references from generated text, checks whether each is supported by supplied context, then resolves and verifies it against the local database. A reference not supported by request evidence is retained as unverified, not upgraded to verified merely because the model mentioned it.

### Separate local research capability

The standalone [bible_research_repository.dart](../lib/features/bible/data/bible_research_repository.dart) exposes separate operations for Strong's, Hebrew/Greek lexicons, morphology, cross-references, topics, places, and stored study notes. Its queries use tables including `study_strongs`, `study_strong_occurrence`, `strong_entry`, `lexicon_entry`, `morphology_record`, `original_word_occurrence`, `research_cross_reference`, `research_topic`, `research_topic_verse`, `bible_place`, `verse_place`, and `study_verse_notes`.

These are real repository features, but the AI provider graph injects only `BibleSearchRepository` into `AIContextBuilder`; the AI Word Study and Deep Study modes therefore do not automatically benefit from the richer separate repository. The app's Deep Research/local research screen is a separate workflow, not an automatic evidence adapter for Eden AI.

The user-study context path is distinct again: the controller can optionally add the signed-in/local user's own notes, bookmarks, and highlights. Those are treated by the server prompt as user-provided study material, not verified Scripture.

### Data certainty

- **Snapshot only:** the stored schema report lists the tables above and reports SQLite integrity `ok` and user version `2000`.
- **Not verified:** current row counts, population/coverage of each research table, distinct language/edition distribution, and correctness of representative lexical/cross-reference joins.
- The inventory test source contains queries for counts, samples, foreign keys, and selected joins, but executing it was excluded by the audit-only constraint.
- Do not infer from table presence that a table is populated, complete, licensed for a new use, or wired into an AI mode.

## 5. Prompt/output contract and response quality

The server defines a mode-specific purpose, method, structure, evidence rule, citation rule, uncertainty rule, and “must not” clause for each mode. A common system prompt instructs the model to answer in the user's language, not force Bible content into non-Bible questions, distinguish Scripture from interpretation/inference, treat supplied context as evidence rather than independent verification, avoid invented citations/quotations, and disclose when current/external sources were not accessed.

The provider receives one system message containing the selected mode contract and formatted context, then the prior messages accepted by the gateway, then the current user question. The configured provider and model are shared across modes. No mode-specific JSON schema, response parser, deterministic section validator, retrieval confidence threshold, or retry-on-contract-violation layer was found in the path inspected. The answer's mode-specific organization is therefore a prompt instruction, not a validated output contract.

The prompt is comparatively explicit about evidence limits, especially for Research and Word Study. That is a strength. It does not overcome missing retrieval capabilities: the model is instructed not to claim external or lexical evidence because those sources are not actually supplied.

### “WHO IS JESUS?” comparison fixture

No live responses were generated for this audit. The following is a **proposed acceptance fixture**, not an observed result. It illustrates how the same subject should be answered differently while retaining the same source boundaries:

| Mode | Required response distinction |
|---|---|
| Ask | Concise direct answer, then only the most relevant supplied KJV evidence and limits. |
| Study | Context and observterpretation/application; distinguish the text from theological inference. |
| Research | State the research question and exactly what local KJV evidence was searched; do not describe unsupplied external sources as researched. |
| Compare | Ask for the second subject if the user only asks “Who is Jesus?”; do not invent a comparison target. |
| Word Study | Ask which word/phrase to study if no target is clear; do not claim a Strong's number or original-language analysis from memory. |
| Deep Study | Provide broader textual structure, supported connections, alternatives, implications, and explicit uncertainty; do not imply exhaustive scholarship. |

The fixture should be evaluated both with and without matching local passages, and with retrieval failure, to ensure the output remains evidence-bounded.

## 6. Backend, persistence, and operational findings

### Gateway flow and controls

The gateway verifies Supabase bearer tokens using the Supabase issuer and `authenticated` audience, validates request shape and limits, uses one configured OpenAI-compatible provider/model, and streams NDJSON. The checked-in gateway includes a 256 KB request body cap, a per-process limit of 20 requests/minute and two concurrent requests per user, plus a provider timeout. The limiter is in memory and will reset on process restart; it is not a distributed quota.

Provider secrets are loaded from server environment variables rather than included in the Flutter app. The allowed origin must be explicit, and non-loopback HTTP URLs are rejected by configuration validation. These are positive baseline controls. They do not establish that production environment values or deployment topology were verified.

### Critical schema-contract mismatch (deployment impact unverified)

The checked-in migrations and server persistence code disagree on multiple columns. This is the most urgent finding to reconcile. The exact deployed Supabase schema was not queried, so the conclusions below are conditional on the checked-in migrations being representative of production.

| Data operation | Server expects/writes | Checked-in migration defines | Likely result if migration schema is deployed |
|---|---|---|---|
| Create conversation | `is_incognito` | `incognito` | New non-incognito conversation insert fails on an unknown column. |
| Read message sequence | `sequence_number` | No `sequence_number` column in `ai_messages` | Existing conversation request fails before saving its user message/provider call. |
| Save message | `sequence_number` | No such column | Message insert is incompatible even if the lookup were changed. |
| Save research event | `research_session_items` with metadata/reference/title/source/etc.; no `item_key` | `item_key text not null`; content is `jsonb`; the separate phase migration creates `research_events` | Required `item_key` is omitted; event table/column contract does not match. |
| Save usage event | `event_type`, `model_name`, `total_tokens`, `success`, `error_code`, `metadata` | `model`, token fields, `latency_ms`, required `status`; phase migration adds `provider` and `error_message` | Column names disagree and required `status` is omitted. |
| Save citation | `citation_type`, `source`, `metadata`, `reference`, plus `conversation_id` | `source_type`, required `source_label`, `content`, `reference`; no `conversation_id` in the cited migration | Payload is incompatible; required `source_label`/`content` are absent. The method is not called in the current request path. |

Relevant evidence: [persistence.ts](../server/src/persistence.ts) (conversation, message, research, usage, citation methods); [202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql) (table definitions); [202609070002_eden_ai_phase1.sql](../supabase/migrations/202609070002_eden_ai_phase1.sql) (later usage/citation/research tables).

The code saves a non-incognito user message before calling the provider. Therefore, under the checked-in migration contract, a newly created conversation is likely to fail at conversation insertion; an existing conversation is likely to fail when querying `sequence_number`. These failures occur before model generation. Incognito avoids conversation persistence but still reaches usage persistence after generation, where the schema mismatch can produce an error after tokens were streamed and prevent a `completed` event.

Server tests use a `GatewayPersistence` test double; the mode streaming tests also use a fake provider. Those tests verify the shared gateway/prompt path, but do not validate the live Postgres schema. A schema-contract integration test against a disposable database initialized by all checked-in migrations is required.

### Research trail and citation persistence

The UI no longer renders the internal research trail; the controller still creates and receives research-step state. The gateway also persists generic research lifecycle events. Hiding the trail in the UI therefore does not mean the internal state is absent from the request or backend.

`saveCitation` exists but is not called by the current generation path. The local AI conversation schema stores message content/status but not citation records; citations are reconstructed in memory after generation. The server migration defines `ai_citations`, but the server writer's column shape does not match that migration. As a result, durable, reloadable citations are not demonstrated by the current source.

## 7. Prioritized gap register

### P0 - Reconcile server persistence with deployed schema before relying on production chat

**Evidence:** The mismatches in Section 6 are direct source-to-migration differences.  
**Impact:** Regular conversations may fail before generation; an otherwise successful incognito generation may be reported as failed at usage recording.  
**Required action:** Inspect the live schema/migration history, choose one canonical contract, then either add forward migrations or update persistence queries. Add integration tests that initialize from migrations and execute create conversation, save user/assistant message, record research, complete research, and record success/failure usage. Do not assume the cloud schema has the columns solely because test doubles accept them.

### P1 - Make each mode's capability match its name and contract

**Evidence:** All six modes share one Bible-text retriever and provider. Research, Word Study, and Deep Study explicitly lack the external/lexical/reference adapters their labels could imply.  
**Impact:** Users can mistake prompt structure for actual source research or lexical verification.  
**Required action:** Add verified retrieval adapters and source provenance before claiming those capabilities; otherwise present the modes as structured answer styles with explicit local-KJV limitations.

### P1 - Enforce clarification before generation for Compare and Word Study

**Evidence:** The planner sets `needsClarification`, but the builder only records it in the trail; the controller still submits the provider request.  
**Impact:** Ambiguous compare/word-study questions can receive speculative answers instead of a deterministic clarifying question.  
**Required action:** Represent clarification as a typed plan outcome and short-circuit generation until the user supplies missing subjects/target.

### P1 - Validate history as complete turns at the gateway boundary

**Evidence:** The Flutter controller filters complete pairs; `parseEdenRequest` validates role/content but does not validate pair order or completeness.  
**Impact:** Older clients, future callers, or malformed request bodies can still pass a dangling user/assistant turn to the model.  
**Required action:** Validate allowed turn sequences server-side, cap history by turns as well as messages, and add tests for dangling user turns, dangling assistant turns, and role order. Preserve the client-side filter as an early safeguard.

### P2 - Wire the existing research repository to the appropriate modes

**Evidence:** `BibleResearchRepository` has local Strong's, lexicon, morphology, cross-reference, topic, place, and note operations; `AIContextBuilder` receives only `BibleSearchRepository`.  
**Impact:** Word Study and Deep Study cannot use the app's richer local data even when it exists.  
**Required action:** Add explicit per-mode adapters and evidence types, verify language/source/provenance, and only provide records whose joins and coverage have been tested. Do not inject all database rows indiscriminately.

### P2 - Define a validated output contract and citation lifecycle

**Evidence:** Mode structures are prompt strings. Citation parsing/verifying is client-side; citation persistence is not integrated and its schema shape disagrees with source.  
**Impact:** Section compliance is not deterministic; verified citations can disappear on reload; an invalid migration/payload can break future persistence.  
**Required action:** Introduce typed mode outputs or a strict response parser with a safe visible fallback. Persist citation evidence against the exact completed message after verifying schema and ownership. Keep unverified references labeled as such.

### P2 - Add per-request stream correlation and cancellation ownership

**Evidence:** Stream events contain no request ID; the client gateway stores one `_activeRequest`. The controller currently prevents overlapping submissions in the normal screen flow.  
**Impact:** Future multi-request UI reuse or concurrent controller instances could make cancellation ownership ambiguous, even though separate HTTP responses normally isolate token streams.  
**Required action:** Add request IDs to the event protocol and associate cancellation handles with the owning request/controller.

### P3 - Clarify what Research means in the UI

**Evidence:** The prompt and context builder correctly say external sources are not available, while the mode name can still imply external investigation.  
**Impact:** Users may overestimate what was actually searched.  
**Required action:** Surface the evidence scope in the answer/UI (not the hidden step-by-step research trail) and distinguish “local Bible-text research” from external-source research.

## 8. Proposed target design

Preserve the current visual design and common transport, but give each mode an explicit, testable workflow contract:

1. **Shared request shell:** auth, bounded request/history, cancellation, stream correlation, local conversation state, and accessible loading/error states.
2. **Mode workflow registry:** each mode declares input requirements, retrieval adapters, evidence budget, clarification policy, output schema, and citation policy. Avoid a single heuristic planner with mode labels doing all orchestration.
3. **Evidence adapters:** local KJV passage search; verified lexical/Strong's/morphology; linked cross-references/topics/places; user-selected notes/bookmarks/highlights; optional external source adapters only when configured and attributable.
4. **Typed evidence:** every item carries stable source ID, label, reference, exact text/data, translation/language, verification status, and provenance. The server should not treat client `verified` flags as trusted proof.
5. **Mode-specific pipeline:**
   - Ask: answer directly, retrieve a few relevant KJV passages, and show only supported citations.
   - Study: require/resolve the intended passage or subject; return observation, interpretation, and application as separately labeled content.
   - Research: report searched source set, evidence, findings, and explicit gaps. If only local Bible text is available, state that scope instead of implying a broader search.
   - Compare: require two or more identified subjects; retrieve and preserve separate evidence sets; ask for clarification before generation if parsing is uncertain.
   - Word Study: require a target; search exact English occurrences; use verified lexicon/original-language records only when the database contains a valid linked record; label English-only findings.
   - Deep Study: expand supported passage and cross-reference evidence, then distinguish observation, interpretation, alternatives, and implications. Depth must come from evidence/analysis, not answer length alone.
6. **Output validation:** parse a typed mode response, check citations against evidence, and handle missing/invalid sections visibly without silently converting an invalid result to success.
7. **Persistence contract:** align migrations, repository types, and tests for conversations, messages, research events, usage, and citations. Record a completed assistant turn only after successful generation and validation; retain failed request telemetry without making it part of future prompt history.
8. **Privacy and scope:** keep user notes/bookmarks/highlights opt-in, keep the internal research trace hidden from the chat UI as requested, and avoid storing user content in telemetry unless the data policy explicitly permits it.

## 9. Recommended verification plan

No tests were run for this report. Before changing behavior, first add or run the narrow checks below once code changes are authorized:

### Planner/context tests

- For each of the six modes, assert the generated query plan, source type, item budget, and no-query behavior for non-Bible questions.
- Compare: zero/one/two/four references, “versus”/“vs”/“and” separators, “compare X to Y” normalization, “compared to” as a known gap, repeated subjects, and ambiguous subject boundaries.
- Word Study: quoted target, prompted target, bare word, no target, multiword phrase, and a question that resembles a target but should clarify.
- Deep Study: primary passage plus additional passages; assert the output evidence set is bounded and de-duplicated.
- Retrieval success, no matches, and database exception; verify failure is not misrepresented as evidence absence.

### Controller/stream tests

- Same question followed by a different question; ensure each answer only receives its own current prompt plus complete prior turns.
- First request fails before any token; first request fails after partial tokens; second request succeeds. Assert failed user/assistant content is excluded from history and request IDs do not cross streams.
- Cancellation during provider setup and during token streaming; ensure only the owning request is aborted.
- New chat while a request is pending; verify stale events cannot populate the new conversation.
- Citation supported by request context and database, unsupported by context, wrong translation, missing local verse, and reload after persistence.

### Gateway/schema integration

- Initialize a disposable Postgres database with all checked-in migrations, then execute all persistence operations. This is the highest-priority check because the current source and migration column contracts disagree.
- Exercise all six modes through a fake provider while using real request parsing and prompt construction.
- Test malformed/incomplete prior-message histories at the server boundary.
- Verify provider failure before headers, provider failure during stream, persistence failure before tokens, persistence failure after tokens, and usage-record failure; assert correct public status/events and no false `completed`.

### Product acceptance: “WHO IS JESUS?”

Run the same input in all six modes after adapters/contracts are implemented. Check the mode-specific distinctions in Section 5, verify every quoted verse against the supplied KJV context, and confirm Research/Word Study/Deep Study do not claim source types that were not supplied. Repeat with no matching retrieval and with retrieval failure. Compare output to the current source contract, not to an unverified screenshot or assumed model response.

## 10. Implementation phases

1. **Database contract repair:** verify deployed schema; align checked-in migrations and server persistence; add migration-backed integration tests.
2. **Request integrity:** server-side complete-turn validation, request IDs, cancellation ownership, and clear partial/failure statuses.
3. **Mode contract enforcement:** typed planner outcomes and deterministic clarification; implement measurable distinct workflows without changing the existing screen design.
4. **Evidence integration:** connect verified standalone repository capabilities where coverage supports them; preserve provenance and language/translation.
5. **Output/citation correctness:** typed output validation, citation persistence aligned with migrations, reload behavior, and explicit unverified-reference UI.
6. **Acceptance and rollout:** run targeted tests, migration integration, mode matrix, the repeated-question separation scenario, and user-facing accessibility/error checks; release behind existing configuration gates where appropriate.

## 11. Files and resources inspected

### Eden AI client/domain

- [eden_ai_screen.dart](../lib/features/eden_ai/presentation/eden_ai_screen.dart)
- [eden_ai_controller.dart](../lib/features/eden_ai/presentation/eden_ai_controller.dart)
- [eden_ai_mode_workflow.dart](../lib/features/eden_ai/domain/eden_ai_mode_workflow.dart)
- [ai_context_builder.dart](../lib/features/eden_ai/domain/ai_context_builder.dart)
- [eden_ai_models.dart](../lib/features/eden_ai/domain/eden_ai_models.dart)
- [eden_ai_gateway_client.dart](../lib/features/eden_ai/data/eden_ai_gateway_client.dart)
- [bible_context_retriever.dart](../lib/features/eden_ai/data/bible_context_retriever.dart)
- [eden_ai_providers.dart](../lib/app/providers/eden_ai_providers.dart)

### Bible/user data and bundled asset evidence

- [bible_search_repository.dart](../lib/features/bible/data/bible_search_repository.dart)
- [bible_research_repository.dart](../lib/features/bible/data/bible_research_repository.dart)
- [database_providers.dart](../lib/app/providers/database_providers.dart)
- [user_study_repository.dart](../lib/features/study/data/user_study_repository.dart)
- [eden_database_service.dart](../lib/core/database/eden_database_service.dart)
- [user_database_service.dart](../lib/core/database/user_database_service.dart)
- [app_config.dart](../lib/core/constants/app_config.dart)
- [schema_report.txt](../schema_report.txt)
- [bible_research_database_inventory_test.dart](../test/unit/bible_research_database_inventory_test.dart) (read only; not run)

### Gateway and migrations

- [request.ts](../server/src/request.ts)
- [index.ts](../server/src/index.ts)
- [provider.ts](../server/src/provider.ts)
- [auth.ts](../server/src/auth.ts)
- [config.ts](../server/src/config.ts)
- [persistence.ts](../server/src/persistence.ts)
- [request.test.ts](../server/src/request.test.ts)
- [index.test.ts](../server/src/index.test.ts)
- [persistence.test.ts](../server/src/persistence.test.ts)
- [202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql)
- [202609070002_eden_ai_phase1.sql](../supabase/migrations/202609070002_eden_ai_phase1.sql)

## 12. Audit conclusion

The app has a real six-mode selection and per-mode prompt/query branches, but its AI evidence engine is substantially shared. Current distinctions are primarily structure and retrieval heuristics, not six independently capable research workflows. The local Bible database includes a richer research schema and repository than the AI provider path currently consumes.

The immediate release-level action is to verify the live Supabase schema against the checked-in migrations and reconcile the persistence contract. After that, make clarification deterministic and close the gap between each mode's name, evidence sources, and actual output behavior. This audit intentionally makes no source-code changes and makes no claim that live database/provider behavior was verified.
