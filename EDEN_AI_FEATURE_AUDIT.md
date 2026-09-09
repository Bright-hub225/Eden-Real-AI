# EDEN AI Feature and Implementation Audit

Audit scope: existing Eden Bible Flutter project at the time of inspection. This is a read-only implementation audit. No source code, production configuration, database migration, or test file was changed for this audit.

## Executive Summary

Eden AI is **partially implemented**. The repository contains a real Flutter domain model, local Bible-context retrieval, an NDJSON gateway client, a Node gateway, Supabase persistence adapters, AI-related migrations, and focused unit tests. However, the active `EdenAiScreen` is still an authenticated-access/configuration gate with optional local context preview. It has no question composer, send action, conversation list, message rendering, streaming response rendering, retry, citation navigation, or Research Trail interaction.

The backend path is substantially more complete than the Flutter presentation path. It can authenticate a request, validate a bounded JSON body, create or resolve a conversation, persist a user message, create research events, stream an OpenAI-compatible provider response, persist an assistant message and supplied Scripture citations, record usage, and complete the research session. These operations are not reachable from the current Eden AI screen because the screen does not invoke the gateway provider.

The most important production blockers are the unfinished client experience, absent gateway integration tests, no rate limiting or quota enforcement, no provider deadline, incomplete request/context validation, non-transactional persistence, and security policies that do not validate the relationship between citation/event rows and their referenced records.

## Evidence and Status Vocabulary

- **IMPLEMENTED**: the code performs the behavior in an executable path, with relevant wiring or tests where applicable.
- **PARTIAL**: some executable pieces exist, but the user flow, integration, or important behavior is incomplete.
- **PLACEHOLDER**: representation, contract, schema, or explanatory UI exists without the promised operation being wired.
- **MISSING**: no implementation was found in the inspected paths.

`CODE EXISTS` is not treated as `FUNCTIONALITY IS WIRED`, and wired functionality is not automatically `PRODUCTION READY`.

## 1. Eden AI Screen Audit

### Actual screen

`lib/features/eden_ai/presentation/eden_ai_screen.dart` contains `EdenAiScreen` and one local helper widget, `_LocalResearchPreparation`.

| Capability | Status | Evidence and current behavior |
|---|---|---|
| Eden AI route | IMPLEMENTED | `/eden-ai` is registered in `lib/app/router.dart`; the shell exposes an Eden AI destination in `lib/app/navigation/eden_shell.dart`. |
| Branded empty/access state | IMPLEMENTED | The screen renders the Eden AI title, Bible Research Assistant subtitle, explanation card, disclosure, and account actions. |
| Authentication gate | PARTIAL | Login and registration buttons navigate to `/auth/login` and `/auth/register`, but the screen itself does not observe auth state or change to a usable authenticated chat. |
| Configuration gate | IMPLEMENTED | The screen states that the secure gateway is not configured. The active UI remains gated even though a gateway client/provider exists in code. |
| Question input | MISSING | No `TextField`, controller, keyboard action, or prompt submission exists. |
| Send action | MISSING | No send button or request dispatch exists. |
| Mode selector | MISSING | `EdenAiMode` defines six modes (`ask`, `study`, `research`, `compare`, `wordStudy`, `deepStudy`), but the screen exposes none. |
| Conversation UI | MISSING | No message list, conversation title, history, or continuation control is rendered. |
| Streaming UI | MISSING | The screen does not consume `EdenAiGatewayClient.streamRequest` or render token deltas. |
| Loading state | PARTIAL | A `LinearProgressIndicator` appears only while local context preparation runs. It is not an AI request state. |
| Error state | PARTIAL | Local preparation displays a fixed error card. Gateway, malformed stream, retry, and auth errors have no screen UI. |
| Local Bible context preview | IMPLEMENTED | A supplied route `context` is passed to `AIContextBuilder`; retrieved items and a textual trail are displayed. |
| Research Trail UI | PARTIAL | The local preparation card displays strings such as `Bible reference detected` and `Scripture record(s) retrieved`; there is no expandable, interactive, persisted, or server-event trail. |
| Citation display | MISSING | No citation widget, source link, verification state, or Bible-reader navigation exists. |
| Bible context selection | PARTIAL | A context label can arrive from a Bible flow and local retrieval runs; users cannot edit, select, remove, or inspect context through Eden AI controls. |
| Suggested prompts | MISSING | No prompt chips or question suggestions exist. |
| New/rename/delete conversation | MISSING | Repository methods exist, but the active screen does not use them. |
| Copy/share/save | MISSING | No response actions exist. |
| Voice input/output | MISSING | No speech or text-to-speech package or behavior was found. |
| Accessibility | PARTIAL | Standard Material buttons and visible text provide baseline semantics. There are no dedicated semantics, focus, streaming-announcement, contrast, or text-scaling tests. |

