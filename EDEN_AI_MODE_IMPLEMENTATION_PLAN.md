# EDEN AI MODE IMPLEMENTATION PLAN

Status: Read-only verification and design plan. No source code changes were made.

## 1. Verified current baseline

### Repository and working tree

| Item | Status | Evidence |
|---|---|---|
| Repository root | VERIFIED | `C:\Users\HP\Desktop\Eden` |
| Current branch | VERIFIED | `main` |
| HEAD | VERIFIED | `d1cf4c95e8833156e0a2891a241a2c9b6acee252` |
| Working tree status | VERIFIED | `git status --short --branch` reported modified files and one untracked plan file before this document was created. |
| Existing uncommitted diffs | VERIFIED | `analysis_options.yaml`, `lib/features/eden_ai/presentation/eden_ai_controller.dart`, `pubspec.lock`, `server/src/request.ts`, `server/src/request.test.ts`, `test/unit/eden_ai_controller_test.dart`, `test/unit/eden_ai_models_test.dart`, `test/widget/home_test.dart` were modified. |
| Existing plan file | VERIFIED | No pre-existing `EDEN_AI_MODE_IMPLEMENTATION_PLAN.md` matched the workspace search before creation. |

### Local verification constraints and test runner status

| Item | Status | Evidence |
|---|---|---|
| Flutter tests | BLOCKED | Focused test command was attempted, but the environment lacked `npm` for the server path and no relevant Flutter runner status was available from the final tool output; the repository itself was not validated end-to-end in this session. |
| Server tests | BLOCKED | `npm` is not installed in the execution environment, so `npm test` could not run here. |
| Model calls | NOT IMPLEMENTED / NOT RUN | No live provider or external AI call was executed in this session. |

### Current branch and diff summary

- Branch: `main`
- HEAD: `d1cf4c95e8833156e0a2891a241a2c9b6acee252`
- Working tree had 8 touched files and one new untracked file before this document was created.
- No source code was modified as part of this planning task.

## 2. Current-state findings and evidence

### 2.1 Mode definitions and contracts

| Area | Result | Evidence |
|---|---|---|
| Six mode enum exists | VERIFIED | `lib/features/eden_ai/domain/eden_ai_models.dart` defines `EdenAiMode { ask, study, research, compare, wordStudy, deepStudy }`. |
| Server-side validation accepts six exact modes | VERIFIED | `server/src/request.ts` defines `EDEN_MODE_CONTRACTS` and validates `mode` against `Object.keys(EDEN_MODE_CONTRACTS)`. |
| Distinct prompt contracts exist | VERIFIED | `server/src/request.ts` defines per-mode `purpose`, `method`, `structure`, `evidence`, `citations`, `uncertainty`, `mustNot`. |
| Current tests verify prompt identity contract | VERIFIED | `server/src/request.test.ts` asserts each mode emits its contract in the system prompt and that methods differ. |

### 2.2 Platform architecture

- Flutter app uses Riverpod provider wiring for Eden AI.
- `lib/app/providers/eden_ai_providers.dart` returns `UnconfiguredEdenAiGateway()` unless both Supabase config and a gateway URL are present.
- `lib/features/eden_ai/presentation/eden_ai_screen.dart` blocks the screen when `!AppConfig.hasEdenGatewayConfig`.
- `lib/core/constants/app_config.dart` reads `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `EDEN_GATEWAY_URL` from `String.fromEnvironment`.
- `server/src/config.ts` requires `PORT`, `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `OPENAI_API_KEY`, `OPENAI_MODEL`, `OPENAI_BASE_URL`, and `EDEN_ALLOWED_ORIGIN` at runtime.

### 2.3 Gateway configuration status

| Item | Status | Finding |
|---|---|---|
| App-side gateway gate | VERIFIED | App requires `EDEN_GATEWAY_URL` to be non-empty to create `EdenAiGatewayClient`; otherwise it returns `UnconfiguredEdenAiGateway()`. |
| Server-side gateway config | VERIFIED | `server/src/config.ts` throws if required env vars are absent. |
| Actual active runtime config in this workspace | PARTIALLY VERIFIED | The workspace contains source-level requirements and examples, but no live deployment values or active runtime environment were inspected or displayed here. |
| Gateway currently operational in this workspace | UNVERIFIED | No deployed backend endpoint or provider was confirmed to be live in this repository or environment. |

