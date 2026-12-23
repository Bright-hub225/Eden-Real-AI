# Eden AI Phase 1G — Progressive Investigation

## Phase 1H closure update

- Added provider-page pagination metadata and stable offset traversal for supported Tavily search pages.
- Removed the former answer-review claim, quote, deficiency, and review-output ceilings.
- Added a production hierarchical synthesis builder for evidence, source findings, topics, cross-topic synthesis, and final synthesis checkpoints.
- Added structured contradiction kinds for direct factual conflicts, historical accounts, missing context, unsupported claims, unresolved disagreements, and existing interpretive/textual categories.
- Added pending/running/paused status types while preserving interrupted, blocked, failed, completed, and partial states.
- The native Node.js harness now exercises production compiled modules for hierarchy, checkpoints, contradiction classification, pagination, text extraction, and answer-review parsing.

### Durable worker implementation

- `research_investigation_jobs` persists queued, running, retry, completed, failed, and cancelled work.
- Service-role RPCs claim one job atomically with `FOR UPDATE SKIP LOCKED`, acquire a bounded lease, renew it with heartbeats, retry after bounded backoff, and prevent completion by a worker without its lease ownership.
- `InvestigationWorker` loads the latest owner-checked checkpoint, processes the next pending action, merges evidence by stable identity, renews its lease, rebuilds hierarchy checkpoints, and requeues remaining work.
- Normal HTTP timeout and client disconnect paths enqueue continuation after interruption; the HTTP request no longer silently abandons Research state.
- Deployment of migration `202612190001` is required before live worker RPCs are available.

## Final implementation status

**Phase 1G: BLOCKED.** The durable worker and all local implementation gates have been added, but formal acceptance is blocked because migration `202612190001` is not recorded on the linked remote project and live RLS/provider verification remains unauthorized or unavailable.

- Added persisted `synthesis` records to `InvestigationState`, supporting section, group, and final hierarchy nodes linked to evidence and parent summaries.
- Added synthesis round-trip and interrupted-state tests, although Vitest execution is blocked in this Windows environment.
- Review-gap retrieval now runs an answer revision using the expanded evidence ledger before reassessment.
- Added conservative contradiction classifier kinds for translation, textual readings, theology, chronology, complementarity, and insufficient evidence.
- Removed the former 20-claim review parser ceiling and the Flutter 10,000-character evidence normalization classification.

## Status

**Partial foundation implemented; Phase 1G acceptance is not met.** This report describes the code currently in the repository. It does not claim unbounded research, autonomous continuation, exhaustive coverage, or the completion of every requested capability.

## Pre-implementation audit

The audit was performed against the working tree before Phase 1G edits. The branch was `main`. The worktree already contained extensive staged, unstaged, and untracked changes, including changes to the Phase 1C–1F files; those changes were preserved.

- **Request understanding:** Flutter supplies a preliminary interpretation; the backend derives an authoritative interpretation and a bounded task plan in [`orchestration.ts`](../server/src/orchestration.ts). Request understanding identifies intent, subject, domains, evidence needs, constraints, passages, ambiguities, and depth. Its lists are parsed with fixed limits.
- **Conversation continuity:** Flutter constructs conversation state and retains saved conversation messages. The request serializer and backend parser no longer truncate message history by count or per-message length. This does not mean every message reaches each model operation: planning still assembles a bounded context from recent messages, and infrastructure request-size limits remain.
- **Evidence contract:** [`eden_ai_models.dart`](../lib/features/eden_ai/domain/eden_ai_models.dart), [`eden_ai_evidence_normalizer.dart`](../lib/features/eden_ai/domain/eden_ai_evidence_normalizer.dart), and [`request.ts`](../server/src/request.ts) represent provenance, retrieval method/status, verification, completeness, limitations, evaluation, and conflicts. The envelope preserves important distinctions but its list parsers also truncate lists.
- **Evidence evaluation:** [`eden_ai_evidence_evaluator.dart`](../lib/features/eden_ai/domain/eden_ai_evidence_evaluator.dart) computes relevance/provenance/verification/completeness/quality/temporal metadata, deduplicates conservatively, and identifies a limited set of potential conflicts. Scores are not truth assessments. Context assembly retains the existing input order rather than selecting by score; ranking is therefore mainly metadata, not a general evidence-selection policy.
- **Retrieval and selection:** Flutter’s [`ai_context_builder.dart`](../lib/features/eden_ai/domain/ai_context_builder.dart) still uses bounded retrieval plans, a 16,000-character aggregate and 10,000-character per-item context limit, and bounded local retrieval calls. Backend [`source_retrieval.ts`](../server/src/source_retrieval.ts) now executes planned queries without a product-level query-count ceiling and requests 20 results per Tavily call, the provider’s documented maximum. The provider result parser retains at most 20 records and excerpts are capped at 5,000 characters; this is search-result retrieval, not full-document examination. Planning output, prompt fields, answer-review claims/quotes/deficiencies, and many context assembly paths remain bounded. [`index.ts`](../server/src/index.ts) has no fixed workflow-call or search-round count, but retains a five-minute request deadline. The HTTP body limit remains.
- **Provider inputs:** [`request.ts`](../server/src/request.ts) builds provider prompts from context assembled for that operation, not the entire research archive. Active prior findings and provenance labels can be rehydrated into later prompts; stored source text is not presented as current evidence. Planner, reviewer, and context-selection limits mean this is not yet a complete progressive archive paging and hierarchical-synthesis implementation.
- **Persistence:** Flutter stores conversations/messages locally and syncs conversations to Supabase. The backend already persists `research_sessions` and append-only `research_events`, but before this phase it had no investigation checkpoint, revision, or investigation item store. A generated answer marked a research session completed.

