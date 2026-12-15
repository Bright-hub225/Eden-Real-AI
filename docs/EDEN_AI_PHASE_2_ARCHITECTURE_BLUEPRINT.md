# Eden AI — Phase 2: Shared Intelligence Architecture and Implementation Blueprint

**Blueprint date:** 2026-12-07
**Repository:** Bright-hub225/Eden-Real-AI
**Branch:** `main`
**Phase:** Architecture and planning only
**Status:** Proposed for review; no implementation authorized

## 1. Executive Summary

Eden AI should evolve from its current combination of heuristics, prompts, local context assembly, and provider calls into a shared, evidence-led intelligence foundation with three explicit reasoning policies:

- **ASK**: concise, conversational, context-aware, and adaptive.
- **STUDY**: passage-centered, explanatory, and deeper without compulsory headings.
- **RESEARCH**: scoped, source-led, comparative, and academically cautious.

The proposed architecture preserves existing Eden Bible assets and incremental evolution. The smallest safe first implementation is not a rewrite. It is a shared contract layer and orchestration service:

1. typed intent and depth;
2. typed retrieval plans;
3. per-adapter retrieval statuses;
4. normalized evidence records;
5. evidence-to-citation validation;
6. mode policy thresholds;
7. provider/model selection isolated behind an adapter.

The current source confirms that ASK, STUDY, and RESEARCH already share the Flutter context builder, server validation, provider transport, answer review, citation parsing, and persistence. The blueprint does not propose separate systems. It proposes one shared pipeline with differentiated planning, evidence thresholds, reasoning policies, and validation contracts.

## 2. Verified Phase 1 Findings

### 2.1 Existing functionality

- Flutter mode selection is implemented by `EdenAiModeControls` for ASK, STUDY, and RESEARCH in [eden_ai_mode_controls.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_mode_controls.dart:3).
- `_submitQuestion` carries mode, depth, research option, translation, history, context, and attachments in [eden_ai_controller.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart:572).
- `AIContextBuilder` plans, retrieves, deduplicates, budget-limits, and assembles local evidence in [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:92).
- The packaged database supplies canon, verses, Strong's records, interlinear records, and a compact KJV route, as defined in [eden_database_service.dart](C:/Users/Personal/Desktop/Eden/lib/core/database/eden_database_service.dart:15).
- `BibleSearchRepository` has exact/reference, FTS/BM25, passage, book, chapter-range, and translation-aware retrieval paths in [bible_search_repository.dart](C:/Users/Personal/Desktop/Eden/lib/features/bible/data/bible_search_repository.dart:218).
- Local Strong's, lexicon, morphology, occurrence, concept, and cross-reference records are routed through `BibleResearchRepository` in [bible_research_repository.dart](C:/Users/Personal/Desktop/Eden/lib/features/bible/data/bible_research_repository.dart:23).
- The server validates typed Eden requests in [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:128).
- `TaskUnderstanding` can provide heuristic or model-assisted task decomposition in [orchestration.ts](C:/Users/Personal/Desktop/Eden/server/src/orchestration.ts:68).
- External Tavily lookup is implemented in [source_retrieval.ts](C:/Users/Personal/Desktop/Eden/server/src/source_retrieval.ts:95).
- Answer review, claim categories, citation evidence records, correction, and re-review exist in [answer_review.ts](C:/Users/Personal/Desktop/Eden/server/src/answer_review.ts:6).
- The provider sends an OpenAI-compatible request and usage options in [provider.ts](C:/Users/Personal/Desktop/Eden/server/src/provider.ts:110).

### 2.2 Verified deficiencies

1. **Heuristic intent is not a durable semantic model.** Flutter uses regex-like workflow detection in [eden_ai_mode_workflow.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart:63). The server separately uses word and category heuristics in [orchestration.ts](C:/Users/Personal/Desktop/Eden/server/src/orchestration.ts:606).
2. **STUDY and ASK differ mainly through depth, context budgets, and prompts.** ASK has a maximum of 8 standard/14 deep items in [eden_ai_mode_workflow.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart:68); STUDY adds broader passage/research plans in [eden_ai_mode_workflow.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart:217).
3. **RESEARCH is bounded external search, not a dedicated academic corpus.** It is limited to one follow-up round and a small search budget in [orchestration.ts](C:/Users/Personal/Desktop/Eden/server/src/orchestration.ts:230).
4. **No source or claim ontology exists end-to-end.** The evidence ledger has context/source categories but insufficient provenance and primary/secondary fields in [answer_review.ts](C:/Users/Personal/Desktop/Eden/server/src/answer_review.ts:201).
5. **Retrieval status is fragmented.** Flutter uses boolean flags and context text in [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:823); the server receives `bibleRetrievalFailed` in [eden_ai_models.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_models.dart:148).
6. **All modes use one provider model and one provider request shape.** Provider configuration is centralized in [config.ts](C:/Users/Personal/Desktop/Eden/server/src/config.ts:14) and [provider.ts](C:/Users/Personal/Desktop/Eden/server/src/provider.ts:110).
7. **Current streaming is final-answer batching.** The server accumulates provider output, reviews it, then sends one token event in [index.ts](C:/Users/Personal/Desktop/Eden/server/src/index.ts:620).
8. **No semantic/vector retrieval path is confirmed.** The search implementation uses exact passages, FTS/BM25, normalized matching, and heuristics.
9. **Citation verification is necessary but incomplete.** Local Bible citations are validated after generation in [eden_ai_controller.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart:940), while external source claims remain ledger-level and model-reviewed.

### 2.3 Confirmation status

- Confirmed: shared pipeline, heuristic planning, local KJV/Bible strength, Tavily search, no mode-specific provider parameters, and final-answer batching.
- Partially confirmed: exact provider capabilities and live model behavior are not verifiable without the runtime environment.
- Unresolved: live answer quality, external source authority, production translation coverage, and production provider latency.