Required configuration keys (without exposing values):
- Client build-time: `EDEN_GATEWAY_URL`
- Server runtime: `PORT`, `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `OPENAI_API_KEY`, `OPENAI_MODEL`, `OPENAI_BASE_URL`, `EDEN_ALLOWED_ORIGIN`
- App runtime also requires the app to have `SUPABASE_URL` and `SUPABASE_ANON_KEY` set when Supabase is used.

### 2.4 End-to-end request path for all six modes

1. User selects mode in `EdenAiScreen` -> `EdenAiChatController.setMode`.
2. `submit()` creates a user message and assistant placeholder, collects prior messages, optional notes/bookmarks/highlights, and then calls `_contextBuilder.build(EdenAiRequest(...))`.
3. `AIContextBuilder.build()` calls the shared `BibleContextRetriever` using the user question and optional translation. It deduplicates retrieved local Bible records and keeps the request’s mode but does not make mode-specific retrieval decisions.
4. `EdenAiGatewayClient.streamRequest()` serializes to JSON and posts to `EDEN_GATEWAY_URL` with current Supabase auth token headers.
5. `server/src/index.ts` authenticates, validates, resolves conversation persistence, starts research, invokes `streamProviderAnswer()`, streams ndJSON events, stores citations and research telemetry, and completes the request.
6. `server/src/request.ts` builds a system prompt that includes the selected mode’s purpose/method/structure/evidence/citation/uncertainty/do-not guidance. This is a prompt contract, not a retrieval planner.
7. Flutter replays token deltas, parses citations from the response, and resolves citation references via the local Bible database.

### 2.5 Actual backend implementation and provider integration

| Area | Status |
|---|---|
| Server gateway | VERIFIED implemented in `server/src/index.ts` |
| Provider abstraction | VERIFIED implemented in `server/src/provider.ts` |
| OpenAI-compatible provider integration | VERIFIED implemented in `server/src/provider.ts` |
| Real provider credentials | UNVERIFIED / not displayed |
| Gateway URL endpoint in Flutter | VERIFIED required via `AppConfig.edenGatewayUrl` |
| Live backend endpoint behind URL | UNVERIFIED |
| Retrieval engine for local Bible context | VERIFIED implemented in `lib/features/eden_ai/data/bible_context_retriever.dart` |
| External research source integration | NOT IMPLEMENTED |
| Mode-aware source selection/planner | PARTIALLY IMPLEMENTED only as a prompt contract; not as a planner |

### 2.6 What is implemented, prompt-only, and missing

| Component | Status |
|---|---|
| Six mode enum and validation | VERIFIED |
| Mode-specific prompt contracts in server | VERIFIED |
| Distinct system prompt instructions per mode | VERIFIED |
| Distinct retrieval policy per mode | FAILED / NOT IMPLEMENTED |
| Distinct workflow logic per mode | FAILED / NOT IMPLEMENTED |
| Source selection planner | NOT IMPLEMENTED |
| Bible-only retrieval service | VERIFIED |
| Non-biblical / general knowledge routing | NOT IMPLEMENTED |
| Lexical/word-study retrieval | NOT IMPLEMENTED |
| Historical research path | NOT IMPLEMENTED |
| Real external web research integration | NOT IMPLEMENTED |
| Current-info and research service boundary | NOT IMPLEMENTED |
| Source provenance and citation integrity enforcement | PARTIALLY IMPLEMENTED in client model parsing and local resolver, but not enforced at mode policy level |

### 2.7 Tests that demonstrate real behavior

Verified existing tests:
- `server/src/request.test.ts`
  - Verifies each mode gets a different method contract.
  - Verifies mode validation and context validation.
  - Verifies context and history constraints.
  - Verifies the system prompt includes the selected mode and translation.
- `test/unit/eden_ai_controller_test.dart`
  - Verifies request failure handling, retry preserving the mode, cancellation semantics, successful stream completion, and assistant persistence behavior.
- `test/unit/eden_ai_models_test.dart`
  - Verifies mode serialization and JSON contract.

Notably missing:
- No tests for mode-specific retrieval/planner selection.
- No tests for non-biblical question handling.
- No tests for word-study lexical evidence availability.
- No tests for source authenticity or insufficient-evidence behavior.
- No tests for gateway unconfigured state at the full app or server integration level.
- No tests for provider failure, interrupted streams, or real external research do-not-fabricate enforcement.

## 3. Target mode specifications

### 3.1 Shared principles

All six modes share the same base contract:
- Request validation, message history, context attachment, citation capture, translation selection, and conversation carry-forward.
- Evidence is supplied context first; anything not supplied is model knowledge and must be labeled as unverified or omitted.
- A mode only changes how the assistant investigates, how evidence is prioritized, how depth is adjusted, and what explicit output sections are expected.
- A mode cannot be treated as distinct merely because a different wording appears in a prompt.

### 3.2 Ask

Purpose: direct, question-focused answer with proportional detail and appropriate evidence.
Required fields: `mode`, `question`; optional `translation`, `previousMessages`, `context`, `conversationId`, `incognito`.
Input clarification: ask only when the user’s question is ambiguous enough that the answer could materially change; otherwise proceed with the best evidence available.
Intent and source selection: if the question is clearly answerable from a Bible passage or user-provided evidence, use that; if not, state the limitation and answer only within the available evidence.
Retrieval plan: low-cost single-pass retrieval; prefer direct exact or nearest relevant passage if explicit; no broad multi-source investigation unless requested.
Evidence budget: 1-3 tight evidence items, not a survey.
Response sections: direct answer; evidence; limits.
Citation policy: cite only the exact references included in context or the question itself; otherwise say “no direct citation available.”
Insufficient evidence: brief honest limitation and a framed answer, not invented certainty.
Follow-up: refine wording or offer a passage if user asks.
Streaming/completion: complete promptly; no unnecessary long chain-of-thought or multi-step plan exposed to the user.
Deterministic tests: direct answer appears before support, no unsupported historical claims, no forced Bible answer for general questions.

### 3.3 Study

Purpose: teaching and explanation built around a passage or concept.
Required: `mode`, `question`, `context` when available; `translation` optional.
Clarification: ask for the passage, topic, or issue to study if missing.
Intent and source selection: prioritize passage context and interpretive anchors; allow notes/bookmarks/highlights when supplied.
Retrieval plan: gather the immediate passage and 1-2 adjacent supporting passages; keep the assignment organized around observation -> interpretation -> application.
Evidence types: primary text and user notes/highlights/bookmarks when supplied.
Response sections: passage focus; observations; interpretation; application; limits.
Citation policy: exact text only when supplied; attribute interpretation separately.
Insufficient evidence: note missing context and avoid overclaiming.
Follow-up: offer a deeper passage or ask whether the user wants a practical application.
Streaming/completion: produce coherent segmented output; maintain conversation continuity.
Deterministic tests: required sections present; evidence is passage-based, not assumed topical match.

### 3.4 Research

Purpose: question-driven investigation with transparent evidence boundaries.
Required: `mode`, `question`, `context` or explicit evidence set; optional `translation` and `previousMessages`.
Clarification: if the question is too broad or under-specified, narrow the research question before the answer.
Intent and source selection: identify whether the issue is biblical, doctrinal, historical, or general information; route to available evidence only. If no external or verified sources are available, state the limitation at the top.
Retrieval plan: gather the exact evidence relevant to the question, assess source quality, and separate findings from inference.
Evidence budget: 3-8 relevant items or more only when a question demands it.
Response sections: question; evidence; findings; interpretation; limitations; unanswered questions.
Citation policy: only cite provided references; no invented bibliographies; mark external research as unavailable unless an actual external integration exists.
Insufficient evidence: explicit “insufficient evidence to conclude beyond the supplied corpus.”
Follow-up: ask clarifying follow-up if needed; continue a research thread only with source-aware context.
Streaming/completion: visible research trail and evidence list; do not fake source discovery steps.
Deterministic tests: question, evidence, findings, limitations sections required; no fabricated external sources.

### 3.5 Compare

Purpose: explicit side-by-side comparison using fair criteria.
Required: subject A, subject B, and the criterion being compared.
Clarification: if the user names only one subject or a vague comparison, ask for the comparison basis.
Intent and source selection: gather evidence for each subject separately before comparing; each side must be supported by its own source evidence.
Retrieval plan: separate evidence retrieval for each subject; do not infer one side from the other.
Evidence types: direct textual evidence for each subject; translation differences only if both texts are supplied.
Response sections: subjects and criteria; evidence for A; evidence for B; similarities; differences; conclusion; limits.
Citation policy: attach each citation to the relevant subject; do not merge unsupported claims.
Insufficient evidence: say which side lacks evidence and prevent false equivalence.
Follow-up: allow a user to compare criteria or a second pair of passages.
Streaming/completion: with explicit subject-by-subject structure.
Deterministic tests: must name subjects and criteria; balanced coverage of both sides; no fabricated support for either side.

### 3.6 Word Study

Purpose: contextual word/phrase investigation using only verified lexical evidence that is actually present.
Required: target word/phrase and the textual context to examine.
Clarification: if the user asks for a lexical definition without supplied lexical resources, explain that the evidence is unavailable and ask what text they want examined.
Intent and source selection: use supplied KJV or available textual context; do not assume Strong’s numbers, Greek/Hebrew forms, or morphology unless they are explicitly supplied.
Retrieval plan: search for the exact word/phrase in the corpus plus nearby verses; remain constrained to supplied evidence.
Evidence types: textual occurrences, immediate context, note when lexical resources are absent.
Response sections: target; occurrences; context observations; what cannot be established; limitations.
Citation policy: exact text and reference only; no fabricated word-meaning claims.
Insufficient evidence: explicitly say whether this is an English-text observation only.
Follow-up: offer a new lexical target or a comparison across passages.
Streaming/completion: concise yet complete; no fake scholarly language claims.
Deterministic tests: if no lexical resource data is supplied, the answer must say so clearly; no original-language claims without supplied resources.

### 3.7 Deep Study

Purpose: comprehensive multi-layered analysis with evidence synthesis and explicit caveats.
Required: clearly framed passage, topic, or theological question; optional supporting evidence, translation, context.
Clarification: ask for scope if the topic is too broad or too thin for the mode.
Intent and source selection: gather all relevant direct evidence first, then identify any missing context or alternative interpretive options.
Retrieval plan: broader than Study but still evidence-bounded; include context, adjacent evidence, and interpretive alternatives if supported.
Evidence types: primary text, passage context, user notes, optional cross-references only when supplied.
Response sections: scope; observations; interpretive options; synthesis; implications; unresolved questions; limitations.
Citation policy: trace each interpretive step to a supplied reference or clearly call it a tentative inference.
Insufficient evidence: identify gaps and the source needed to resolve them.
Follow-up: offer a narrower extension or ask for additional source material.
Streaming/completion: longer but structured and reviewable.
Deterministic tests: required sections, explicit limitations, and unsupported historical or lexical claims are absent.

## 4. Proposed shared architecture and mode-specific workflows

### 4.1 Shared components

- `EdenAiModeRouter` or planner: classifies question intent and selects evidence source types.
- `SourcePlanner` / `EvidencePlanner`: decides whether the request is Bible-text-only, interpretation-heavy, historical, general knowledge, word-study, or mixed.
- `EvidenceBundle` model: tracks source type, provenance, verification status, citation, and whether it was retrieved or user-supplied.
- `ModePolicy` object: stores each mode’s purpose, required sections, retrieval budget, and validation rules.
- `ResponseContractValidator`: validates the output structure without being brittle to wording changes.
- `GatewayAdapter`: handles provider transport and event streaming; it must surface configuration errors and provider failures explicitly.

### 4.2 Execution workflows

- Ask: direct answer with minimal retrieval.
- Study: structured teaching with passage and context emphasis.
- Research: question-led evidence collection; if sources are unavailable, mark the boundary early and do not fabricate them.
- Compare: two explicit subjects and a common criterion, with balanced coverage.
- Word Study: only lexical evidence actually present; otherwise the answer is a text-based observation with explicit limits.
- Deep Study: broader synthesis over the passage and relevant interpretation, with explicit uncertainty and alternative readings.

### 4.3 Planner requirements

The planner must decide whether the question is:
- Bible passage / KJV textual evidence
- Biblical-theological interpretation
- Historical information
- General knowledge or non-biblical subject
- Word/lexical investigation
- Mixed evidence question
- Real-time current information requiring external research service
- Insufficient evidence or unsupported topic

The planner must never fabricate evidence or claim a source was searched if it was not. It should choose evidence from the available corpus only and explicitly mark the boundary when source support is absent.

## 5. Gateway and external research prerequisites

### 5.1 Required gateway configuration

The current code requires the following configuration patterns (values not displayed):
- Flutter build-time environment: `EDEN_GATEWAY_URL`
- App runtime: `SUPABASE_URL`, `SUPABASE_ANON_KEY` if Supabase is enabled
- Gateway server runtime: `PORT`, `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `OPENAI_API_KEY`, `OPENAI_MODEL`, `OPENAI_BASE_URL`, `EDEN_ALLOWED_ORIGIN`

