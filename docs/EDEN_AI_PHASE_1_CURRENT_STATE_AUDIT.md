# Eden AI — Phase 1: Comprehensive Current-State Intelligence Audit

**Audit date:** 2026-12-07
**Repository:** Bright-hub225/Eden-Real-AI
**Branch:** `main`
**Audit type:** Read-only source and test audit
**Target report:** `docs/EDEN_AI_PHASE_1_CURRENT_STATE_AUDIT.md`

## 1. Executive Summary

Eden AI has a real multi-layer implementation, but the three public modes are only partially distinct. ASK, STUDY, and RESEARCH share the same Flutter context builder, server request parser, provider transport, answer-review loop, citation parser/verifier, and Supabase persistence infrastructure. They differ through heuristic retrieval plans, mode-specific prompt contracts, depth settings, and some strategy/research-budget rules.

The existing implementation is strongest at:

- translation-aware local Bible retrieval;
- bounded, reference-aware Scripture context;
- local Strong's, lexicon, occurrence, concept, cross-reference, and whole-book/chapter sampling;
- conversational history and edit/retry persistence;
- external search through Tavily for eligible questions;
- post-generation evidence review and removal of unmatched external markers;
- citation verification against supplied local Scripture context.

The implementation is weakest at:

- semantic intent understanding, which is predominantly heuristic;
- knowledge breadth beyond the packaged database and Tavily snippets;
- primary/secondary source classification and scholarly-source synthesis;
- geographic, archaeological, manuscript, and historical-document retrieval;
- adaptive provider parameters, since every mode uses the same model and the same provider body;
- true streaming, since the server generates the complete answer in memory and sends it as one token event;
- preserving separate streaming and final response structures, since the same final answer is persisted and rendered.

The mandatory ASK scripture issue is not caused by a fixed `Answer / Scripture / Brief Explanation` backend template. No implementation string constructs that exact structure. The current ASK prompt explicitly forbids a Scripture section or fixed template for ordinary questions, and the answer-review guidance likewise forbids requiring Scripture for simple/direct answers. The observed result is more likely one or more interacting behaviors: conditional or empty retrieval, translation mismatch/unavailability, a model-generated heading or section, context-budget truncation, and separate Flutter citation rendering. The strongest confirmed root-cause candidates are inappropriate retrieval/translation status interpretation and over-reliance on model output because the backend does not post-process or validate the prose structure.

## 2. Audit Scope and Methodology

This audit inspected the current working copies, not only committed `HEAD`, because the repository contains substantial staged and unstaged work.

The trace followed:

1. Flutter mode selection and submission.
2. Controller history/context assembly.
3. Local workflow planning.
4. Local Bible and research retrieval.
5. Request serialization.
6. Server request validation and orchestration.
7. Provider request and streaming.
8. Answer review/correction.
9. External search.
10. Citation verification and persistence.
11. Flutter rendering and replay.

Prior audit reports were reviewed as historical evidence, then current source, tests, and working-tree behavior were used to confirm or qualify their claims.

## 3. Repository Baseline and Preservation Record

### 3.1 Baseline

- Confirmed repository root: `C:\Users\Personal\Desktop\Eden`
- Current branch: `main`
- Tracking: `main...origin/main`
- The existing Phase 1 report target was absent.
- Existing audit already exists: `docs/EDEN_AI_THREE_MODE_RETRIEVAL_INTELLIGENCE_AUDIT.md`
- Existing staged, unstaged, and untracked work was preserved; no reset, clean, checkout, restore, commit, or stage operation was performed.

The working tree has extensive mixed modifications. The Eden AI, server, database, documentation, test, and application UI areas are already modified or newly added. The prior three-mode audit is itself untracked and was used as existing evidence.

The audit did not alter `.gitignore`, `.vscode/launch.json`, source files, tests, databases, prompts, package manifests, or generated artifacts.

### 3.2 Existing diffs inspected

The baseline showed:

- unstaged modifications to `.gitignore` and `.vscode/launch.json`;
- staged additions and modifications across Eden AI and server implementation;
- mixed staged/unstaged modifications across Eden AI context, controller, gateway, workflow, and server files;
- a large existing staged and unstaged documentation set;
- an untracked local configuration directory and an untracked Eden AI audit report;
- no deletion of existing source or report files.

Existing work was not overwritten. The only new file created for this assignment is the requested audit report.

## 4. Existing Architecture Overview

The practical architecture is:

```text
Flutter EdenAiScreen
  -> EdenAiController
  -> EdenAiModeWorkflowPlanner
  -> AIContextBuilder
  -> Local SQLite Bible/research repositories
  -> EdenAiRequest serialization
  -> EdenAiGatewayClient NDJSON HTTP
  -> Node server request/auth/config orchestration
  -> optional Tavily retrieval
  -> OpenAI-compatible provider
  -> answer review/correction/re-review
  -> Supabase persistence
  -> Flutter stream rendering and citation verification
```

