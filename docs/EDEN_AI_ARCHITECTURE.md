# Eden AI architecture

## Product flow

Eden AI answers general questions directly and uses local Scripture evidence when it is relevant:

QUESTION -> PLAN -> RETRIEVE -> SYNTHESIZE -> STREAM -> VERIFY CITATIONS

## Boundaries

- `EdenAiGateway`: authenticated streaming boundary between Flutter and the server.
- `EdenAiModeWorkflowPlanner`: distinguishes Ask, Study, Research, and Compare, then selects bounded local retrieval based on both the question and selected mode. Research handles explicit lexical questions; deep analysis is the Study depth, not a separate mode. General subjects in Research Compare do not search the Bible corpus.
- `BibleContextRetriever` and `BibleSearchRepository`: read the bundled read-only Bible SQLite asset using the selected or explicitly requested available translation. Eden AI does not silently select KJV when no translation is selected.
- `BibleResearchRepository`: supplies selected Strong’s, lexicon, morphology, derived cross-reference, and topic queries from local records, with source provenance and coverage limitations retained in context.
- `AIContextBuilder`: combines the current request's selected study context with retrieved Scripture, removes duplicate evidence, and distinguishes retrieval failure from a successful empty search.
- Ask is the general-purpose conversational mode: it follows explicit response-length and format requests, avoids default headings, retrieves Bible context only for clear biblical questions, and plans external lookup for historical or source-backed questions.
- Deep response depth remains available within Study; complex Study requests receive a bounded planning pass whose subquestions guide a coherent, text-grounded explanation. The Study review checks interpretive context, theological precision, relevant cross-references, and evidence limits without requiring a fixed template.
- Research plans a multi-period, evidence-led synthesis, diversifies bounded external searches across planned queries, and reviews for distinct analysis and a final four-to-five-source reference list when enough relevant results are available.
- The server validates the request, derives detail from the selected mode, applies the mode-specific response contract, optionally retrieves external sources server-side, then calls the deployment-configured OpenAI-compatible provider.
- Flutter preserves prior conversation messages, streams response tokens, and verifies model-generated Scripture citations against the local database and supplied text.

## Security and evidence

- Provider secrets and service-role credentials stay server-side.
- Model and endpoint are supplied through backend environment configuration; source-level tests do not establish that a deployment is live.
- General questions do not trigger Bible retrieval. Past retrieved Scripture is not automatically attached to unrelated subsequent questions.
- Research, Strong’s, lexicon, morphology, derived cross-reference, and topic context can be retrieved from the connected local Bible research repository. Coverage varies and stored verification labels are not independent validation.
- The server optionally calls Tavily Search when `TAVILY_API_KEY` is configured. Research mode always searches; other modes search automatically for questions that appear to need current, historical, academic, or explicitly researched evidence. Without the key, or if retrieval fails or returns no usable result, the stream and answer UI disclose the lookup status; the model must not claim a successful search.
- Retrieved outside sources are discovery results, not independently verified evidence. Their titles, publisher hosts, URLs, and available publication dates are visible and tappable with each answer. Users should open and verify sources before relying on them.
- Bible quotations are included only when exact text is supplied from the selected translation. When translation text is unavailable, Eden AI should give references rather than silently substitute a version or invent a quotation.
- Citation verification establishes reference and text provenance, not claim-level entailment.
- Incognito requests are excluded from conversation persistence.