### 5.2 External research integration

If the application is intended to support current-information or non-biblical research, the following must be implemented as a distinct phase:
- trusted external search service adapter
- auth boundary and secret isolation
- explicit allowlist of domains
- provenance metadata per citation
- rate limiting and cost control
- fail-safe mode when external research is unavailable
- citation provenance and source authenticity checks

Required tests before enabling live external research:
- provider configured / failed / rate-limited
- prompt instructions forcing explicit “not searched” or “searched and verified” labels
- no fabricated citations or URLs
- no external research for Bible-only requests without an explicit flag

## 6. Evidence and citation integrity design

### 6.1 Principles

- Only cite what is present in the supplied context or a verified external source.
- Treat user notes and bookmarks as user-provided evidence, not automatically verified Scripture.
- Distinguish direct quotation, interpretation, inference, and uncertainty.
- Do not allow model memory to replace actual source retrieval.

### 6.2 Verification layers

1. Request-level validation: source type, label length, content length, context limit, history limit.
2. Retrieval-level validation: only include retrieved items from approved types and known sources.
3. Prompt-level contract: mode-specific instructions and explicit evidence boundary.
4. Response-level validation: required sections, comparison coverage, passage anchoring, mention of insufficiency, etc.
5. Citation-level validation: each citation must map to a known record and provenance flag.