## Implemented architecture

### Stable scope and persistence

- Each non-incognito research request creates a distinct Supabase `research_sessions` identity. A continuation must supply the saved investigation ID; the backend verifies the session owner and conversation association before loading its checkpoint and uses the persisted original question as the objective. The Flutter screen currently surfaces the latest active investigation for a conversation, rather than a selector for all active investigations.
- Migration [`202612090001_eden_ai_progressive_investigations.sql`](../supabase/migrations/202612090001_eden_ai_progressive_investigations.sql) adds the conversation association, a JSONB checkpoint and optimistic revision, plus an owner-scoped `research_investigation_items` table with a unique item key.
- The migration’s `save_eden_ai_investigation_checkpoint` function atomically updates the checkpoint and upserts its evidence/finding/stage records. It verifies that the session belongs to the supplied user. Revision conflicts are surfaced instead of overwriting newer progress. Existing conversation and research data is not deleted.
- Incognito requests do not create or persist investigation state.

### Shared investigation lifecycle

[`investigation.ts`](../server/src/investigation.ts) supplies one shared state model for Ask, Study, Research, and Compare. It records the initial question, mode, structured interpretation, objectives, dimensions, evidence, findings, disagreements, unresolved questions, stages, status, and completion rationale.

Each gateway request against an investigation creates a stage. The current pipeline checkpoints after request understanding, retrieval, action planning/execution, evidence selection/examination, and answer review. The state model itself does not impose a stage or evidence count, but database row limits, provider contexts, request timeouts, and retrieval calls remain real constraints.

For eligible Research requests, deep Study requests, and evidence-seeking Ask requests, the gateway repeatedly calls the existing structured task planner to request the single best next research action. Each action records an objective, question, search query, relevant entity/passage, evidence category, rationale, related finding IDs, expected contribution, timestamps, attempted stages, and a status (`pending`, `executing`, `completed`, `blocked`, or `cancelled`). Stable action IDs make repeated planning idempotent. Actions are checkpointed before execution; continuation currently requeues both `executing` and `blocked` actions, so an unavailable source can be retried without a progress-aware backoff or a distinct durable retry schedule. Newly retrieved sources are merged into the investigation and supplied to the next planning call and final response generation. The loop ends when the planner reports no useful action, produces an already-known action, retrieval is blocked, the request is cancelled, or the existing HTTP workflow deadline expires. There is no fixed total action or cumulative-source count in the gateway loop, but provider output, input assembly, Tavily per-request maximum, and infrastructure limits remain.

On subsequent requests, active prior findings are added to the provider prompt with confidence, evidence IDs, source identity/name, verification status, and completeness. Findings explicitly superseded by later findings remain in durable state but are not presented as active conclusions. The prompt marks this memory as prior intermediate analysis, not source text; it cannot be cited as a current `[S#]` result. Full prior source content is not automatically selected for re-examination in the new request.

The evidence ledger distinguishes:

1. **Discovered/stored:** a record and its content/provenance are added to the checkpoint.
2. **Selected:** the current request’s context/results are marked as supplied to the answer-generation prompt.
3. **Examined:** answer review returned a supported claim with a source quote that exactly matches text supplied in the evidence excerpt. Merely sending evidence to generation or review is not sufficient.
4. **Used for a finding:** the checked quote maps to the evidence ID retained by the finding.

