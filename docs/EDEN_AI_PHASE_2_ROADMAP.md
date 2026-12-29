# Eden AI — Phase 2 Roadmap

## Purpose

Phase 2 extends Eden AI from a working evidence pipeline into progressively deeper semantic and domain intelligence. The phases share the existing Ask, Study, Research, provider, persistence, review, and Flutter contracts.

## Phase 2A — Semantic Intelligence and Contextual Understanding

**Status:** **PARTIAL** — locally verified; no live gateway/Nemotron trace, authenticated configuration evidence, or end-to-end latency/call-count report was available during Phase 2B baseline inspection.

Scope:

- Deterministic intent and task classification.
- Selective model-assisted task planning through the existing provider path, with deterministic fallback and a 15-second timeout.
- Validated planner confidence and explicit invocation telemetry.
- Elliptical follow-up and pronoun resolution.
- Explicit topic reset, ambiguous-antecedent clarification, and biblical-reference correction handling.
- Biblical reference detection.
- Entity and passage target extraction.
- Multi-part objective preservation for planning and answer review.
- Adaptive minimal/standard/deep response planning.
- Mode-aware retrieval requirements.
- Deterministic hybrid source ranking using reference, lexical, entity, contextual, source metadata, and completeness signals.
- Conflict-preserving excerpt retention and ranking provenance.
- Intent-aware answer review payloads.
- Preservation of existing architecture and contracts.

The hybrid ranker is not an embedding/vector system. No vector store or database migration was introduced. Native Node tests and TypeScript compilation pass locally; actual gateway/Nemotron behavior and end-to-end latency remain unverified because provider/gateway credentials and verification artifacts are unavailable in the execution environment. The documented gateway settings describe intended configuration; they do not establish the deployed configuration.

Exit criteria:

- Representative question types are classified.
- Follow-ups resolve to relevant conversation subjects.
- Ambiguity is preserved when no antecedent exists.
- Answer review receives the resolved semantic task.
- Retrieval ranks relevant evidence without changing evidence identity.
- Backend and Flutter behavior remain backward compatible.

## Phase 2B — Theological Reasoning

**Scope:** Position awareness, textual-theological distinctions, interpretive frameworks, denominational sensitivity, doctrinal synthesis, and uncertainty representation.

**Dependencies:** Phase 2A intent and evidence contracts.

**Status:** The deterministic reasoning-plan integration is implemented and locally verified. **Acceptance remains PARTIAL** until live Nemotron behavior and real gateway call/latency measurements are verified.

Implementation extends the existing semantic planner, authoritative request interpretation, Nemotron generation prompt, and bounded answer-review/correction flow. The plan identifies relevant theological domains, passage-sensitive interpretive checks, canonical themes, named positions, requested perspective, text/inference/doctrine/application distinctions, and only the evidence actually supplied. It is guidance, not evidence or a user-facing outline. ASK, STUDY, RESEARCH, and COMPARE retain separate guidance.

No new provider or answer-authoring pipeline was added. Deterministic planning makes no model call. The existing task planner is selectively reused for an explicit comparison of multiple named theological positions; review and correction continue through the existing review contract. Native Node tests and backend TypeScript compilation pass. No Flutter, migration, or remote Supabase changes were made.

**Boundary:** No original-language engine, historical/archaeological evidence engine, or independent theological fact database is part of Phase 2B. The plan is deterministic and bounded; it does not adjudicate doctrine or prove the accuracy of generated theological claims. Live quality and end-to-end performance remain unverified.

## Phase 2B.1 — Theological Intelligence Evaluation

**Status:** **PARTIAL / LIVE-VERIFIED WITH MATERIAL BLOCKERS**

Authenticated live Eden gateway testing established that:

- Simple Nemotron generation can complete.
- Several theological answers completed through the existing gateway and review workflow.
- Romans 9, James/Paul, Calvinism/Arminianism, Matthew 24, and Jeremiah 29:11 answers showed generally responsible live context and uncertainty handling.
- Normal conversation persistence and intermittent provider-generation behavior remain reproducible blockers.
- Incognito isolation produced completed answers for the tested theological scenarios.
- The exact runtime model identifier, provider stage logs, provider call counts and persistence exception were not exposed by the deployed public gateway.