### 6.3 Deterministic controls

- Response parser checks for required headings/sections.
- Comparison validator ensures both subject names are present in the answer.
- Word-study validator ensures the answer either has evidence or explicitly states no lexical evidence is available.
- Research validator ensures any “external source” claim is backed by provider metadata, not by model wording alone.
- Error/stream validators ensure the final answer is not emitted when a failure occurs or the stream is incomplete.

## 7. Testing and acceptance criteria

### 7.1 Test strategy

1. Unit tests for mode-policy validation and deterministic response-contract checks.
2. Request validation tests for invalid mode, invalid source type, oversized context, malformed UUIDs, and unsupported questions.
3. Retrieval policy tests for Bible vs non-Bible routing, mixed-question handling, and insufficient-evidence behavior.
4. Provider failure tests for configuration errors, network errors, timeout, interrupted streams, and empty provider responses.
5. Citation integrity tests for exact reference resolution, unsupported references, and inferred citations.
6. Conversation tests for follow-up history and continuity across modes.
7. Integration tests only when the gateway and provider are configured.

### 7.2 Acceptance criteria per mode

- Ask: direct answer first; evidence after; no unnecessary study expansion.
- Study: clear observation-to-interpretation structure; application if relevant; explicit uncertainty.
- Research: evidence boundary and limitations present; no fabricated citations.
- Compare: both subjects and criteria named; balanced evidence.
- Word Study: no lexical claims without supplied resources; explicit what is unavailable.
- Deep Study: multi-layered analysis and alternative readings when relevant; no unsupported historical or lexical claims.