### Navigation and context entry points

Navigation is functional at the routing level. `EdenShell` exposes the destination and `router.dart` accepts an optional `context` query parameter. The Bible reader and Scripture Explorer can navigate toward Eden AI with a verse context. This is context handoff, not a complete Eden AI study workflow.

## 2. Flutter Client and Gateway Audit

### Request model and provider

`lib/features/eden_ai/domain/eden_ai_models.dart` defines `EdenAiRequest` with mode, question, optional conversation ID, context, previous messages, and incognito. `EdenAiMessage` is only a text/from-user value object. The typed request includes `previousMessages`, but the gateway request serializer does not send them.

`lib/app/providers/eden_ai_providers.dart` provides:

- `edenAiGatewayProvider`: returns `UnconfiguredEdenAiGateway` unless both Supabase and gateway configuration are present; otherwise constructs `EdenAiGatewayClient`.
- `edenAiConversationRepositoryProvider`: constructs the local conversation repository.
- `bibleContextRetrieverProvider` and `aiContextBuilderProvider`.

The active screen reads only `aiContextBuilderProvider`. It does not read the gateway or conversation repository providers.

### `eden_ai_gateway_client.dart`

| Concern | Status | Findings |
|---|---|---|
| Gateway URL | IMPLEMENTED | Reads `EDEN_GATEWAY_URL` from `AppConfig`; no URL is hardcoded. The example server configuration expects the full `/api/eden-ai/stream` endpoint. |
| Supabase JWT | IMPLEMENTED | Reads `Supabase.instance.client.auth.currentSession` and sends `Authorization: Bearer <access token>`. |
| Request format | IMPLEMENTED | Sends JSON fields `conversationId`, `mode`, `question`, `incognito`, and typed context items. |
| Stream protocol | IMPLEMENTED | Reads newline-delimited JSON using UTF-8 decoding and `LineSplitter`. This is NDJSON, not general SSE parsing. |
| Event mapping | IMPLEMENTED | Maps `started`, `token`, `research_step`, `citation`, `completed`, and `error` payload types to typed events where applicable. Unknown event types are silently ignored. |
| Token accumulation | PARTIAL | `streamAnswer` yields token text, but no UI consumes it and the client does not assemble a message or persist it. |
| HTTP status handling | PARTIAL | Maps 401 to authentication, 5xx and other non-2xx responses to server exceptions. Detailed 400/403/413 responses are discarded. |
| Timeout | PARTIAL | A 15-second `postUrl` timeout and two-minute response-close timeout exist. There is no explicit stream-read deadline after headers arrive. |
| Cancellation | MISSING | No exposed cancellation token, request handle, or client abort method exists. |
| Retry | MISSING | No automatic or user-triggered retry behavior exists. |
| Network/malformed response | PARTIAL | Network exceptions propagate; malformed JSON from a line propagates raw; no client-safe conversion or recovery is implemented. |
| Auth failure | IMPLEMENTED | Missing session and HTTP 401 are converted to `EdenAiAuthenticationException`. |

The gateway abstraction itself only exposes `streamAnswer(prompt, mode)`, which is less capable than the concrete `streamRequest(EdenAiRequest)`. This makes the public abstraction unsuitable for conversation IDs, context, incognito, event rendering, and citations.