The architecture has shared evidence orchestration, but mode-specific behavior is split across:

- Flutter workflow heuristics;
- Flutter retrieval data sources;
- server mode contracts;
- server task planning;
- server answer-review rules;
- external-search eligibility;
- provider call budgeting.

This is not a shared explicit intent-and-depth state machine. It is a collection of heuristics and prompt policies operating in parallel.

## 5. Flutter Execution Architecture

### 5.1 Screen and mode controls

The screen collects the user's prompt and attachment and submits it to the controller. Evidence: [eden_ai_screen.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_screen.dart:348), [eden_ai_screen.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_screen.dart:350).

The public mode controls expose ASK, STUDY, and RESEARCH. Evidence: [eden_ai_mode_controls.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_mode_controls.dart:3), [eden_ai_mode_controls.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_mode_controls.dart:11).

COMPARE remains an internal enum despite not being one of the three public requested controls. Evidence: [eden_ai_models.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_models.dart:6), [eden_ai_mode_controls.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_mode_controls.dart:5).

### 5.2 Controller submission

`EdenAiChatController._submitQuestion`:

- chooses mode, research option, and depth;
- creates temporary user and streaming assistant messages;
- limits completed conversation history to 12 Eden AI messages;
- gathers memory and study context;
- calls `AIContextBuilder.build`;
- streams gateway events;
- appends token text;
- resolves citations and persists completed answers.

Evidence: [eden_ai_controller.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart:572), [eden_ai_controller.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart:657), [eden_ai_controller.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart:670), [eden_ai_controller.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart:720).

The selected translation is serialized in `_submitQuestion` as `diagramRequest ? 'KJV' : state.translation`. Evidence: [eden_ai_controller.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart:684), [eden_ai_controller.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart:685).

An explicit translation in the question overrides the selected translation during local resolution. Evidence: [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:916), [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:938).

### 5.3 Request model

`EdenAiRequest` carries mode, research option, depth, question, translation, conversation/history, context, retrieval-failure flags, attachments, and replacement-turn metadata. Evidence: [eden_ai_models.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_models.dart:121), [eden_ai_models.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_models.dart:160).

Translation and retrieval flags are included only when present/true. Evidence: [eden_ai_models.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_models.dart:160), [eden_ai_models.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_models.dart:164).

### 5.4 Context and retrieval

`AIContextBuilder.build`:

- resolves the selected or explicit translation;
- creates a mode plan;
- includes bounded existing context;
- executes Scripture/research lookups;
- merges and deduplicates evidence;
- enforces 16,000-character and 10,000-character item limits;
- emits retrieval coverage status;
- returns a provider-ready request.

Evidence: [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:92), [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:96), [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:755), [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:848).

The evidence-item limits are constants at [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:10), [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:11).

### 5.5 Gateway and Flutter rendering

`EdenAiGatewayClient` sends authenticated JSON through a configured gateway URL and parses NDJSON events. Evidence: [eden_ai_gateway_client.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/data/eden_ai_gateway_client.dart:23), [eden_ai_gateway_client.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/data/eden_ai_gateway_client.dart:54), [eden_ai_gateway_client.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/data/eden_ai_gateway_client.dart:70).

The controller appends token text directly to the assistant message. It does not assemble or validate separate answer, scripture, or explanation sections. Evidence: [eden_ai_controller.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart:738), [eden_ai_controller.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart:742).

Flutter rendering is plain Markdown-style bold parsing; there is no fixed Ask answer-template parser. Evidence: [eden_ai_markdown.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_markdown.dart:3), [eden_ai_screen.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_screen.dart:1236).

Flutter independently renders verified citations under the heading `Scriptures to read`. Evidence: [eden_ai_screen.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_screen.dart:1265), [eden_ai_screen.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_screen.dart:1278).

## 6. Backend Execution Architecture

### 6.1 Request validation

`parseEdenRequest` validates:

- question length and mode;
- research option/depth;
- conversation replacement metadata;
- retrieval flags;
- translation;
- previous-message and context limits;
- attachment count and size;
- extracted-document constraints.

Evidence: [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:128), [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:150), [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:411).

The server accepts a 12,000-character question, 12 history items, 16 context items, and an aggregate 100 KB context size. Evidence: [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:120), [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:128).

### 6.2 Authentication and orchestration

The backend verifies Supabase tokens and resolves/creates an Eden AI conversation before generation. Evidence: [auth.ts](C:/Users/Personal/Desktop/Eden/server/src/auth.ts:1), [persistence.ts](C:/Users/Personal/Desktop/Eden/server/src/persistence.ts:64).