### 7.3 Current test coverage gaps

The current test suite confirms prompt contract arrangement and controller retry semantics, but not the mode-specific retrieval and response-validity design described above. That is a known gap and a required implementation target.

## 8. Dependencies and implementation order

### Required dependencies and constraints

- No unsupported new database resources are required for the first implementation phase.
- No installation or environment changes are required for the planning task itself.
- Do not invent a new source system before verifying the actual local SQLite Bible DB and server/provider contracts.

### Implementation order

1. Phase 0: configuration and runtime verification (gateway/build-time checks already present, but remain unverified for live runtime)
2. Phase 1: secure gateway configuration and provider integration (recommended next phase)
3. Phase 2: source planner and evidence-bundle model
4. Phase 3: mode-specific workflow policy implementation
5. Phase 4: response-contract validator and deterministic acceptance tests
6. Phase 5: external research adapter (if required)
7. Phase 6: production monitoring, security hardening, and performance tuning

## 9. Risks, security considerations, and performance considerations

### Risks
- mode distinctions remain prompt-only and thus unreliable
- model memory can substitute for actual evidence when the planner is underspecified
- unconfigured gateway creates a false “AI available” state in UI without a live backend
- citation parsing may appear valid while still being tone- or memory-based rather than evidence-based

### Security
- keep provider secrets in server-side env only
- validate JWTs before gateway mutation or persistence
- enforce allowed origins and request size limits
- never expose internal provider errors to clients without safe sanitization
- restrict external research to approved domains and suppliers