The live evaluation found no reproducible theological-generation defect sufficient to justify a speculative production code change. The persistence and provider failures are separately material, but require server-side logs and a precise failure reproduction before a narrowly scoped correction can be implemented.

Full live acceptance remains blocked until normal persistence is stable, provider/runtime identity is established, repeated corpus and multi-turn scenarios complete, and exact call/latency measurements are available.

The formal report is [EDEN_AI_PHASE_2B_1_EVALUATION_REPORT.md](EDEN_AI_PHASE_2B_1_EVALUATION_REPORT.md).

## Phase 2B.2 — Reliability and Observability

**Status:** **PARTIAL / LIVE PROVIDER BLOCKED**

Read-only forensic audit found that normal mode persists a conversation and user message in the latest local code, while incognito deliberately bypasses normal persistence. The historical public normal-request assistant-message failure is not conclusively reproduced against the public deployed revision.

The latest local live test used:

- Backend authentication through a temporary Supabase identity.
- Latest compiled repository code.
- Real Supabase persistence.
- Real NVIDIA-compatible provider configuration.

Both normal and incognito latest-local requests failed at provider generation with HTTP 401. The private local environment resolved to `nvidia/nemotron-3-ultra-550b-a55b`, and the provider reported invalid JWT serialization. This is a credential/provider configuration blocker, not a confirmed application persistence defect.

Privacy-safe observability was implemented by extending the existing telemetry system:

- Stable request correlation.
- Provider-stage duration and HTTP status.
- Configured provider model labels.
- Attempted/successful/failed/timed-out/retried model-call counters.
- Explicit skipped/failed stage status.
- Privacy allowlisting for sensitive fields.

No speculative persistence or answer-authoring change was made. No migration was applied.

The implementation report is [EDEN_AI_PHASE_2B_2_IMPLEMENTATION_REPORT.md](EDEN_AI_PHASE_2B_2_IMPLEMENTATION_REPORT.md).

## Phase 2B.2.1 — Provider Runtime Alignment

**Status:** **BLOCKED / EXTERNAL CREDENTIAL REQUIRED**

Read-only configuration and provider diagnostics confirmed:

- The backend uses `OPENAI_BASE_URL` and the existing Bearer header correctly.
- The private environment has no quote/whitespace corruption.
- The private provider key is not JWT-shaped and does not use the common `nvapi-` prefix.
- One minimal NVIDIA chat-completion request returned HTTP 401 with Unauthorized.
- The safe provider detail previously confirmed “Invalid JWT serialization: Missing dot delimiter(s).”
- The private configuration resolves the Ultra Nemotron model family.
- Public `/v1/models` lists both Ultra and 3.5 Lightning, but provider authorization remains unverified.
- Public OneBit `/health` is intermittent and exposes no source revision or runtime model.

No credential, model or provider setting was changed.

The alignment report is [EDEN_AI_PHASE_2B_2_1_PROVIDER_RUNTIME_ALIGNMENT.md](EDEN_AI_PHASE_2B_2_1_PROVIDER_RUNTIME_ALIGNMENT.md).

## Phase 2B.3 — Formal Theological Quality Evaluation

**Status:** **PASS WITH KNOWN LIMITATIONS**

Actual preserved Nemotron answers were evaluated for Jeremiah 29:11, James 2/Paul, Romans 9, Calvinism/Arminianism, and Matthew 24. The engineering-led MVP sample found no critical fabrication or serious material contextual/theological distortion.

The formal report is [EDEN_AI_PHASE_2B_3_EVALUATION_REPORT.md](EDEN_AI_PHASE_2B_3_EVALUATION_REPORT.md).

This is an MVP-quality verdict, not comprehensive academic certification. Seven of the twelve fixed corpus scenarios remain not tested, and provider/persistence gates are not fully live-verified. Independent theological review is still recommended before broad public claims.