The backend creates a deterministic/model-assisted workflow plan, executes source lookup, builds provider messages, generates, reviews, corrects, re-reviews, persists, and streams completion. Evidence: [index.ts](C:/Users/Personal/Desktop/Eden/server/src/index.ts:393), [index.ts](C:/Users/Personal/Desktop/Eden/server/src/index.ts:415), [index.ts](C:/Users/Personal/Desktop/Eden/server/src/index.ts:520), [index.ts](C:/Users/Personal/Desktop/Eden/server/src/index.ts:620).

### 6.3 Provider

The provider is OpenAI-compatible and sends only `model`, `messages`, `stream: true`, and usage inclusion. Evidence: [provider.ts](C:/Users/Personal/Desktop/Eden/server/src/provider.ts:110), [provider.ts](C:/Users/Personal/Desktop/Eden/server/src/provider.ts:115).

No temperature, top-p, max-tokens, stop, seed, or mode-specific provider parameters are sent. Evidence: [provider.ts](C:/Users/Personal/Desktop/Eden/server/src/provider.ts:115).

Provider timeout is 300 seconds in the current implementation, with provider-stream [DONE] validation and malformed-SSE handling. Evidence: [provider.ts](C:/Users/Personal/Desktop/Eden/server/src/provider.ts:1), [provider.ts](C:/Users/Personal/Desktop/Eden/server/src/provider.ts:135).

### 6.4 Answer review

After generation, the server:

1. builds a local evidence ledger;
2. removes unmatched `[S#]` markers after correction;
3. checks Ask format constraints;
4. checks Research reference requirements;
5. runs answer review;
6. performs at most one correction and re-review.

Evidence: [index.ts](C:/Users/Personal/Desktop/Eden/server/src/index.ts:415), [index.ts](C:/Users/Personal/Desktop/Eden/server/src/index.ts:418), [index.ts](C:/Users/Personal/Desktop/Eden/server/src/index.ts:470).

Review/correction guidance is mode-aware but the correction prompt cannot add evidence that was not supplied. Evidence: [answer_review.ts](C:/Users/Personal/Desktop/Eden/server/src/answer_review.ts:228), [answer_review.ts](C:/Users/Personal/Desktop/Eden/server/src/answer_review.ts:491).

## 7. Ask Execution-Flow Diagram

```text
User prompt
  -> EdenAiScreen._submit()
  -> EdenAiChatController._submitQuestion()
  -> 12-message history + memory + notes/bookmarks/highlights
  -> EdenAiModeWorkflowPlanner.plan()
  -> heuristic intent:
       biblical / lexical / mixed / historical / current / general / unknown
  -> ASK conditional retrieval:
       - skip writing-without-evidence
       - skip casual/general questions
       - retrieve for explicit/strong biblical signal
       - at most 8 standard / 14 deep planned items
       - resolved selected or explicit translation
  -> AIContextBuilder retrieves local Scripture/research
  -> 16-item / 16,000-character context assembly
  -> EdenAiRequest with mode=ask, depth, translation, history, context
  -> server validation
  -> ASK task understanding and direct retrieval strategy
  -> optional conditional external search
  -> provider generation
  -> answer review / optional correction / re-review
  -> one final answer token event
  -> Flutter appends text
  -> local citation parser/verifier
  -> Supabase persistence
  -> Markdown and separate "Scriptures to read" rendering
```

Key evidence:

- ASK depth and conditions: [eden_ai_mode_workflow.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart:63), [eden_ai_mode_workflow.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart:68), [eden_ai_mode_workflow.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart:115).
- ASK query: [eden_ai_mode_workflow.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart:206).
- ASK prompt: [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:65), [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:496).

## 8. Study Execution-Flow Diagram

```text
User prompt
  -> mode=study
  -> selected depth defaults to deep unless concise request
  -> passage-aware/contextual Flutter plan
  -> exact passage, topic, chapter/book-range, local research, lexical
  -> 16-item / 16,000-character evidence budget
  -> server Study mode contract
  -> contextual task planning if complex
  -> external search if evidence/current/historical patterns qualify
  -> provider generation
  -> Study-specific answer review
  -> optional correction/re-review
  -> final answer and local/optional external citations
  -> persistence and rendering
```

Key evidence:

- Study default depth: [eden_ai_mode_workflow.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart:68).
- Study query expansion: [eden_ai_mode_workflow.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart:217).
- Study server contract: [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:73).
- Study review guidance: [answer_review.ts](C:/Users/Personal/Desktop/Eden/server/src/answer_review.ts:238).

## 9. Research Execution-Flow Diagram