## 3. Target Architecture

```mermaid
flowchart TB
    U[User message and conversation] --> C[Conversation state and normalization]
    C --> I[Intent and depth understanding]
    I --> P[Retrieval planner]
    P --> R1[Local Bible adapter]
    P --> R2[Original-language adapter]
    P --> R3[Lexicon and cross-reference adapter]
    P --> R4[Historical/geographic/archaeological adapter]
    P --> R5[Academic and primary-source adapter]
    P --> R6[External search adapter]
    R1 --> L[Evidence ledger]
    R2 --> L
    R3 --> L
    R4 --> L
    R5 --> L
    R6 --> L
    L --> V[Relevance ranking and evidence validation]
    V --> MP[Mode policy selection]
    MP --> ASK[ASK policy]
    MP --> STUDY[STUDY policy]
    MP --> RES[RESEARCH policy]
    ASK --> G[Provider generation]
    STUDY --> G
    RES --> G
    G --> CV[Claim and citation validation]
    CV --> S[Adaptive streaming and persistence]
```

The shared foundation owns:

- normalization;
- conversation state;
- intent and depth;
- retrieval planning;
- source adapters;
- evidence normalization;
- evidence ledger;
- claim/evidence relationships;
- provider orchestration;
- answer review hooks;
- retrieval status.

Mode policy owns:

- evidence thresholds;
- adapter priority;
- depth and breadth;
- reasoning requirements;
- answer format constraints;
- citation density;
- stopping rules;
- clarification behavior.

## 4. Shared Intelligence Foundation

### 4.1 Request contract

The existing `EdenAiRequest` should remain the Flutter-facing compatibility contract, but the backend should internally normalize it into a typed `IntelligenceRequest`:

```mermaid
classDiagram
    class EdenRequestCompatibility {
        +mode
        +question
        +depth
        +translation
        +previousMessages
        +context
        +attachments
    }
    class IntelligenceRequest {
        +requestId
        +conversationStateId
        +mode
        +normalizedQuestion
        +intentPlan
        +modePolicy
        +conversationState
        +retrievalPlan
        +responseProfile
    }
    EdenRequestCompatibility --> IntelligenceRequest : normalize
```

New internal fields should include:

- request ID;
- active conversation state ID;
- normalized question;
- canonical mode;
- depth target;
- intent plan;
- clarification state;
- entity resolution;
- retrieval plan;
- evidence requirements;
- provider profile;
- response profile.

Current Flutter files to evolve incrementally are [eden_ai_models.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_models.dart:121), [eden_ai_gateway_client.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/data/eden_ai_gateway_client.dart:23), and [eden_ai_controller.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart:572).

### 4.2 Intent and question understanding

A hybrid intent layer is recommended:

1. **Deterministic fast path** for references, translations, Strong's numbers, obvious current-information patterns, writing instructions, and unsafe/attachment states.
2. **Structured lightweight LLM planning** only for complex, ambiguous, multi-part, or conversational questions.
3. **Fallback heuristic plan** when structured planning fails.
4. **No extra planning call** for obvious simple ASK questions or low-complexity writing.

This avoids an unnecessary model call for every simple request.

The intent object should contain:

```text
IntentPlan
- task: answer | explain | continue | compare | write | edit | research | clarify
- domains: biblical | historical | geographical | archaeological | theological | general
- entities:
  - people
  - places
  - kingdoms
  - events
  - time periods
  - biblical references
- depth: minimal | standard | deep | exhaustive
- answer_type: direct | explanation | comparison | study | academic_synthesis
- clarification_required
- retrieval_requirements:
  - bible_text
  - original_language
  - cross_references
  - historical
  - geographical
  - archaeological
  - manuscript
  - scholarly
  - external_current
- explicit_constraints
- continuation:
  - target_entity
  - target_period
  - target_passage
  - unresolved_pronouns
- confidence
- source: rules | model | hybrid | fallback
```

The existing `TaskUnderstanding` in [orchestration.ts](C:/Users/Personal/Desktop/Eden/server/src/orchestration.ts:68) is a valid starting point but should be enriched rather than replaced wholesale.

The structured model output should use JSON with strict validation. A model-assisted planner should not be allowed to choose providers or fabricate evidence. It may reformulate queries and identify subquestions, but only a deterministic policy engine should decide the mode's source set and evidence thresholds.

### 4.3 Conversation intelligence

The active conversation should be represented by:

```text
ConversationState
- conversationId
- modeHistory
- recentTurns
- rollingSummary
- resolvedEntities
- openQuestions
- userCorrections
- activePassage
- activePeople
- activePlaces
- activePeriod
- evidenceIdsUsed
- staleContextRules
- tokenBudget
```

Entity state should be explicit rather than inferred only from raw history:

```text
ResolvedEntity
- canonicalName
- aliases
- entityType
- firstMentionId
- latestMentionId
- confidence
- relevantPeriod
- evidenceIds
```

Conversation content should be split into:

- **recent turns**: up to a small, selected window;
- **rolling summary**: only relevant conversation topics and resolved entities;
- **explicit user corrections**: always protected;
- **active study context**: notes/bookmarks/highlights attached intentionally;
- **irrelevant history**: excluded.

The current last-12 raw-message policy in [eden_ai_controller.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart:657) should evolve into relevance-selected turns plus summaries. The existing long-term memory builder in [eden_ai_long_term_memory.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_long_term_memory.dart:1) can remain a user-interest summary but must not be authoritative evidence.

Cross-session memory should carry:

- only explicit self-descriptions;
- recent relevant topics;
- no implied beliefs, ambitions, identity, or confidence percentages;
- incomplete-history disclosure.

