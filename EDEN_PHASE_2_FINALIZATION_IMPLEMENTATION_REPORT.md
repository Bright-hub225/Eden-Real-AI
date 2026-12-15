# Eden AI Phase 2 Finalization — Implementation Report

## Outcome

Implemented the three requested server-side capabilities on top of the existing Phase 1/Phase 2 architecture:

1. Claim-level evidence review with deterministic source-ID and exact-excerpt integrity checks.
2. A request-aware answer-quality evaluator with one bounded correction and one re-review.
3. Explicit runtime execution policies for Ask, Study, Research, and Word Study.

The answer is buffered until review completes so unsupported source markers and review stages cannot be exposed as completed output prematurely. Existing NDJSON event names and the Flutter token/completion contract remain compatible. This report does **not** certify Phase 2 release readiness: Vitest execution remains blocked by Windows Defender, and live provider/search integration remains unverified.

## Implementation details

### Claim-to-source verification

Added [answer_review.ts](./server/src/answer_review.ts) with a bounded evidence ledger, typed claim records, typed evaluation dimensions, structured reviewer prompts, strict response parsing, and exact excerpt checks.

- Request-provided context is assigned `C#` identifiers and labeled as request-supplied; client `verified` flags are not treated as server authentication.
- External excerpts retain their retrieved `S#` identifiers and source metadata.
- A `supported`, `partially_supported`, or `contradicted` judgment is retained only when its referenced ID exists and an exact quote is a substring of that evidence excerpt. Unknown IDs, mismatched evidence associations, and absent quotes cannot produce a supported result.
- Direct quotations, references, interpretation, theological inference, historical, academic, factual, and writing claims have distinct categories.
- Exact quote integrity is deterministic; semantic entailment remains a bounded model judgment, not a formal proof. The implementation does not claim source independence or source completeness.
- Unsupported or contradictory material claims can trigger a concrete correction. Unmatched `[S#]` markers trigger correction and are removed if still unmatched; the final stream and persistence never present them as valid citations.
- If review is invalid or unavailable, the answer can still be delivered, but evidence-sensitive answers carry a limitation notice and review metadata remains `unavailable`.

### Substantial-answer quality evaluator

The same bounded reviewer evaluates intent satisfaction, completeness, relevance, accuracy, evidence quality, instruction compliance, clarity, depth, uncertainty handling, and mode compliance as applicable. It receives the actual question, mode, depth, classified deliverable/audience/style, available evidence, and draft. Its prompt expressly permits concise complete answers and rejects length/headings as substitutes for substance.

- Review output is validated against typed dimensions, statuses, field limits, and required intent/completeness coverage.
- A concrete deficiency and corrective action are required before the evaluator's retry flag can cause a retry. Unsupported/contradicted evidence claims independently qualify for a single attempt to remove or qualify them.
- Correction output is capped at 20,000 characters; review output is capped at 12,000 characters. There can be no more than one correction and one re-review.
- The provider-call budget reserves generation, review, correction, re-review, and any required planning/gap-analysis calls. The workflow also has a five-minute deadline; each provider call retains its existing 120-second timeout.
- If review or correction fails, the system retains the best available answer and reports the limitation instead of fabricating a pass.

### Distinct four-mode execution

[orchestration.ts](./server/src/orchestration.ts) now produces typed runtime decisions in addition to prompt guidance. The gateway executes those decisions and emits mode-specific progress only after the corresponding request/context/source decision has occurred.

- **Ask:** direct response unless the question or supplied context warrants evidence.
- **Study:** evaluates supplied context separately and uses a contextual teaching completion criterion.
- **Research:** non-writing research requests always invoke task planning and evidence retrieval; complex investigations may perform the existing bounded gap-directed follow-up. Ordinary writing/editing avoids external search unless the request is evidence-seeking.
- **Word Study:** distinguishes lexical requests from passage summaries and writing/editing. Lexical evidence is required only for lexical requests; this server reports supplied database records but does not replace the real packaged Bible database or fabricate missing lexical data.
- All four modes share the same source-aware answer review. Runtime progress differentiates direct/contextual/evidence/lexical paths without claiming retrieval that did not occur.

### Citation persistence and restoration

- Corrected `SupabasePersistence.saveCitation` to use the checked-in migration's `ai_citations` columns: `message_id`, `user_id`, `source_type`, `source_label`, `content`, and `reference`. The obsolete `conversation_id`, `citation_type`, `source`, and `metadata` insert fields were removed.
- Newly persisted citations are limited to exact excerpts linked to supported or partially supported claims. Incognito requests remain non-persistent; edited-turn writes continue using the existing atomic replacement operation.
- Stored answer bundles retain retrieved excerpts and bounded review status/claim-source links. The Flutter source-bundle decoder restores those fields while remaining compatible with existing V1 bundles. These are review records, not user-facing numerical scores or authenticated Bible-database attestations.

## Changed files

- [server/src/answer_review.ts](./server/src/answer_review.ts)
- [server/src/answer_review.test.ts](./server/src/answer_review.test.ts)
- [server/src/index.ts](./server/src/index.ts)
- [server/src/index.test.ts](./server/src/index.test.ts)
- [server/src/orchestration.ts](./server/src/orchestration.ts)
- [server/src/orchestration.test.ts](./server/src/orchestration.test.ts)
- [server/src/persistence.ts](./server/src/persistence.ts)
- [server/src/persistence.test.ts](./server/src/persistence.test.ts)
- [lib/features/eden_ai/domain/eden_ai_sources.dart](./lib/features/eden_ai/domain/eden_ai_sources.dart)
- [test/unit/eden_ai_models_test.dart](./test/unit/eden_ai_models_test.dart)

No Bible asset, translation policy, authentication, navigation, database migration, dependency version, or deployment behavior was changed.

## Remaining limitations

- The semantic portion of claim support and answer completeness is evaluated by the configured provider, not a separate independent oracle. Deterministic checks establish that evidence IDs and quoted text exist in the request's evidence set, not that a quote logically entails every part of a claim.
- Request-supplied Bible/database excerpts cannot be independently authenticated by this gateway. They are labeled as supplied evidence.
- Publisher metadata is passed to the reviewer, but source authority and independence are not independently certified. Duplicate URLs are deduplicated by the existing retrieval layer; syndication relationships are not inferred.
- New Vitest cases are not runtime-verified because Defender blocks the installed esbuild executable. No security bypass, exclusion, reinstall, or replacement binary was attempted.
- No live credentials/configuration were present; no real provider, Tavily, or Supabase call was made.

See the [final acceptance matrix](./EDEN_PHASE_2_FINAL_ACCEPTANCE_MATRIX.md) and [final validation report](./EDEN_PHASE_2_FINAL_VALIDATION_REPORT.md) for per-gate evidence.
