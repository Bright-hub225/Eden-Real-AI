# Eden Bible four-mode AI intelligence forensic audit

**Audit date:** 2026-12-01  
**Repository:** `Bright-hub225/Eden-Real-AI`  
**Branch:** `main`  
**HEAD at audit start:** `d1cf4c95e8833156e0a2891a241a2c9b6acee252`  
**Scope:** Read-only inspection of the current working tree, selected local tests, and packaged Bible data. No application, prompt, database, migration, configuration, or test source was changed.

## 1. Executive findings

Eden AI has a real shared model-generation path and four distinct prompt contracts, but it does **not** run four independent reasoning or research systems. Every mode eventually makes one request to the same configured OpenAI-compatible provider. Mode behavior is mostly determined by a heuristic query planner, bounded local context assembly, optional web search, and mode-specific instructions. The model is not given tools with which to continue researching, decompose the question, verify sources, or run a second synthesis pass.

The strongest confirmed causes of generic or shallow answers are:

1. **No multi-step model orchestration (High, confirmed).** The planner is a set of deterministic regular expressions and query branches. The server then constructs one system message plus the conversation and question, and makes one model call. There is no model-driven question decomposition, iterative evidence gathering, source cross-check, or result validation.
2. **Bible retrieval is disabled when no translation preference is selected (High, confirmed).** The translation preference returns `null` when unset. `AIContextBuilder` then deliberately substitutes a list of null retrieval results instead of querying the Bible repository. The screen labels this state “Not selected.” This leaves Study (and the Bible portion of Word Study) without Scripture context by default, despite the repository being able to default to KJV for direct searches. This is a strong explanation for generic Bible answers, not by itself an explanation for a failed HTTP response.
3. **Research is bounded search plus one synthesis, not a research workflow (High, confirmed).** Research mode requests one external search (when configured), accepts at most six validated HTTPS snippets, and passes those snippets to the model. There is no follow-up search, sub-question planning, source reliability assessment, claim-to-source verification, or scholarly-position comparison service.
4. **Retrieval does not understand all study topics (High, confirmed).** Study retrieval depends on phrase/reference heuristics and Bible-term recognition. For example, “theophany” is not a Bible signal in the planner, so Study makes no local Bible query for that topic. Search is lexical/FTS, not semantic.
5. **The reported Word Study prompt can be misclassified (High, confirmed parser defect).** The user-reported “explain Genesis 6” is matched by the Word Study target regex as a study of the word “Genesis,” then triggers Strong’s and lexicon queries for that word. This is not a valid passage-study interpretation of that prompt.
6. **A mode-specific retrieval exception can fail before the model is called (High, confirmed failure path; actual occurrence unverified).** Ask commonly avoids the research repository. Study, Research, and Word Study can invoke it. The builder translates only `BibleResearchUnavailableException` into a recoverable status; other database exceptions escape, are caught by the controller, and produce a failed response without ever reaching the gateway.
7. **The actual deployed Nemotron model and live answer quality could not be verified.** `OPENAI_MODEL` and `OPENAI_BASE_URL` are read from runtime environment variables. The checked-in `.env.example` contains a placeholder model, not an active identifier. No runtime `.env` file or active provider configuration was present in the workspace; no live provider call was made.

**Bottom line:** The evidence points first to application orchestration, context availability, heuristic retrieval, and error visibility—not to a proven Nemotron capability failure. Word Study has meaningful local Strong’s/lexicon/morphology integration and passed packaged-database tests, but the model still authors the answer and is not constrained by a verified lexical-output schema. The most urgent diagnostic leads are (a) the user’s selected-translation state, (b) the Word Study parser false positive, and (c) server/client logs for repository exceptions in the failed modes.

### Preservation record

At audit start, `git status --short --untracked-files=all` showed **88 tracked paths modified or staged and 66 untracked paths**. These changes predated this report; their authorship was not inferred. No reset, checkout, clean, stash, deletion, or source edit was performed. The only new file produced by this assignment is this requested report.

## 2. Complete AI execution architecture