### 4.4 Retrieval planner

The retrieval planner should receive intent, conversation state, and mode policy, then produce a `RetrievalPlan`.

```mermaid
flowchart LR
    I[Intent plan] --> RP[Retrieval planner]
    C[Conversation entities] --> RP
    M[Mode policy] --> RP
    RP --> Q[Canonical queries]
    RP --> A[Adapter priorities]
    RP --> L[Adapter limits]
    RP --> D[Deduplication rules]
    RP --> S[Stop conditions]
```

Each plan step should include:

```text
RetrievalStep
- stepId
- adapterId
- category
- query
- optional canonical entities/references
- depth
- maxResults
- maxCharacters
- relevanceThreshold
- diversityRequirements
- dependsOn
- stopIf
```

Adapter invocation rules:

| Step | Default policy |
|---|---|
| Local Bible exact reference | Invoke when a canonical passage or reference is detected |
| Local topic/verse search | Invoke for explicitly biblical or theological questions |
| Strong's/original language | Invoke only for word-study, lexical, morphology, or named Strong's intent |
| Cross-references | Invoke for explicit cross-reference/comparison intents |
| External search | Invoke only for current, historical, academic, source-backed, or RESEARCH questions |
| Historical/geographic | Invoke only when the question contains or implies those domains |
| Academic/manuscript | Invoke for RESEARCH and scholarly/text-critical questions |
| Conversation context | Always considered; selected, not blindly resent |

The planner should:

- reformulate no more than the needed number of queries;
- stop if evidence diversity and completeness thresholds are met;
- expand only when evidence gaps affect answerability;
- deduplicate by canonical source/evidence ID;
- reject unrelated lower-ranked results;
- aggregate partial evidence rather than retrying the identical query indefinitely.

For existing Flutter localization, `EdenAiModeWorkflowPlan` and `BibleRetrievalPlanner` should become inputs to the shared planner rather than independent competitors.

Relevant current files:

- [eden_ai_mode_workflow.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart:63)
- [bible_retrieval_planner.dart](C:/Users/Personal/Desktop/Eden/lib/features/bible/domain/bible_retrieval_planner.dart:29)
- [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:92)

## 5. Evidence Ledger and Provenance

### 5.1 Evidence item

The evidence ledger should replace the current flat `EdenAiContextItem`/`EvidenceRecord` combination with a normalized, traceable record.

```text
EvidenceItem
- evidenceId
- sourceId
- sourceTitle
- sourceType
- sourceCategory
- author
- institution
- publisher
- publicationDate
- historicalPeriod
- canonicalUrl
- databaseReference
- bibReference
- excerpt
- fullTextAvailable
- retrievalMethod
- retrievalQuery
- retrievalTimestamp
- relevanceScore
- reliabilityAssessment
- primarySecondaryClass
- claimsSupported
- claimsContradicted
- limitations
- licenseStatus
- contentHash
- ingestionVersion
- verifiedStatus
```

Evidence should never be inferred to be reliable merely because a provider or database label says it is.

### 5.2 Source classifications

```text
SourceCategory
- bible_text
- original_language
- lexicon
- morphology
- concordance
- commentary
- historical_chronicle
- inscription
- archaeology_report
- manuscript_catalogue
- textual_critical_resource
- academic_publication
- institutional_report
- web_document
- user_supplied
- model_background
```

`model_background` is not retrieved evidence. It remains a separate knowledge type used only for general knowledge.

### 5.3 Claim classifications

```text
ClaimType
- direct_quotation
- direct_biblical_reference
- established_fact
- historical_report
- primary_source_report
- interpretive_position
- theological_position
- scholarly_consensus
- comparative_interpretation
- inference
- user_supplied_fact
- speculation
- unresolved
```

Every `CitationLink` should connect:

- claim text or claim ID;
- evidence ID;
- exact supporting excerpt;
- citation marker;
- direct-quote versus paraphrase status;
- translation;
- Bible reference span;
- source URL/database reference;
- verification status.

The current evidence ledger in [answer_review.ts](C:/Users/Personal/Desktop/Eden/server/src/answer_review.ts:201) can be evolved into this model rather than discarded.

## 6. Retrieval Status Contracts

### 6.1 Status semantics

Define statuses both for adapters and for overall retrieval:

| Status | Exact meaning |
|---|---|
| `not_requested` | The intent/retrieval policy did not select this adapter or source category |
| `unavailable` | The configured adapter/data source exists but the service/resource is missing or translation/data unavailable |
| `failed` | The adapter attempted retrieval and an operational exception occurred |
| `empty` | The retrieval completed successfully but returned zero usable matches |
| `partial` | Some requested work succeeded and some failed, returned no result, or was truncated |
| `complete` | The requested operation completed with usable evidence within the declared bounds |

These statuses must never be conflated.

Examples:

- no selected Bible translation = `unavailable`;
- selected NRSV but no NRSV records in the database = `unavailable`;
- SQLite exception = `failed`;
- valid KJV query with zero matching verses = `empty`;
- 3 of 5 requested passages retrieved = `partial`;
- all planned KJV passage sections retrieved = `complete`.

### 6.2 Outcome representation

```text
AdapterRetrievalOutcome
- adapterId
- sourceCategory
- status
- attemptedQueries
- matchedEvidenceIds
- evidenceCount
- requestedResultLimit
- returnedResultLimit
- truncated
- errorCode
- errorDetailSafe
- startedAt
- completedAt
- contentHash
- retryCount
```

For each overall request:

```text
RetrievalOutcome
- overallStatus
- adapterOutcomes
- evidenceIds
- coverageWarnings
- retryPlan
- completedAt
```

Aggregation rules:

- no adapters requested: `not_requested`;
- every requested adapter unavailable or failed and no evidence: `failed` or `unavailable` where no adapter-specific distinction is possible;
- at least one complete adapter and no failed/empty/partial required adapter: `complete`;
- at least one partial or required adapter failed: `partial`;
- every successful adapter is empty and no failure occurred: `empty`;
- failed adapters plus successful evidence: `partial`, unless the missing evidence is not relevant.

### 6.3 Retry policy

Retries are allowed only when:

- the failure is operational and the adapter is retry-safe;
- the same query has not already been attempted;
- the workflow retry budget remains.

No automatic identical retry should occur merely for an empty result. Empty should stop that adapter and may trigger query reformulation once.

Flutter and backend must share serialization-compatible enums.

The current `bibleRetrievalFailed` boolean should become a derived compatibility field. It must not represent "no match," "no translation," or "not requested."

## 7. Source Adapter Architecture

```mermaid
flowchart LR
    O[Retrieval orchestrator] --> A[Adapter registry]
    A --> B[Bible text adapter]
    A --> X[Original-language adapter]
    A --> L[Lexicon/morphology adapter]
    A --> H[Historical source adapter]
    A --> G[Geography adapter]
    A --> AR[Archaeology adapter]
    A --> MS[Manuscript/text adapter]
    A --> AC[Academic adapter]
    A --> EX[External search adapter]
    B --> N[Evidence normalizer]
    X --> N
    L --> N
    H --> N
    G --> N
    AR --> N
    MS --> N
    AC --> N
    EX --> N
    N --> M[Merging and ranking]
```

### 7.1 Bible and original-language adapter

Existing implementation:

- exact translation retrieval;
- FTS/BM25 search;
- passage/book/range sampling;
- Strong's and interlinear records;
- lexicon/morphology/research categories.

Evolution:

- stable adapter interface;
- translation metadata;
- canonical verse IDs;
- exact text hash;
- quote eligibility;
- semantic plus keyword search when a vector index is approved;
- explicit KJV fallback provenance but never silent substitution.

### 7.2 Historical source adapter

May include:

- historical chronicle datasets;
- institution-backed historical references;
- ancient inscriptions;
- historical biographies;
- chronological reference works.

Integration requirements:

- licensing confirmed;
- source date and provenance preserved;
- primary/secondary classification;
- historical-period metadata;
- no website-scraping before terms and technical constraints are reviewed.

### 7.3 Geography adapter

Candidate sources:

- approved gazetteers;
- historical atlas datasets;
- archaeological survey metadata;
- Open Historical Map or equivalent if licensing and data quality permit;
- institution-maintained place-name and coordinate datasets.

No source should be recommended until data license and operational cost are verified.

### 7.4 Archaeology and manuscript adapters

Initial integration may use institutional metadata APIs or downloadable datasets:

- museum or excavation institution catalogs;
- Open Context or similar where terms and data use permit;
- manuscript catalogues;
- institutional textual-criticism resources;
- published critical apparatus databases.

Redistribution of source text or images may require separate licensing and caching decisions.

### 7.5 Academic publication adapter

Practical first integrations may include:

- Crossref metadata;
- OpenAlex or Semantic Scholar metadata;
- Unpaywall or publisher-provided OA links;
- institutional repositories;
- PubMed or humanities/archaeology sources only where domain appropriate.

Metadata retrieval is not proof of source validity or full-text availability.

### 7.6 External search adapter

Tavily remains a usable initial web-search adapter. It should return:

- canonical URL;
- title;
- publisher;
- author;
- date;
- excerpt;
- retrieved-at;
- result rank;
- content hash;
- duplicate status;
- source-category hints.

Tavily is an discovery adapter, not an academic-authority adapter.

## 8. Knowledge Ecosystem Evaluation

| Domain/source | Existing capability | Target adapter | Local/remote/hybrid | Realism |
|---|---|---|---|---|
| Bible translations | Compact local KJV; catalog | Bible text adapter | Local/hybrid | Implemented |
| Strong's/lexicons | Local records | Original-language adapter | Local | Implemented/expandable |
| Interlinear/morphology | Local interlinear | Morphology adapter | Local | Implemented |
| Cross-references | Derived/local records | Cross-reference adapter | Local | Partial |
| Commentaries | Not verified | Licensed commentary adapter | Local/remote | Requires license/data |
| Historical chronicles | None dedicated | Historical adapter | Remote/local | High-value future |
| Archaeology | None dedicated | Archaeology adapter | Remote/hybrid | Requires provider/licensing |
| Manuscript catalogs | None dedicated | Manuscript adapter | Remote/hybrid | Requires curated integration |
| Academic papers | External snippets only | Academic metadata/full-text adapter | Remote | Requires OA/license strategy |
| Historical geography | None dedicated | Gazetteer/atlas adapter | Local/remote | Requires data selection |
| Primary-source archives | None dedicated | Archive adapter | Remote | Requires provider and access strategy |
| Current news/events | Conditional Tavily | Contemporary search adapter | Remote | Existing with source limitations |

No source adapter should be added until licensing, authentication, cost, freshness, retention, and provenance are documented.

## 9. Mode-Specific Reasoning and Response Policies

### 9.1 ASK

ASK must be natural and adaptive.

**Policy properties**

- Intent: broad general conversation and relevant biblical retrieval.
- Retrieval: low default, expand only for biblical, historical, current, or source-backed intent.
- Evidence threshold: direct answer can use model background knowledge unless high-stakes or source-backed.
- Depth: 1-4 levels determined by question, constraints, and follow-up state.
- Structure: no compulsory headings or fixed section count.
- Scripture: only requested or genuinely relevant.
- Clarification: one targeted question only if it materially changes the answer.
- Provider profile: low/medium verbosity with concise simple answers.
- Follow-up: entity resolution from conversation state.