## Phase 2C — Original-Language Intelligence

**Status:** **READ-ONLY AUDIT COMPLETE / PHASE 2C.1 MVP IMPLEMENTATION VERIFIED LOCALLY**

The audit verified a 56 MB packaged compact Bible/interlinear database and a 48 MB standalone HGIB extraction database.

Verified MVP-relevant assets:

- 448,105 interlinear words.
- 14,197 compact Strong entries.
- Greek/Hebrew H/G interlinear coverage.
- Surface forms, transliteration, compact morphology codes and English alignment glosses.
- 31,102 exact KJV/HGIB verse mappings.

Important limitations:

- No dedicated runtime Greek/Hebrew lexicon detail tables.
- No dedicated runtime morphology-decoding table.
- No runtime word-occurrence or original-word-occurrence table.
- 10,146 interlinear words have unresolved compact Strong entries.
- No controlled A-prefixed or Aramaic-specific MVP data.

Flutter already provides Strong, interlinear, compact lexicon, morphology-code and occurrence-oriented word-study UI. It builds local evidence and sends it to the existing Eden gateway; the Node backend does not directly open the Bible database.

The report is [EDEN_AI_PHASE_2C_READ_ONLY_AUDIT.md](EDEN_AI_PHASE_2C_READ_ONLY_AUDIT.md).

### Phase 2C.1 — MVP original-language evidence

**Status:** **PARTIAL / LIVE PROVIDER AND END-TO-END QUALITY NOT VERIFIED**

The first practical implementation adds a backward-compatible structured original-language evidence object, targeted Greek/Hebrew Strong and lexicon reuse, explicit missing/unresolved/failed lookup states, and immediate verse context where available. It preserves the existing compact database and evidence pipeline.

The implementation is covered by focused Flutter and native Node tests. Live gateway/Nemotron behavior, deployed payload behavior, and repeated end-to-end quality remain unverified and are not claimed as passing.

### Phase 2C.1.1 — Targeted integration corrections

**Status:** **PASS LOCALLY / LIVE PROVIDER NOT VERIFIED**

The targeted corrections wire the existing original-language evidence model into the production Flutter research path and the Node provider/review payloads. Structured evidence now has explicit parsing, bounded provider-prompt rendering, evidence-ledger review propagation and correction-payload propagation. The implementation reuses the compact database and existing caches; it adds no database or provider architecture.

Live Nemotron behavior remains unverified. Live gateway acceptance is not included in this local MVP verdict.

### Remaining Phase 2C work

- Controlled live verification of generated Ask, Study, Research and Compare behavior.
- Additional first-party evidence for uncommon Greek/Hebrew forms and unresolved identifiers.
- Dedicated decoded morphology data and a controlled Aramaic resource, if separately evaluated and approved.
- Independent scholarly/lexical review of model explanations.

## Phase 2D — Historical, Geographical, Archaeological and Academic Intelligence

**Scope:** Chronology models, geography, archaeological evidence, source-critical analysis, academic publication provenance, and structured historical synthesis.

**Dependencies:** Phase 2A evidence ranking and Phase 2B–2C reasoning extensions.

**Boundary:** No implementation is part of Phase 2A.

## Final MVP Development Freeze

**Status:** **MVP implementation and local verification complete; live authenticated provider acceptance remains externally gated.**

The essential Eden AI implementation scope is frozen. No additional AI development phase or feature expansion is authorized.

Locally verified:

- Four-mode request planning and distinct ASK, STUDY, RESEARCH, and COMPARE guidance.
- Conversation follow-up and topic-reset behavior.
- Bible retrieval, Strong's lookup, compact Greek/Hebrew lexical retrieval, interlinear records, morphology-code preservation, citations, evidence review, and graceful missing-evidence handling.
- Structured original-language evidence in the generation and correction payload paths.
- Existing OneBit, Supabase, persistence, usage, and error-handling architecture.

The following remain future upgrades rather than required MVP work:

