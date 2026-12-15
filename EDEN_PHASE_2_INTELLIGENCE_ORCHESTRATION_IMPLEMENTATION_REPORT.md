# Eden AI Phase 2 — Intelligence Orchestration Implementation Report

## Executive status

**Phase 2 is partially implemented, not complete.** The required pre-change architecture assessment was completed first. A bounded server-side planning foundation and a multi-stage Research path are now in the worktree. Flutter regression tests and analysis pass. The backend TypeScript tests could not be run because Node/npm are unavailable in this environment, so the new server implementation must not be treated as release-verified.

The assessment is documented in [EDEN_PHASE_2_ARCHITECTURE_ASSESSMENT.md](./EDEN_PHASE_2_ARCHITECTURE_ASSESSMENT.md). No public request fields, migrations, dependencies, credentials, or provider-specific API features were added.

## Implementation matrix

| Requirement | Status | Implementation and remaining limit |
|---|---|---|
| Current baseline and Phase 1 verification before code changes | **PASS** | Architecture, dirty worktree, provider, retrieval, streaming, persistence, database, and focused tests were inspected and recorded before application changes. |
| Typed shared task understanding | **PARTIAL** | Complex requests receive a bounded plain-chat planning call with validated task category, objective, subject, deliverable, audience, style, evidence needs, current-information flag, subquestions, and search queries. Malformed output and provider failure use an explicit deterministic fallback. Short tasks avoid this call. |
| Complexity-sensitive execution and budgets | **PARTIAL** | A deterministic complexity gate preserves a one-call path for direct requests. Complex Ask/Study/Word Study requests allow at most two provider calls; complex Research allows at most three. Research search is limited to two rounds and three queries total; retrieval remains bounded to six unique sources. Tokenizer-based/context-window budgeting is not implemented. |
| Ask workflow | **PARTIAL** | Ask retains its universal conversational prompt and history. Complex requests can use task planning; current-information retrieval can be selected by the planner as well as existing triggers. No live factual-quality evaluation or dedicated Ask executor is verified. |
| Study workflow | **PARTIAL** | Study retains the existing selected-translation/local-context path and educational/biblical prompt. Complex requests can use task planning and optional external retrieval. There is no separate lesson-outline generation or completeness evaluator. |
| Research workflow | **PARTIAL** | Complex Research can plan subquestions/searches, retrieve initial evidence, ask one bounded evidence-gap question, run at most one follow-up query, merge/deduplicate results, renumber source markers, disclose partial coverage or planning fallback, and synthesize the answer. Source authority/independence scoring and claim-to-source entailment verification are not implemented. |
| Word Study workflow | **PARTIAL** | The existing Flutter `AIContextBuilder` and packaged SQLite repository remain the source of lexical, morphology, occurrence, and passage evidence; the provider synthesizes only supplied records. This change adds planning for complex requests but does not expand database coverage or add backend database access. A separate read-only audit documents material source-data limitations; retrieval from the local database does not establish independent textual or linguistic accuracy. |
| Universal writing and language work | **PARTIAL** | Existing mode contracts allow writing/editing in any mode; complex writing can be classified into a bounded deliverable/audience/style plan. No dedicated language-preservation or output-format evaluator has been added. |
| Evidence and citation handling | **PARTIAL** | Follow-up source results are deduplicated and assigned stable `[S#]` IDs, and usage is aggregated across internal provider calls. Existing marker-to-ID checks still happen after answer tokens stream and do not verify whether a source supports a cited claim. |
| Streaming, cancellation, continuity, persistence | **PARTIAL** | The endpoint, request schema, authentication, conversation history, persistence behavior, and token/completed/error NDJSON contract are unchanged by inspection. Internal stages emit progress events, use the existing heartbeat, and share request cancellation; backend cancellation/persistence behavior for the new stages remains untested. |
| Translation and database integrity | **PASS** | No implicit translation default, Bible database replacement, schema migration, or local retrieval substitution was introduced. |
| Requirement-by-requirement quality rubric and live model evaluation | **UNVERIFIED** | No authorized provider/search credentials or live deployment model were used. A deterministic 0–5 response-quality evaluation has not been run. |

## Changed implementation

