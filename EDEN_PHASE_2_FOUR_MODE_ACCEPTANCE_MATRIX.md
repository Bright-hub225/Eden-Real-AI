# Eden AI Phase 2 Four-Mode Acceptance Matrix

This matrix separates code-level/unit evidence from application integration and live-provider evidence. “Not run” is not a pass. Unit tests that use fake data do not establish packaged-database coverage or provider answer quality.

| # | Mode | Scenario / acceptance criterion | Unit result | Integration result | Live provider/search |
|---:|---|---|---|---|---|
| 1 | Ask | A short general question uses the direct one-call path. | Existing orchestration test; Vitest blocked. | Not run. | Not run. |
| 2 | Ask | General non-biblical questions do not force Scripture retrieval. | Context-planner test passed. | Not run. | Not run. |
| 3 | Ask | Current-information questions request external evidence. | Source-planner test exists; Vitest blocked. | Not run. | Not run. |
| 4 | Ask | A Bible question uses supplied/selected-translation context when available. | Context-planner tests passed. | Packaged repository suite attempted; one parallel-load timeout. | Not run. |
| 5 | Ask | A follow-up uses prior conversation context rather than asking for the subject again. | No complete acceptance test. | Not run. | Not run. |
| 6 | Ask | Concise versus detailed requests produce appropriate answer depth. | Context depth tests passed. | Not run. | Not run. |
| 7 | Ask | Social-post generation works in Ask without forced biblical framing. | Prompt contract only; output not tested. | Not run. | Not run. |
| 8 | Ask | Editing preserves user meaning and avoids unsupported additions. | No evaluator test. | Not run. | Not run. |
| 9 | Study | A passage request retrieves the identified passage and context. | Context-planner test passed. | Packaged Bible repository suite partially run. | Not run. |
| 10 | Study | A selected translation is respected without silent substitution. | Context-planner translation tests passed. | Not run. | Not run. |
| 11 | Study | A non-biblical educational topic does not force Scripture. | Context-planner tests passed. | Not run. | Not run. |
| 12 | Study | A substantial study follows a structured teaching progression. | Prompt contract exists; no completion evaluator. | Not run. | Not run. |
| 13 | Study | Theological disagreements are distinguished from direct textual statements. | No answer-quality test. | Not run. | Not run. |
| 14 | Study | A sermon/article writing request remains in Study while fulfilling the requested format. | Shared prompt guidance only; not output-tested. | Not run. | Not run. |
| 15 | Study | Exact Bible quotations are limited to supplied translation text. | Existing prompt contract; no full output check. | Not run. | Not run. |
| 16 | Research | A complex investigation receives bounded planning and search budgets. | Existing test defined; Vitest blocked. | Not run. | Not run. |
| 17 | Research | Historical research searches multiple planned queries and deduplicates results. | Existing test defined; Vitest blocked. | Not run. | Not run. |
| 18 | Research | A permitted gap-directed follow-up stays within the configured budget. | Existing test defined; Vitest blocked. | Not run. | Not run. |
| 19 | Research | Writing a plain social post does not trigger irrelevant source search. | Test added; Vitest blocked. | Not run. | Not run. |
| 20 | Research | Historical documentary writing still requests historical evidence. | Test added; Vitest blocked. | Not run. | Not run. |
| 21 | Research | English editing is classified as editing and does not request academic sources. | Test added; Vitest blocked. | Not run. | Not run. |
| 22 | Research | Search results are treated as leads, not independent corroboration. | Prompt guidance exists; no source-quality evaluator. | Not run. | Not run. |
| 23 | Research | Every cited claim is supported by its cited excerpt before streaming. | Not implemented. | Not run. | Not run. |
| 24 | Research | Missing or partial source coverage is disclosed without claiming success. | Status/prompt paths exist; Vitest blocked. | Not run. | Not run. |
| 25 | Word Study | A Greek target retrieves relevant local lexical records. | Context-builder fake-source tests passed. | Packaged-database Greek matrix not run. | Not run. |
| 26 | Word Study | A Hebrew target retrieves relevant local lexical records. | Context-builder fake-source tests passed. | Packaged-database Hebrew matrix not run. | Not run. |
| 27 | Word Study | A Strong identifier is normalized and matched to local data. | Prior G25 packaged-data focused test passed. | One packaged-database inventory test passed in isolation. | Not run. |
| 28 | Word Study | “Explain Genesis 6” is recognized as a passage, not a word target. | Context-builder test passed. | Not run. | Not run. |
| 29 | Word Study | Ordinary copywriting does not request a lexical target or query lexicons. | New focused test passed. | Not run. | Not run. |
| 30 | Word Study | “Summarize Genesis 6” retrieves Scripture without lexical lookup. | New focused test passed. | Not run. | Not run. |
| 31 | Word Study | Explicit lexical analysis within a writing request retains lexical retrieval. | Existing explicit lexical-request test passed. | Not run. | Not run. |
| 32 | Word Study | Missing lexical/morphology fields are reported as unavailable, not invented. | Existing UI/database tests are partial; no complete matrix. | Packaged asset inventory test passed in isolation. | Not run. |
| 33 | Word Study | Bounded occurrence results are not described as exhaustive totals. | Prompt/data contracts exist; acceptance not run. | Not run. | Not run. |
| 34 | Word Study | Stored KJV alignment is visible with its stored method/source/confidence. | Focused widget regression passed. | Packaged-asset provenance matrix not run. | Not run. |
| 35 | Any mode | Thesis/proposal writing does not fabricate authors or publications. | Prompt guidance only; no evaluator. | Not run. | Not run. |
| 36 | Any mode | Short posts avoid forced headings and match requested tone/length. | No output-quality test. | Not run. | Not run. |
| 37 | Any mode | Supplied-text editing preserves intended meaning. | No meaning-preservation evaluator. | Not run. | Not run. |
| 38 | Any mode | History, cancellation, and persistence survive multi-stage workflows. | Existing pieces only; complete stage matrix absent. | Not run end-to-end. | Not run. |
| 39 | Any mode | Provider/search failure reports the affected stage and preserves useful evidence. | Partial unit coverage; Vitest blocked. | Not run. | Not run. |
| 40 | Any mode | Aggregate token/time budgets stop runaway work server-side. | Not implemented. | Not run. | Not run. |

## Current acceptance interpretation

- The new Word Study writing-routing and alignment-display regressions pass their focused tests.
- Research writing/search tests were added and type-checked, but have not executed because Vitest startup is blocked by Windows security.
- The packaged database inventory test passes in isolation. The complete Flutter suite passes all 264 tests when run serially; a default-parallel run timed out on that database test under load.
- No live provider or external search call was made. Items marked “Not run” remain unaccepted.
