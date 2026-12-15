# Eden AI universal-intelligence upgrade — baseline

**Snapshot:** 2026-12-01, before implementation  
**Branch / HEAD:** `main` / `d1cf4c95e8833156e0a2891a241a2c9b6acee252`  
**Working tree:** 88 tracked changed paths and 67 untracked paths, including the earlier forensic report. These changes predate this upgrade; they are preserved.

## Architecture verified in the current tree

- Flutter has four selectable modes, one controller/request path, local context planning, authenticated streaming to one backend endpoint, and one shared OpenAI-compatible provider call.
- Mode-specific prompts are already substantially developed. Ask is general-purpose; Study, Research, and Word Study have different instructions. There is no model-driven tool loop or multi-call reasoning workflow.
- Client context assembly includes translation-aware Scripture retrieval, local research categories, bounded deep research, source-status context, and controller-side verification of Bible references against the local database.
- The packaged database has KJV Scripture and real Strong’s, Hebrew/Greek lexicon, morphology, cross-reference, topic, and related records. The repository has richer lexical detail/occurrence APIs than the AI builder currently uses.
- Research performs one Tavily lookup (up to six results) when configured. The backend streams source bundles and progress events and records request/research telemetry. Search is not multi-query or independently corroborated.
- The provider/model ID and endpoint are runtime environment values. This workspace cannot establish the deployed model or perform live provider/search verification.

## Confirmed defects and incomplete integrations

1. **Word Study passage misclassification:** the generic `explain <word>` pattern can interpret “Explain Genesis 6” as lexical target “Genesis.” Word Study then requests lexical records instead of studying the passage.
2. **Local research exception handling:** the builder catches only `BibleResearchUnavailableException` for category and deep-research calls. Other database exceptions can escape context preparation and prevent a provider request.
3. **Translation policy is explicit and tested:** no selected translation means Bible text is not silently replaced with KJV. Existing tests assert this. The requested KJV authority does not justify quietly changing that behavior; implementation must preserve user choice and disclose unavailable/unselected text.
4. **Research is still one-shot:** one optional Tavily query and one model synthesis; no sub-question search plan, source corroboration, scholarly-source enforcement, or claim-level citation entailment check.
5. **The research trail is collected but not rendered in the conversation UI.** The server emits progress events; the controller stores them.
6. **Word Study is genuinely database-backed but bounded:** the AI path does not use all available occurrence/detail APIs to establish exhaustive counts and alignments.
7. **Limits are mainly character-based:** no model-aware token budget or explicit generation-output budget is configured. The client stream inactivity timeout is shorter than the provider request timeout.
8. **Current answer verification is partial:** Bible citations are checked against supplied/local Scripture; external `[S#]` markers are instructions, not claim-to-source verification.

## Scope and dependencies

The project already has Flutter and backend unit-test suites. Flutter/Dart executables are available. Node/npm are not on `PATH`, so backend tests/build cannot currently be run without locating an existing runtime; dependencies will not be installed merely to attempt validation. No live model or Tavily credentials/configuration are verified.

The prior audit is useful historical evidence, not a substitute for this snapshot: current source contains later local-research, source-bundle, and telemetry changes. Implementation has not started at the time this baseline was recorded.
