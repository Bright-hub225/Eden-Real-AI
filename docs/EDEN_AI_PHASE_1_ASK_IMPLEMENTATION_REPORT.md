# Eden AI — Phase 1 Ask Implementation Report

**Implementation date:** 2026-12-07
**Repository:** Bright-hub225/Eden-Real-AI
**Branch:** `main`
**Scope:** ASK mode only
**Architecture references:** [Phase 2 blueprint](C:/Users/Personal/Desktop/Eden/docs/EDEN_AI_PHASE_2_ARCHITECTURE_BLUEPRINT.md), [Phase 1 audit](C:/Users/Personal/Desktop/Eden/docs/EDEN_AI_PHASE_1_CURRENT_STATE_AUDIT.md)

## 1. Executive Summary

The Ask implementation now carries an explicit local-Scripture retrieval status across Flutter and the backend:

- `not_requested`
- `unavailable`
- `failed`
- `empty`
- `partial`
- `complete`

The existing `bibleRetrievalFailed` boolean remains for compatibility.

The implementation also strengthened Ask's natural-depth and conversation guidance in the provider prompt. It did not add a fixed answer template and did not redesign Study or Research.

## 2. Original Root Cause of the Rigid Response Structure

No fixed `Answer / Scripture / Brief Explanation` template was found in the Ask renderer or backend. The Ask prompt already contained natural-answer guidance, and Flutter rendered Markdown and separate verified Scripture citations rather than a three-section Ask model.

The source of the reported behavior was a combination of prompt/model drift and ambiguous retrieval status:

- Ask could be sent a boolean failure signal, but not a precise no-match or not-requested outcome.
- Empty and unavailable retrieval were not represented with first-class semantics.
- The model was required to infer whether Scripture was unnecessary, unavailable, empty, failed, or retrieved.
- The server had no status-specific Ask instruction that was shared consistently by the request contract.
- Flutter separately added a `Scriptures to read` section, which could be mistaken for a fixed generated structure.

No exact historical live-provider output could be reproduced, so model-generated rigid formatting remains possible if the provider ignores prompt guidance. The implementation now removes that structural ambiguity and continues to enforce no compulsory Ask template in both prompt and answer review.

## 3. Original Root Cause of the Scripture-Retrieval Error

The previous `bibleRetrievalFailed` field represented only an exception-style failure. It did not distinguish:

- Scripture not being needed;
- no selected translation;
- unavailable translation;
- successful query with no matches;
- operational database failure;
- partial retrieval;
- complete retrieval.

As a result, the backend could receive a boolean failure or an empty context and still leave the model to decide what happened.

The context builder also calculated result items and failure text separately, allowing an empty result and an operational failure to be described inconsistently.

## 4. Files Changed

### 4.1 Flutter request and retrieval

- [eden_ai_models.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_models.dart:31)
  - Added `EdenAiBibleRetrievalStatus`.
  - Added canonical JSON values.
  - Added `bibleRetrievalStatus` to `EdenAiRequest`.
  - Preserved `bibleRetrievalFailed` compatibility serialization.

- [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:819)
  - Computes typed Scripture status after all requested lookup work.
  - Distinguishes no retrieval, unavailable, failed, empty, partial, and complete.
  - Serializes the typed status into the provider request.

- [eden_ai_mode_workflow.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_mode_workflow.dart:63)
  - Preserved existing adaptive Ask heuristic depth behavior.
  - Kept concise Ask requests on standard depth.
  - Kept deep-analysis patterns on deep depth.

### 4.2 Backend request and prompt

- [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:6)
  - Added `EdenBibleRetrievalStatus`.
  - Added request validation and parsing.
  - Added status-specific Ask provider guidance.
  - Added Ask conversation guidance for pronouns, follow-ups, detail requests, and brevity.
  - Kept legacy `bibleRetrievalFailed` handling for older clients.

### 4.3 Tests

- [ai_context_builder_test.dart](C:/Users/Personal/Desktop/Eden/test/unit/ai_context_builder_test.dart:57)
  - Added typed status coverage for not requested, unavailable, failed, empty, partial, and complete.

