# Eden AI Phase 1 Roadmap Status

## Final status

**FAIL — Phase 1G is not accepted and Phase 2 remains prohibited.**

Ask, Study, and Research share request, evidence, review, and persistence interfaces. The Phase 1 foundation is not accepted: hierarchical synthesis is absent, progressive archive paging and evidence selection still have product limits, review retrieval does not rewrite the draft, contradiction classification is incomplete, and backend tests and remote migration state are unavailable.

## Phase status

- Phase 1A–1F: substantial implementation exists locally; historical and current verification is mixed.
- Phase 1G: persisted investigation/checkpoint model, explicit Resume, review-gap retrieval, pagination metadata, hierarchy construction, and contradiction records exist, but autonomous continuation and remote migration verification remain incomplete.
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
| Supabase remote migrations | Unknown — CLI/project/auth unavailable; no deployment attempted |
| Live provider behavior | Unknown — no live provider call was made |

## Phase 1G final implementation snapshot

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
- Resume is an explicit user-triggered continuation of a saved checkpoint; there is no durable background worker.
- Retrieval has search/Extract and section records, but not a verified resumable hierarchy of source-to-section-to-group synthesis.
- Product-level Flutter item/query allocations and backend review/correction limits remain. A provider window or API result cap is not evidence that the full investigation is complete.

## Phase 2 boundary

Do not treat this foundation as accepted or start Phase 2. First implement and test hierarchical, provenance-preserving synthesis; progressive retrieval/pagination without arbitrary product ceilings; answer revision after review-driven retrieval; complete contradiction assessment; and interruption/retry/ownership behavior. Then execute backend tests in an approved environment, verify full Flutter analysis, and establish the intended Supabase migration state before issuing a new acceptance verdict.