## 3. Local Bible Integration

`LocalBibleContextRetriever` calls `BibleSearchRepository.search(query, limit: 8)`, deduplicates by book/chapter/verse, and creates Scripture context items. `BibleSearchRepository` dynamically identifies a verse-like table and columns, parses references, or falls back to a SQL `LIKE` text search. `AIContextBuilder` preserves supplied context, retrieves more context, deduplicates, and bounds the result to eight items.

| Bible capability | Status | Actual support |
|---|---|---|
| Verse text | IMPLEMENTED | Retrieved from the offline SQLite Bible database. |
| Chapter/book lookup | PARTIAL | Reference parsing supports book/chapter and optional verse ranges, but retrieval is still through the verse search repository. |
| Translation selection | MISSING | No translation field or translation-aware retrieval is passed to Eden AI. |
| Strong's numbers | MISSING | No Eden adapter or relevant schema/table was found. |
| Hebrew/Greek/morphology | MISSING | No Eden adapter or relevant schema/table was found. |
| Cross references | MISSING | No retrieval path was found. |
| Dictionary/concordance/topics | MISSING | No Eden context adapters were found. |
| Notes/bookmarks/highlights | MISSING as AI context | Local user tables exist, but Eden AI does not load them into context. |
| Semantic/vector retrieval | MISSING | No embeddings/vector search path was found. |
| FTS5 retrieval | MISSING | Search uses `LIKE`; no Eden FTS5 query was found. |
| Automatic question retrieval | PARTIAL | The builder automatically runs local search when invoked, but the active screen invokes it only for a supplied route context and does not send the result to AI. |

The current grounding is therefore bounded local verse text, not a comprehensive Bible research engine.

## 4. Backend Gateway Audit

### HTTP and lifecycle

`server/src/index.ts` implements:

- `GET /health` without authentication.
- `POST /api/eden-ai/stream` with bearer authentication.
- `OPTIONS` and JSON 404 responses.
- A 256,000-byte request body cap.
- NDJSON response headers and event writes.
- Abort of the provider request when the response closes before completion.

| Backend component | Status | Findings |
|---|---|---|
| HTTP server | IMPLEMENTED | Node `http.createServer` and a production startup entry point exist. |
| Health endpoint | IMPLEMENTED | Returns `{ status: "ok" }`. It does not verify provider or Supabase reachability. |
| Eden endpoint | IMPLEMENTED | `POST /api/eden-ai/stream` is executable. |
| JWT verification | IMPLEMENTED | `jose` verifies HS256, pins issuer to `<SUPABASE_URL>/auth/v1`, and requires `sub`. |
| Request validation | PARTIAL | Requires non-empty question, mode, valid context shape, and question max length. It does not allow-list mode/source types or bound context fields/count. |
| Provider integration | IMPLEMENTED | Sends OpenAI-compatible `chat/completions` with configured model/API key/base URL. |
| Provider streaming | IMPLEMENTED | Parses split `data:` lines, token deltas, usage, and `[DONE]`. |
| Abort/cancellation | PARTIAL | Client disconnect aborts provider fetch. There is no independent server timeout and no explicit reader cancellation path. |
| Error handling | PARTIAL | Pre-header errors receive safe status responses; post-header failures emit a generic error event. Persistence errors can interrupt a stream. |
| CORS | PARTIAL | Static configured origin and methods/headers are returned; incoming origins are not validated dynamically and credentials policy is not declared. |
| Production startup | PARTIAL | Required environment variables are validated and `main.ts` listens. There is no graceful shutdown or explicit server-error handling. |
| Logging | PARTIAL | Startup logs the port; no structured request, latency, status, provider, or correlation logging exists. |
| Rate limiting/quota | MISSING | Usage is recorded after a request; it is not used to throttle or reject requests. |
| Abuse protection | MISSING | No per-user/IP throttling, concurrency cap, or provider budget guard was found. |
| Transactionality | MISSING | Conversation, message, research, citations, and usage writes are separate operations. |

