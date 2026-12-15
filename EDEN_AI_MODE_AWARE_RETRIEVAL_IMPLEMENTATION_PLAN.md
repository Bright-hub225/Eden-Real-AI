# Eden AI — Mode-Aware Retrieval Implementation Plan

**Status:** Read-only architecture plan; no implementation performed  
**Workspace examined:** `C:\Users\HP\Desktop\Eden`  
**Scope:** Current mode contracts, retrieval/context flow, backend/provider path, database capability evidence, and a proposed deterministic implementation plan.

## Executive summary

The current source confirms six exposed modes: `ask`, `study`, `research`, `compare`, `wordStudy`, and `deepStudy`. Flutter serializes each enum name unchanged, the server validates those exact identifiers, and the server builds a distinct prompt contract for each. The mode distinction is therefore real in the prompt, but the current retrieval policy is shared: it makes one generic local Bible-search request from the question, regardless of selected mode or question intent.

The backend is present in this workspace: `server/src/index.ts` authenticates, validates, builds provider messages, streams an OpenAI-compatible provider response, and records persistence/research events. It does not retrieve evidence itself; it consumes context supplied by Flutter. Older AI reports and docs that say the backend is absent or the stream is not implemented conflict with current source and should not be used as the current implementation baseline.

The bundled database schema report confirms Bible, FTS, word, Strong’s, lexicon, morphology, cross-reference, and topic schema objects, as well as `integrity_check = ok` and `user_version = 2000`. That does **not** establish that each table contains usable verified records. The active AI retrieval code queries Bible text only; it does not query the lexical, cross-reference, topic, or external research sources. No database runtime diagnostic or table row counts could be run in this session.

Gateway configuration is conditionally supplied via Dart compile-time defines. The app selects an unconfigured gateway if the required Supabase/gateway values are absent, and the screen shows a configuration gate when the gateway URL is empty. The server also requires its environment configuration at startup. The source establishes these gates, but not whether the currently running build or a deployed server has values configured; no values were read or disclosed.

## 1. Confirmed baseline and environmental blockers

| Item | Result |
|---|---|
| Workspace path | Confirmed from the active workspace: `C:\Users\HP\Desktop\Eden`. |
| Git root | The environment identifies this project as the workspace/repository. Terminal Git confirmation was unavailable. |
| Branch and HEAD | **Blocked / unverified.** |
| Working-tree status, tracked diffs, staged diffs, untracked files | **Blocked / unverified.** PowerShell could not be started, so diffs could not be inspected. |
| Existing requested report | Checked by exact-path workspace search; `EDEN_AI_MODE_AWARE_RETRIEVAL_IMPLEMENTATION_PLAN.md` was not present before this report was created. |
| Source/test edits | None made. This task creates only this requested Markdown report. Git status could not independently verify the final tree. |
| Flutter tests | The VS Code test runner reported test discovery pending and matched no test items. It did not run the requested tests. The repository-level command for the focused baseline is `flutter test test/unit/ai_context_builder_test.dart test/unit/eden_ai_models_test.dart test/unit/eden_ai_controller_test.dart`. |
| Server tests/build | Defined by `server/package.json` as `npm test` (`vitest run`) and `npm run build` (`tsc -p tsconfig.json`); terminal unavailable, so neither ran. |
| Model calls | None made. |

### Configuration findings (without reading values)