- [eden_ai_models_test.dart](C:/Users/Personal/Desktop/Eden/test/unit/eden_ai_models_test.dart:14)
  - Added status serialization.
  - Added adaptive Ask depth checks for concise and deep questions.

- [request.test.ts](C:/Users/Personal/Desktop/Eden/server/src/request.test.ts:20)
  - Added typed status acceptance and invalid-status rejection tests.
  - Added status-specific prompt expectations.
  - Strengthened Ask conversation-history guidance assertions.

## 5. Behaviour Before and After

### Before

- Ask relied on `bibleRetrievalFailed` and context/status text.
- No-match, unavailable translation, and operational failure were not distinct across the request contract.
- The provider had to infer whether Scripture was necessary or whether a lookup failed.
- Ask and reply depth depended mostly on the existing heuristic question scan.
- Conversation history existed, but Ask prompt guidance did not explicitly emphasize resolving pronouns and preserving a relevant follow-up line.

### After

- Every local-Scripture request receives a typed status.
- `not_requested` tells the model not to discuss retrieval.
- `unavailable` prevents silent substitution or claims that Scripture does not exist.
- `failed` prevents a database failure from being represented as no passage.
- `empty` means no matching local record, not absence from the Bible.
- `partial` discloses incomplete evidence when relevant.
- `complete` permits natural Scripture use within the supplied evidence.
- Ask receives explicit conversation-follow-up and adaptive-depth guidance.
- The legacy boolean remains available to older clients.

## 6. Retrieval-Status Handling

The Flutter context builder determines status as follows:

1. `not_requested`: no passage/query/book/range retrieval was planned.
2. `unavailable`: retrieval was needed but no usable/selected local translation existed.
3. `failed`: a lookup exception occurred and no successful evidence was returned.
4. `empty`: retrieval completed but no query returned local evidence.
5. `partial`: evidence or a subset of lookups succeeded while another lookup failed, returned empty, or was context-truncated.
6. `complete`: all requested evidence completed without an exception or missing query.

Relevant implementation:

- Status computation: [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:819)
- Request serialization: [eden_ai_models.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/eden_ai_models.dart:195)
- Server validation and parsing: [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:179)
- Server Ask status prompt: [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:492)

## 7. Adaptive-Depth Implementation

The implementation preserves the existing Ask heuristic depth policy:

- Concise explicit formats remain standard-depth.
- Deep-analysis language, detailed/comparative questions, and sufficiently long complex questions receive deep depth.
- Simple greetings and direct questions remain concise.
- User-requested format constraints remain provider and answer-review requirements.

The server prompt now explicitly tells Ask to:

- answer directly for ordinary and simple questions;
- expand for analysis, history, comparison, or more detail;
- respect concise and brevity requests;
- avoid turning shallow conversation into a study;
- use headings, lists, or tables only when helpful.

Relevant prompt:

- [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:533)
- [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:534)

No provider sampling, temperature, or output-length parameter was changed.

## 8. Conversation-Awareness Implementation

Conversation history continues to be assembled and limited to relevant completed turns. Existing code sends up to 12 prior Eden AI messages and optionally a memory context.

The Ask prompt now explicitly:

- resolves pronouns and references from clear prior subjects;
- does not unnecessarily repeat information already established;
- avoids carrying irrelevant older subjects into the current turn;
- follows a requested line of inquiry rather than resetting to a generic answer.

The implementation does not introduce a separate planning-model call for simple follow-ups.

Relevant existing implementation:

- [eden_ai_controller.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart:657)
- [eden_ai_controller.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_controller.dart:833)
- Server message assembly: [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:565)

## 9. Fixed-Template Removal

The Ask backend contract and provider prompt continue to state:

- natural conversation;
- no compulsory headings;
- no Scripture section for ordinary/simple requests;
- no fixed template;
- headings/lists/tables only when genuinely useful.

Flutter rendering also remains generic Markdown rendering. The separate `Scriptures to read` UI is a verified-citation presentation, not a compulsory answer section.

Relevant existing guidance:

- [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:65)
- [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:496)
- [answer_review.ts](C:/Users/Personal/Desktop/Eden/server/src/answer_review.ts:233)
- [eden_ai_markdown.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_markdown.dart:3)
- [eden_ai_screen.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/presentation/eden_ai_screen.dart:1265)

## 10. Tests Executed and Exact Results

### 10.1 Focused Flutter Ask/context suite

Command:

```text
flutter test test/unit/ai_context_builder_test.dart
test/unit/eden_ai_models_test.dart
test/unit/eden_ai_controller_test.dart
test/unit/eden_ai_citation_evidence_verifier_test.dart
test/widget/eden_ai_mode_controls_test.dart
```

Result:

- **97 tests passed**
- **0 failures**

The first run exposed two test/compatibility issues:

- a partial status test used a topic that did not trigger retrieval;
- an existing Ask depth test asserted simple “Who is Jesus?” should remain standard despite a separate deep-depth hint.

Both were corrected in the test/implementation compatibility approach, and the rerun passed.

### 10.2 Broader relevant regression suite

Command:

```text
flutter test test/unit/bible_repository_test.dart
test/unit/bible_retrieval_planner_test.dart
test/unit/eden_ai_lexical_retrieval_test.dart
test/unit/eden_ai_controller_test.dart
test/unit/eden_ai_citation_parser_test.dart
test/unit/eden_ai_citation_evidence_verifier_test.dart
test/widget/eden_ai_mode_controls_test.dart
```

Result:

- **120 tests passed**
- **0 failures**

This suite covered:

- Bible repository and translation behavior;
- passage/range/book retrieval;
- lexical and Strong's retrieval;
- controller conversation behavior;
- citation parsing and verification;
- public mode controls.

### 10.3 Flutter analyzer

Analyzed:

- `lib/features/eden_ai`
- the new/updated Ask unit tests

Result:

- **No issues found**

### 10.4 Backend tests

TypeScript tests were updated for typed status validation and Ask prompt behavior, but backend Vitest execution was not possible because Node, npm, and npx are unavailable on the active Windows PATH and no Node executable was found in the common locations checked.

Therefore, backend test results are **not reported as passed**.

### 10.5 Diff verification

`git diff --check` passed for all implementation and test files, with no whitespace errors.

## 11. Remaining Limitations

- The provider/model itself was not live-tested.
- The exact behavior of a third-party provider for arbitrary questions remains unverified.
- Typed Scripture status does not by itself prove that a model will follow the prompt perfectly.
- The server TypeScript tests could not run in this environment.
- Semantic/LLM entity resolution is not yet a separate conversation-state service.
- Current Ask depth remains a heuristic unless a future implementation adds a structured intent/depth contract.
- External search behavior remains existing behavior and was not redesigned.
- Existing `bibleRetrievalFailed` is retained for compatibility; old clients may omit the typed status.

## 12. Study and Research Preservation

Study and Research source contracts were not redesigned.

The shared `EdenAiRequest` gained an optional typed status field, but:

- status guidance is emitted only for Ask;
- Study and Research providers retain their existing mode contracts;
- no Study prompt or Research prompt was changed except for the shared request/system assembly receiving the optional status field;
- existing public mode controls remain unchanged;
- the focused and broader regression suites passed.

## 13. Initial and Final Git Status

Implementation-start baseline:

- 236 porcelain status entries.
- All pre-existing staged, unstaged, untracked, and modified files were already present.
- Branch: `main`.

Before creation of this report:

- 236 porcelain status entries.
- No new status entries were introduced.
- The 236 baseline entries were unchanged.
- Implementation touched the existing Ask/request/test files listed above.

After this report:

- The report itself is the only newly created implementation artifact.

The architecture documents and existing user work were not overwritten or reverted.

## 14. Preservation Confirmation

- No reset, clean, checkout, restore, or stash operation was performed.
- No commit or stage operation was performed.
- No existing untracked file was deleted or overwritten.
- No Bible database or user database was modified.
- No package, dependency, prompt configuration, or unrelated source file was modified as part of this Ask implementation.
- No existing Study or Research policy was redesigned.
- All pre-existing Git changes remain preserved.
