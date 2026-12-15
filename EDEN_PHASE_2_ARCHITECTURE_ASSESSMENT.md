# Eden AI Phase 2 — Architecture Assessment

## Status and scope

This assessment was completed before Phase 2 application-code changes. The only Phase 2 repository addition at this point is this document.

**Repository baseline:** `main`, HEAD `d1cf4c95e8833156e0a2891a241a2c9b6acee252`, tracking `origin/main`. The current worktree has **89 modified tracked paths, 71 untracked paths, 0 staged paths, and no tracked deletions**. The pre-existing changes span application, database, documentation, tests, configuration, and assets. Their authorship is not inferred; they must all be preserved.

## Documents inspected and evidence precedence

- [EDEN_FOUR_MODE_AI_INTELLIGENCE_FORENSIC_AUDIT.md](./EDEN_FOUR_MODE_AI_INTELLIGENCE_FORENSIC_AUDIT.md)
- [EDEN_FOUR_MODE_UNIVERSAL_INTELLIGENCE_BASELINE.md](./EDEN_FOUR_MODE_UNIVERSAL_INTELLIGENCE_BASELINE.md)
- [EDEN_FOUR_MODE_UNIVERSAL_INTELLIGENCE_UPGRADE_REPORT.md](./EDEN_FOUR_MODE_UNIVERSAL_INTELLIGENCE_UPGRADE_REPORT.md)
- [EDEN_PHASE_1_DATABASE_AUTHORITY_AND_PRESERVATION_AUDIT.md](./EDEN_PHASE_1_DATABASE_AUTHORITY_AND_PRESERVATION_AUDIT.md)
- [EDEN_AI_ARCHITECTURE.md](./docs/EDEN_AI_ARCHITECTURE.md), [EDEN_AI_DATA_FLOW.md](./docs/EDEN_AI_DATA_FLOW.md), and [EDEN_AI_RESEARCH_FLOW.md](./docs/EDEN_AI_RESEARCH_FLOW.md)
- [EDEN_AI_FOUR_MODE_IMPLEMENTATION_BLUEPRINT.md](./docs/EDEN_AI_FOUR_MODE_IMPLEMENTATION_BLUEPRINT.md), [EDEN_AI_MODE_AWARE_RETRIEVAL_IMPLEMENTATION_PLAN.md](./EDEN_AI_MODE_AWARE_RETRIEVAL_IMPLEMENTATION_PLAN.md), and [EDEN_AI_PERSISTENCE_REPAIR_PLAN.md](./docs/EDEN_AI_PERSISTENCE_REPAIR_PLAN.md)
- [EDEN_AI_IMPLEMENTATION_AUDIT.md](./EDEN_AI_IMPLEMENTATION_AUDIT.md)

The AI upgrade report and current source are the Phase 1 baseline. The older implementation audit claims the gateway/provider do not exist; that is contradicted by current `server/src` and is historical, not authoritative. The implementation blueprint and mode-aware plan describe an older six-mode state in parts; current Dart/server contracts expose four modes. The persistence repair report was rechecked against the current migrations rather than accepted verbatim.

## Current architecture verified in source

### Flutter request path

`EdenAiScreen` and Riverpod providers expose the four modes. `EdenAiChatController` builds a request from the current question, the selected mode/depth/translation, up to 12 recent complete user/assistant messages, optional route/study context, and optional long-term memory. It invokes `AIContextBuilder`, then sends the resulting `EdenAiRequest` through the authenticated `EdenAiGatewayClient`.

`EdenAiModeWorkflowPlanner` is deterministic and heuristic. It identifies some biblical, lexical, historical, current-information, mixed, and general requests; parses references/comparisons; selects a Research operation; and sets bounded retrieval/depth budgets. `AIContextBuilder` dispatches bounded lookups to:

- The read-only packaged Bible database through `BibleContextRetriever` / `BibleSearchRepository`.
- The injected `BibleResearchRepository` for Strong's, Hebrew/Greek lexicon, morphology, cross-reference candidates, topics, place, notes, deep research, and occurrence summaries.
- User-selected study records and existing conversation context.

Independent local lookups can run concurrently; Strong-linked lemma lookups depend on prior Strong results. Context is deduplicated and bounded. If no translation is selected, Scripture retrieval remains skipped; there is no silent KJV substitution.

### Backend request and generation path

The Flutter client posts to `/api/eden-ai/stream` with a Supabase bearer token. The Node gateway authenticates, applies an in-memory per-user rate/concurrency limit, validates the request, starts conversation/research persistence, optionally retrieves external sources, builds mode-specific provider messages, and invokes the provider.