### Provider and prompt behavior

`buildProviderMessages` creates one system message telling the model to act as a careful Bible research assistant, distinguish Scripture from interpretation, avoid invented citations, and state uncertainty. It appends all supplied context as `[sourceType] label/content`, followed by the user question.

This is a real Bible-oriented prompt, but it is minimal. It does not enforce translation awareness, denominational neutrality, original-language handling, citation format, source verification, distinction among commentary sources, study answer structure, or conversation history. The provider receives only the current question and context; prior messages are not used by the backend request builder.

## 5. Supabase and Database Audit

### Cloud migrations

`supabase/migrations/202609060001_eden_core.sql` defines `ai_conversations`, `ai_messages`, `ai_usage_events`, `research_sessions`, and supporting research/session tables. `202609070002_eden_ai_phase1.sql` adds `ai_citations` and `research_events`, plus usage provider/error columns.

| Table/capability | Status | Findings |
|---|---|---|
| `ai_conversations` | IMPLEMENTED schema and server use | User-owned rows; gateway creates or resolves them. No Flutter cloud history UI. |
| `ai_messages` | IMPLEMENTED schema and server use | User and assistant messages are written by gateway. RLS checks user and conversation ownership for direct Supabase access. |
| `ai_usage_events` | IMPLEMENTED schema and server use | Completion/failure telemetry and token counts are recorded. It is not a quota system. |
| `ai_citations` | IMPLEMENTED schema and server write | Gateway stores supplied Scripture context as citations attached to the assistant message. No Flutter display/verification path. |
| `research_sessions` | IMPLEMENTED schema and server use | Gateway starts/completes sessions unless incognito. No session history UI. |
| `research_events` | IMPLEMENTED schema and server write | Gateway records request/context/generation/citation events. No UI reader or resumable workflow. |
| `ai_context_items` | MISSING | No table with this name was found; context is request JSON, not a persisted context-item table. |
| Incognito | PARTIAL | Gateway skips conversation/research persistence when `incognito` is true; client screen has no incognito control. |
| RLS | IMPLEMENTED but incomplete | AI tables have owner policies. Citation/event policies check `user_id` but do not independently verify that `message_id` belongs to the user or `session_id` belongs to the user. |
| Indexing | PARTIAL | Main user/conversation/session indexes exist; `ai_messages` has conversation/time indexing but no leading user index. |

The server uses `SUPABASE_SERVICE_ROLE_KEY`, so these persistence calls bypass RLS. Explicit user predicates are present for conversation lookup/update and session completion, but server-side authorization remains critical.

### Local persistence

`UserDatabaseService` version 2 creates local `ai_conversations` and `ai_messages`. `EdenAiConversationRepository` implements local create/list/rename/delete, save-message, and get-messages methods and skips local conversation creation for incognito. No active screen or gateway client invokes these methods. Local `research_sessions` tables also exist, but the Eden AI repository does not implement local research event persistence.

## 6. Research Trail Audit

The local `AIContextBuilder` returns a list of textual trail entries: question received, reference detection, Scripture records retrieved, and a statement that additional domains are unavailable. The screen renders these strings in a card when route context exists.

The backend has a separate real event path: it creates a research session for non-incognito requests, emits `request_started`, `context_processed`, `citation_discovered`, `generation_started`, and `generation_completed`, persists those events, and marks the session completed or failed. The gateway emits research events only after an actual request reaches the server.

| Research capability | Status |
|---|---|
| Research session creation | IMPLEMENTED server-side, not exposed in active UI |
| Research event persistence | IMPLEMENTED server-side |
| Scripture retrieval events | PARTIAL: context/citation events are recorded, but server does not perform retrieval |
| Search events | MISSING as a distinct real event |
| Citation events | IMPLEMENTED server-side for supplied Scripture context |
| Context gathering | PARTIAL: local Flutter builder gathers bounded Scripture; gateway trusts supplied context |
| Source ranking | MISSING |
| Source display | PARTIAL: local labels/text only |
| Expandable trail | MISSING |
| Research history | MISSING UI and client repository |
| Resumable research | MISSING |
| Research persistence | IMPLEMENTED server-side; not connected to active screen |

