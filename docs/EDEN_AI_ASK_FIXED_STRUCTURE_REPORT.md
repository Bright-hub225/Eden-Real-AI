# Eden AI — Ask Fixed-Structure Removal Report

**Date:** 2026-12-07
**Scope:** Ask mode only
**Branch:** `main`

## What Was Removed

The Ask response contract no longer requires or rewards:

- `Answer`
- `Scripture`
- `Brief Explanation`
- A repeated three-part sequence
- A separate automatic brief explanation
- A standard “no translation” or “no Scripture” disclaimer

Ask may still use headings, lists, paragraphs or tables when they genuinely improve the answer.

## Actual Sources

The rigid behavior came from multiple places:

1. **Ask mode contract**
   - [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:73)
   - The Ask structure is now explicitly conversational and prohibits the three old headings.

2. **Ask retrieval-status prompt**
   - [request.ts](C:/Users/Personal/Desktop/Eden/server/src/request.ts:493)
   - An unavailable or empty selected translation now produces a narrow accuracy instruction.
   - It does not create an automatic translation-selection warning or no-Scripture section.

3. **Ask context construction**
   - [ai_context_builder.dart](C:/Users/Personal/Desktop/Eden/lib/features/eden_ai/domain/ai_context_builder.dart:182)
   - The automatic `Bible text not supplied` context item is excluded for Ask.
   - Study and Research context behavior is unchanged.
   - Typed internal retrieval status remains available.

4. **Ask answer review**
   - [answer_review.ts](C:/Users/Personal/Desktop/Eden/server/src/answer_review.ts:275)
   - Review guidance now rejects the old headings and redundant separate explanations.

5. **Ask correction**
   - [answer_review.ts](C:/Users/Personal/Desktop/Eden/server/src/answer_review.ts:536)
   - Correction instructions preserve requested length and do not add a Brief Explanation section.

No fixed three-section generation template or Flutter postprocessor is used. Because prompt-only correction cannot guarantee a model follows the requested format, the gateway now removes the three rigid Ask headings from the final response before emitting or persisting it. Answer text and Scripture references are preserved.

## Behavior Preserved

- Scripture retrieval remains functional.
- The typed retrieval outcomes remain:
  - `not_requested`
  - `unavailable`
  - `failed`
  - `empty`
  - `partial`
  - `complete`
- Citation parsing and local citation verification remain intact.
- Ask conversation history remains intact.
- Study and Research contracts and context behavior are not changed.

## Tests Updated

- [bible_repository_test.dart](C:/Users/Personal/Desktop/Eden/test/unit/bible_repository_test.dart)
  - Verifies Ask no longer receives an automatic “Bible text not supplied” context item.

- [eden_ai_controller_test.dart](C:/Users/Personal/Desktop/Eden/test/unit/eden_ai_controller_test.dart)
  - Verifies an unrelated Ask question does not carry prior Scripture context or add a Scripture disclaimer.

- [request.test.ts](C:/Users/Personal/Desktop/Eden/server/src/request.test.ts)
  - Added Ask prompt checks for:
    - no Answer/Scripture/Brief Explanation headings;
    - no translation-warning wording;
    - no standard no-Scripture message.

- [answer_review.test.ts](C:/Users/Personal/Desktop/Eden/server/src/answer_review.test.ts)
  - Ask review and correction guidance continues to reject rigid extra sections.
- [index.test.ts](C:/Users/Personal/Desktop/Eden/server/src/index.test.ts)
  - Verifies the final Ask response suppresses the headings even when the correction model repeats them.

## Verification

Focused Flutter suite:

- **101 tests passed**
- **0 failures**

Analyzer:

- Eden AI Ask/Bible scope: **No issues found**
- Earlier broader Eden AI scope: **No issues found**

Backend TypeScript tests were not executed because Node/npm/npx are unavailable on the active Windows PATH.

## Git Preservation

Initial status entries: 240
Final status entries before this report: 240

The only additional file after this report is this implementation report.

No reset, clean, checkout, restore, stash, commit or stage operation was performed.