The four server prompt contracts differ, but the current generation boundary is one call:

`provider(buildProviderMessages(edenRequest), config, abort.signal)`

The provider uses `fetch` against an OpenAI-compatible `/chat/completions` endpoint and parses streamed text/usage events. It does not implement tool calls, structured output handling, or a follow-up generation loop. The configured API key, model, base URL, and Tavily key remain server-side runtime settings. The checked-in `.env.example` contains placeholders; no active deployment model or credentials were inspected.

Research uses the optional Tavily adapter. Research mode always requests sources; other modes use wording-based triggers. Recognized historical-range/comparison prompts can produce up to three parallel searches, capped at six unique HTTPS results and a seven-second lookup timeout. This is bounded decomposition, not iterative investigation or source corroboration.

The server streams NDJSON events, including `started`, `sources`, `research_step`, `token`, `completed`, and `error`; it emits heartbeats every 15 seconds while waiting for provider output. Flutter consumes tokens, progress, sources, and completion and verifies Bible references against supplied context and the packaged database.

### Persistence, evidence, and continuity

- The local conversation repository syncs conversations/messages and supports incognito isolation. The controller sends at most 12 completed prior messages, not an unbounded transcript.
- External source bundles are encoded into stored assistant-message content and decoded when messages are reopened.
- Bible citations are resolved locally and marked verified only when supplied Scripture context matches the database. This verifies reference/text provenance, not theological or claim entailment.
- The server checks external `[S#]` identifiers against retrieved IDs **after the response has streamed**. It records a trail event but does not retract, repair, or semantically verify unsupported claims.
- A `saveCitation` persistence method exists but has no gateway caller. Its payload does not match the checked-in `ai_citations` migration (`source_label` and top-level `content` are required by the migration; the method instead sends fields such as `citation_type`, `conversation_id`, and `metadata`). Do not start relying on that method without reconciling the contract.
- Current migrations do add the message `sequence_number` and `replace_eden_ai_message_turn` RPC used by persistence; older persistence findings about those items are stale. Research-event and usage payloads align with the currently inspected migrations. Live Supabase schema state remains unverified.

## Independent Phase 1 verification

| Phase 1 feature | Current status | Evidence and limit |
|---|---|---|
| Passage-versus-word recognition | **Implemented and tested** | Word Study does not treat “Explain Genesis 6” as the word “Genesis”; the packaged-database suite exercises the passage path. |
| Passage-level Word Study retrieval | **Implemented, bounded** | Retrieves selected-translation passage text, Strong-linked records for up to two retrieved verses, and up to two lemma follow-ups. No exhaustive passage lexical analysis is claimed. |
| Strong-linked occurrence summaries | **Implemented, bounded** | Real SQL count query against the packaged database; builder prioritizes up to three summaries. Counts are explicitly dataset-local, not completeness claims. |
| Bible/research exception handling | **Implemented for ordinary `Exception`s** | Lookups log and return explicit failure state; successful concurrent evidence is retained. Dart `Error` subclasses are not caught by these `on Exception` handlers. |
| Response-depth propagation | **Implemented** | Client depth is serialized and parsed; Study/Research/Word Study default deep and concise wording can select standard. Not token-aware. |
| Shared task recognition | **Prompt guidance only** | Prompts ask the model to infer writing/explanation/research/follow-up tasks. There is no structured task classifier or model-validated task representation. |
| Historical/comparison search decomposition | **Implemented, heuristic and bounded** | At most three planned parallel searches; not generated from discovered evidence and not iterative. |
| Duplicate search-result removal | **Implemented** | External results are deduplicated by URL. |
| Partial-search status | **Implemented** | Search status distinguishes partial, failed, empty, unavailable, and available results and is supplied to the model/UI. |
| Evidence/progress panel | **Implemented** | UI shows mapped progress events. Events describe actual local/server stages but are not a persisted, complete evidence ledger. |
| Source-marker validation | **Partial** | Checks marker-to-ID existence after tokens are sent; does not test whether source content entails the cited claim. |
| Stream heartbeats | **Implemented** | Server writes heartbeat lines every 15 seconds during generation; Flutter consumes/skips unknown heartbeat events while keeping the line timeout active. |
| Failure-stage reporting | **Implemented, not live-verified** | Safe stage identifiers are returned in pre-header errors or post-header stream events; production failure causes are not known. |