## 7. Citation Audit

Citations are not generated by independently parsing or verifying the model answer. The gateway takes every request context item whose `sourceType` is `scripture`, emits its label as a citation event, and stores the original supplied label/content on the persisted assistant message. Therefore citations are **supplied-context citations**, not AI-generated or database-verified answer citations.

| Citation behavior | Status |
|---|---|
| Produced from supplied Scripture context | IMPLEMENTED server-side |
| Generated by AI | MISSING |
| Verified against Bible database | MISSING server-side |
| Stored in Supabase | IMPLEMENTED server-side when conversation persistence is active |
| Displayed in Flutter | MISSING |
| Clickable to Bible reader | MISSING |
| Translation-aware | MISSING |
| Verse-level | PARTIAL: local context labels can be verse-level, but arbitrary client labels are accepted |
| Chapter-level | PARTIAL: labels are not normalized or validated |

## 8. Conversation Audit

The local repository and server persistence support the data operations below, but the active UI does not expose them.

| Conversation capability | Status |
|---|---|
| New conversation | PARTIAL: gateway creates one when no ID is supplied; no UI control |
| Conversation history | PARTIAL: local list method and cloud rows exist; no read path in active Eden UI |
| Rename | PLACEHOLDER/partial: local repository method only |
| Delete | PLACEHOLDER/partial: local repository method only |
| Continue conversation | PARTIAL: gateway accepts conversation ID; previous message content is not sent/loaded into provider prompt |
| Persistence | IMPLEMENTED backend and local repository, unwired from screen |
| Incognito | PARTIAL: server behavior exists; no UI toggle |
| Message persistence | IMPLEMENTED backend and local repository methods, unwired from screen |
| Streaming messages | PARTIAL: backend/client event paths exist; no message UI |
| Failed-message recovery | MISSING |
| Retry | MISSING |
| Copy/share/save | MISSING |
| Search history | MISSING |

## 9. Security Audit

### Strengths already present

- Provider and service-role secrets are server environment variables, not Flutter constants.
- Flutter sends a Supabase access token rather than a provider key.
- JWT verification restricts the algorithm to HS256, validates issuer, and requires a subject.
- Conversation resolution scopes an existing conversation by both ID and authenticated user ID.
- Request body size is limited.
- Post-header provider failures use a generic client-facing message.
- RLS is enabled on the relevant cloud tables.

### Must fix before production

1. Add rate limiting, concurrency limits, and enforce per-user usage/budget quotas before provider calls.
2. Add an explicit provider timeout/deadline independent of client disconnects.
3. Tighten request validation: allow-list modes and source types; bound conversation IDs, labels, content, context item count, and aggregate context size; validate identifiers and boolean fields.
4. Verify citation `message_id` belongs to the authenticated user and research event `session_id` belongs to the authenticated user in both database policy design and service-layer writes.
5. Avoid persisting raw upstream/provider error details; the current failure telemetry stores up to 200 characters of `error.message`, and upstream failures can include response text.
6. Make persistence lifecycle consistent, ideally with transaction or compensating-failure behavior so partial conversation/research/citation writes cannot be mistaken for completed work.
7. Add route-level authorization, stream, disconnect, failure, CORS, body-limit, and persistence tests.
8. Review JWT claim requirements for the deployment. `aud`, account status, and required `exp` policy are not explicitly enforced by application code, although `jose` validates time claims when present.
9. Restrict CORS to an intentionally validated origin and document whether credentials are allowed.
10. Add structured redacted logs and request IDs without logging questions, Scripture content, tokens, or provider secrets.

## 10. Accessibility and Performance

### Accessibility