External search records remain marked `retrieved` and `search_snippet`; they are not upgraded to verified or full-text evidence. Distinct excerpts from the same URL are retained separately; exact URL-plus-excerpt retries are deduplicated. Finding revisions retain prior finding IDs when a normalized identical statement is recorded again. A repeated evidence ID with different source identity or content raises an error rather than silently dropping the distinct record.

### Continuation, completion, and user communication

- The explicit Resume action submits the persisted investigation ID. The backend reloads that exact checkpoint, preserves its original objective, adds a stage, and requeues interrupted actions. Provider failures, cancellation, and the gateway deadline have explicit checkpoint statuses; failed investigations are not archived as if complete. Answer generation alone no longer marks the investigation complete.
- Completion considers answer-review delivery status, planned dimensions, unresolved questions, claim support, blocked actions, outstanding actions, and likely material follow-up. If criteria are not met, the state remains partial/awaiting continuation and the answer is labeled preliminary. A no-action planner result is a model assessment, not proof of exhaustive coverage.
- Research-trail events now distinguish action planning, retrieval start, retrieval completion, blocked retrieval, and no further action identified. The Flutter chat displays current status, evidence/finding/unresolved-question counts, and a Resume button wired to the persisted ID. It does not yet show source-level provenance, detailed examination/verification states, competing hypotheses, or a selectable list of older active investigations. “Completed” is emitted only after the backend retrieval operation completes, not when an action is merely planned.
- The model and retrieval work still run synchronously inside each HTTP request. There is no durable worker/queue that continues investigating after the response ends.

## Design rationale and infrastructure

The implementation reuses Supabase and the existing research-session/event path rather than adding a second database or orchestration system. Investigation records are owned by the same user as the existing session and conversation. Optimistic revision checks protect concurrent continuations; item upserts make repeated writes idempotent by `(session_id, item_type, item_key)`.

The checkpoint is stored as a complete JSONB state and item projections are indexed in a separate table. This avoids application-side item truncation, but the state is still subject to PostgreSQL row/storage constraints. The checkpoint save is atomic. Retrieval of a checkpoint is currently one session-row read; the item table is a durable projection, not yet a queryable evidence index for provider context selection.

## Known gaps and unresolved dependencies

The following requirements remain incomplete; therefore this phase is not complete:

1. **Planner judgment is provider-dependent.** It receives the original request, task dimensions, findings, action history, unresolved questions, and retrieved excerpts, but cannot guarantee discovery of every contradiction, unsupported claim, or relevant dimension. Review gaps can produce follow-up retrieval and reassessment in the same HTTP request. The reassessment uses the existing draft and does not regenerate the answer from newly retrieved evidence. Stable action IDs, duplicate detection, and no-new-evidence checks stop repeated work; a provider can still fail or identify no useful action.
2. **Document retrieval is not complete archive paging.** Tavily Extract is called for accessible Research sources, extracted content is split into local section records, and checkpoint metadata is retained. This does not demonstrate provider-side page traversal through every large source, continued retrieval of every search result, or provider-sized paging and re-examination of the durable evidence archive. A quote-checked search snippet remains a checked snippet, not a fully examined document.
3. **Finding and contradiction reassessment is limited.** Exact quote checks constrain which findings are recorded, and superseded findings remain in state. Contradiction categorization is heuristic and commonly records only one claim rather than a verified competing pair. It does not robustly distinguish textual, translation, definitional, terminological, historical-reconstruction, and interpretive disagreements or reassess prior findings across those categories.
4. **Product-level ceilings remain.** Flutter still has fixed evidence-item/query allocations and a `2147483647` default budget sentinel in the mode workflow; removing character checks did not remove these item limits. Backend review parsing and answer correction also have fixed limits. Tavily's 20-result request size and request-body, workflow-duration, provider-context, quota, network, database, and OCR limits are technical constraints, but complete progressive paging across requests is not established. Deadline interruption is checkpointed; the user must explicitly resume later.
5. **No durable background continuation.** The Supabase checkpoint survives the HTTP request and the app can explicitly resume the latest active investigation in a conversation. Research does not continue after a client disconnects or server stops. The UI does not yet expose all historical active investigations for selection.
6. **Research identity is per request, not a full research-workspace selector.** New requests create separate sessions; explicit continuation reuses the given session ID. This avoids overwriting a different investigation, but the current UI surfaces only the most recently updated active session and provides no branch or complete investigation list.
7. **Completion is conservative but heuristic.** It considers review status and available gaps, but cannot prove exhaustive coverage or that all relevant academic, historical, archaeological, or primary sources were examined. “No further useful action” means the planner did not identify another action from supplied context; it is not an exhaustive-search claim.
8. **Mode and request limits remain.** Ask avoids orchestration for ordinary direct questions, while eligible historical/evidence-seeking Ask, deep Study, and Research share the same action and checkpoint machinery. Other Ask/Study requests do not automatically run this planner.
9. **Operational prerequisites:** the migration must be applied to the configured Supabase project. Its deployment status is unknown; no production migration was applied. Node `v24.24.0` was found in the local Copilot runtime and backend TypeScript compilation now passes. Vitest cannot start because Windows security blocks its bundled esbuild executable. Flutter analysis and test outcomes are recorded below.