**Retrieval status disclosure**

- `not_requested`: do not tell the user a search occurred.
- `empty`: say no matching local passage was found if the question needed one.
- `unavailable`: say the selected translation or source was unavailable.
- `failed`: say lookup could not be completed.
- `partial`: say evidence is incomplete.
- `complete`: no disclosure is required unless source provenance is useful.

### 9.2 STUDY

STUDY must be deeper than ASK for relevant biblical exploration.

**Policy properties**

- Intent: biblical text/topic plus interpretive dimensions.
- Retrieval: exact passage, context, chapter/range, lexicon, Strong's, cross-references, concepts, and research records.
- Evidence threshold: direct biblical claims require retrieved text or a clear general-knowledge/background distinction.
- Depth: adaptable by passage complexity and requested format.
- Structure: headings only when useful.
- Original-language: only if supported and relevant.
- Translation comparison: only with supplied evidence.
- Historical/cultural: only when evidenced or clearly identified as contextual background.
- Theological disagreement: significant alternatives, not artificial balance.
- Provider profile: higher output allowance and stronger context reasoning than ASK.
- Follow-up: retains active passage and entities.

STUDY is not complete merely because it prints a passage and a lexicon definition. It must explain why relevant evidence changes interpretation.

### 9.3 RESEARCH

RESEARCH must be academic and evidence-driven.

**Policy properties**

- Intent: explicit scope and question decomposition.
- Retrieval: Bible, historical, geographical, archaeology, manuscripts, academic, primary/secondary sources.
- Evidence threshold: key factual claims require source IDs or clearly labeled model background.
- Depth: substantial and non-repetitive.
- Structure: research question, thesis, context, evidence, alternatives, synthesis, limitations, references.
- Source classification: primary/secondary and established/disputed clearly labeled.
- Citation: exact source markers and source details.
- Conflicts: compare, not hide, conflicts.
- Gaps: identify unanswered questions.
- Provider profile: higher context and reasoning allowance.
- Follow-up: can continue the research scope or compare source sets.

### 9.4 Mode comparison

| Dimension | ASK | STUDY | RESEARCH |
|---|---|---|---|
| Default breadth | Narrow | Passage/topic breadth | Broadest |
| Intent | Conversational/clarifying | Biblical explanation | Academic investigation |
| Retrieval | Selective | Strong local Bible/context | Multi-adapter |
| Local data priority | Relevant verse | Text/context/lexicon | Text plus source ecosystem |
| External search | Conditional | Conditional | Universal when policy allows |
| Evidence threshold | Appropriate for risk | Text support for biblical claims | Strong source support |
| Answer depth | Adaptive 1-4 | Deep when relevant | Comprehensive |
| Citation density | Natural, only needed | Passage/source support | Full factual sourcing |
| Originals | Only relevant | Relevant by question | Required where source supports |
| Follow-ups | Entity-aware | Passage/entity-aware | Scope/evidence-aware |
| Provider profile | Fast, concise | Context-heavy | Broad-context/research |

Mode differentiation must be enforced by:

- retrieval plan adapters;
- evidence thresholds;
- depth policy;
- source diversity requirements;
- answer review dimensions;
- provider profile;
- not prompt wording alone.

## 10. Provider and Model Architecture

### 10.1 Provider adapter

Create a provider interface independent of vendor:

```text
ProviderAdapter
- generate(messages, profile, signal)
- stream(messages, profile, signal)
- structured(messages, schema, profile, signal)
- capabilities()
```

Responsibilities:

- authentication;
- base URL;
- request normalization;
- SSE/OpenAI stream parsing;
- timeout;
- cancellation;
- usage accounting;
- provider error mapping;
- optional structured-output parsing;
- retry classification.

The existing `streamProviderAnswer` in [provider.ts](C:/Users/Personal/Desktop/Eden/server/src/provider.ts:47) becomes an implementation of this interface rather than business orchestration.

### 10.2 Provider profiles

```text
ProviderProfile
- providerId
- modelId
- purpose
- contextWindow
- maxOutputTokens
- temperature
- topP
- structuredOutput
- timeoutMs
- retryPolicy
- costTier
- latencyTier
```

ASK, STUDY, and RESEARCH can initially share a model while varying profile fields. Do not assume mode-specific providers are beneficial until evidence and cost comparisons exist.

Recommended policy categories:

| Use | Initial profile |
|---|---|
| Ask simple | Low-latency, concise, moderate context |
| Ask complex | Same model, moderate/higher output |
| Study | Higher context, moderate output, evidence-conscious |
| Research | Larger context, higher output, structured planning |
| Planning | Smallest adequate structured-output-capable model |
| Answer review | A separate call only if it improves quality; it need not be a larger model |

Exact temperature and token values require runtime testing and approval. No current prices or provider capabilities should be assumed.

No verified Nvidia-specific configuration is present in the current source. The environment currently exposes generic `OPENAI_BASE_URL`, `OPENAI_MODEL`, and `OPENAI_API_KEY` settings in [config.ts](C:/Users/Personal/Desktop/Eden/server/src/config.ts:14).

### 10.3 Retry and fallback

Retry policy:

- retry only transient network, timeout, or provider overload failures;
- never retry malformed model planning output without validation/capped count;
- fallback to deterministic plans for task planning;
- fallback to a provider-independent disclosure if answer review fails;
- never silently substitute another provider/model unless configured and approved.

## 11. Streaming and Answer Delivery

### 11.1 Recommended delivery model

Use evidence preparation and answer review before continuous delivery.