Baseline Material semantics exist for visible buttons and text. Missing practical coverage includes keyboard/focus order, text scaling layout, high-contrast review, screen-reader announcement of streaming deltas, accessible citation labels/links, expandable Research Trail semantics, and error announcements. Voice input/output is absent.

### Performance opportunities

- `_LocalResearchPreparation` creates the context-builder `Future` during `build`; rebuilds can repeat database diagnostics/search work.
- `BibleSearchRepository` discovers table metadata and loads distinct book/chapter locations for each search; this may become expensive as the database grows.
- Context is capped at eight items, but the server does not independently cap context item count/content beyond the whole request body.
- Streaming UI, once implemented, should avoid rebuilding the entire conversation for every token and should define backpressure/buffering behavior.
- Conversation history and research trails need pagination and bounded rendering.
- There is no caching or instrumentation for retrieval latency, prompt size, provider latency, or memory usage.

## 11. Test Coverage Audit

Current focused tests cover:

- JWT acceptance/rejection: `server/src/auth.test.ts`.
- Request validation and inclusion of Scripture context in provider messages: `server/src/request.test.ts`.
- Split provider stream parsing, token deltas, usage, and DONE: `server/src/provider.test.ts`.
- Context-builder bounded Scripture context and reference trail: `test/unit/ai_context_builder_test.dart`.
- Typed Eden request fields: `test/unit/eden_ai_models_test.dart`.
- Navigation and current authentication gate: `test/widget/navigation_test.dart`.
- Broader authentication, database models, Bible parser, and widget tests exist under `test/`.

Important missing tests:

- Flutter gateway client status mapping, NDJSON events, malformed lines, unknown events, timeouts, and cancellation.
- Authenticated end-to-end gateway stream and all response status codes.
- Conversation ownership denial and service persistence failures.
- Incognito non-persistence.
- Research-session/event/citation persistence and completion failure paths.
- RLS relationship checks for citations and research events.
- Provider timeout, upstream error, client disconnect, and partial stream behavior.
- Conversation repository CRUD and local schema upgrade behavior.
- Active Eden AI composer, streaming rendering, retry, citations, history, and accessibility.

Known validation supplied with the workspace: `flutter analyze` PASS and `flutter test` PASS. They were not rerun during this audit because the request asked for inspection and the current context already records the successful results. Server tests were inspected but not rerun for this audit.

## 12. Feature Gap Analysis

### MUST HAVE

| Feature | Why and existing foundation | Changes | Difficulty |
|---|---|---|---|
| Complete authenticated chat screen | Makes the existing gateway usable: composer, mode, messages, loading/error/retry, stream lifecycle. | Flutter; likely no schema change. | HIGH |
| Wire gateway and persistence providers | Connects existing `EdenAiGatewayClient`, `AIContextBuilder`, and conversation repository to the screen. | Flutter; backend contract review. | MEDIUM |
| Verified citation pipeline | Normalize references, verify them against the local Bible DB, display clickable citations, and distinguish supplied Scripture from AI explanation. | Flutter and gateway; likely backend metadata changes, no new schema required initially. | HIGH |
| Security and abuse controls | Prevent uncontrolled provider cost and malicious context/input. | Backend and likely usage-policy/schema support. | MEDIUM |
| Gateway integration tests and operational timeout | Establishes reliable stream, auth, persistence, disconnect, and failure behavior. | Backend/tests. | MEDIUM |
| Conversation history and recovery | Makes persistence useful: list, open, rename, delete, retry failed message, pagination. | Flutter; existing local/cloud tables. | HIGH |

### HIGH VALUE