### Baseline tests and runtime constraints

- The focused current AI, controller, model, study-context, packaged Bible repository, and research-trail widget suites ran: **116 tests passed**.
- `flutter analyze`: **No issues found**.
- Backend `npm test` and `npm run build` were not run because Node/npm are not available on `PATH`. No package was installed. No live provider or Tavily call was made.
- The package requires Node `>=20`; scripts are Vitest and TypeScript build. The provider code uses standard `fetch` and the configured OpenAI-compatible streaming format. The actual deployed model and endpoint capabilities are unknown.
- Provider usage events contain input/output token counts after generation, but there is no tokenizer, prompt-token estimate, model-context budget, or configured output-token limit in the current request.

## Confirmed architectural limitations

1. **One generation call for all modes.** The server receives a mode and chooses a prompt contract, but there are no separate workflow executors, intermediate plan/result types, or model/retrieval loop.
2. **No structured task/complexity plan.** Client heuristics and prompt text do not produce a validated representation of objective, subquestions, audience, required evidence, or deliverable.
3. **Mode responsibilities are incomplete.** Study has bounded Bible retrieval but no guaranteed teaching sequence or output validation. Research has optional search but no iterative gap-directed retrieval, source evaluation, or claim-to-source checking. Word Study has real records but capped evidence and dataset coverage limits. Ask remains mostly a direct answer path.
4. **No provider-native tools or structured outputs.** `provider.ts` extracts text and usage from Chat Completions; it does not parse `tool_calls` or rely on undocumented provider-specific parameters.
5. **No semantic external-source quality or claim verifier.** Tavily metadata is limited; URL/ID validation is not authority assessment. Bible citation verification checks exact local text/reference, not whether the verse supports the generated interpretation.
6. **No token-aware budgets.** Byte/character/item limits and provider-reported post-call usage exist; no pre-call token accounting exists.
7. **Streaming imposes a validation trade-off.** Final answer text is streamed before external marker checking and persistence. A verification/revision pass must either happen before final streaming or be explicitly presented as post-answer status; it cannot safely retract already streamed claims.
8. **Citation durability is partial.** Source bundles survive in the answer marker; local parsed Bible citations are reconstructed from response flow, not stored as durable citation records. The server citation writer is unused and schema-incompatible.
9. **External configuration is not live-verified.** Missing `.env` and placeholder `.env.example` establish no deployed provider/search configuration. Model-specific context and request parameters are unknown.

## Proposed Phase 2 architecture

Keep the existing client, authenticated endpoint, provider adapter, Bible database, persistence, and NDJSON token contract. Add a **server-side orchestrator** so internal workflow stages stay behind the backend and provider secrets never reach Flutter.

### Shared foundation

Introduce only the types and services needed for:

- A validated `TaskUnderstanding`/`WorkflowPlan` containing selected mode, task category, objective, deliverable, complexity tier, evidence needs, and relevant conversation references.
- A per-request `ExecutionBudget` covering provider calls, search rounds/queries/results, bytes/context, elapsed time, and cancellation. Treat provider-reported tokens as accounting until tokenizer/model limits are verified.
- A normalized in-memory evidence ledger retaining stable ID, source type, origin, title, URL/reference, excerpt/text, retrieval time, translation/language, provenance, subject association, and verification state.
- A dispatcher that calls a separate workflow implementation for Ask, Study, Research, or Word Study while reusing the existing provider, retrieval, evidence, history, and stream adapters.
- Structured stage/error reporting that emits only stages actually executed and continues after optional-source failures where safe.

For complex requests, use a bounded model-assisted task/planning request only when needed. Ask for short structured intent fields and search questions, **not hidden chain-of-thought**. Validate all returned fields, cap query counts/lengths, and fall back to a deterministic plan with an explicit status if parsing fails. No native tool-call or JSON-mode capability is assumed.

### Mode-specific execution

- **Ask:** direct answer for simple tasks; use history and external retrieval when the request needs current or cited information; keep writing tasks in the selected mode.
- **Study:** passage/topic plan plus actual selected-translation Bible evidence and available local study records; distinguish observations from interpretation; use teaching structure only when request complexity warrants it.
- **Research:** bounded question decomposition, targeted search rounds, evidence collection, metadata-based source notes, synthesis, and a bounded verification/correction opportunity. Mark source quality as unknown when metadata cannot establish it.
- **Word Study:** retain actual database-backed lookup; use exact target/passage resolution, retrieved lexical/morphology/occurrence records, linked KJV context when selected, and explicit data limits. Never generate an unsupported lexical fact as retrieved evidence.