```text
User prompt
  -> mode=research
  -> research operation: compare / cross_reference / theme_analysis
  -> deep default unless concise
  -> passage, local lexicon, Strong's, concept, cross-reference, book/range plans
  -> external Tavily search for all Research questions
  -> up to five bounded search queries / six final sources
  -> optional model-assisted task planning
  -> optional gap-analysis follow-up for deep/complex questions
  -> provider generation
  -> Research-specific reference/evidence review
  -> optional correction/re-review
  -> citation/source bundle
  -> Supabase persistence
  -> Flutter answer and source/citation rendering
```

Key evidence:

- Research workflow: [eden_ai_mode_workflow.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart:235).
- Research server contract: [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:82).
- external search: [source_retrieval.ts](C:/Users/Personal/Desktop/Eden/server/src/source_retrieval.ts:95).
- search limits: [source_retrieval.ts](C:/Users/Personal/Desktop/Eden/server/src/source_retrieval.ts:50).
- provider-call and search budgets: [orchestration.ts](C:/Users/Personal/Desktop/Eden/server/src/orchestration.ts:230), [orchestration.ts](C:/Users/Personal/Desktop/Eden/server/src/orchestration.ts:282).

## 10. Mandatory ASK Scripture-Failure Investigation

### 10.1 Current behavior

ASK does not always retrieve Scripture. Local retrieval is skipped for:

- ordinary writing requests;
- casual conversation;
- general questions without biblical signal;
- questions with no selected/available translation;
- questions whose evidence budget is zero.

Evidence: [eden_ai_mode_workflow.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart:115), [eden_ai_mode_workflow.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart:125), [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:92).

The test suite confirms ordinary/writing/current ASK questions do not trigger Bible retrieval. Evidence: `test/unit/ai_context_builder_test.dart:373`, `test/unit/ai_context_builder_test.dart:391`.

### 10.2 Translation transmission

The selected translation is stored in state and placed into `EdenAiRequest.translation`. Evidence: [eden_ai_controller.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart:684), [eden_ai_models.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_models.dart:164).

The context builder resolves it against `availableTranslations()` and returns:

- canonical match;
- unavailable-name status;
- or no name if none is selected.

Evidence: [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:916), [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:922), [bible_context_retriever.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/data/bible_context_retriever.dart:158).

The retrieved database is presently compact/KJV-oriented for translation-aware retrieval. Non-KJV translation selection throws/returns unavailable rather than silently substituting. Evidence: [bible_search_repository.dart](C:/Users/Personal/Desktop/Eden/lib/features/bible/data/bible_search_repository.dart:218), [bible_search_repository.dart](C:/Users/Personal/Desktop/Eden/lib/features/bible/data/bible_search_repository.dart:231).

### 10.3 Empty-result and failure distinction

The context builder distinguishes:

- no selected translation;
- unavailable translation;
- actual lookup exception;
- no matching record.

Evidence: [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:179), [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:190), [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:823).

However, if a query returns an empty result with no exception:

- `retrieval ==` a non-null result;
- no items are added;
- `bibleRetrievalFailed` remains false;
- the coverage warning says no matching local record was returned.

Evidence: [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:190), [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:875).

This distinction is mostly correct but the server only receives the boolean `bibleRetrievalFailed` for exceptions, not an explicit “empty/no match” status. The no-match information is carried only as context text/trail. Evidence: [eden_ai_models.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_models.dart:148), [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:875).

### 10.4 Prompt and review behavior

The Ask prompt explicitly says:

- answer naturally;
- no headings or fixed templates;
- no Scripture section for ordinary/simple questions;
- use Scripture only when asked or genuinely relevant;
- disclose unavailable Scripture.

Evidence: [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:65), [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:66), [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:496).

Answer review also does not require Scripture for a direct/simple Ask answer and does not reward a verse list by default. Evidence: [answer_review.ts](C:/Users/Personal/Desktop/Eden/server/src/answer_review.ts:233), [answer_review.ts](C:/Users/Personal/Desktop/Eden/server/src/answer_review.ts:234).

### 10.5 Formatting origin

Confirmed absent:

- no `Answer`, `Scripture`, or `Brief Explanation` fixed backend template;
- no Flutter parser that inserts these labels;
- no streaming-stage reassembly that adds them;
- no answer-review string that injects the exact three-section structure.

The server writes the provider answer as a single token event and appends only post-review disclosures/attachment notes. Evidence: [index.ts](C:/Users/Personal/Desktop/Eden/server/src/index.ts:620), [index.ts](C:/Users/Personal/Desktop/Eden/server/src/index.ts:625).

Flutter rendering follows exactly the assistant text and only adds a separate citation heading. Evidence: [eden_ai_screen.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_screen.dart:1236), [eden_ai_screen.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_screen.dart:1265).

### 10.6 Confirmed root-cause conclusion