| Feature | Value and foundation | Changes | Difficulty |
|---|---|---|---|
| Reference-aware study workflow | Select passage, ask follow-up, preserve verified context, and jump to reader. | Flutter plus citation/context contract. | MEDIUM |
| Real Research Trail | Render server events as expandable, typed steps with source counts and timing. | Flutter; existing research tables/events. | MEDIUM |
| Translation-aware context | Let users choose an available translation and label every citation. | Flutter, local DB adapter, request/prompt contract. | MEDIUM |
| Study answer formats | Structured observation, interpretation, application, comparison, and uncertainty sections tied to the selected mode. | Prompt/backend and Flutter rendering. | MEDIUM |
| User study context | Explicitly include selected notes, bookmarks, highlights, and reading history with user consent. | Flutter and local context builder; no cloud schema required initially. | MEDIUM |
| Better local retrieval | Replace `LIKE` with indexed/FTS retrieval and add passage ranking while preserving offline behavior. | Local database/repository; possibly database asset changes. | MEDIUM/HIGH |
| Conversation search and export | Useful for long-term study review. | Flutter; export format and possibly server query APIs. | MEDIUM |

### FUTURE

| Feature | Why later | Changes | Difficulty |
|---|---|---|---|
| Original-language word study | High value but requires validated Hebrew/Greek lexicon, morphology, licensing, and UI. | Database, Flutter, backend/prompt. | HIGH |
| Cross-reference graph and thematic research | Requires curated source relationships and ranking. | Database, retrieval service, Flutter, likely schema. | HIGH |
| Embedding/semantic retrieval | Expensive and unnecessary until lexical retrieval and citations are reliable. | Backend, vector storage/schema, ingestion, operations. | HIGH |
| Multi-source commentary/research adapters | Requires source provenance, licensing, retrieval policy, and stronger citation verification. | Backend, schema, Flutter. | HIGH |
| Voice study assistant | Useful after text interaction and accessibility foundations are stable. | Flutter packages, permissions, backend/provider policy. | HIGH |
| Collaborative/shared research | Privacy, authorization, sharing, conflict resolution, and schema complexity are not yet justified. | All layers. | HIGH |

## 13. Top Five Next Features

1. **Complete the authenticated chat screen and wire the gateway.** This unlocks the existing architecture and is the largest gap between code and user value.
2. **Implement verified, clickable Scripture citations.** This is Eden's strongest differentiator and prevents the current supplied-label citation behavior from being mistaken for verification.
3. **Add conversation history, streaming message state, retry, and incognito controls.** These make the assistant usable over repeated study sessions while reusing existing persistence tables.
4. **Make the Research Trail a real, inspectable UI.** The server already emits events; exposing them would turn hidden backend work into a trustworthy study workflow.
5. **Harden and test the gateway.** Rate limits, quotas, timeout, strict validation, ownership checks, redacted telemetry, and route-level tests are prerequisites for safely exposing provider-backed generation.

## 14. Do Not Build Yet

- Embeddings/vector search before bounded local retrieval, citation verification, and prompt/context contracts are stable.
- Original-language study before licensed, validated lexicon/morphology data and a clear scholarly UX exist.
- Broad commentary/web research before provenance, licensing, source ranking, and citation display are implemented.
- Voice input/output before the text chat, streaming accessibility, permissions, and error recovery are reliable.
- Shared/collaborative research before ownership, sharing authorization, conflict handling, and privacy design are complete.
- Autonomous multi-step agent research before rate limits, cancellation, resumability, source verification, and cost controls exist.

## 15. Actual Architecture

```text
Bible reader / Scripture Explorer
        |
        | optional context query parameter
        v
Flutter EdenAiScreen
        |
        | CURRENT: local context preview only
        | MISSING: composer, gateway invocation, stream/message UI
        v
AIContextBuilder
        |
        v
LocalBibleContextRetriever
        |
        v
Offline SQLite BibleSearchRepository
        |
        | (gateway path exists but is not called by the active screen)
        v
EdenAiGatewayClient
        |
        | Supabase access-token bearer header
        v
POST /api/eden-ai/stream
        |
        +--> JWT verification and request validation
        +--> Supabase service-role persistence
        |       +--> conversations/messages
        |       +--> research_sessions/research_events
        |       +--> ai_citations
        |       +--> ai_usage_events
        |
        v
OpenAI-compatible provider
        |
        v
Provider SSE parsing -> gateway NDJSON events
        |
        v
Flutter event model exists; active screen does not consume it
```

