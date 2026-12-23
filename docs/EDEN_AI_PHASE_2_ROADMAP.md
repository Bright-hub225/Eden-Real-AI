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
