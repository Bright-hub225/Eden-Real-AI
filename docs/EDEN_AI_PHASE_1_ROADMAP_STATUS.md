# Eden AI Phase 1 Roadmap Status

## Final status

**BLOCKED — implementation exists, remote deployment verification is the remaining external gate.**

Ask, Study, and Research share request, evidence, review, and persistence interfaces. Phase 1G implementation includes hierarchical synthesis, provider pagination metadata, targeted answer correction, and a Supabase-backed durable worker. Formal acceptance remains blocked until migration `202612190001` is deployed and remote RLS/provider behavior is verified.

## Phase status

- Phase 1A–1F: substantial implementation exists locally; historical and current verification is mixed.
- Phase 1G: persisted investigation/checkpoints, explicit Resume, review-gap correction, pagination metadata, hierarchy construction, contradiction records, and durable Supabase job leases exist. Live remote deployment is not established.
- Phase 1H: document extraction metadata, explicit retry semantics, contradiction records, and review-gap retrieval exist. Production compilation passes; backend tests are blocked by Windows security preventing Vitest's bundled esbuild executable from launching. Full Flutter analysis exits 1 with 12 info-only findings; five focused Flutter regression suites pass (122 tests).
- Phase 2: **not authorized by this acceptance result; do not begin implementation.**

## Verification snapshot

| Area | Status |
|---|---|
| Backend TypeScript compile | Pass — Node v24.24.0, `tsc -p tsconfig.json`, exit 0 |
| Backend tests | Blocked — esbuild executable denied by Windows security; 0 tests collected |
| Focused Flutter regressions | Pass — 122 tests across context, model, controller, conversation repository, and research trail |
| Full Flutter analysis | Fail — exit 1, 12 info-level brace-style findings, no errors/warnings |
| Updated Flutter context-builder analysis | Pass — no issues |
| Supabase remote migrations | BLOCKED — project linked, migration `202612190001` is absent from remote history; no deployment performed |
| Live provider behavior | Unknown — no live provider call was made |

## Phase 1G final implementation snapshot

- A Supabase-backed `research_investigation_jobs` worker contract is implemented in migration `202612190001`, with atomic service-role claiming, leases, heartbeats, retries, cancellation, and completion RPCs.
- `InvestigationWorker` runs from the production backend entry point, processes persisted checkpoints, merges evidence idempotently, renews leases, and requeues remaining actions.
- Normal HTTP disconnect and timeout interruption now enqueue durable continuation after the interruption is checkpointed.
- The Flutter chat now renders the actual research-trail panel and preserves Resume as an explicit user action.
- Stable offset traversal and duplicate detection are implemented for provider search pages.
- Answer-review claim, quote, deficiency, and review-output parser ceilings were removed or materially raised to the evidence-ledger/provider limit.
- Hierarchical synthesis now has evidence, source-finding, topic, cross-topic, and final nodes with parent/evidence/source references.
- Direct factual, historical-account, missing-context, unsupported, unresolved, textual, chronological, and interpretive contradiction categories are represented.
- Pending, running, paused, interrupted, blocked, failed, completed, partially completed, and waiting states are part of the investigation model and Flutter presentation.
- A native Node/TypeScript harness passed production-module checks for hierarchy, checkpoint round-trip, pagination, text extraction, contradiction classification, and review parsing.
- The full Vitest suite remains blocked by the quarantined esbuild executable.
- Remote Phase 1G migration deployment is not established.

## Stable interfaces and current boundaries

- Flutter `EdenAiRequest`, `EdenAiContextItem`, `EdenAiGateway`, and controller state.
- Node gateway request parsing, NDJSON streaming, source retrieval, review, and persistence boundaries.
- Shared `InvestigationState`, evidence, findings, actions, contradictions, stages, and versioned checkpoint state.
- Supabase `research_sessions`, `research_events`, `research_investigation_items`, and checkpoint CAS RPC definitions (remote deployment unknown).
- Resume is an explicit user-triggered continuation of a saved checkpoint; a Supabase-backed worker implementation exists locally but its migration deployment remains blocked.
- Retrieval has search/Extract and section records, but not a verified resumable hierarchy of source-to-section-to-group synthesis.
- Product-level Flutter item/query allocations and backend review/correction limits remain. A provider window or API result cap is not evidence that the full investigation is complete.

## Phase 2 boundary

## Phase 2A update

Phase 2A semantic intelligence is partially implemented and locally verified. It adds deterministic intent classification, follow-up resolution, ambiguity preservation, passage/entity targets, adaptive depth, semantic source ranking, and intent-aware answer-review payloads. Live provider semantic quality and model-assisted planning remain not verified.

Do not begin Phase 2B, 2C, or 2D.