**Most likely confirmed mechanism:** the reported rigid structure is model/output drift interacting with conditional retrieval and translation status. It is not caused by a fixed prompt section or backend renderer in the current source. There is a secondary independent Flutter “Scriptures to read” section, but it does not generate or state “no Scripture retrieved.”

**Confirmed deficiency:** Ask has no explicit structured retrieval outcome object exposed to the model; it only passes:

- context status text;
- `bibleRetrievalFailed`;
- selected translation;
- a general anti-invention prompt.

This makes the model responsible for inferring whether retrieval was empty, unavailable, unnecessary, or merely not needed. The model can therefore produce a Scripture heading or phrase even when no result was supplied.

**Severity:** High, because it creates an inconsistency between answer behavior and evidence status.

**Classification:** Confirmed interaction defect; the exact historical origin of the reported phrase is not reproducible from source alone and remains unverified against live model/provider output.

## 11. Knowledge-Source Capability Matrix

| Capability | Classification | Evidence |
|---|---|---|
| Complete 66-book/31,103-verse KJV local text | Implemented and verified | [AppConfig](C:/Users/Personal/Desktop/Eden/lib/core/constants/app_config.dart:3), [eden_database_service.dart](C:/Users/Personal/Desktop/Eden/lib/core/database/eden_database_service.dart:15) |
| Translation identifier/catalog | Implemented and partially verified | available-translations query at [bible_search_repository.dart](C:/Users/Personal/Desktop/Eden/lib/features/bible/data/bible_search_repository.dart:218); package mainly exposes KJV |
| Exact passage search | Implemented | [bible_context_retriever.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/data/bible_context_retriever.dart:204) |
| Translation-aware FTS/keyword search | Implemented and partially translation-limited | [bible_search_repository.dart](C:/Users/Personal/Desktop/Eden/lib/features/bible/data/bible_search_repository.dart:2540) |
| Surrounding passage context | Implemented | [bible_context_retriever.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/data/bible_context_retriever.dart:204) |
| Whole-book bounded sampling | Implemented | [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:220) |
| Chapter-range bounded sampling | Implemented | [bible_context_retriever.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/data/bible_context_retriever.dart:250) |
| Cross-references | Partially implemented | derived/local records in [bible_research_repository.dart](C:/Users/Personal/Desktop/Eden/lib/features/bible/data/bible_research_repository.dart:35); explicitly labeled not published source |
| Strong's numbers | Implemented/verified schema + routed retrieval | [bible_research_repository.dart](C:/Users/Personal/Desktop/Eden/lib/features/bible/data/bible_research_repository.dart:24), [eden_ai_mode_workflow.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart:235) |
| Hebrew/Greek lexicon | Implemented with local data | [bible_research_repository.dart](C:/Users/Personal/Desktop/Eden/lib/features/bible/data/bible_research_repository.dart:31) |
| Aramaic lexicon | Unknown/partially represented | category/morphology support exists, but no verified dedicated Aramaic workflow |
| Original-language morphology | Partially implemented | morphology category exists; evidence reach depends on the local repository |
| Word occurrences | Implemented in selected paths | [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:520) |
| Topic/concept retrieval | Implemented, KJV-derived | [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:680) |
| Biblical chronology | Model knowledge only unless supplied in context | no dedicated source/repository was confirmed |
| Biblical geography | Model knowledge only or external search if eligible | no dedicated geography corpus was confirmed |
| Ancient/modern civilizations | External search for eligible questions or model knowledge | [source_retrieval.ts](C:/Users/Personal/Desktop/Eden/server/src/source_retrieval.ts:95) |
| Archaeology | External search partial/conditional or model knowledge | no archaeology data adapter confirmed |
| Historical documents | Not implemented as a dedicated corpus; external snippets only | [source_retrieval.ts](C:/Users/Personal/Desktop/Eden/server/src/source_retrieval.ts:95) |
| Primary sources | Not distinguished structurally | prompt guidance only; no source-type classifier confirmed |
| Secondary academic sources | Tavily snippets or model knowledge | no academic corpus or citation-quality ranking confirmed |
| Manuscripts/textual criticism | Model knowledge only or external snippets | no dedicated manuscript source adapter confirmed |
| Contradictory accounts | Prompt review guidance only | no contradiction-detection/side-by-side source ranking confirmed |
| Established vs. interpretive claims | Partial | prompts and evidence ledger label support, but no provenance ontology/claim classifier |
| External search | Implemented through Tavily | [source_retrieval.ts](C:/Users/Personal/Desktop/Eden/server/src/source_retrieval.ts:95) |

## 12. Database and Retrieval Assessment

