# Eden AI data flow

## Current request flow

User question

-> `EdenAiScreen` and `EdenAiChatController`

-> validated prior messages and currently selected study context

-> `EdenAiModeWorkflowPlanner` selects mode-appropriate local Bible/research lookups and automatic answer depth

-> independent local Bible, research, and expanded-dataset lookups run concurrently where they have no result dependency; lemma lookups follow Strong's results

-> `AIContextBuilder` deduplicates results and bounds context before generation

-> authenticated `EdenAiGatewayClient` streams the request to the server

-> server validates the request and automatically retrieves outside sources when appropriate (Research always searches)

-> gateway overlaps outside-source lookup with conversation/session setup and records research events without blocking token delivery

-> server builds the selected mode's response contract and includes retrieved evidence

-> configured OpenAI-compatible provider streams tokens to the gateway

-> newline-delimited events return to Flutter for display and citation checking

## Retrieval and evidence boundaries

- Clearly general questions skip new Scripture retrieval.
- Bible references and biblical topics retrieve from the selected or explicitly requested translation in the local Bible database. If no translation is selected, Bible text retrieval is skipped rather than defaulting to KJV.
- Existing route context is supplied to its first request, while retrieved context from completed turns is not automatically reused for unrelated questions. Retries retain the failed request's context.
- Context size and retrieval counts are bounded. Successful empty searches and retrieval failures are reported differently.
- Strong’s, lexicon, morphology, derived cross-reference, and topic lookups are available through the local Bible research repository, with stored provenance and coverage limits.
- External web lookup uses the server-only Tavily Search configuration. Research always triggers it; other modes trigger it for evidence-sensitive/current questions. Missing configuration, failure, and empty results have distinct stream statuses and are not represented as successful retrieval.
- Retrieved source titles, publisher hosts, URLs, and available publication dates are displayed as tappable per-answer sources and persisted with the assistant message. A retrieved result is not independently verified; users should check sources directly.
- Model-generated Bible references are verified against database records and supplied text before being marked verified. This verifies reference/text provenance, not whether a passage supports the model's claim.

## Data boundaries

- Canonical Bible SQLite remains read-only.
- User-created notes, bookmarks, highlights, and conversations belong in the separate user database.
- Provider secrets remain server-side; model and endpoint are deployment-configured.
- The client preserves valid prior conversation messages but does not duplicate the current question in history.
- Incognito requests do not persist conversation content.