## Tests and verification

Added backend tests:

- [`investigation.test.ts`](../server/src/investigation.test.ts): multiple stages, no fixed stage-count ceiling in the state model, action idempotency/recovery, evidence identity/provenance preservation, separate selection/examination/support state, deferred evidence retention, honest completion, interruption, checkpoint parsing, and revised findings.
- [`persistence.test.ts`](../server/src/persistence.test.ts): distinct investigation-session insertion, owner-scoped checkpoint loading, atomic checkpoint RPC payload, and stale-revision rejection.
- [`orchestration.test.ts`](../server/src/orchestration.test.ts): structured follow-up action planning.
- [`source_retrieval.test.ts`](../server/src/source_retrieval.test.ts): preserves distinct excerpts from one URL and confirms cumulative merging has no six-source cap.
- [`index.test.ts`](../server/src/index.test.ts): resumed findings/provenance prompt coverage and a gateway integration test that performs initial retrieval, plans and executes an additional archaeological search, checkpoints the added evidence/action, and asks the planner whether another action is warranted.

Added action progress-label and interrupted-investigation resume-control coverage in [`eden_ai_research_trail_test.dart`](../test/widget/eden_ai_research_trail_test.dart). Added a backend test for continuing the saved original objective; the backend suite is not executable in the current environment.

Execution results:

- Five focused Flutter regression suites completed: **122 tests passed**. Full `flutter analyze` executed and exited 1 with 12 info-level brace-style findings in unrelated files and no errors or warnings. Focused analysis of the updated context builder and test reported no issues.
- Backend TypeScript compilation executed under Node `v24.24.0` and exited 0 after fixing compile errors. Targeted Vitest suites collected 0 tests because Windows security blocked the local esbuild executable; tests are **blocked**, not passed.
- The focused regression run does not establish full Ask/Study/Research E2E behavior.
- `git diff --check` completed without whitespace errors. The worktree remains heavily modified and was preserved; no destructive Git operation, commit, push, cleanup, or remote migration was performed.

## Final verification report

- Backend compilation is verified; backend tests, including the resumed-request and successive-action gateway tests, are blocked by the security denial of esbuild. Mock integration tests would not validate live provider behavior even if executed.
- Five focused Flutter regression suites passed (122 tests). Full Flutter analysis returned exit 1 for 12 info-only findings; updated context-builder files pass focused analysis.
- Remote migrations, Supabase RLS/RPC behavior, live provider extraction, and complete Ask/Study/Research integration remain unverified.
- Existing staged, unstaged, and untracked work was preserved. No commit, push, cleanup, reset, or remote database migration was performed.

## Acceptance assessment

This increment adds a structured planner, in-request iterative retrieval, persisted investigation state, explicit Resume, Tavily Extract sections, review-gap retrieval, retry semantics, and typed contradiction records. It does not provide persisted hierarchical synthesis or an autonomous background worker. Fixed item/query allocations remain in Flutter, review-driven retrieval does not rewrite the draft, contradiction classification is incomplete, remote migration state is unknown, and backend tests are blocked. Phase 1G remains **FAIL / not accepted**.

## Migration deployment

Apply migrations [`202612090001_eden_ai_progressive_investigations.sql`](../supabase/migrations/202612090001_eden_ai_progressive_investigations.sql) and [`202612090002_eden_ai_separate_research_sessions.sql`](../supabase/migrations/202612090002_eden_ai_separate_research_sessions.sql). Together they add conversation linkage, versioned JSONB checkpoints, owner-scoped investigation-item storage and an atomic checkpoint RPC, and remove the conversation-level unique index so separate requests can have distinct investigation identities. The second migration is a forward-compatible idempotent index drop for installations that may already have applied the first migration. After linking to the intended project, use the authorized workflow (for example, `supabase migration list` to inspect, then `supabase db push` to deploy). Deployment status is **unknown**; this task did not connect to or migrate a remote database.