The application packages `tools/database_audit/eden_bible_complete.db` and content-addresses a runtime copy. Evidence: [app_config.dart](C:/Users/Personal/Desktop/Eden/lib/core/constants/app_config.dart:3), [eden_database_service.dart](C:/Users/Personal/Desktop/Eden/lib/core/database/eden_database_service.dart:15).

The database supports:

- canonical 66-book names;
- 31,103 verse records/text rows;
- Strong's records;
- 448,105 interlinear words;
- compact KJV verse data;
- metadata and mapping tables.

Evidence: [eden_database_service.dart](C:/Users/Personal/Desktop/Eden/lib/core/database/eden_database_service.dart:25), [eden_database_service.dart](C:/Users/Personal/Desktop/Eden/lib/core/database/eden_database_service.dart:50).

Actual retrieval is:

- identifier/reference-based for explicit passages;
- FTS/BM25 or normalized text matching for phrase/word search;
- bounded canonical sampling for books/ranges;
- local repository lookup for Strong's/lexicons/morphology/occurrences;
- derived concept and cross-reference joins;
- no verified semantic/vector embedding execution path.

Evidence: [bible_search_repository.dart](C:/Users/Personal/Desktop/Eden/lib/features/bible/data/bible_search_repository.dart:2540), [bible_context_retriever.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/data/bible_context_retriever.dart:204), [bible_research_repository.dart](C:/Users/Personal/Desktop/Eden/lib/features/bible/data/bible_research_repository.dart:2171).

The 16-item/16,000-character context boundary can omit relevant data; omitted items are reported as coverage warnings. Evidence: [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:755), [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:870).

Retrieval rank quality is bounded by BM25/heuristic term ranking and small result budgets. No relevance calibration or reranker is implemented.

No vector embeddings or vector-similarity search were confirmed in the Eden AI execution path.

## 13. Model and Provider Assessment

Ask, Study, and Research use the same OpenRouter/OpenAI-compatible provider transport and model. Evidence: [config.ts](C:/Users/Personal/Desktop/Eden/server/src/config.ts:14), [provider.ts](C:/Users/Personal/Desktop/Eden/server/src/provider.ts:110).

Only prompts, workflow plans, retrieval budgets, and review rules differ. Temperature, top-p, max-tokens, and provider routing do not differ by mode. Evidence: [provider.ts](C:/Users/Personal/Desktop/Eden/server/src/provider.ts:115).

There is no fallback provider or model. Provider failure is surfaced as a stage-specific or generic gateway failure. Evidence: [index.ts](C:/Users/Personal/Desktop/Eden/server/src/index.ts:700), [eden_ai_gateway_client.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/data/eden_ai_gateway_client.dart:54).

The server has a provider-call budget and workflow timeout, but retry behavior is limited to answer correction rather than provider fallback/retry. Evidence: [orchestration.ts](C:/Users/Personal/Desktop/Eden/server/src/orchestration.ts:230), [orchestration.ts](C:/Users/Personal/Desktop/Eden/server/src/orchestration.ts:282).

The current provider implementation does not expose actual per-mode token limits or adaptive output contracts.

## 14. Citation and Evidence-Integrity Assessment

Local citations are parsed from generated prose, checked against supplied context, then resolved against the database and requested translation. Evidence: [eden_ai_controller.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart:940), [eden_ai_citation_evidence_verifier.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_citation_evidence_verifier.dart:12).

An unsupported citation is retained as unverified rather than silently removed. Evidence: [eden_ai_controller.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart:976).

External markers are only `[S#]`; unmatched markers are removed and source context is attached separately. Evidence: [index.ts](C:/Users/Personal/Desktop/Eden/server/src/index.ts:415), [index.ts](C:/Users/Personal/Desktop/Eden/server/src/index.ts:552).

The system can still generate unsupported Bible references because the current prompt and review cannot guarantee every natural-language biblical claim is traceable to supplied text. Flutter verification is limited to references present in supplied context and database resolution.

Derived cross-references and concepts are explicitly labeled in context/status where implemented, but the model may integrate them without carrying a robust machine-readable claim classification. Evidence: [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:520), [eden_ai_mode_workflow.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart:235).

External Tavily sources preserve URL, title, excerpt, and optional publisher/author/date, but no source-quality or primary-source classifier exists. Evidence: [source_retrieval.ts](C:/Users/Personal/Desktop/Eden/server/src/source_retrieval.ts:1).

## 15. Streaming and Persistence Assessment

The backend currently:

- accumulates the provider stream into `answer`;
- performs review/correction/re-review;
- emits the final answer once as a `token` event.

Evidence: [index.ts](C:/Users/Personal/Desktop/Eden/server/src/index.ts:393), [index.ts](C:/Users/Personal/Desktop/Eden/server/src/index.ts:520), [index.ts](C:/Users/Personal/Desktop/Eden/server/src/index.ts:620).