- `lib/core/constants/app_config.dart` reads `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `EDEN_GATEWAY_URL` through `String.fromEnvironment`.
- `lib/app/providers/eden_ai_providers.dart` uses `UnconfiguredEdenAiGateway` unless both Supabase and gateway configuration are present.
- `lib/features/eden_ai/presentation/eden_ai_screen.dart` renders a configuration gate when `hasEdenGatewayConfig` is false.
- `server/src/config.ts` requires server environment variables before startup. No environment values were read.

Therefore, the code supports the hypothesis that the app is unconfigured when these values are absent, but the actual active build/deployment configuration remains **unverified**. The report does not claim that a live endpoint is available or working.

### Documentation baseline caveat

`EDEN_AI_IMPLEMENTATION_AUDIT.md`, `docs/EDEN_AI_ARCHITECTURE.md`, `docs/EDEN_AI_DATA_FLOW.md`, `docs/EDEN_AI_FEATURE_MATRIX.md`, and `docs/EDEN_AI_IMPLEMENTATION_STATUS.md` contain statements that the backend/provider or stream is missing. Those statements conflict with the current `server/src` implementation and parts of the current Flutter gateway client/controller. Treat the older documents as historical or stale unless their status is reconciled. This plan does not edit them.

## 2. Verified current architecture

### Request and response path

1. **Mode selection:** `lib/features/eden_ai/domain/eden_ai_models.dart` defines the six-value `EdenAiMode` enum. `lib/features/eden_ai/presentation/eden_ai_screen.dart` builds the selector from `EdenAiMode.values`.
2. **Controller:** `EdenAiChatController` captures the selected mode in the request and preserves it for retry. It gathers up to 12 completed prior messages and optionally selected private notes/bookmarks/highlights.
3. **Request serialization:** `EdenAiRequest.toJson()` serializes `mode.name`, question, context, translation, conversation ID, incognito flag, and at most 12 prior messages.
4. **Context construction:** `AIContextBuilder.build()` keeps up to `maxItems` existing context (default 8), calls a translation-aware or ordinary Bible retriever once using the current user message, deduplicates, and appends retrieved items up to that same limit. It preserves the mode in the resulting request but does not branch on it.
5. **Local retrieval:** `LocalBibleContextRetriever` uses `BibleSearchRepository`. The search repository discovers a compatible verse table, parses references, attempts FTS for text queries, and falls back to `LIKE` when FTS is unavailable/errors. Reference lookup with a selected translation attempts `v_verse_reference`. The context builder currently requests up to eight records.
6. **Gateway client:** `EdenAiGatewayClient` posts the JSON request to the configured endpoint with the current Supabase bearer session, then maps newline-delimited events to started, conversation, token, research-step, citation, completion, and error events.
7. **Server request validation:** `server/src/request.ts` accepts only keys in `EDEN_MODE_CONTRACTS`; unknown modes are rejected. It bounds context to 16 items, 12,000 characters per item, and 100,000 serialized context bytes, and history to 12 messages of at most 8,000 characters each.
8. **Prompt/provider:** `buildProviderMessages()` includes a shared system safety/evidence preamble, the selected mode’s purpose/method/structure/evidence/citation/uncertainty/do-not contract, supplied context, prior messages, and the user question. `server/src/index.ts` passes those messages to one provider implementation. The backend does not perform its own retrieval or intent classification.
9. **Streaming/persistence:** The gateway streams provider tokens and completion/error events, and records supplied Scripture context citations and research/persistence events. These research-step events are workflow telemetry, not evidence retrieval. The client resolves surfaced citations against the local Bible database and parses references from response text; resolution checks reference availability, not whether a claim is actually supported by that passage.
10. **Rendering/history:** The UI renders streamed text and citation chips. Previously completed messages are sent as history. Reopening a conversation loads messages, but the controller initializes its selected mode to Ask; the saved conversation mode is displayed in history but is not restored into controller state. The repository also falls back to Ask when a persisted mode string is unknown.

### Current behavior versus desired behavior by mode

| Mode | Current contract and behavior | Mode-aware retrieval policy desired | Budget proposal for first implementation |
|---|---|---|---|
| **Ask** | Prompt asks for a concise direct Bible answer. Same Bible search as every other mode. | Use a focused reference/subject lookup only when intent is biblical. Do not attach Bible context to a clearly non-biblical question. | Up to 4 evidence items; one primary target. |
| **Study** | Prompt requests observation → interpretation → application. Same generic search. | Retrieve the requested passage and only relevant available supporting evidence; preserve the distinction between text and interpretation. | Up to 8 context items. |
| **Research** | Prompt asks for an evidence boundary, findings, and limitations. No research planner or source retrieval exists. | Plan several evidence requests only across source adapters that are actually available. Label local Bible search as local retrieval, not external research. | Up to 8 context items in phase one; expand only after adding and verifying other sources. |
| **Compare** | Prompt asks for subjects, a fair basis, similarities, and differences. No subject extraction or independent retrieval exists. | Identify at least two subjects and criteria; retrieve per subject separately, retain ownership of each item, and report missing-side evidence. | Up to 8 total; normally no more than 4 per subject. |
| **Word Study** | Prompt prohibits unsupported lexical claims. No exact occurrence or lexicon query is in the AI path. | Prefer exact English occurrences. Use Strong’s, lexicon, morphology, or interlinear evidence only after a populated, verified adapter exists. Separate English observations from original-language claims. | Up to 8 occurrences/evidence items; lexical item limit is zero until a usable adapter is verified. |
| **Deep Study** | Prompt asks for broader context, cross-connections, alternatives, and limits. Same retrieval and context cap as other modes. | Broaden candidate retrieval across relevant dimensions only when supporting adapters exist; deduplicate and select a diverse set without padding. | Up to 8 delivered items initially; retrieval may consider multiple targeted queries, but only verified sources can contribute. |

The numerical limits are proposed **item** budgets, not token guarantees. Current code has an 8-item client context limit and server-side item/byte limits, but no mode-specific token budget or model-context accounting. The phase-one design should preserve current server caps and explicitly cap each item/total client context; any future token budget must be based on the configured provider/model rather than guessed.

## 3. Actual evidence resource inventory

The bundled `assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0.db` exists. `schema_report.txt` lists database objects and reports integrity `ok` and user version `2000`; it does not provide table row counts in the reviewed portions. `EdenDatabaseService.diagnostics()` can inspect runtime table/view definitions, counts, integrity, and categories, but it was not run here.

| Resource | Static evidence and active use | Status |
|---|---|---|
| Bible text, verse/reference tables | Schema report contains `bible_text`, `verse`, `chapter`, `book`, `translation`, and `v_verse_reference`. Active `BibleSearchRepository` performs verse/reference lookup and text search. Population and KJV availability were not runtime-checked. | **PARTIALLY VERIFIED** |
| FTS5 Bible search | Schema report contains `bible_fts` using FTS5. Active search queries it and falls back to `LIKE` if the FTS query fails. Whether the current shipped database has usable indexed rows was not tested. | **PARTIALLY VERIFIED** |
| Translation-aware lookup | Code queries `translation` and `v_verse_reference`; selected translation is passed to the retriever. The available translation list catches failures and returns an empty list, so absence and query failure are not distinguished. KJV row availability is unverified. | **PARTIALLY VERIFIED** |
| Word occurrences | Schema report includes `word_occurrence` and related schema/indexes. No AI retrieval query uses them. Populated rows and exact-search suitability are unverified. | **PARTIALLY VERIFIED schema; NOT IMPLEMENTED in AI retrieval** |
| Strong’s records/links | Schema report includes Strong’s tables and `bible_strong_link`/`study_strong_occurrence`. No AI retrieval adapter queries them. | **PARTIALLY VERIFIED schema; NOT IMPLEMENTED in AI retrieval** |
| Hebrew/Greek/original-language | Schema report includes `original_language_verse` and `original_word_occurrence`. No AI retrieval adapter queries them; data population, licensing, provenance, and verification state were not inspected at runtime. | **PARTIALLY VERIFIED schema; NOT IMPLEMENTED in AI retrieval** |
| Lexicon | Schema report includes `lexicon_entry`; no active Eden AI query uses it. | **PARTIALLY VERIFIED schema; NOT IMPLEMENTED in AI retrieval** |
| Morphology/interlinear | Schema report includes `morphology_record` and morphology-related views/tables. No active AI query uses them; interlinear usability and population are unverified. | **PARTIALLY VERIFIED schema; NOT IMPLEMENTED in AI retrieval** |
| Cross-references | Schema report includes study/research cross-reference tables. No active AI query uses them. Rows and provenance are unverified. | **PARTIALLY VERIFIED schema; NOT IMPLEMENTED in AI retrieval** |
| Topics/themes | Schema report includes research topic tables. No active AI query uses them. Population and relevance quality are unverified. | **PARTIALLY VERIFIED schema; NOT IMPLEMENTED in AI retrieval** |
| External historical/scientific/current sources | No web/search source adapter is present in the inspected AI request/retrieval path. The provider receives only supplied context and user history. | **NOT IMPLEMENTED** |
| Semantic/vector retrieval | No embedding/vector retriever is present in the inspected path; project capability docs also describe it as unavailable. | **NOT IMPLEMENTED** |

**Interpretation:** Table/view presence is not proof of populated or trustworthy evidence. Before enabling lexical, cross-reference, topical, or other research retrieval, runtime diagnostics must establish non-zero relevant records, relationships, provenance, and successful representative queries. Until then, these sources are unavailable to policy planning even if their schema exists.

## 4. Selected mode and question intent are separate

Keep the user-selected mode as a response/retrieval **method preference**, not a claim about what the question is asking. Add only a small, explicit request-analysis value, for example:

```text
QuestionIntent =
  biblical | historical | scientific | general | currentInformation |
  lexical | mixed | unknown