- Dedicated decoded morphology tables.
- Controlled A-prefixed or Aramaic-specific lexical resources.
- Additional first-party evidence for uncommon Greek/Hebrew forms.
- A complete academic lexicon or independent morphological engine.
- Full-text academic-source and manuscript adapters.
- Independent scholarly/lexical review of model explanations.
- Live, repeated, authenticated provider-quality certification.

## Authorized Stage 2 — Ordinary Ask Efficiency

**Status: IMPLEMENTED LOCALLY / BACKEND REGRESSION VERIFICATION BLOCKED**

The ordinary Ask path skips creation and checkpoint persistence for new investigations only when the request qualifies for the bounded low-risk Ask path and does not require clarification. Conversation history, memory, and relevant study context do not disqualify Ask by themselves. When Scripture evidence is needed, lightweight routing additionally requires supplied KJV or explicitly selected-translation evidence with structurally consistent provenance metadata, full-record completeness, exact requested-verse coverage or a relevant subject match, and no unresolved context-selection warning or structured `relevantScriptureContextIncomplete` signal. The structured signal is serialized independently of the bounded context-item list when a relevant retrieved Scripture item is dropped by the Ask context budget; unrelated non-Scripture omissions do not set it. A retrieval status of `complete` alone is insufficient. Missing, unrelated, incomplete, truncated, or omitted required Scripture evidence retains investigation setup; chapter-level requests also retain setup when complete chapter coverage cannot be established from the supplied verse-level metadata. Attachments, external-source requests, complex comparisons, scholarly or historical research, resumed investigations, Study, Research, and Compare retain their existing workflows. The lightweight Ask decision does not remove Scripture context, local checks, investigation persistence when needed, or reviewed handling for escalated requests.

**Scripture evidence trust boundary:** The backend currently validates the structure and internal consistency of client-supplied Scripture evidence metadata, but does not independently authenticate the underlying Bible records. Client-provided `verified` or `locally_verified` values are not proof of backend authentication. A future backend-authenticated evidence mechanism is separate work; this stage does not solve evidence authenticity.

`createWorkflowPlan()` also reuses the semantic plan it already computed instead of calculating the same plan a second time. Focused routing regressions cover relevant and unrelated Scripture context, incomplete metadata, retrieval status, follow-up ambiguity, doctrinal comparisons, scholarly-intent variations, and mode isolation. Backend Vitest remains unexecuted because the Windows Defender detection affecting its esbuild toolchain is unresolved. No runtime latency improvement has been measured.

## Authorized Stage 3 — Retrieval and Intelligence Optimization

**Status: COMPLETE FOR THE LOCALLY VERIFIABLE SCOPE / LIVE PROVIDER QUALITY NOT CERTIFIED**

The read-only audit confirmed that the shipped compact Bible asset supports KJV plus HGIB/interlinear records, while the existing retrieval pipeline already validates exact verse ranges, selected translations, evidence provenance, and missing original-language data. No schema, provider, or database changes were needed.

Targeted corrections:

- Verse-specific Strong evidence now uses surface forms and interlinear source IDs only when a matching record exists at the requested verse. It no longer attributes an unrelated occurrence's original form to that verse or fabricates an interlinear record ID.
- Original-language evidence requests are coalesced while in flight. Only fully resolved, complete results remain reusable; failed, unresolved, or partial results are removed so a later request can retry.
- A new self-contained question or explicit correction clears the prior active passage/entity, claims, references, constraints, and open questions. Recognized follow-ups and explicit returns retain their relevant context; recent subjects remain bounded navigation history.
- Citation range resolution and reference detection now accept the same ASCII, en-dash, and em-dash separators already supported by Bible reference parsing.

The selected-translation Bible path, Study/Research workflows, original-language resources, and provider contract were otherwise left unchanged. No latency or live answer-quality improvement is claimed.

Verification:

- `flutter test --timeout 1m test/unit/bible_repository_test.dart test/unit/eden_ai_models_test.dart` passed on the current tree: 113 tests, including ASCII, en-dash, and em-dash verse-range checks. An earlier default-timeout run had two slow retrieval tests time out; each passed in isolation, and the combined rerun passed with the longer per-test timeout.
- The verse-specific Strong provenance/cache-retry regressions passed in isolation, as did the 37-test conversation-model suite.
- Targeted Dart analysis of the changed implementation and test files reported no issues; `git diff --check` reported no whitespace errors.
- Backend Vitest/build commands were not run, as requested. The previously identified Windows Defender detection remains unresolved, and no blocked executable was run, replaced, whitelisted, or bypassed. The Stage 3 changes did not alter the backend contract; live provider quality and end-to-end Research citation behavior remain uncertified.

Before Stage 4, resolve the Defender detection through normal security procedures, run the required backend regression suites without bypassing the block, and perform controlled end-to-end checks of passage citations and original-language evidence through the gateway. Continue to preserve the documented database coverage and evidence limitations.

## Authorized Stage 4 — Backend Resilience and Resource Bounds

**Status: TARGETED IMPLEMENTATION COMPLETE / BACKEND AND LIVE VERIFICATION BLOCKED**

### Audit findings

- Stage 1 provider completion validation and one-terminal-event handling are present in the current backend; Stage 2 ordinary Ask selectively avoids investigation setup while specialized paths remain intact; Stage 3 retrieval corrections are Flutter-side.
- The gateway reuses its Supabase client and already emits privacy-allowlisted per-request stage telemetry. Existing ownership checks, message sequence lookups, and research persistence boundaries were preserved; no schema changes or speculative query batching were justified.
- Gateway concurrency/rate limits were hard-coded and local to one process. Per-user request-history entries were not evicted after expiring. There was no optional process-wide admission cap.
- The investigation worker's periodic drain could overlap a slow prior drain. Heartbeat and job-failure update errors could escape fire-and-forget work.
- The provider parser waited for HTTP body EOF after `[DONE]`; early consumer termination released the reader lock without cancelling the body. Gateway token writes did not wait for Node response backpressure.
- No current production traces establish a latency bottleneck or capacity target. No speed or throughput improvement is claimed.

### Targeted changes

- Provider parsing now treats `[DONE]` as the stream terminator, cancels any remaining response body, and still requires the completion marker. Provider truncation and missing-marker handling are unchanged.
- Ask and provisional token forwarding now waits for response `drain` when Node signals backpressure; close, error, and cancellation release the wait.
- JSON request-body size accounting is incremental by chunk rather than recalculating the byte size of the entire accumulated body for each chunk.
- Per-user concurrency and request-rate limits are configurable while retaining their existing defaults. An optional process-wide concurrency cap can be configured; excess requests receive an explicit HTTP 429, not silent loss or queueing. In-memory limits are per process/replica, not distributed.
- Expired per-user rate history is pruned. Admission counts are recorded in the existing allowlisted request telemetry.
- Investigation-worker drains are single-flight per process. Heartbeat failures and rejected lease updates are logged by safe error category; failure text persisted for retry is generic rather than copying exception text.

No provider/model, request/event contract, AI-mode guidance, retrieval depth, answer-review rules, Supabase schema, or production configuration was changed. The optional process-wide cap is intentionally unset unless an operator configures it from measured instance/provider/database capacity.

### Verification and remaining limits

- Backend regression tests were added for provider `[DONE]` cleanup, process-wide admission/rejection, and overlapping worker drains.
- No backend test or build was executed because the previously reported Windows Defender `esbuild.exe` detection remains unresolved. No blocked binary was executed, replaced, whitelisted, or bypassed. `git diff --check` passed.
- No live provider, Supabase, multi-replica, load, or end-to-end streaming measurement was performed. Existing Flutter behavior was not changed and prior Stage 3 Flutter verification is not a verification of these backend changes.
- Limits and worker single-flight state are process-local. Operators must set a global cap only after capacity testing; multiple replicas still require platform-level capacity controls. Safe idempotency/replay for duplicate request IDs is not implemented. Message sequence lookup/insert and per-event ownership validation still require their current database round trips absent a separately authorized database contract change.