## 16. Final Implementation Matrix

| Feature | Status | Evidence/File | Missing work | Priority |
|---|---|---|---|---|
| Eden AI navigation | IMPLEMENTED | `lib/app/router.dart`, `lib/app/navigation/eden_shell.dart` | None for route exposure | Medium |
| Eden AI presentation | PARTIAL | `lib/features/eden_ai/presentation/eden_ai_screen.dart` | Build usable authenticated chat workflow | Must have |
| Auth gate | PARTIAL | `eden_ai_screen.dart`, auth routes | Observe auth state and transition to chat | Must have |
| Request/domain models | IMPLEMENTED | `lib/features/eden_ai/domain/eden_ai_models.dart` | Add message/history contract as needed | High |
| Local Scripture retrieval | IMPLEMENTED | `bible_context_retriever.dart`, `bible_search_repository.dart` | Ranking, FTS, translation support | High |
| Context builder | IMPLEMENTED | `lib/features/eden_ai/domain/ai_context_builder.dart` | Wire to send flow and add sources | Must have |
| Flutter gateway provider | IMPLEMENTED but unwired | `lib/app/providers/eden_ai_providers.dart` | Consume from screen/controller | Must have |
| NDJSON gateway client | PARTIAL | `eden_ai_gateway_client.dart` | Cancellation, robust parsing, UI integration, tests | Must have |
| Gateway HTTP endpoint | IMPLEMENTED | `server/src/index.ts` | Integration tests and operational hardening | Must have |
| JWT auth | IMPLEMENTED | `server/src/auth.ts` | Deployment claim/account policy review | Must have |
| Provider stream | IMPLEMENTED | `server/src/provider.ts` | Timeout, broader error/stream handling | Must have |
| Bible-aware system prompt | PARTIAL | `server/src/request.ts` | Stronger study/citation/uncertainty contract | High |
| Cloud conversations | IMPLEMENTED backend | `server/src/persistence.ts`, core migration | UI list/open/rename/delete | Must have |
| Local conversations | IMPLEMENTED repository, unwired | `eden_ai_conversation_repository.dart`, `user_database_service.dart` | Controller/UI integration and tests | Must have |
| Message streaming UI | MISSING | No active widget/controller | Render deltas and final state | Must have |
| Incognito | PARTIAL | `persistence.ts`, request/model fields | UI control and tests | Must have |
| Research sessions | IMPLEMENTED backend, unwired | `persistence.ts`, core migration | UI/history/resume | High |
| Research Trail | PARTIAL | `AIContextBuilder`, `eden_ai_screen.dart`, gateway events | Typed expandable UI and persistence reader | High |
| Citations | PARTIAL | gateway persistence and migration | Verify, display, link, translation metadata | Must have |
| Usage telemetry | IMPLEMENTED | `ai_usage_events`, `persistence.ts` | Use for quotas/alerts; redact failures | Must have |
| Rate limits/quotas | MISSING | No implementation found | Add server enforcement | Must have |
| Strong's/Hebrew/Greek | MISSING | No adapter/schema found | Curated data and retrieval later | Future |
| Cross references/topics | MISSING | No adapter/schema found | Curated retrieval later | Future |
| Notes/bookmarks/highlights as context | MISSING | Local tables exist, no Eden adapter | Consentful context adapter | High |
| Accessibility validation | PARTIAL | Standard Material baseline only | Semantics, focus, scaling, stream announcements | Must have |
| Gateway integration tests | MISSING | Only auth/request/provider unit tests | Add full HTTP/persistence lifecycle tests | Must have |

## Final Assessment

The project has a credible foundation for an offline-first, Bible-grounded assistant, but Eden AI is not currently a usable AI assistant in the Flutter application. The backend and schema should be treated as an early integration foundation, not a production-ready service. The next implementation phase should close the client wiring and verification loop first: authenticated chat, reliable stream state, verified clickable citations, conversation recovery, visible research events, and gateway hardening/tests. Advanced research capabilities should wait until those foundations are real and observable.