This is not live token streaming. The user receives a small NDJSON `started` lifecycle but the answer text arrives after generation/review/persistence preparation.

Flutter appends the final text and performs citation verification afterward. Evidence: [eden_ai_controller.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart:738), [eden_ai_controller.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart:940).

Persistence stores source bundles inside assistant answer content and separately records source metadata/citations. Evidence: [index.ts](C:/Users/Personal/Desktop/Eden/server/src/index.ts:625), [eden_ai_sources.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_sources.dart:193).

## 16. Test Coverage and Verification Results

### 16.1 Flutter tests executed

Executed focused Eden AI/database test files:

- `test/unit/ai_context_builder_test.dart`
- `test/unit/eden_ai_controller_test.dart`
- `test/unit/eden_ai_models_test.dart`
- `test/unit/eden_ai_lexical_retrieval_test.dart`
- `test/unit/bible_research_database_inventory_test.dart`
- `test/widget/eden_ai_mode_controls_test.dart`

Results:

- 91 tests passed before the database inventory test failed.
- The database inventory test timed out at its 30-second timeout.
- The timeout then caused a secondary `database_closed` tearDown failure.
- Therefore, no database inventory assertions in that test run are reported as passed.

Classification: existing test failure/environment timeout, not a source modification.

Flutter analyzer:

- analyzed Eden AI and database scope;
- no issues found;
- runtime approximately 357.7 seconds.

### 16.2 Backend tests

Backend tests were discovered in:

- `server/src/request.test.ts`
- `server/src/orchestration.test.ts`
- `server/src/source_retrieval.test.ts`
- `server/src/answer_review.test.ts`
- `server/src/provider.test.ts`
- `server/src/index.test.ts`
- `server/src/persistence.test.ts`
- `server/src/auth.test.ts`
- `server/src/config.test.ts`

Backend execution was not possible because `node`, `npm`, and `npx` are not available on the active Windows PATH. The server test/build commands could therefore not run. This is an environment limitation, not a code-result failure.

### 16.3 Live endpoint

A credential-free live `/health` request timed out after 15 seconds with no response. This reproduces an externally unverified service limitation and does not prove a local backend defect.

### 16.4 Untested/high-risk behavior

- live provider output for ASK with/without Scripture;
- live Tavily result quality and source integrity;
- real model correction/re-review behavior;
- server streaming under network loss;
- selected non-KJV translations;
- Aramaic workflows;
- primary-source and archaeological provenance;
- semantic ranking/retrieval quality;
- large research synthesis depth.

## 17. Confirmed Defects with Severity

| Severity | Defect | Evidence |
|---|---|---|
| High | Ask can produce model-formatted Scripture sections despite conditional/no retrieval | prompt permits relevant Scripture but backend has no structured status for no-match vs. unnecessary [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:496), [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:875) |
| High | No semantic intent graph; indirect/multi-step follow-ups rely on heuristic keywords and prompt history | [eden_ai_mode_workflow.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart:63) |
| High | No dedicated broad historical/geographic/archaeological/manuscript corpus | only Bible DB and Tavily adapters confirmed |
| High | Research cannot distinguish primary from secondary or established vs. speculative sources structurally | source retrieval returns snippets only [source_retrieval.ts](C:/Users/Personal/Desktop/Eden/server/src/source_retrieval.ts:1) |
| Medium | Answer review/correction is provider-call and prompt dependent, not deterministic evidence validation | [answer_review.ts](C:/Users/Personal/Desktop/Eden/server/src/answer_review.ts:228) |
| Medium | Provider parameters and token limits are identical across modes | [provider.ts](C:/Users/Personal/Desktop/Eden/server/src/provider.ts:115) |
| Medium | Server sends full answer as one NDJSON token, not incremental tokens | [index.ts](C:/Users/Personal/Desktop/Eden/server/src/index.ts:620) |
| Medium | No-match and retrieval-failure semantics are not first-class in one retrieval-status enum | [eden_ai_models.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_models.dart:148), [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:823) |
| Medium | Context truncation can omit relevant items and uses character rather than evidence-aware limits | [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:755) |
| Medium | Cross-reference and concept evidence are derived/bounded, not independent publication authorities | [eden_ai_mode_workflow.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart:235) |

## 18. Architectural Limitations

1. Three modes are prompt/workflow variants, not separate reasoning systems.
2. Intent/depth understanding is heuristic and not persistent as structured state.
3. The database is treated by default as the knowledge boundary for local evidence.
4. External search is only a snippet retriever, not a scholarly research pipeline.
5. No source provenance ontology, claim ledger, or source reliability ranking exists.
6. Strong's/lexicon/cross-reference data is not equally available or used in every mode.
7. Context assembly uses character budgets rather than relevance-ranked evidence budgets.
8. Provider retry/fallback behavior is absent.
9. Live provider and external research APIs are not locally verifiable in this environment.
10. Answer review uses another model call and may evaluate format/evidence inconsistently.