- [server/src/orchestration.ts](./server/src/orchestration.ts) adds typed task/workflow plans, mode-specific planning guidance for all four modes, a complexity gate, bounded task-planning and Research gap-planning calls, output validation, deterministic fallback, and provider/search execution budgets.
- [server/src/index.ts](./server/src/index.ts) integrates planning, optional retrieval selected by the plan, one bounded Research follow-up, cancellation-aware progress, and aggregate usage for planning, follow-up, and final generation.
- [server/src/source_retrieval.ts](./server/src/source_retrieval.ts) accepts validated planned queries, bounds query lengths/counts, and merges follow-up results without duplicate URLs or stale source IDs.
- [server/src/request.ts](./server/src/request.ts) supplies validated classification metadata to the final prompt without promoting free-form planner text to system instructions; it also clarifies that retrieved text is untrusted evidence.
- The existing Research progress panel maps the new planning and follow-up stages to user-facing text.
- Focused server tests were added in `server/src/orchestration.test.ts`, `server/src/index.test.ts`, `server/src/source_retrieval.test.ts`, and `server/src/request.test.ts`.

Planner and gap-planner requests use the existing OpenAI-compatible streaming adapter and ordinary chat messages. They do not assume JSON mode, tool calling, model-specific parameters, or a particular NVIDIA/Nemotron capability. The planner’s free-form fields are validated and bounded; final prompt metadata includes only normalized classifications, evidence labels, flags, and complexity—not free-form planner text.

## Bible-data quality boundary

The separate [read-only Biblical Data Integrity and Scholarly Accuracy Audit](./EDEN_PHASE_2_BIBLICAL_DATA_INTEGRITY_AND_SCHOLARLY_ACCURACY_AUDIT.md) reports important limitations in the packaged research data: Hebrew contextual glosses are absent from the audited exact-token layer; Aramaic records are not cleanly distinguished from Hebrew; some morphology/key representations need care; and some stored word alignments are structurally present but not independently verified. These findings mean that database-backed retrieval must not be described as proof of scholarly accuracy or complete lexical coverage. The audit also reports a Greek `strong_entry` key mismatch based on an exact-string code path; the current worktree’s `_loadStrongDetails` uses numeric normalization for standard identifiers, so that code-level finding appears stale for this source version. A production-asset integration assertion now checks that a Greek Strong detail record is returned. It verifies retrieval behavior only, not the lexicographical accuracy of that record. No Bible database was modified.

## Verification

| Check | Result |
|---|---|
| Focused Flutter AI/controller/model/study-context/Bible repository/research-trail tests | **116 passed before the additional Strong-detail assertion** |
| Production-asset Greek Strong-detail assertion | **Passed** in the focused interlinear repository integration test; G25 details and a nonempty definition were returned |
| `flutter analyze` | **Passed — no issues found** |
| Focused research progress widget test | **Passed** |
| `git diff --check` | **Passed**; only existing LF/CRLF working-copy warnings were reported |
| Backend Vitest/TypeScript tests | **Not run** — the test command cannot start because `node` is not available; VS Code test discovery found no matching backend tests |
| Live provider/Tavily verification | **Not run** |

The server tests exercise direct one-call behavior, complex planning, fallback, call/search budgets, Research follow-up retrieval, deduplication, and source-marker renumbering, but their results remain unverified until run with the repository’s supported Node `>=20` runtime.

## Remaining work and release risks

1. Run backend Vitest and TypeScript build with Node `>=20`; fix any compiler or test failures before deployment.
2. Complete mode-specific execution/completion evaluators for Ask, Study, and Word Study rather than treating shared final generation plus mode contracts as sufficient.
3. Add source-quality notes only where retrieved metadata supports them; do not infer scholarly authority or source independence from a URL alone.
4. Implement and evaluate claim-to-source verification before final answer tokens are streamed, or explicitly retain the current post-stream marker-only status.
5. Add token-aware provider budgets only after the deployed model’s tokenizer and supported request limits are verified.
6. Run the required deterministic 0–5 evaluation fixtures and separately conduct authorized live-provider/search evaluation.

The worktree was already substantially dirty before this task. Existing work was preserved; no reset, cleanup, migration, dependency installation, or destructive Git operation was performed.