### Performance
- limit source retrieval and context size per mode
- use one planner pass followed by one model call when possible
- avoid unnecessary per-step model calls for routine direct answers
- apply streaming only when the gateway supports it and the response contract is stable

## 10. Phased roadmap

### Recommended next implementation phase

This is the single recommended phase to begin next:

## Phase 1 — Secure gateway and provider integration

Objective: finish the working backend pathway behind the existing Flutter contract so the six modes are not blocked by configuration-only UI gates.

Required scope:
- configure and verify the server runtime environment for `PORT`, Supabase, OpenAI-compatible provider, and allowed origin
- ensure the app build can supply `EDEN_GATEWAY_URL` in a safe, explicit manner
- verify the server starts and responds correctly on the configured health endpoint and the `/api/eden-ai/stream` route
- confirm the provider adapter handles valid, empty, timeout, malformed, and auth-failure responses
- verify the gateway emits structured events that the client can decode without silent fallback

### Completion criteria for Phase 1

The phase is complete only when all of the following are true:
- The server can bootstrap with required configuration values present.
- The app can build or run with a valid `EDEN_GATEWAY_URL` and authenticated session state.
- The gateway route accepts the existing request schema and emits valid ndJSON events.
- Provider failures, empty responses, misconfigurations, and auth failures are surfaced as explicit errors.
- No mode-specific design is considered complete until the gateway is verified live or through deterministic integration mocks.

## 11. Definitions of status labels used in this plan

- VERIFIED: confirmed by file contents or command output in this workspace
- FAILED: current implementation does not satisfy the requirement
- PARTIALLY VERIFIED: partially present or gated, but not fully proven live
- NOT IMPLEMENTED: no working implementation exists in this repository
- BLOCKED: the task is prevented by missing environment or configuration
- UNVERIFIED: cannot be proven from the current workspace without deployment or runtime data

## 12. Summary conclusion

The current codebase does contain a real six-mode contract and a real server-side gateway skeleton with OpenAI-compatible provider streaming. However, the system does not yet have a genuine mode-aware retrieval planner or source-selection policy. The existing design treats all six modes as prompt variations over one generic Bible retrieval path, which is insufficient for a reliable AI assistant. The project is therefore not ready to claim that all six modes operate as genuinely distinct workflows in practice.

The strongest next implementation step is to complete the secure gateway and provider integration behind the existing contract so that configuration, streaming, failure handling, and source authenticity can be verified before mode-specific behaviors are expanded.

This plan deliberately documents the current state without claiming live provider behavior, passed tests, or successful deployment.
