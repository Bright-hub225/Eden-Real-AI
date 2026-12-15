# Eden AI Phase 1 Roadmap Status

## Final status

**FAIL — Phase 1 is not ready for Phase 2.**

Ask, Study, and Research share request, evidence, review, and persistence interfaces. The Phase 1 foundation is not accepted: hierarchical synthesis is absent, progressive archive paging and evidence selection still have product limits, review retrieval does not rewrite the draft, contradiction classification is incomplete, and backend tests and remote migration state are unavailable.

## Phase status

- Phase 1A–1F: substantial implementation exists locally; historical and current verification is mixed.
- Phase 1G: persisted investigation/checkpoint model, explicit user-triggered Resume, follow-up actions, and review-gap retrieval exist, but no hierarchical synthesis or complete no-limits evidence paging.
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