## 19. Risks and Dependencies

- **Provider dependency:** generation/review require configured OpenAI-compatible API credentials.
- **Tavily dependency:** outside research is unavailable unless configured and reachable.
- **Database integrity dependency:** broad capability depends on the packaged SQLite asset.
- **Translation availability:** only verified compact KJV routes are dependable in the current database path.
- **Network/reachability:** live gateway could time out; Flutter surfaces stage-specific or generic failures.
- **Evidence integrity:** external snippets may be promotional, stale, secondary, or unverifiable.
- **Conversation continuity:** history is last-12 plus memory, not a structured conversation graph.
- **Persistence:** Supabase is a separate dependency and failure is isolated at the response level.

## 20. Recommended Phase 2 Architecture

The proposed conceptual architecture is technically appropriate if implemented as one evidence-and-reasoning foundation with mode policies, not as three independent systems.

A realistic target should use:

1. a shared request normalization and conversation-state layer;
2. a structured intent/depth plan;
3. a shared evidence source registry;
4. separate local and external retrieval adapters;
5. translation-aware Bible retrieval;
6. original-language retrieval;
7. historical/geographic/archaeological repositories or external scholarly providers;
8. source provenance and claim/evidence types;
9. relevance ranking and reranking;
10. one evidence ledger with retrieval status and source provenance;
11. mode-specific policies for depth, breadth, and response structure;
12. a deterministic citation validator;
13. provider adapters supporting mode-specific parameters without three disconnected pipelines;
14. incremental token streaming only after final safety checks or explicitly staged review;
15. persistence of evidence, review status, and source provenance separately from answer text.

This architecture should preserve the existing Flutter context builder and server contracts while separating three concepts:

- evidence retrieval;
- reasoning policy;
- presentation.

## 21. Prioritized Implementation Roadmap

### Priority 0 — correctness and evidence

1. Define a typed retrieval outcome: not_requested, unavailable, failed, empty, partial, complete.
2. Prevent model sections or claims when retrieval is empty or unavailable.
3. Unify Ask no-match, no-selection, and failure disclosure.
4. Build a source/provenance type model for local, external, primary, secondary, and model knowledge.

### Priority 1 — shared intelligence foundation

5. Extract shared intent/depth understanding.
6. Add structured conversation resolution.
7. Introduce evidence-aware context budgets and relevance ranking.
8. Centralize citation and evidence verification.

### Priority 2 — knowledge expansion

9. Add dedicated original-language/Aramaic and lexicon provenance.
10. Add geography and archaeology adapters.
11. Add manuscript/textual criticism and historical-document sources.
12. Add contradiction and claim-classification capabilities.

### Priority 3 — model and streaming

13. Introduce mode-specific generation profiles with provider-appropriate parameters.
14. Add provider fallback/retry.
15. Implement incremental provider streaming.
16. Separate answer review from live response presentation.

### Priority 4 — verification

17. Add live Ask/Study/Research integration tests.
18. Add no-retrieval and no-match tests.
19. Add source/citation provenance tests.
20. Add database inventory tests with environment-safe timeouts.

## 22. Unresolved Questions and Environment Limitations

1. Which provider/model was actually live could not be exposed or verified without credentials.
2. The live gateway timed out; live provider behavior remains unverified.
3. Node/npm are unavailable on PATH, preventing server test/build execution.
4. The database inventory test timed out in this environment.
5. Exact historical origin of the `Answer / Scripture / Brief Explanation` output cannot be proven from source alone.
6. It is not confirmed whether production's selected translation differs from the packaged compact KJV path.
7. The completeness and authority of local Strong's/lexicon/morphology datasets are unverified beyond routing/schema tests.
8. External source quality, recency, and primary-source proportion are unverified.
9. No vector/semantic index was confirmed, so relevant knowledge may remain keyword-only.

## 23. Final Phase 1 Conclusion

Eden AI already has a substantial evidence-assisted architecture: it retrieves local Scripture, lexical data, and limited research records; it performs conditional external search; it reviews and corrects answers; and it verifies local citations. However, it remains a shared transport and context platform with heuristic mode policies rather than a complete universal-intelligence foundation.

The most important immediate Phase 2 work is to represent retrieval outcomes and source provenance explicitly. This will resolve the ASK scripture inconsistency and provide a reliable basis for Study and Research depth expansion.

The previous three-mode audit remains directionally consistent with this source review. It overstated live validation only where it relied on prior reports; the current source confirms substantial implementation, and this audit confirms significant boundaries and unresolved live behavior.
