# Eden AI Phase 2 Test and Validation Report

**Environment:** Windows; repository working tree was already heavily modified before this continuation. No changes were committed.

## Results

| Command / check | Result | Notes |
|---|---|---|
| `flutter test test/unit/ai_context_builder_test.dart` | **PASS** | All 32 context/workflow tests passed, including the new Word Study writing and passage-writing cases. |
| Focused Word Study alignment widget test | **PASS** | `Study Mode separates Hebrew gloss, dictionary entries, and KJV alignment` passed after displaying the stored alignment fields. |
| `flutter test test/unit/bible_research_database_inventory_test.dart --timeout 120s` | **PASS** | Packaged research-database inventory test passed in isolation. |
| Prior focused packaged Strong G25 test | **PASS (reported from immediately preceding work)** | Confirms a packaged record query, not broad lexical accuracy. |
| `flutter test --concurrency=1 --timeout 120s` | **PASS** | All 264 tests passed in the full serial run. |
| Full `flutter analyze` | **PASS** | No analyzer issues. |
| `npm run build` (Node v24.23.0, using the temporary verified runtime) | **PASS** | `tsc -p tsconfig.json` completed successfully. |
| Compiled Research-writing runtime smoke check | **PASS** | Verified plain social-post requests suppress search and irrelevant evidence, while historical documentary writing retains search requirements. |
| `git diff --check` | **PASS** | No whitespace errors; Git emitted only existing line-ending warnings. |
| Default-parallel `flutter test` after the UI fix | **PASS ON SERIAL RERUN** | The parallel run had 263 passing tests and one packaged-database inventory timeout at 30 seconds; the isolated test passed, then all 264 passed in the serial run above. |
| Backend `npm test` / Vitest | **BLOCKED** | Windows security flagged `server/node_modules/@esbuild/win32-x64/esbuild.exe` as a virus/potentially unwanted program. The block was not bypassed. The new server tests therefore remain unexecuted. |
| Live provider / Tavily validation | **NOT RUN** | No configured live call was made; model identity, live search quality, and deployed behavior are unverified. |

## TypeScript build issues corrected

The gateway build initially exposed an extra closing bracket in `index.test.ts`, two persistence-test requests missing the required `depth` field, and `EdenRequest.externalSources` lacking the optional `author` property used by retrieval/prompt construction. These source/type inconsistencies were corrected; the current TypeScript build passes. Vitest execution remains blocked independently by the endpoint-security decision.

## Full Flutter suite failure detail

The first full run exposed a real UI omission: the interlinear detail panel did not show stored KJV alignment evidence. The detail panel now renders stored aligned words and the associated method/source/available confidence, without changing the underlying alignment. Its focused widget test passes.

On the subsequent default-parallel run, 263 tests passed and `updated asset contains populated final original-language layers` timed out at the default 30-second per-test limit amid concurrent work. Running that database test alone with `--timeout 120s` passed in approximately one second. The complete serial run with a 120-second per-test limit then passed all 264 tests.

## Release validation limitations

- Server Vitest assertions for Research writing suppression and task categorization are present but were not executed.
- The default-parallel suite encountered one database-test timeout, but all 264 tests passed in the serial run.
- No live calls validated provider output, claim-to-source support, source reliability, or stream/persistence behavior.
- No aggregate server token/time budget or pre-stream claim-support evaluator was implemented in this continuation.
- Accordingly, Phase 2 completion and release readiness are **not established**. See the [four-mode acceptance matrix](./EDEN_PHASE_2_FOUR_MODE_ACCEPTANCE_MATRIX.md) and [implementation report](./EDEN_PHASE_2_FINAL_IMPLEMENTATION_REPORT.md).