```

The initial analyzer should be conservative and deterministic:

- A successfully parsed Bible reference is strong evidence for `biblical`.
- Clear lexical/word-form prompts can be `lexical`, but that does not make unavailable lexicon sources available.
- Explicit current/recent/latest requests require a current source adapter; none is currently available.
- Other domain labels should be inferred only from unambiguous cues. Mixed or ambiguous questions remain `mixed`/`unknown`; do not force a Bible search as a default.
- Do not add a separate model classification call in phase one. It would add cost, latency, non-determinism, and another failure mode without adding sources.

The selected mode then shapes how evidence is gathered **within** the recognized intent. For example, Research + biblical means a deeper, transparent Bible evidence plan; Research + historical means historical-source requests if a verified historical adapter exists; Compare + mixed means subject-specific requests across available sources. If no suitable source exists, report that gap rather than substitute unrelated Bible verses or claim research was performed.

## 5. Proposed mode-aware retrieval architecture

### Smallest suitable design

Use one pure planner and the existing shared retrieval/context components. Avoid six independent pipelines and do not add dependencies or database migrations in the first phase.

```text
EdenAiRequest (selected mode, question, optional follow-up context)
  -> QuestionIntentAnalyzer (intent + comparison subjects/target when unambiguous)
  -> RetrievalPlanner (mode + intent + source capabilities -> RetrievalPlan)
  -> shared RetrievalExecutor (runs typed requests against available adapters)
  -> AIContextBuilder (deduplicates, associates evidence, enforces budget)
  -> existing EdenAiGateway request contract (mode + question + context + history)
  -> existing server validation / mode prompt / provider stream