**Stage 4 is not fully verified and is not declared complete.** Before Stage 5, resolve the Defender detection normally, run the backend Vitest suite and TypeScript build, validate cancellation/backpressure and persistence fault paths end-to-end, and collect controlled concurrency/latency measurements. Configure an optional global request cap only from those measurements.

## Authorized Stage 5 — Final Production Validation and Release Readiness

**Status: NOT PRODUCTION READY / BACKEND AND LIVE VERIFICATION BLOCKED**

### Inventory and safety

- The worktree contains no staged changes. Existing unstaged modifications, two deleted files, and untracked test/report files were preserved; no reset, clean, commit, push, deployment, production configuration change, or migration was performed.
- A read-only Windows Defender check found active detections associated with the backend `esbuild.exe` toolchain, including `Virus:Win32/Expiro.HNW!MTB` with unsuccessful remediation actions and `Virus:Win64/Expiro.DD!MTB`. The detection was unresolved. No affected executable was run, replaced, whitelisted, or bypassed; backend tests and builds were not executed.

### Verification completed

- Targeted Flutter tests for Bible retrieval, AI models, controller behavior, and the gateway client passed: **148 tests**. The gateway URL was a test-only value and the gateway client used a stub HTTP client; this is not live connectivity or end-to-end verification.
- Targeted Dart analysis of the Stage 3 implementation and related tests reported no issues.
- `git diff --check` passed (Git emitted an existing line-ending conversion warning for `eden_ai_screen.dart`).
- Static source review covered the gateway/authentication and persistence paths, incognito behavior, AI modes, retrieval provenance checks, and ownership/RLS migration definitions. No live Supabase policy state or external provider behavior was tested.
- The review found raw JWT verification exception objects written to the backend log. Logging was narrowed to a structured error category and exception name, and a focused regression test was added. That backend test remains unexecuted due to the Defender block.

### Not verified

- Backend Vitest suites, TypeScript build/type-check, and production-start configuration.
- Live authenticated gateway/provider generation, provider failure/cancellation, full stream completion, and Research citation correctness.
- Deployed Supabase authentication, authorization, RLS, persistence, research finalization, and cross-user isolation.
- Aramaic/original-language coverage beyond the existing local targeted retrieval tests; model factuality and citation entailment.
- Full application/widget suite, concurrent/load behavior, multi-replica limits, memory/resource use, and current latency/TTFT benchmarks.

No latency, scalability, live AI quality, or production-security claim is made from source inspection or stubbed Flutter tests. Process-local concurrency/rate limits do not establish distributed limits. No production database or external production service was accessed.

### Production readiness gates

| Gate | Status | Evidence |
| --- | --- | --- |
| A — Backend | **BLOCKED** | Backend tests and build were not run because Defender detections remain unresolved. |
| B — Flutter | **PASS (targeted scope)** | 148 targeted Flutter tests and targeted Dart analysis passed; full app/widget coverage was not run. |
| C — AI and retrieval | **BLOCKED** | Local retrieval tests passed, but live mode quality, end-to-end original-language provenance, and Research citation verification remain outstanding. |
| D — Persistence | **BLOCKED** | Persistence and research finalization were reviewed statically only; backend/live fault-path verification remains outstanding. |
| E — Security | **BLOCKED** | Authentication/ownership/RLS code was reviewed statically; the focused safe-logging test and live RLS/isolation verification remain outstanding. |
| F — Performance and resilience | **BLOCKED** | No live streaming, cancellation, concurrency, load, or latency measurements were obtained; backend execution remains blocked. |

**Stage 5 is not complete. Eden AI has not passed all critical production-readiness gates and is not approved for production release.** Before reconsidering release, resolve the security detection through normal Defender procedures, run backend tests and build/type-check, verify live or isolated provider and persistence fault paths without production credentials, complete Scripture/original-language and citation acceptance, perform security/isolation checks, and record controlled performance/resilience measurements. Stage 5 does not authorize deployment; obtain separate explicit authorization before any deployment activity.