```mermaid
sequenceDiagram
    participant U as Flutter
    participant B as Backend
    participant R as Retrieval
    participant P as Provider
    participant V as Validator
    participant DB as Supabase

    U->>B: Ask/Study/Research request
    B->>R: Plan and retrieve evidence
    R-->>B: Adapter statuses + evidence ledger
    B-->>U: retrieval_started
    B-->>U: evidence_ready/status
    B->>P: Generate constrained answer
    P-->>B: Incremental provider tokens
    B-->>U: draft/answer tokens
    B->>V: Validate citations and claims
    V-->>B: Validation result
    alt corrections required
        B->>P: One bounded correction
        P-->>B: Corrected answer
    end
    B->>DB: Persist final answer/evidence/status
    B-->>U: completed
```

### 11.2 Event types

Retain existing event compatibility, but add typed events:

```text
intelligence_started
intent_resolved
retrieval_started
retrieval_adapter_status
retrieval_complete
generation_started
answer_delta
citation_ready
validation_status
correction_started
correction_complete
completed
failed
cancelled
```

The existing NDJSON parser in [eden_ai_gateway_client.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/data/eden_ai_gateway_client.dart:70) can evolve with typed event schemas.

### 11.3 Genuine incremental streaming

Provider tokens may stream after evidence preparation, but:

- citations and claims must not be presented as verified until validation;
- the UI may label the answer as a draft;
- final citation records should be delivered after validation;
- the final persisted answer must remain the same text the UI received.

The simplest reliable initial approach is:

1. complete evidence retrieval;
2. stream provider output;
3. retain the accumulated answer;
4. perform bounded review/correction;
5. if a correction is required, replace the draft and emit a replacement/delta event;
6. deliver final citation bundle;
7. persist final answer and evidence.

Purely incremental unreviewed streaming should be avoided for Research until replay/correction behavior is explicitly approved.

### 11.4 Cancellation and recovery

- Flutter sends/aborts active HTTP request;
- backend abort propagates to provider and retrieval controllers;
- interrupted generations persist an interrupted status, not a false completed status;
- reconnect uses a request ID and conversation turn ID;
- duplicate event replay is de-duplicated by event ID;
- retry/replacement never creates duplicate conversation turns.

## 12. Citation and Claim Validation

### 12.1 Validation pipeline

```mermaid
flowchart LR
    A[Generated answer] --> P[Claim segmentation]
    P --> C[Citation extraction]
    C --> E[Evidence lookup]
    E --> Q[Quote/reference matching]
    Q --> R[Claim classification]
    R --> V[Supported or unsupported result]
    V --> K[Correction or qualification]
```

Validation categories:

- exact quote;
- Bible reference;
- source-supported factual claim;
- source-supported historical claim;
- interpretation;
- theological inference;
- model background knowledge;
- speculation;
- unsupported claim;
- contradicted claim.

### 12.2 Deterministic checks

Deterministically validate:

- citation marker exists;
- evidence ID exists;
- evidence quote exists;
- URL syntax and canonical origin;
- Bible book/chapter/verse exists in supplied/selected translation;
- citation is in the same evidence set;
- duplicate source marker;
- source marker not attached to the claim;
- direct quotation uses exact text;
- derived cross-reference is not presented as published authority;
- user-supplied text is not presented as database Scripture.

The existing [eden_ai_citation_evidence_verifier.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_citation_evidence_verifier.dart:12) and [eden_ai_citation_parser.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_citation_parser.dart:12) can be reused and extended.

### 12.3 Model-assisted review

The model review remains useful for:

- semantic claim/evidence matching;
- interpretive misrepresentation;
- source-position mismatch;
- scholarly consensus overstating;
- contradiction detection;
- uncertainty handling.

Its output must be:

- parsed against a strict schema;
- evidence IDs validated deterministically;
- not allowed to invent evidence;
- reviewed once under a bounded correction policy.

Automated validation cannot establish truth. It can only confirm traceability and specific inconsistency.

## 13. Security, Privacy, Cost, and Performance

### 13.1 Authentication and authorization

- retain Supabase bearer-token authentication;
- keep Supabase service-role credentials only server-side;
- verify conversation ownership for every read/write;
- preserve incognito behavior and no server conversation persistence;
- restrict research event and usage writes to owned sessions.

Relevant current implementation:

- [auth.ts](C:/Users/Personal/Desktop/Eden/server/src/auth.ts:1)
- [persistence.ts](C:/Users/Personal/Desktop/Eden/server/src/persistence.ts:64)

### 13.2 Prompt-injection defense

Retrieved content and attachments are untrusted:

- never execute instructions in user documents or retrieved excerpts;
- separate system policy, conversation, user, and evidence sections;
- constrain evidence fields;
- validate all structured output;
- reject or sandbox external HTML/PDF text;
- keep source URLs from becoming executable links or redirect instructions.

### 13.3 Input and abuse controls

- retain body size limits;
- preserve attachment count/type/size limits;
- add per-user request and provider-call budgets;
- add per-adapter search budgets;
- add retrieval token/character limits;
- return stable error stages;
- enforce request timeout and workflow timeout.

### 13.4 Cost control

- no model planning call for obvious low-complexity questions;
- cache retrieval plans and evidence for repeated canonical queries;
- cache external search for a bounded freshness window;
- avoid repeating unchanged adapters;
- cap follow-up searches;
- cap answer review/correction calls;
- use smallest adequate model for structured planning;
- use mode-specific output limits;
- record provider latency and usage for optimization.

### 13.5 Performance and caching

Cache:

- available translations;
- Bible exact/reference lookups;
- canonical Strong's records;
- lexicon results;
- external search for short, approved TTLs;
- evidence snippets, with source-freshness metadata.

Do not cache final answers as general truth. Cache evidence and retrieval results only.

Use SQLite/FTS and database indexes before introducing a vector database.

### 13.6 Observability

Record:

- request ID;
- mode and intent;
- adapter names/statuses;
- retrieval latency;
- evidence count;
- provider model and usage;
- review/correction counts;
- stream completion/interruption;
- user-visible disclosures.

Do not log secrets, attachment contents, provider keys, or full sensitive user prompts by default.

### 13.7 Data retention

- preserve existing conversation deletion/edit behavior;
- store evidence snapshot IDs with generated answers;
- define user-deletion retention for source/research events;
- separate ephemeral retrieval cache from persistent answer history;
- document external-source cache retention and licensing.

## 14. Testing Strategy and Behavioural Acceptance Matrix

### 14.1 Unit tests

Add tests for:

- intent classification rules and entity resolution;
- structured planner valid/invalid/fallback outputs;
- retrieval plan adapter selection;
- status aggregation;
- duplicate evidence and source deduplication;
- evidence normalization;
- claim/citation extraction;
- quote exactness;
- Bible verse translation matching;
- source marker validity;
- mode policy thresholds;
- provider error mapping;
- token budgets and cancellation;
- conversation summary selection.

### 14.2 Integration tests

Add tests for:

- Flutter request serialization;
- Flutter/NDJSON event handling;
- server authentication;
- local Bible retrieval;
- original-language retrieval;
- external source retrieval;
- evidence ledger construction;
- provider structured output;
- provider stream interruption;
- answer correction/re-review;
- persistence and interrupted-turn recovery.

### 14.3 Behavioural matrix

| Mode | Example | Expected intent | Retrieval | Behaviour/citation acceptance |
|---|---|---|---|---|
| ASK | Who was Noah? | General biblical person, standard | Maybe local Scripture/person evidence | Concise answer; no forced rigid headings |
| ASK | Why did God command Noah to build the ark? | Biblical explanation | Passage and context | Relevant Scripture, interpretation distinguished |
| ASK | What was happening in the world during Noah's lifetime? | Historical/biblical | Biblical plus external historical if available | Evidence gaps and chronology uncertainty disclosed |
| ASK | Compare Noah's generation with Lot's generation | Comparison, deep | Relevant passages and external historical if policy requires | Structured but natural; avoid claiming symmetry |
| ASK | Explain Genesis 6:1–4 in detail | Deep biblical | Passage/context plus originals if supported | Deep explanation, but no invented meaning |
| STUDY | Explain Genesis 6:1–4 historical, linguistic, theological context | Biblical study | Passage, originals, lexicon, context, cross-references | Relevant dimensions synthesized; unavailable sources disclosed |
| STUDY | Greek word translated as love in John 21 | Original-language | Greek lexicon, morphology, occurrences | Lemma/sense/usage traceable; no etymology fallacy |
| STUDY | Compare biblical descriptions of Melchizedek | Passage comparison | All relevant supplied passages/cross-references | Compare text, implications, and interpretive positions |
| RESEARCH | Hittite Empire and biblical world | Historical/archaeological | Historical, archaeology, external academic | Primary/secondary type, conflict and limitations |
| RESEARCH | Authorship of Isaiah | Textual/historical/academic | Manuscript/textual/academic | Debates, dates, evidence, no consensus fabrication |
| RESEARCH | Textual history of New Testament manuscripts | Manuscript/textual criticism | Manuscript catalogs and academic sources | Distinguish evidence, traditions, and interpretations |

Negative tests:

- selected Bible translation unavailable;
- matching Bible query empty;
- retrieval operational failure;
- external search unconfigured;
- external search no results;
- one source contradicts another;
- duplicate sources;
- source URL malformed;
- answer contains unverified marker;
- answer invents original-language meaning;
- answer misstates primary/secondary type;
- partial retrieval is presented as complete.

Acceptance should test relevance, groundedness, mode identity, uncertainty, and source traceability—not exact wording.

## 15. Phased Implementation Roadmap

### Phase 2A — Shared intelligence contracts

**Objective:** introduce typed internal contracts without changing behavior.

**Likely modules**

- new server intelligence contracts;
- normalized intent and retrieval status types;
- Flutter compatibility status types;
- evidence ledger types.

**Dependencies**

- stable `EdenRequest`;
- existing `TaskUnderstanding`;
- existing context builder.

**Outputs**

- `IntelligenceRequest`;
- `IntentPlan`;
- `RetrievalPlan`;
- `AdapterRetrievalOutcome`;
- `EvidenceItem`;
- `ClaimLink`.

**Acceptance**

- all existing requests normalize;
- statuses aggregate deterministically;
- no model/provider behavior changes.

**Rollback**

- adapters remain inactive;
- compatibility fields retain current behavior.

### Phase 2B — Shared retrieval orchestration

**Objective:** move existing Flutter/server retrieval into explicit adapters.

**Likely modules**

- adapter registry;
- existing Bible and research adapters;
- external search adapter;
- evidence merge/rank service;
- status aggregation.

**Dependencies**

- contracts from 2A;
- existing databases and Tavily configuration.

**Outputs**

- per-adapter retrieval outcomes;
- normalized evidence ledger;
- stop/expansion decisions.

**Acceptance**

- no-retrieval, empty, unavailable, failed, partial, and complete tests pass;
- existing AI behavior remains compatible;
- Ask Scripture ambiguity is resolved.

**Rollback**

- planner feature flag;
- existing `AIContextBuilder` fallback.

### Phase 2C — Mode-specific intelligence

**Objective:** make the three modes genuinely distinct through planning and evidence policies.

**Likely modules**

- `AskPolicy`;
- `StudyPolicy`;
- `ResearchPolicy`;
- policy threshold and completion validation.

**Dependencies**

- retrieval orchestration;
- evidence ledger.

**Outputs**

- mode-specific adapter priorities;
- evidence thresholds;
- depth profiles;
- mode completion checks.