```

Illustrative internal types (not implemented):

```dart
class RetrievalPlan {
  const RetrievalPlan({
    required this.intent,
    required this.queries,
    required this.maxItems,
    required this.policy,
  });

  final QuestionIntent intent;
  final List<RetrievalQuery> queries;
  final int maxItems;
  final RetrievalPolicy policy;
}

class RetrievalQuery {
  const RetrievalQuery({
    required this.query,
    required this.sourceType,
    this.subjectId,
    this.purpose,
  });

  final String query;
  final EdenAiSourceType sourceType;
  final String? subjectId;
  final String? purpose;
}
```

The exact type shape should follow current project patterns. The plan is an internal planning object; do not add a required JSON field or change existing wire values. The shared executor can initially wrap `BibleContextRetriever` and return an explicit unavailable result for source types without adapters. Add adapters only after their resources pass runtime verification.

### Policy selection and shared responsibilities

- **Planner:** select from six explicit policy cases; combine that policy with intent and source capabilities. Keep this a pure deterministic function suitable for unit tests.
- **Shared retriever/executor:** query adapters, preserve cancellation/timeouts where applicable, and return source-specific records. Do not place mode prompt text in retrieval.
- **Context builder:** deduplicate, enforce per-mode caps and global limits, preserve each evidence record’s source, translation, reference, verification/provenance, and optional subject association.
- **Server:** continue strict mode validation and prompt-contract selection. It should not claim a source was searched unless that retrieval result is present and labeled.
- **UI:** keep current mode options and display concise evidence gaps/errors distinctly from “no matching evidence.”

No separate provider call is needed for intent classification or evidence planning in phase one. No backend/server contract change is required: serialize the same mode identifiers and existing context fields. If a later server-side plan field becomes necessary, introduce it as optional/versioned and preserve legacy requests.

### Evidence integrity and citation policy

1. A retrieved record must retain source type, source/data-set identity, reference or locator, translation/language, exact text, verification/provenance status, and subject association when comparing.
2. Do not accept `verified: true` from a client as independent proof. The adapter/resolver must establish verification against its local source.
3. A citation must point to a real retrieved/resolved item. Current reference resolution proves only that a reference can be resolved locally; it does not establish claim-to-evidence support.
4. Preserve source/subject association through deduplication and serialization. Never merge evidence from Compare subjects into an unlabeled pool.
5. Distinguish:
   - successful retrieval with results,
   - successful retrieval with no matches,
   - unavailable source/adapter,
   - retrieval failure.
   Do not turn query errors into empty-result success.
6. For unsupported current-information or external-research requests, say that current/external sources were not accessed. Do not make citations from model memory.
7. Server-emitted context citations should not be presented as if the model explicitly cited each one. The final answer/citation relationship needs a structured response or validated reference extraction before it can be treated as claim-level citation.

### Retrieval failure representation

The current `BibleRetrievalResult` has items/query/reference-detected fields but no explicit failure/unavailable state. `BibleSearchRepository` sometimes returns empty data when the verse table/columns are missing and swallows FTS/translation errors into fallback or empty lists. The first implementation should use a typed result (e.g. success-with-items, success-empty, unavailable, failed) at the adapter boundary. Preserve fallback behavior only when the fallback itself succeeds; surface a real final query failure to the controller using the repository’s established error state.

## 6. Deterministic test plan and acceptance criteria

Use fakes for adapters and pure planner tests. These prove selection, limits, and provenance—not live provider quality.

| # | Test | Acceptance criteria |
|---|---|---|
| 1 | Each mode selects its policy | All six enum values map to a documented deterministic policy; no mode silently receives a default policy. |
| 2 | Non-biblical question avoids Bible context | Given a clearly general/historical/scientific/current query and no biblical signal, no Bible adapter is called and no Scripture item is added unless the analysis explicitly marks mixed intent. |
| 3 | Biblical question receives available context | A parsed reference/explicit biblical query invokes the Bible adapter; only returned records are attached with source, reference, and translation intact. |
| 4 | Compare separates each subject | With two recognized subjects, executor calls distinct subject queries; each record retains its `subjectId`; context budget is divided or explicitly rebalanced; missing one side stays missing. |
| 5 | Word Study does not invent lexical support | With no verified lexicon adapter, lexical source calls are zero; result says unavailable; English word matches are not labeled as original-language findings. |
| 6 | Research distinguishes local from external | Local Bible records are labeled local; no external-research claim/citation is emitted when no external adapter ran. |
| 7 | Deep Study is broader only when justified | When verified adapters exist, planner requests additional relevant dimensions/candidates vs Study while respecting the same configured final budget; without them it does not fabricate extra evidence. |
| 8 | Empty results and retrieval failures differ | Empty successful query returns an empty-evidence outcome; thrown/failed adapter returns failed/unavailable outcome and does not masquerade as “no matches.” |
| 9 | Invalid mode rejected | Server parser rejects unknown/alias values; persisted legacy unknown mode behavior is explicitly tested and documented rather than silently assumed equivalent to Ask. |
| 10 | Citation/provenance association preserved | Every surfaced citation resolves to an evidence item; translation/source/subject association survives builder, serialization, and response handling; no ungrounded item is marked verified. |
| 11 | Follow-up uses prior context correctly | Follow-up reference resolution uses relevant prior conversation/context without reusing stale unrelated evidence; only the bounded message history is sent. Reopened conversation restores its saved mode or explicitly asks for a mode. |
| 12 | Current request contract remains compatible | Existing JSON fields and six mode strings remain accepted; older payloads with no optional analysis/plan field still parse and preserve existing behavior. |

Additional budget assertions should check item count, per-item size, total serialized bytes, deduplication, and Compare allocation at exact boundaries. Integration tests should use a fake provider and fake persistence, as current server tests do. No deterministic unit/integration test should be described as proving model output quality.

### Existing relevant tests

- `test/unit/eden_ai_models_test.dart`: checks mode serialization and optional request fields.
- `test/unit/ai_context_builder_test.dart`: checks mode preservation and a bounded Scripture result, but not mode-specific policy.
- `test/unit/eden_ai_controller_test.dart`: checks mode propagation/retry and streaming/error/persistence behavior.
- `test/unit/eden_ai_study_context_test.dart`: checks optional user-study material selection.
- `server/src/request.test.ts`: checks per-mode prompt contracts, distinct method strings, request validation, bounds, history, and context formatting.
- `server/src/index.test.ts`: checks the common streaming pipeline for all six modes; it does not test mode-specific retrieval.

These are useful baseline tests but do not test non-biblical suppression, intent handling, independent Compare retrieval, lexical-source availability, or provenance-to-citation correctness.

## 7. Phased implementation sequence

1. **Preflight and resource verification:** Re-run Git status/diff in a working terminal; run app diagnostics against the bundled DB and record table counts/capabilities; confirm current build/deployment configuration presence without printing values. Resolve contradictory docs after checking current deployment facts.
2. **Pure intent and policy planning (recommended first code phase):** Add small typed intent/plan types and a deterministic planner; keep the six mode identifiers and wire contract unchanged. Initially enable only existing Bible text/reference capabilities. Enforce no-Bible context for clearly non-biblical intent.
3. **Typed shared execution and evidence outcomes:** Adapt the shared retriever to typed requests and explicit empty/unavailable/failed outcomes; preserve source and comparison-subject associations; add mode budgets and regression tests.
4. **Enable verified local evidence adapters:** Only after runtime verification, selectively add word occurrence, cross-reference, topic, Strong’s, lexicon, morphology, or original-language queries. Add one adapter and tests per verified resource; do not infer availability from table names.
5. **External research and response citation work (separate approval/scope):** Add an external source provider only with explicit source policy, authentication/licensing, timeout/cost controls, provenance, and citations. Consider structured response/citation blocks to bind claims to evidence. Keep model calls gated until configured.
6. **History and UX consistency:** Restore persisted mode when reopening conversations; define follow-up intent/context resolution and prevent stale prior context from consuming the entire next-request evidence budget.

## 8. Risks, dependencies, and exclusions

### Risks/dependencies

- Database schema is available statically, but row population, licenses, and source verification remain runtime questions.
- Current search fallbacks can obscure missing FTS/query failures as empty results.
- Current context builder retains existing context before new search results; a full existing context can exclude fresh results and contaminate follow-ups.
- Current prompt is the only mode-specific response enforcement. Structured output/schema validation is not present.
- Server emits citations for supplied Scripture context before generation, not only for claims actually cited by the model.
- Reopened conversation mode is not restored by the inspected controller path.
- The test runner did not complete test discovery, and the terminal was unavailable; branch/diff/configuration/runtime status remain unknown.

### Explicit exclusions for this plan

- No source, test, database, prompt-contract, deployment, or environment changes.
- No migration or database-content changes.
- No new dependencies.
- No web search, external research source, paid model call, or inference-based test.
- No claim that lexical/research tables are populated or production-usable.
- No production enablement or claim that current gateway configuration is active.

## 9. Recommended first implementation phase

**Recommendation: Phase 2 — pure intent and retrieval-policy planning, with only the existing local Bible adapter enabled.**

This is the smallest phase that fixes the root architectural issue without a rewrite or a new backend contract. The planner should represent selected mode separately from question intent, select among six explicit policies, and return no Bible query for clearly non-biblical questions. It should preserve the current `EdenAiRequest` JSON mode strings, use existing Bible/reference search only when appropriate, and never advertise unimplemented lexical/external sources.

### Acceptance criteria

1. All six modes select deterministic, separately testable policies.
2. A clearly non-biblical question produces no Bible retrieval call or unrelated Scripture context.
3. A recognized Bible reference still retrieves only available local evidence and preserves exact source/reference/translation metadata.
4. Compare plans keep each detected subject separate, even if phase one can only issue the existing local text queries.
5. Word Study and Research explicitly report unavailable lexical/external sources rather than implying those searches occurred.
6. Deep Study may plan multiple relevant local candidate queries, but its final context remains bounded by the current client/server limits.
7. Empty, unavailable, and failed retrieval outcomes are distinguishable in tests.
8. Existing request serialization and server parsing tests continue to pass without a required wire-format change.
9. Reopening a saved conversation’s selected mode and follow-up evidence behavior are covered before claiming consistent conversation behavior.
10. No provider or paid model call is needed to validate phase one.

**Approval gate:** This document proposes work only. No implementation should begin until explicitly approved.