## Final V1 Closure — Practical Usability

**Status: READY FOR V1 WITH KNOWN LIMITATIONS**
**Scope:** Practical first-release usability, not production certification. This closure ends further development-phase expansion; it does not erase the historical verification gaps recorded above or authorize deployment.

### Completed and accepted for V1

- **Ask:** Ordinary requests can use the direct answer path without unnecessary investigation setup. Explicit memory questions and memory-enabled chats retain cross-chat context; current conversation context remains available. Ambiguous follow-ups and requests needing scholarly, doctrinal, or external evidence retain safer routing.
- **Study:** Study requests retain their distinct planning and contextual workflow, including available Strong's, interlinear, compact Greek/Hebrew lexical, morphology-code, and cross-reference context. Missing optional saved context or unavailable retrieval does not by itself prevent generation of an explanation.
- **Research:** Research retains investigation progression, source gathering, review, persistence, and resume behavior. Answers can state evidence and retrieval limitations; the implementation does not establish exhaustive source coverage or guarantee scholarly citation quality.
- **Scripture and follow-ups:** KJV remains the default, explicit translation selection is preserved, and supplied passage context can support relevant answers and follow-ups. Missing evidence does not silently become verified evidence or automatically prevent a useful response.
- **Delivery and failures:** Existing conversation history and persistence paths remain in place. Streamed text is retained when a provider stream fails after yielding usable text and is marked incomplete; empty output and other failures remain visible with retry available. Optional context retrieval failures are logged and generation continues where possible.

These are implementation-level capabilities, not a guarantee that every model response is accurate, that every follow-up is resolved correctly, or that every upstream provider request succeeds.

### Accepted limitations for later improvement

- Model answers vary in quality. Research source availability, traceable citations, and independent scholarly review are not comprehensive.
- Original-language assets are useful but incomplete: some Strong identifiers remain unresolved, dedicated decoded morphology and lexicon detail are absent, and controlled Aramaic coverage is unavailable.
- Backend Scripture checks validate the structure and consistency of client-supplied evidence metadata; they do not authenticate the underlying Bible records. Client `verified` and `locally_verified` values are not proof of backend authentication. Backend-authenticated evidence remains separate work.
- No end-to-end latency or time-to-first-token target has been measured. Current local evidence does not justify a speed or scalability claim.
- Provider availability and credentials remain an operational dependency. A prior private local provider request returned HTTP 401; the active deployed credentials and runtime model were not verified here. A successful provider-authentication smoke check is still needed in the intended release environment. If that environment has the same authorization failure, generated answers will not be available there.

### Verification and machine limits

- The focused Flutter controller suite was executed and passed: **37 tests**. It covers the controller behavior, including optional Study-context failure, ordinary Ask memory retrieval, streaming completion, cancellation, and retry behavior.
- Dart formatting completed for the changed controller and screen files. `git diff --check` passed; Git reported only its line-ending conversion warning for `eden_ai_screen.dart`.
- During earlier V1 work, the backend TypeScript production build, focused changed-test-file type checks, and compiled manual Ask gateway assertions completed successfully. They were not rerun for this closure.
- Backend Vitest was **not run**, as explicitly excluded; the previously reported Windows Defender `esbuild.exe` detection was not bypassed or modified. The full Flutter suite and a completed Flutter analyzer run are not available as evidence for this closure; the earlier analyzer attempt stalled.
- No live authenticated provider, deployed gateway, Supabase persistence/RLS, full multi-mode end-to-end run, or production latency measurement was performed. Historical live-provider and production-readiness gaps above remain unverified.

### Final readiness decision

**READY FOR V1 WITH KNOWN LIMITATIONS** for a practical, controlled first release, provided the target environment has valid provider credentials and a successful basic generation smoke check. No outstanding code defect was identified in this closure that makes Ask, Study, or Research fundamentally unusable. The prior Stage 5 production-certification status remains distinct: live backend, security/isolation, provider, and performance acceptance have not been established, so this status is not a claim of production certification.