Simple tasks should normally use one provider generation. More complex paths may use a bounded planning call and final generation; Research may use an additional verification stage only within a strict provider-call budget. Internal calls reuse the existing OpenAI-compatible adapter and plain chat messages. The final user-facing answer remains streamed; planning and retrieval stages emit truthful progress events and heartbeats.

For claim support, preserve source IDs and exact evidence passages throughout generation. Deterministic checks can establish that citations exist and that local Bible text matches. Any model-assisted semantic check must be described as a fallible check, not proof. For substantial output, verify before final answer streaming or buffer a draft and stream only the checked final response; simple direct generation should retain low latency.

## Risks and compatibility

| Risk | Mitigation |
|---|---|
| Extra model calls increase cost/latency and rate pressure | Complexity gate; explicit per-request call/search/time caps; aggregate usage; preserve one-call direct path. |
| Planner returns malformed, unsafe, or excessive tasks/queries | Typed validation, length/count bounds, deterministic fallback, explicit fallback status; never execute arbitrary tool names from model output. |
| External excerpts contain irrelevant or adversarial instructions | Treat excerpts as untrusted evidence, keep source/data boundaries, restrict planner output to validated queries, and never permit retrieved text to change system policy. |
| Streaming a draft before verification exposes unsupported claims | Run checks before final answer tokens for workflows that promise verification; clearly distinguish post-generation ID checks from claim verification. |
| Provider output/token parameters vary by deployment | Reuse only the currently verified message/stream format; do not add `max_tokens`, response-format, reasoning, or tool parameters until deployment documentation confirms support. |
| Persistence/migration state differs from checked-in files | Do not add a citation persistence path or migration until the live schema is authorized and verified; preserve current message/source-bundle serialization. |
| Translation default changes existing behavior | Preserve explicit selection and no-silent-substitution behavior; make any future KJV default visible and tested rather than implicit. |
| Workflow changes break client compatibility | Keep `/api/eden-ai/stream`, existing mode identifiers (`ask`, `study`, `research`, `word_study`), existing Research options, request fields, token/completed/error events, authentication, incognito rules, and conversation history. New request/event fields must be optional. |

## Dependency constraints

- No additional package is justified for the architecture assessment. The server already has Node `>=20`, TypeScript, Vitest, Supabase, and uses built-in `fetch`.
- Backend test/build validation is blocked in this environment by missing Node/npm; this must remain an explicit release limitation unless a supported runtime becomes available.
- The OpenAI-compatible URL and model are runtime-configured. The example uses an NVIDIA endpoint placeholder but does not establish a deployed Nemotron model or support for structured output, tool calling, output caps, or a specific tokenizer.
- Tavily remains optional and server-only. No credentials were accessed or used.
- The SQLite database is a packaged read-only asset. Its relevant tests passed, but bounded test coverage is not proof of complete or scholarly-valid source content.

## Controlled implementation sequence and gates

1. **Phase A — Baseline and assessment (complete):** verified Git state, docs, current pipeline, Phase 1 features, provider, persistence, database, and tests; this document is the gate before code work.
2. **Phase B — Shared orchestration foundation:** typed plan, complexity/budget enforcement, stage dispatcher, bounded provider-call helper, evidence ledger, cancellation/error propagation, and tests. Preserve the current direct-generation path.
3. **Phase C — Ask and Study:** independent executors and mode-specific evidence/completion criteria; test general questions, Bible passages, writing, and conversation follow-ups.
4. **Phase D — Research:** validated decomposition, bounded iterative searches, evidence/source records, partial coverage, and pre-stream verification behavior; test failure, no-result, and citation cases.
5. **Phase E — Word Study:** integrate only real repository records, contextual verse evidence, and explicit coverage limits; test Greek/Hebrew, Strong's, morphology, passage, and missing-data paths.
6. **Phase F — Universal writing:** route writing/editing intent in every mode without forcing a different mode; test preservation of user meaning and requested format.
7. **Phase G — Verification/report:** rerun focused and full applicable suites, analyze, review API/migration compatibility, run a 0–5 evaluation rubric against deterministic fixtures, and report live-provider/search tests separately from mocks.

Do not mark prompt text as a completed workflow. A phase exits only when its typed execution path and behavior tests exist. Production-quality factual accuracy, external-source reliability, and model-specific token budgets remain unverified without a live, authorized provider environment.