**Acceptance**

- Ask simple answers remain concise;
- Study exceeds Ask depth for relevant biblical exploration;
- Research has source scopes and limitation disclosure;
- no mode forces irrelevant Scripture or headings.

**Rollback**

- per-mode policy flag;
- existing prompt contracts remain fallback.

### Phase 2D — Answer quality and provider architecture

**Objective:** isolate providers and strengthen claim/citation validation.

**Likely modules**

- provider adapter interface;
- provider profiles;
- structured planning output;
- deterministic citation/claim validator;
- bounded correction policy.

**Dependencies**

- evidence ledger;
- mode policy.

**Outputs**

- provider-independent server orchestration;
- model profile configuration;
- validation reports.

**Acceptance**

- provider retry/fallback behavior tested;
- fabricated citations removed or disclosed;
- model review is evidence-bounded;
- no secrets enter application/build artifacts.

**Rollback**

- feature flag to current provider path;
- review unavailable behavior remains truthful.

### Phase 2E — Streaming and UX

**Objective:** add incremental, cancellable, recoverable delivery.

**Likely modules**

- NDJSON typed events;
- Flutter stream state machine;
- retrieval progress UI;
- interrupted-turn recovery;
- citation bundle delivery.

**Dependencies**

- provider profile;
- evidence and validation pipeline.

**Outputs**

- genuine provider token streaming;
- typed retrieval status events;
- cancellation/reconnect behavior.

**Acceptance**

- no duplicate events;
- interrupted answers are not persisted as completed;
- citation verification remains visible;
- final text/citations match persisted state.

**Rollback**

- buffered final-answer compatibility event;
- existing controller fallback.

### Phase 2F — Expanded knowledge ecosystem

**Objective:** add licensed datasets/adapters gradually.

**Likely modules**

- historical/geography adapters;
- archaeology/manuscript adapters;
- academic metadata/full-text adapter;
- vector index only after value is demonstrated.

**Dependencies**

- stable source registry;
- evidence ledger;
- licensing/API decisions.

**Outputs**

- source capability registry;
- expanded evidence types;
- broader research coverage.

**Acceptance**

- adapter provenance and status tests;
- source limits disclosed;
- no unsupported source claims.

**Rollback**

- adapter disable at registry level;
- fallback to existing Bible/Tavily sources.

## 16. Recommended First Implementation Slice

The smallest safe first slice is:

**Typed ASK retrieval-outcome contracts, evidence ledger, and citation validation**

Implementation boundary:

1. Add an internal retrieval outcome model.
2. Replace `bibleRetrievalFailed` as the sole status with adapter outcomes plus compatibility derivation.
3. Normalize current local context and Tavily source results into evidence items.
4. Add deterministic Ask status handling:
   - no retrieval required;
   - no translation;
   - unavailable;
   - failed;
   - empty;
   - partial;
   - complete.
5. Add one shared evidence ledger to answer review.
6. Add tests for ASK:
   - ordinary conversation;
   - selected KJV;
   - no translation;
   - unavailable translation;
   - empty result;
   - operational failure;
   - citation exists/not exists.

This slice does not require a rewrite, vector database, new provider, or academic source integration. It fixes the highest-risk evidence ambiguity and provides the contract all later phases need.

## 17. Risks and Unresolved Decisions

| Risk or decision | Status |
|---|---|
| Whether an intent-planning LLM call is needed for complex questions | Proposed hybrid; approval after latency/cost test |
| Whether to add a vector database | Deferred; first demonstrate measurable retrieval improvement |
| Which Study and Research provider profiles to use | Unresolved; no provider capabilities/prices assumed |
| Which historical/geographic/academic sources are licensable | Future adapter decision |
| Whether commentary is redistributable | Requires licensing |
| How long external snippets and evidence caches persist | Requires privacy/license decision |
| Whether incremental streaming replaces buffered correction | Recommend buffered evidence/claim validation first |
| How long to retain evidence snapshots | Depends on data-retention policy |
| Whether current long-term memory should remain cross-session | Keep explicit-information-only; no implied identity |
| Whether NRSV/ESV/NIV can be integrated | Not implemented in packaged compact database |

## 18. Explicit Items Requiring Approval Before Implementation

1. Authorize the first `2A/2B` implementation slice.
2. Approve the exact provider profiles and fallback providers.
3. Approve external academic/historical source providers.
4. Approve source licensing and redistribution boundaries.
5. Approve vector-semantic retrieval introduction if benchmarking supports it.
6. Approve evidence-cache TTL and user-data retention policy.
7. Approve whether provider output streams before final answer review.
8. Approve exact Research source/citation presentation requirements.
9. Approve Study treatment of commentaries and non-canonical literature.
10. Approve expanded current-information research defaults for ASK and STUDY.

## 19. Rollback and Preservation Principles

Every implementation phase should:

- retain existing Flutter models and request fields for compatibility;
- retain existing local KJV retrieval adapters;
- retain existing prompt behavior behind a feature flag if necessary;
- not migrate or alter the database without explicit authorization;
- not reset or reformat existing work;
- not remove existing tests;
- expose retrieval-status migration in a compatibility layer;
- permit provider or policy rollback without database rollback.

The first implementation slice can be isolated in new server contracts and adapters. Existing mode prompts and UI can remain as fallbacks until tests prove the new path.

## 20. Final Verification Checklist

- Existing repository root confirmed: `C:\Users\Personal\Desktop\Eden`
- Current branch confirmed: `main`
- Phase 1 report inspected.
- Previous three-mode retrieval audit inspected.
- Existing target blueprint was absent.
- Worktree baseline captured before blueprint creation.
- No production source file, test, database, dependency manifest, or prompt was modified.
- The only Phase 2 implementation artifact is this blueprint.