1. **Screen and mode selection.** [EdenAiScreen](lib/features/eden_ai/presentation/eden_ai_screen.dart#L29) exposes Ask, Study, Research, and Word Study through [EdenAiModeControls](lib/features/eden_ai/presentation/eden_ai_mode_controls.dart#L6). Submission reads the typed text and calls the family provider’s controller ([screen submit](lib/features/eden_ai/presentation/eden_ai_screen.dart#L325)). The screen requires authentication and an `EDEN_GATEWAY_URL`; the URL comes from a Dart compile-time define, not from a mode-specific endpoint ([app config](lib/core/constants/app_config.dart#L20)).
2. **Controller/request construction.** [EdenAiChatController.setMode](lib/features/eden_ai/presentation/eden_ai_controller.dart#L311) changes mode and nominal depth only. [submit](lib/features/eden_ai/presentation/eden_ai_controller.dart#L429) creates the user and streaming assistant messages. [_submitQuestion](lib/features/eden_ai/presentation/eden_ai_controller.dart#L508) gathers optional user notes/bookmarks/highlights, prior complete conversation turns, memory, route context, and translation preference; then constructs an [EdenAiRequest](lib/features/eden_ai/domain/eden_ai_models.dart#L91).
3. **Local context planning.** [_submitQuestion](lib/features/eden_ai/presentation/eden_ai_controller.dart#L628) calls [AIContextBuilder.build](lib/features/eden_ai/domain/ai_context_builder.dart#L63). The builder calls [EdenAiModeWorkflowPlanner.plan](lib/features/eden_ai/domain/eden_ai_mode_workflow.dart#L62), queries local Scripture and/or the injected Bible research repository, adds status records, caps/deduplicates evidence, and returns a request. A deterministic clarification can end this step without a network request.
4. **Client gateway and auth.** [EdenAiGatewayClient.streamRequest](lib/features/eden_ai/data/eden_ai_gateway_client.dart#L30) posts serialized JSON to the configured endpoint with the current Supabase bearer token. Word Study is serialized as `word_study`; other mode identifiers are their enum/API values ([request serialization](lib/features/eden_ai/domain/eden_ai_models.dart#L5)). The server [verifies the bearer token](server/src/auth.ts#L34), applies limits, then [parses/validates the request](server/src/request.ts#L118).
5. **Server persistence and research lookup.** In [createGatewayServer](server/src/index.ts#L19), authentication and request validation happen before generation. Non-incognito conversation/research persistence is attempted before provider invocation ([server persistence setup](server/src/index.ts#L68)). An external-source lookup is started for Research and certain evidence-sensitive wording ([source lookup policy](server/src/source_retrieval.ts#L27)); the server awaits it before invoking the model.
6. **Investigation-to-generation boundary.** The boundary is `provider(buildProviderMessages(edenRequest), ...)` in [index.ts](server/src/index.ts#L120). Before this line, work consists of client-side regex planning, database lookup, optional Tavily search, and persistence. After it, there is one provider call and no model-driven tool loop or research cycle.
7. **Prompt and model provider.** [buildProviderMessages](server/src/request.ts#L181) formats retrieved context, a single system message, previous conversation messages, and the raw current question. [streamProviderAnswer](server/src/provider.ts#L55) POSTs those messages to `${OPENAI_BASE_URL}/chat/completions` as an OpenAI-compatible streaming request.
8. **Streaming/persistence.** The gateway relays provider token events as NDJSON ([token loop](server/src/index.ts#L136)), accumulates the complete answer, persists it, records research events/usage, and finally sends `completed`. Some persistence operations therefore occur after tokens have already been sent ([completion persistence](server/src/index.ts#L152)).
9. **Client parsing/display.** The Flutter client converts `token` events into `EdenAiTextDelta` ([client event parser](lib/features/eden_ai/data/eden_ai_gateway_client.dart#L75)). The controller appends deltas, parses Bible references after completion, verifies them against supplied local Bible context and the local Bible database, and marks the assistant message complete ([controller stream loop](lib/features/eden_ai/presentation/eden_ai_controller.dart#L691), [completion/citation handling](lib/features/eden_ai/presentation/eden_ai_controller.dart#L882)). [EdenAiScreen](lib/features/eden_ai/presentation/eden_ai_screen.dart#L936) displays Markdown-rendered text, local Scripture chips, external source links, and a generic “This response failed” state.

The authentication, request validation, stream parsing, and local citation-verification stages are real integrations. The generation stage is real but single-shot. Evidence gathering and “research” have no loop back to the model.

## 3. Ask mode audit

**What it is:** The most general-purpose of the four modes. Its prompt explicitly permits open discussion of religion and says not to assume a biblical frame ([Ask contract](server/src/request.ts#L39), [shared identity guidance](server/src/request.ts#L212)). It asks for a natural answer and adaptable depth, but explicitly does not require headings or a fixed template.

**What it does not do:** There is no question-complexity classifier, sub-question generator, multi-step reasoning controller, source-evidence plan, or argument-evaluation tool. Bible retrieval occurs only when the regex planner recognizes a biblical signal; general questions are intentionally passed without Bible retrieval. External lookup is also wording-based and not guaranteed.

**Assessment against requested capabilities:**

- Complex reasoning, theological comparison, and balanced arguments: **model/prompt-only**. The app supplies no explicit decomposition or evidence-coverage checks.
- Historical or scholarly explanation: **conditional and incomplete**. Search can run if the question matches configured search triggers; otherwise the single model call relies on supplied context/general model knowledge.
- Facts vs interpretation vs uncertainty: **prompt-only**; no output validator enforces the distinction.
- Comprehensive answers: **not guaranteed**. “Adapt depth” and “use explanations/examples” are soft instructions; no minimum coverage, output-length parameter, or completeness check exists.

So Ask is a general-purpose assistant, not a Bible-specialized research pipeline. That generality can make it appear more responsive than the other modes, especially when they have no selected translation or their retrieval path errors.

## 4. Study mode audit

The Study contract asks for a “thorough, structured study” and names context, observations, interpretation, cross-references, implications, and limits ([Study contract](server/src/request.ts#L48)). These are **instructions to the model**, not separately executed analysis stages. There is no output schema or post-generation test that those sections are present or evidence-backed.

What is actually retrieved:

- The planner recognizes explicit Bible references and a fixed list of Bible/person/topic signals; it then chooses a small number of query terms ([planner](lib/features/eden_ai/domain/eden_ai_mode_workflow.dart#L336)).
- If the request has an explicitly selected translation, Bible context can be retrieved. With a reference, a passage query and limited related references may be requested; broader deep-database work is also conditionally attempted.
- That deep database path can return local cross-reference, Strong’s, morphology, topic/place, and verse-linked records for some recognized requests. It is not a general-purpose historical or literary-analysis service.
- The standalone study notes stored by the application are not automatically equivalent to scholarly commentaries; only explicitly selected user notes/bookmarks/highlights are attached.

**Important default-state defect:** [EdenAiPreferencesRepository.translation](lib/features/eden_ai/data/eden_ai_preferences_repository.dart#L11) returns `null` when the preference is absent. The screen visibly reports “Not selected” ([screen](lib/features/eden_ai/presentation/eden_ai_screen.dart#L193)). In [AIContextBuilder.build](lib/features/eden_ai/domain/ai_context_builder.dart#L131), if the resolved translation is null, planned Scripture queries are replaced by null results; a “Bible text not supplied” status is added instead ([builder](lib/features/eden_ai/domain/ai_context_builder.dart#L148)). The model is then told not to default to or quote KJV unless asked ([prompt](server/src/request.ts#L217)). This is a confirmed path to a generic Study answer. `BibleSearchRepository` itself can select KJV if called with no translation ([repository](lib/features/bible/data/bible_search_repository.dart#L360)), but the context builder prevents that implicit default from being used in this case.

Original-language work, literary/historical context, and interpretation disagreements are **partial or prompt-only**. The shared database can contribute some original-language fields via the deep-research path, but Study does not run a dedicated lexical analysis for every passage. Historical source retrieval only happens when its text-based external-search trigger matches and a Tavily key is configured.

## 5. Research mode audit

### Implemented

- Research mode always requests external search in [shouldRetrieveSources](server/src/source_retrieval.ts#L27).
- When `TAVILY_API_KEY` exists, it makes one Tavily search, uses `advanced` search depth, asks for up to six results, rejects non-HTTPS/invalid entries, and stores excerpts capped at 5,000 characters ([retrieval function](server/src/source_retrieval.ts#L40)).
- Specific biblical questions can additionally trigger local topic/cross-reference/deep-research lookups through the AI context builder and [BibleResearchRepository.deepResearch](lib/features/bible/data/bible_research_repository.dart#L342).
- The prompt receives source snippets and source IDs, and is instructed not to treat snippets as independently verified ([source status and prompt construction](server/src/request.ts#L203)).

### Partially implemented

- **Decomposition/planning:** A regex-based single strategy (`compare`, `cross_reference`, or `theme_analysis`) is selected from the question. It does not generate a sub-question tree or iterative plan.
- **Source discovery:** One external query, not multiple targeted searches. Search is optional at runtime and failure is converted to a status rather than stopping the request.
- **Evidence extraction/synthesis:** Raw snippets are placed into one context string. The provider is asked to synthesize them in one pass.
- **Citations:** The model is asked to use `[S#]` IDs, and source URLs are separately displayed. No claim-level citation checker verifies that each statement is entailed by its source.

### Missing

No primary-source-specific adapter, academic-source filtering, source-reliability evaluation, source triangulation, quotation verification, position-by-position evidence ledger, or multi-round research workflow is present. The prompt says to prefer primary/academic/institutional sources, but the retrieval code does not enforce that preference or validate source quality.

Accordingly, Research is **a single-shot answer with optional web search and local Bible-data enrichment**, not a genuine iterative research system. If search is not configured, its own prompt correctly tells the model not to claim live research, but the mode can still produce a research-formatted answer from model knowledge.

## 6. Word Study mode audit

### Verified integration

The app does inject [BibleResearchRepository](lib/app/providers/eden_ai_providers.dart#L33) as the AI builder’s research data source. Word Study extracts a Strong’s number, a quoted/prompted word, or an original-script word ([target extraction](lib/features/eden_ai/domain/eden_ai_mode_workflow.dart#L486)). Its planner requests `strongs` and, where applicable, Hebrew/Greek lexicon records ([Word Study planning](lib/features/eden_ai/domain/eden_ai_mode_workflow.dart#L246)).

The repository queries real local tables:

- Strong’s and linked occurrences: `study_strongs`, `strong_entry`, `study_strong_occurrence`, verse/book/chapter, with lemma, transliteration, pronunciation, definition, derivation, source/version/license, morphology, and verse references ([Strong’s query](lib/features/bible/data/bible_research_repository.dart#L1080)).
- Hebrew lexicon: `lexicon_entry`, with language, lemma, transliteration, definition, references, verification status, and source metadata ([Hebrew query](lib/features/bible/data/bible_research_repository.dart#L1256)).
- Greek lexicon: `study_lexicon_detail`, including Strong’s identifier, lemma, transliteration, gloss, lexical category, definition, license/source metadata. The query explicitly marks that table’s verification status as not supplied.
- Morphology/interlinear: `original_word_occurrence`, `study_greek_word_complete`, related morphology tables, and alignment tables. The records include original forms, transliterations, stored morphology codes/descriptions, verse references, KJV alignment details and source metadata ([morphology query](lib/features/bible/data/bible_research_repository.dart#L1385)).
- KJV verse text is retrieved separately for a bounded set of references when a translation has been selected.

`BibleResearchRepository` also contains richer standalone APIs for word details and occurrences ([details](lib/features/bible/data/bible_research_repository.dart#L627), [occurrences](lib/features/bible/data/bible_research_repository.dart#L654)). The AI builder does not call those APIs as a comprehensive occurrence-count workflow. Its adapter searches bounded records and flattens them into context ([context conversion](lib/features/eden_ai/domain/ai_context_builder.dart#L530)).

### Limits and reliability

- The provider still generates the prose. The database supplies evidence; it does not calculate the final explanation.
- “VERIFIED” is a database status, not independent source verification; the repository itself qualifies that distinction. Greek lexicon rows do not carry a verification status from the queried table.
- The AI path does not compute or transmit a complete Hebrew/Greek occurrence count or complete KJV occurrence count. Results are limited and grouped; a finite returned sample cannot establish a full count.
- Word-to-verse/alignment evidence exists in the repository, but only selected rows and fields fit the capped context budget. It is not guaranteed that all alignments, occurrences, or source provenance reach the model.
- Root/compound-word analysis is not a dedicated integration. A stored derivation may be supplied for Strong’s records, but no complete root/compound graph or verified explanation service is called.
- If no translation is selected, lexical records can still be queried, but the Bible occurrence-text enrichment is skipped. The screen suppresses the general context strip in Word Study mode, so users cannot inspect those local records in that strip ([screen condition](lib/features/eden_ai/presentation/eden_ai_screen.dart#L239)).
- The prompt forbids inventing lexical details ([Word Study contract](server/src/request.ts#L66)), but this is a prompt guard, not a typed response validator. Missing context can still lead to an incomplete answer; a model can still fail to follow instructions.

### Confirmed Word Study parsing risk

The target regex includes a generic `explain <word>` form ([pattern](lib/features/eden_ai/domain/eden_ai_mode_workflow.dart#L635)). Therefore the previously reported “explain Genesis 6” prompt is parsed as target **Genesis** in Word Study, not as the passage Genesis 6. This leads to `strongs`/lexicon searches for “Genesis” and a Word Study prompt contract. This is a confirmed false-positive interpretation; whether it caused the reported failed stream is not established without logs.

## 7. NVIDIA Nemotron integration audit

### What source establishes

- [loadConfig](server/src/config.ts#L13) reads `OPENAI_MODEL`, `OPENAI_BASE_URL`, and `OPENAI_API_KEY` at runtime. The `.env.example` has a placeholder for the model identifier and an NVIDIA-compatible base URL; it does not establish a deployed model.
- The provider is generic OpenAI-compatible HTTP, not an NVIDIA SDK: it appends `/chat/completions`, sends `model`, `messages`, `stream: true`, and `stream_options.include_usage`, and uses bearer authentication ([provider request](server/src/provider.ts#L107)).
- No `temperature`, `top_p`, `max_tokens`, output-token limit, reasoning-effort flag, or model-specific reasoning parameter is sent.
- The entire constructed messages array is passed to the provider; application code does not count tokens or truncate it. The request/context is nevertheless bounded earlier: request body 256 KB, 16 context items, each context content at most 12,000 characters, total serialized context 100 KB, and 12 prior messages up to 8,000 characters each ([gateway body limit](server/src/index.ts#L9), [request limits](server/src/request.ts#L104)).
- The provider timeout is 120 seconds ([provider](server/src/provider.ts#L7)); Flutter’s NDJSON stream has a 45-second per-line inactivity timeout ([client](lib/features/eden_ai/data/eden_ai_gateway_client.dart#L75)). A long delay without a token can therefore fail on the client before the provider’s 120-second timeout.
- The SSE parser extracts `delta.content`, `delta.text`, message content/text, and structured text parts; it requires `[DONE]` and rejects empty/truncated streams ([parser](server/src/provider.ts#L159)). There is no retry or repair request.

### What cannot be established

The exact active model identifier, model availability, account entitlement, deployed endpoint, active reasoning behavior, and actual provider token limits cannot be established from the checked-in source. The only concrete Nemotron identifier found is in a mocked provider test fixture; it is **not evidence of production configuration**. No live model call was made. Do not infer the deployed model from a test or the `.env.example`.

The app does not strip system/context text before the provider call; it builds a single system message containing the shared rules, mode contract, depth, and context. Whether the configured service accepts that full prompt, whether it truncates internally, and how the model responds require runtime telemetry or a controlled live request.

## 8. Prompt architecture comparison

All four mode contracts are constants in [request.ts](server/src/request.ts#L38). They become fields in one shared system message in [buildProviderMessages](server/src/request.ts#L181); previous messages and the current question follow it. There is no separate developer message and no tools schema.

| Mode | Prompt requirement | What the application actually adds | Main gap |
|---|---|---|---|
| Ask | Conversational answer; adapt depth; no fixed template; use evidence where relevant | Small local Bible query only for recognized biblical signals; optional basic external lookup for trigger words | No explicit coverage/decomposition requirement; source retrieval can be bypassed |
| Study | Context, observations, interpretation, evidence/cross-references, implications, limits | Heuristic Scripture queries; optional database deep research; optional external lookup on matching words | Section headings are prompt-only; not all topics trigger retrieval; no section/evidence validation |
| Research | Research question, evidence/provenance, findings, positions, assessment, limits | One web search if configured; optional local topic/cross-reference/deep lookup for some biblical questions | “Research” method text exceeds what the code executes; no iterative plan, source-quality evaluation, or claim verification |
| Word Study | Target/language, form/morphology, lexical evidence, occurrences, contextual meaning, limits; do not invent | Actual bounded Strong’s/lexicon/morphology rows and some KJV context | No complete count or response validator; user cannot inspect context in the screen; parser may misclassify passage questions |

Shared prompt instructions ask the model to separate facts, interpretation, inference and uncertainty and not invent sources/quotes. This is valuable but remains instruction-following rather than an application-enforced output contract. Ask permits general knowledge for Bible questions; the other three modes prohibit quoting Bible wording unless the exact text is supplied. When no translation is selected, the latter modes may receive no local Scripture at all.

There is a practical citation mismatch: the prompts ask for `[S#]` markers for external factual claims, but local Scripture/research records are not assigned those same stable source IDs. Local Bible references are parsed and locally checked separately. No final model-answer validator ensures each `[S#]` exists or supports its adjacent claim.

The prompt tests in [request.test.ts](server/src/request.test.ts#L8) assert that strings are present, that mode contracts differ, and that request construction is correct. They do **not** evaluate real answer depth, reasoning, citations, or factual accuracy.

## 9. Retrieval and context quality

### Bible text

[BibleSearchRepository.search](lib/features/bible/data/bible_search_repository.dart#L61) first parses references, then uses FTS where available and orders FTS results with `bm25`; if that yields no rows, it uses normalized SQL `LIKE` text matching and then approximate fuzzy matching ([FTS](lib/features/bible/data/bible_search_repository.dart#L648), [LIKE fallback](lib/features/bible/data/bible_search_repository.dart#L386), [approximate fallback](lib/features/bible/data/bible_search_repository.dart#L481)). The fallback text query matches term ORs and sorts by canonical book/chapter/verse order, not relevance. Topic terms are extracted by stopword lists and regexes, not semantic similarity or embeddings.

The packaged database is opened read-only by [EdenDatabaseService](lib/core/database/eden_database_service.dart#L40). The data path is offline-capable, but retrieval budget is small: the planner defaults to 8 items for standard/Ask and 14 for deep modes, with Ask capped at 3. This is evidence selection, not exhaustive passage/context retrieval.

### Research context

The local research adapter provides meaningful Strong’s, lexicon, morphology, cross-reference, topics, places, and study-note capabilities. However, the AI builder uses only selected categories and terms determined by the planner; it does not expose the full repository capability as a research engine. For Word Study, searches and lexicon follow-ups are sequential. The context builder bounds item count and only selects up to four linked Scripture references for Word Study.

### Failure handling and context limits

- Bible search exceptions are caught by `_retrieve` and returned as `null`; the builder marks a Bible-retrieval failure for the primary query path ([builder retrieval](lib/features/eden_ai/domain/ai_context_builder.dart#L468)).
- Research/deep-research catches only `BibleResearchUnavailableException` ([research wrapper](lib/features/eden_ai/domain/ai_context_builder.dart#L504), [deep wrapper](lib/features/eden_ai/domain/ai_context_builder.dart#L518)). Other SQL/runtime exceptions escape before the gateway request. This affects modes that query the local research database more than Ask.
- Context items are concatenated with all fields and references. The server rejects a context item above 12,000 characters, more than 16 items, or context above 100 KB ([validation](server/src/request.ts#L104)). There is no token-aware budget or truncation policy. Whether a particular lexical record exceeds the limit is unverified.
- `researchTrail` is recorded in controller state and server events, but no research-trail rendering was found in the active screen. The user therefore cannot inspect the actual local lookup plan/status from the visible conversation.
- External-source retrieval reports `not_configured`, `failed`, `no_results`, or `available`, but no quality score or independent validation is computed. The external excerpts are prompt context, not vetted scholarly evidence.

## 10. Controlled intelligence evaluations

**Live-answer evaluation was not possible in this audit.** There was no active runtime `.env` configuration in the workspace; `.env.example` contains placeholders. No credentials were read or exposed, and no provider/Tavily request was made. The table below reports the actual static execution path expected from the current source, not fabricated model outputs.

| Mode and prompt | Expected/actual evidence path from current code | Live output result |
|---|---|---|
| Ask — “History of Noah’s Ark” | Noah triggers Bible-topic planning; local Bible retrieval is small. The word “history” triggers basic external search only if Tavily is configured. No historical-source cross-check. | Not executed |
| Ask — creation vs ancient Near Eastern traditions | “biblical” can trigger lexical Bible search; `ancient` alone is not an external-search trigger. No guaranteed ANE source is retrieved. | Not executed |
| Ask — divine sovereignty and human responsibility | No obvious term in the planner’s Bible-signal list; likely no Bible or external retrieval. Ask is instructed not to impose a biblical frame. | Not executed |
| Study — theophany | `theophany` is not in the Bible signal list; Study plans no Bible query. External lookup is not triggered by this word alone. Prompt structure is still sent. | Not executed |
| Study — Romans 5 and Romans 6 | Explicit references can retrieve limited verses from each chapter plus topic terms; this is not full-chapter exegesis. Translation selection is required for Bible context. | Not executed |
| Study — being conformed to Christ’s image | “Christ” is a Bible signal; topic-term queries may retrieve a few matching verses. No mandatory literary/historical or interpretation-comparison workflow. | Not executed |
| Research — church leadership, apostolic to modern era | Research always requests one advanced external search; no Bible signal is guaranteed, so local Bible research may be absent. At most six snippets if configured. | Not executed |
| Research — historical/biblical Trinity | “biblical” can trigger theme/topic and local deep lookup; Research also requests one external search. No source corroboration or claim checking. | Not executed |
| Research — early church and contemporary Pentecostalism | Research requests one advanced search. The listed Bible-signal terms do not guarantee local Bible context for this wording. | Not executed |
| Word Study — Agape (G26) | Target parser identifies G26; local Strong’s/morphology lookup and lemma-based lexicon follow-up are intended. KJV occurrence text is translation-dependent; no external search is expected. | Not executed for G26 |
| Word Study — Logos (G3056) | Target parser identifies G3056; Greek Strong’s/morphology and lexicon records are intended. | Not executed for G3056 |
| Word Study — Hebrew hesed (H2617) | Target parser identifies H2617; Hebrew Strong’s/morphology and Hebrew lexicon records are intended. | Not executed for H2617 |

The previous user-reported test (“explain Genesis 6” succeeds in Ask and fails in Study, Research, and Word Study) is **not independently reproduced** against a live gateway. Static inspection finds a Word Study false positive for that exact wording, and shared research-database error paths that could fail before provider invocation, but neither establishes the runtime cause.

## 11. Confirmed defects and probable root causes

Severity means user impact if the path is exercised; “confirmed” means visible in current source, not necessarily observed in production.

| Rank | Category | Finding / evidence | User-facing consequence | Status |
|---|---|---|---|---|
| 1 | Reasoning orchestration / mode separation | One regex planner and one model call; no tools or iteration ([planner](lib/features/eden_ai/domain/eden_ai_mode_workflow.dart#L62), [provider boundary](server/src/index.ts#L120)) | Multi-part questions can receive a fluent but incomplete synthesis; Research does not independently verify conclusions | High, confirmed |
| 2 | Bible retrieval / context management | No selected translation causes planned Bible retrieval to be skipped ([builder](lib/features/eden_ai/domain/ai_context_builder.dart#L131), [preference](lib/features/eden_ai/data/eden_ai_preferences_repository.dart#L11)) | Study may have no Scripture evidence and fall back to model knowledge under quote restrictions | High, confirmed |
| 3 | Word Study / mode separation | `explain Genesis 6` can parse “Genesis” as the lexical target ([target pattern](lib/features/eden_ai/domain/eden_ai_mode_workflow.dart#L635)) | Wrong evidence plan and wrong answer framing; can add costly or failing research lookups | High, confirmed parser defect; production incident relation unverified |
| 4 | Retrieval/error handling | Non-custom database exceptions from `_searchResearch`/`_deepResearch` propagate; Ask often avoids these paths ([builder](lib/features/eden_ai/domain/ai_context_builder.dart#L504)) | Research modes can fail before reaching Nemotron; likely mode-specific failure candidate | High, confirmed path; actual trigger unverified |
| 5 | External research | One optional search, six snippets, no reliability/corroboration/claim verification ([source retrieval](server/src/source_retrieval.ts#L40)) | “Research” answers can be shallow, one-sided, or unsupported even when the prompt requests scholarly evidence | High, confirmed |
| 6 | Bible retrieval | Heuristic topic terms and lexical search; non-FTS fallback is canonical-order LIKE, not relevance ranking ([Bible search](lib/features/bible/data/bible_search_repository.dart#L386)) | Relevant context can be missed or displaced by shallow keyword matches | High, confirmed |
| 7 | Prompt architecture | Answer structures and detail levels are prompt-only; no schema or quality gate ([contracts](server/src/request.ts#L38)) | Headings/depth/counterarguments may be omitted; generic answer may still pass as complete | Medium-high, confirmed |
| 8 | Streaming/error handling | Provider timeout is 120 s but client fails after 45 s without a line ([provider](server/src/provider.ts#L7), [client](lib/features/eden_ai/data/eden_ai_gateway_client.dart#L75)) | Long pauses/slow first tokens can turn otherwise-running generation into a failed response | High for reliability; confirmed mismatch |
| 9 | Error transparency | Server emits generic post-header error; client maps it to server exception; bubble says “This response failed” ([gateway](server/src/index.ts#L186), [controller](lib/features/eden_ai/presentation/eden_ai_controller.dart#L988), [screen](lib/features/eden_ai/presentation/eden_ai_screen.dart#L1143)) | User cannot distinguish retrieval, provider, timeout, or persistence failure | Medium-high, confirmed |
| 10 | Citation verification | Bible references are parsed and local-context checked; `[S#]` claim/source relationships are not validated. Server citation writer is not called from gateway flow ([persistence method](server/src/persistence.ts#L128), [gateway flow](server/src/index.ts#L152)) | Bible citations can be labeled unverified appropriately, but external citations remain prompt-trusted and durable citation records are not produced | Medium, confirmed |
| 11 | Context management | Character caps only, no token counting/model-specific budget; context concatenates full fields ([builder](lib/features/eden_ai/domain/ai_context_builder.dart#L530), [server limits](server/src/request.ts#L104)) | Some large contexts may be rejected or exceed provider capacity; actual affected records unverified | Medium, probable risk |
| 12 | Model capability | No live request or production model ID evidence | Cannot attribute shallow outputs to model limitations or certify Nemotron’s reasoning quality | Unverified hypothesis, not a confirmed root cause |

The current code provides a credible explanation for **generic** answers (missing evidence, weak decomposition, soft templates). It also provides separate, credible explanations for **failed** answers (mode-specific database exceptions, stream timeouts, downstream persistence/provider failures). The available evidence does not establish which failure occurred for the reported live requests.

## 12. Missing capabilities

- Model-driven research planning, sub-question decomposition, iterative search, and evidence-aware synthesis.
- Guaranteed passage retrieval for biblical Study questions when the user has not configured a translation.
- Semantic passage/topic retrieval and ranking for non-reference questions.
- Explicit Bible passage boundaries and context windows tied to literary units.
- Research source trust/reliability scoring, primary/academic source policy enforcement, cross-source comparison, and claim-level citation verification.
- Output completeness/format validation and grounded-answer checks.
- Word Study’s complete occurrence-count path in the AI context, including explicit coverage and word-to-verse alignment completeness.
- End-user visibility into local evidence/research trail for Word Study and other modes.
- Token-aware provider context budgeting, a configured output budget, and aligned client/server timeouts.
- Useful, request-correlated user error diagnostics that identify whether failure occurred during local retrieval, gateway, provider, or post-generation persistence.
- Runtime proof of exact deployed Nemotron model/endpoint and live source-search configuration.

## 13. Requirement-by-requirement implementation status

| Requirement | Status |
|---|---|
| Four distinct prompt contracts | **Implemented**, prompt-only |
| Four distinct execution engines | **Missing**; one shared provider and one request lifecycle |
| Ask multi-step analysis and balanced arguments | **Prompt/model-only**, no orchestration or verification |
| Study passage retrieval and structured answer organization | **Partial**; heuristic retrieval and prompt template, no output enforcement |
| Study original-language/cross-reference access | **Partial** through shared local repository on selected paths; not a guaranteed Study workflow |
| Research external source retrieval | **Implemented conditionally**; one search and up to six excerpts |
| Research planning, decomposition, source evaluation, corroboration | **Missing** |
| Word Study Strong’s and lexical table access | **Implemented and locally tested** |
| Word Study original form, transliteration, morphology and some alignment metadata | **Implemented partially** in queried local records |
| Complete Word Study occurrence counts and exhaustive coverage | **Missing from AI request path** |
| Citation parsing/local Scripture verification | **Implemented partially** for references supported by supplied local context |
| External `[S#]` claim entailment verification | **Missing** |
| Provider streaming protocol parsing | **Implemented and unit-tested with mock streams** |
| Active production model identity and capability | **Unverified** |
| Live controlled response quality evaluation | **Not executed** |

## 14. Prioritised recommendations for a future implementation

These are diagnostic recommendations only; nothing below was implemented in this audit.

1. **First make failures observable.** Preserve a request ID from server to Flutter; identify the failing stage; provide a safe actionable error state and correlate it with structured server logs. Confirm whether reported failures stop before provider invocation.
2. **Resolve mode-specific retrieval failures.** Add tests for generic SQL/runtime exceptions in local research searches, verify exact database/runtime asset parity, and distinguish “no results” from “lookup failed.” Check the translation preference path in a fresh user profile.
3. **Correct mode intent classification.** Evaluate prompts that contain passage words in ordinary explanatory phrases; require the Word Study target extractor to distinguish explicit lexical targets from book/chapter references.
4. **Set a measurable evidence contract.** Define what a mode must retrieve and disclose for each input class, including selected/default translation behavior and required context scope. Enforce those conditions before generation rather than relying on prompt wording.
5. **Build a genuine Research workflow.** Decompose the question into auditable sub-questions; search separately; track source provenance; apply source-selection policy; compare evidence; and verify citations against returned source material before presenting findings.
6. **Harden answer generation.** Use explicit answer-level requirements that match verified evidence, bound inputs/outputs by model token budgets, and validate output structure/citation identifiers without asking the model for hidden reasoning traces.
7. **Complete the Word Study evidence contract.** Include bounded but clearly qualified lexical/morphology/occurrence evidence, explicit coverage counts, source status, and alignment caveats in the model context and visible evidence UI.
8. **Run a pinned live benchmark.** Record the exact model ID and endpoint, search configuration status (without logging secrets), request/response token counts, evidence passed, latency, failures, and output rubric results for the 12 prompts in this report. Compare modes using identical questions and repeat runs.

## 15. Proposed remediation phases

1. **Diagnosis and reliability:** correlate request stages, expose useful failure causes, confirm database and runtime configuration, align stream timeouts.
2. **Retrieval correctness:** translation default/selection, false-positive mode parsing, topic/reference detection, and ranked evidence selection.
3. **Mode contracts:** explicit testable behaviors and evidence requirements for Ask, Study, Research, and Word Study; preserve clear separation between prompt requests and executed capabilities.
4. **Research and original-language evidence:** source verification/cross-checking for Research; auditable lexical occurrence/alignment completeness for Word Study.
5. **Evaluation and release gates:** live model benchmarking and regression thresholds for completeness, evidence quality, citations, failure rate, and latency.

## 16. Files requiring attention in a future implementation

- [lib/features/eden_ai/presentation/eden_ai_screen.dart](lib/features/eden_ai/presentation/eden_ai_screen.dart)
- [lib/features/eden_ai/presentation/eden_ai_controller.dart](lib/features/eden_ai/presentation/eden_ai_controller.dart)
- [lib/features/eden_ai/data/eden_ai_gateway_client.dart](lib/features/eden_ai/data/eden_ai_gateway_client.dart)
- [lib/features/eden_ai/domain/eden_ai_mode_workflow.dart](lib/features/eden_ai/domain/eden_ai_mode_workflow.dart)
- [lib/features/eden_ai/domain/ai_context_builder.dart](lib/features/eden_ai/domain/ai_context_builder.dart)
- [lib/features/eden_ai/domain/eden_ai_models.dart](lib/features/eden_ai/domain/eden_ai_models.dart)
- [lib/features/eden_ai/data/eden_ai_preferences_repository.dart](lib/features/eden_ai/data/eden_ai_preferences_repository.dart)
- [lib/features/bible/data/bible_search_repository.dart](lib/features/bible/data/bible_search_repository.dart)
- [lib/features/bible/data/bible_research_repository.dart](lib/features/bible/data/bible_research_repository.dart)
- [server/src/config.ts](server/src/config.ts)
- [server/src/request.ts](server/src/request.ts)
- [server/src/source_retrieval.ts](server/src/source_retrieval.ts)
- [server/src/provider.ts](server/src/provider.ts)
- [server/src/index.ts](server/src/index.ts)
- [server/src/persistence.ts](server/src/persistence.ts)
- [test/unit/ai_context_builder_test.dart](test/unit/ai_context_builder_test.dart)
- [test/unit/eden_ai_controller_test.dart](test/unit/eden_ai_controller_test.dart)
- [test/unit/bible_repository_test.dart](test/unit/bible_repository_test.dart)
- [server/src/request.test.ts](server/src/request.test.ts)
- [server/src/source_retrieval.test.ts](server/src/source_retrieval.test.ts)
- [server/src/provider.test.ts](server/src/provider.test.ts)
- [server/src/index.test.ts](server/src/index.test.ts)

## Validation and limitations

- `flutter test test\unit\eden_ai_controller_test.dart test\unit\ai_context_builder_test.dart test\unit\eden_ai_models_test.dart` — **62 tests passed**.
- `flutter test test\unit\bible_repository_test.dart --name 'Word Study prepares context|Strong search returns|Greek lexicon search|lexicon and morphology searches'` — **8 selected packaged-database tests passed**, including Strong’s G25/H7225, natural-language “agape,” Greek-script lexicon, and morphology retrieval. This validates local data plumbing, not G26/G3056/H2617 live answers.
- Node/npm were unavailable on `PATH`; backend Vitest suites were not run in this audit. Their test source was inspected. Existing backend test fixtures mock provider/search responses and do not establish production answer quality.
- No live Nemotron/Tavily request was made. No secrets or credential values were inspected or included.
- Final repository status should contain this report as the only audit-created change; all pre-existing worktree changes remain preserved.
