# EDEN AI — FULL IMPLEMENTATION AUDIT

## EXECUTIVE SUMMARY

### CURRENT STATE
Eden currently has a real offline Bible application, a Supabase-auth boundary, a local SQLite user database, and an Eden AI entry screen that clearly states the secure gateway is not configured. The codebase contains a provider-neutral AI gateway contract and a local context builder, but it does not yet have a live backend gateway, a provider client, or persisted AI conversation/citation/history functionality.

### WHAT ALREADY WORKS
- Flutter app boots and initializes Supabase only when environment values are provided.
- Local SQLite Bible database is bundled and read as an asset and can be inspected dynamically.
- Local Bible search and chapter loading functions exist and can resolve verse tables generically.
- User database exists for local reading progress/history/bookmarks/highlights/notes and includes early AI-local tables.
- Authentication repository boundary exists and maps Supabase auth state to app-level state.
- Router exposes Eden AI, login, register, Bible, and research screens.
- Research metadata screens and local context preparation UI exist but are informational, not connected to live generation.

### WHAT IS PARTIAL
- Authentication is only partially implemented: repository and UI exist, but the app chooses UnconfiguredAuthenticationRepository unless build-time Supabase values exist.
- Eden AI gateway contract is partially implemented: interface and client shell exist, but the client refuses to run without configured environment values and there is no backend behind it.
- Local Bible context retrieval is partially implemented: the app can detect a verse table and build a small context list, but it is not a full RAG pipeline.
- Conversation persistence is partially implemented: local ai_conversations and ai_messages tables and repository methods exist, but they are not wired to a live backend or UI.

### WHAT IS MISSING
- Real backend gateway
- Real AI provider SDK/integration
- JWT-backed secure server orchestration
- Streaming backend and real event model
- Citation persistence and display
- Research Trail persistence and AI event logging
- AI conversation sync to Supabase or secure server
- Real auth flows beyond repository boundary and environment gating
- Full RAG/context pipeline for Bible retrieval and semantic retrieval
- Production-grade database schema, RLS validation, and monitoring

### BIGGEST BLOCKER
The biggest blocker is architectural: the project has a Flutter-side AI abstraction and a local research facade, but it does not have a real secure backend service behind it. Without a backend gateway and provider integration, all AI features remain intentionally blocked and cannot produce real responses, citations, or usage tracking.

### NEXT IMPLEMENTATION MILESTONE
The immediate milestone is to implement a secure backend gateway and provider integration behind the existing `EdenAiGateway` contract, then connect it to authenticated Supabase JWT sessions and a real Bible retrieval pipeline. Until that is in place, Eden AI remains a gated placeholder rather than a functioning product feature.

---

## 1. CURRENT ARCHITECTURE ASSESSMENT

The project architecture is not yet a complete AI stack. Based on the actual implementation, the current flow is:

```text
Flutter
   ↓
Authentication boundary (Supabase optional, app-gated)
   ↓
Eden AI provider-neutral interface & local context builder
   ↓
No live backend gateway implemented
   ↓
Local SQLite Bible database and user DB
   ↓
No live AI provider integration
```

### Component status

- Flutter app: EXISTS, WORKS for the local Bible app and UI shell.
- Authentication: PARTIALLY IMPLEMENTED.
  - Evidence: `lib/features/authentication/data/supabase_authentication_repository.dart`, `lib/app/providers/authentication_providers.dart`, and `lib/features/authentication/presentation/authentication_screen.dart`.
  - Status: functional only when `SUPABASE_URL` and `SUPABASE_ANON_KEY` are set at build time.
- Eden AI Client: PARTIALLY IMPLEMENTED.
  - Evidence: `lib/features/eden_ai/data/eden_ai_gateway.dart`, `lib/features/eden_ai/data/eden_ai_gateway_client.dart`, `lib/app/providers/eden_ai_providers.dart`.
  - Status: interface exists; runtime path is blocked by missing secure gateway or build-time config.
- Backend/Gateway: NOT IMPLEMENTED.
  - Evidence: no server-side project folder, no API route code, no Edge Functions project, no gateway service implementation in the workspace.
- Database: PARTIALLY IMPLEMENTED.
  - Evidence: local Bible DB asset and `UserDatabaseService`; Supabase migration tables exist for profiles, conversations, usage events, etc.
  - Status: local DB works; cloud DB schema exists but is not connected to the app runtime in a live way.
- AI Provider: NOT IMPLEMENTED.
  - Evidence: no OpenAI/Anthropic/Gemini/OpenRouter packages or server integration code.

### Actual flow evidence
- `lib/main.dart` only initializes Supabase when environment flags are in place.
- `AppConfig.hasSupabaseConfig` and `AppConfig.hasEdenGatewayConfig` gate runtime functionality.
- `EdenAiGatewayClient.streamRequest()` posts to `EDEN_GATEWAY_URL` using a bearer token and expects SSE-like JSON lines.
- The gateway URL is supplied by environment only; there is no implementation behind it in the current workspace.
- The UI intentionally displays the secure gateway is not configured in this build.

---

## 2. AUDIT OF SUPABASE AUTHENTICATION

### Relevant files
- `lib/main.dart`
- `lib/core/constants/app_config.dart`
- `lib/app/providers/authentication_providers.dart`
- `lib/features/authentication/data/authentication_repository.dart`
- `lib/features/authentication/data/supabase_authentication_repository.dart`
- `lib/features/authentication/domain/authentication_state.dart`
- `lib/features/authentication/presentation/authentication_screen.dart`
- `supabase/migrations/202609060001_eden_core.sql`

### Current implementation
- `Supabase.initialize()` is called at app startup only if `SUPABASE_URL` and `SUPABASE_ANON_KEY` are set.
- `authenticationRepositoryProvider` returns `UnconfiguredAuthenticationRepository` when config is unavailable.
- If configured, it returns `SupabaseAuthenticationRepository(Supabase.instance.client)`.
- `authStateChanges` listens to `Supabase.auth.onAuthStateChange` and converts it into `AuthenticationState`.
- Sign in uses `supabase.auth.signInWithPassword()`.
- Registration uses `supabase.auth.signUp()` with `data: {'display_name': displayName}`.
- `resetPasswordForEmail()` exists but is not surfaced in the UI.
- `signOut()` calls `supabase.auth.signOut()`.

### Whether the required auth functions actually work

- Registration: PARTIALLY IMPLEMENTED / UNCONFIGURED IN RUNTIME.
  - Works only when Supabase is configured and the app is built with values.
  - No evidence of additional validation, email confirmation handling, or profile sync logic beyond metadata storage.
- Login: PARTIALLY IMPLEMENTED / UNCONFIGURED IN RUNTIME.
  - `signInWithPassword()` exists and is wired to the provider.
- Logout: PARTIALLY IMPLEMENTED.
  - `signOut()` exists and is invoked from `AuthenticationStateController`.
- Session restoration: PARTIALLY IMPLEMENTED.
  - Supabase handles session restoration internally, but the app’s custom state is initialized to unauthenticated and then updates from auth stream.
- Password reset: PARTIALLY IMPLEMENTED.
  - `resetPasswordForEmail` exists in repository, but no UI or endpoint demonstrates actual full reset flow.
- Auth state changes: IMPLEMENTED on the client side, to the extent Supabase is configured.
- JWT/session handling: PARTIALLY IMPLEMENTED.
  - The gateway client reads `session.accessToken` and sends it as a bearer token, which is the correct pattern. However, no server-side JWT verification is present in this repo.
- Current-user retrieval: IMPLEMENTED via `_client.auth.currentUser` and `currentUser` getter.
- User profile synchronization: PARTIALLY IMPLEMENTED.
  - `supabase/migrations/202609060001_eden_core.sql` creates `public.profiles`, a trigger for `handle_new_user()`, and RLS policies. This is real schema logic.
  - The app does not seem to read/write profile data beyond display name metadata in auth registration.
- Error handling: PARTIALLY IMPLEMENTED.
  - The UI catches errors and sets state status to `error`.
  - There is no structured auth failure mapping, retry states, or token refresh handling logic beyond Supabase’s built-in handling.
- Token expiration handling: UNKNOWN / NOT IMPLEMENTED AT APP LEVEL.
  - No explicit token refresh or expiry retry logic in the project code.

### Security risks
- App config relies on `String.fromEnvironment(...)`, meaning secrets are expected to be provided at build time, not from a `.env` file in source control.
- `public.handle_new_user()` is a `SECURITY DEFINER` function; this is valid but must be audited carefully.
- The migration file includes `public.is_admin()` and `SECURITY DEFINER` triggers, which are normal but should be reviewed for least privilege.
- There is a real risk if a client build ever contains a service role or backend secret; this repo has no evidence of that in Flutter code, but the app does accept server URLs and auth tokens from build-time config.

### Summary
Supabase auth is a real boundary but is not fully product-ready, and the app remains effectively gated in unsupported builds. The app is not ready to treat auth as confirmed working unless Supabase config is supplied and validated in a real environment.

---

## 3. AUDIT OF THE EDEN AI GATEWAY

### Search target status
The project contains references to `Eden AI`, `gateway`, `Supabase`, `AI` and provider-neutral models; however, there is no actual backend server project or deployed gateway implementation in the current workspace.

### Relevant files
- `lib/features/eden_ai/data/eden_ai_gateway.dart`
- `lib/features/eden_ai/data/eden_ai_gateway_client.dart`
- `lib/features/eden_ai/domain/eden_ai_exceptions.dart`
- `lib/app/providers/eden_ai_providers.dart`
- `lib/core/constants/app_config.dart`

### Actual situation
`EdenAiGatewayClient` is the only client implementation and it is constructed only when both `AppConfig.hasSupabaseConfig` and `AppConfig.hasEdenGatewayConfig` are true.

```dart
final edenAiGatewayProvider = Provider<EdenAiGateway>((ref) {
  if (!AppConfig.hasSupabaseConfig || !AppConfig.hasEdenGatewayConfig) return UnconfiguredEdenAiGateway();
  return EdenAiGatewayClient(Supabase.instance.client);
});
```

This means:
- The Flutter client expects a secure gateway URL.
- The gateway is not implemented in this repo.
- The gateway is not a local server or Edge Function project in the current workspace.
- The client uses bearer token auth and posts JSON to the configured URL.

### Gateway status
BACKEND GATEWAY: NOT IMPLEMENTED

### What the code expects
The client sends:
- `conversationId`
- `mode`
- `question`
- `incognito`
- `context` list with `sourceType`, `label`, and `content`

It expects streamed JSON lines with payload types like:
- `token`
- `research_step`
- `citation`
- `completed`

### What is missing
- server runtime/framework
- endpoint definition and auth verification
- provider integration logic
- database access for AI conversations, citations, and usage events
- secure JWT validation
- HTTP streaming server side
- environment variables for provider credentials
- deployment configuration

### Conclusion
The gateway is designed as an integration point, not a real backend. The current code is a contract stub, not an implementation.

---

## 4. AUDIT OF AI PROVIDER INTEGRATION

### Search status
No actual provider integration code exists in the current project for:
- OpenAI
- Anthropic
- Gemini
- OpenRouter
- custom provider SDKs
- server-side AI runtime

### Relevant files inspected
- `lib/features/eden_ai/data/eden_ai_gateway_client.dart`
- `lib/features/eden_ai/data/eden_ai_gateway.dart`
- `lib/features/eden_ai/domain/eden_ai_models.dart`
- `pubspec.yaml`
- `docs/EDEN_AI_*` documents

### Findings
- No provider dependency is declared in `pubspec.yaml`.
- No API key environment usage is present anywhere in the Flutter source.
- No provider request/response schema exists in the Flutter code.
- No provider model configuration is implemented.
- No retry, timeout, quota, or streaming provider code is present.
- No explicit provider contract such as OpenAI chat-completions or Anthropic messages API exists.

### Secret status
- SECRET PRESENT: NO EVIDENCE IN SOURCE CODE
- SECRET VALUE: NOT DISPLAYED

### Real provider integration status
AI PROVIDER: NOT IMPLEMENTED

### Reasoning
The only AI-related runtime behavior is an HTTP POST to a configured URL with bearer auth, and the app expects a remote service to reply in a JSON-line stream format. The provider is intentionally unspecified and is not implemented in this repo.

---

## 5. AUDIT OF STREAMING

### Relevant files
- `lib/features/eden_ai/data/eden_ai_gateway_client.dart`
- `lib/features/eden_ai/data/eden_ai_gateway.dart`

### Current implementation
The client uses:
- `HttpClient.postUrl(Uri.parse(AppConfig.edenGatewayUrl))`
- a bearer token from `Supabase.auth.currentSession.accessToken`
- a JSON body with a question and context
- `response.transform(utf8.decoder).transform(const LineSplitter())`
- parsing each line as JSON and switching on `payload['type']`

This is an actual streaming client pattern, but it is not connected to a real streaming server.

### Determination
STREAMING STATUS: PARTIAL / NOT CONNECTED TO A REAL BACKEND

### Evidence of partial streaming
- The client exposes a stream of `EdenAiStreamEvent`: `EdenAiStarted`, `EdenAiTextDelta`, `EdenAiResearchStep`, `EdenAiCitationEvent`, `EdenAiCompleted`.
- The parser understands `token`, `research_step`, `citation`, and `completed` events.
- Real HTTP streaming may be possible if a live gateway is implemented.

### Why it is not real yet
- `EdenAiGatewayClient` throws configuration/authentication exceptions when the environment is missing.
- No backend implementation exists to emit the stream events.
- The code has no cancellation logic, retry logic, reconnect logic, or partial-response persistence.
- There is no SSE server or WebSocket server in the project.

### Conclusion
The app has a client-side streaming abstraction, but not a real streaming implementation. It is neither fully simulated nor fully absent; it is a design contract waiting for a backend.

---

## 6. AUDIT OF BIBLE CONTEXT RETRIEVAL

### Relevant files
- `lib/features/bible/data/bible_repository.dart`
- `lib/features/bible/data/bible_search_repository.dart`
- `lib/core/database/eden_database_service.dart`
- `lib/core/database/database_models.dart`
- `lib/features/bible/domain/bible_reference_parser.dart`
- `lib/features/eden_ai/data/bible_context_retriever.dart`
- `lib/features/eden_ai/domain/ai_context_builder.dart`

### What exists
- A bundled SQLite Bible database is present as an asset.
- `EdenDatabaseService` dynamically inspects the database schema and identifies likely verse tables using table/column names.
- `BibleSearchRepository.search()` can search the Bible by:
  - parsed book + chapter + optional verse references when the query matches a Bible reference pattern
  - SQL `LIKE` match against a text column when not a structured reference
- `BibleRepository` can load daily verse, available locations, and chapter data.
- A `BibleContextRetriever` exists that converts search results to `EdenAiContextItem` objects with label and content.
- `AIContextBuilder` deduplicates context and limits output to a max item count.

### What is not implemented
- No SQLite FTS5 table is discovered or used in the app.
- No embeddings table exists.
- No vector search implementation exists.
- No semantic search layer exists.
- No cross-reference database or retrieval logic exists.
- No Strong’s, Greek/Hebrew lexicon, morphology, dictionary, or concordance retrieval exists.
- No full Bible context retrieval beyond generic verse search is implemented.

### Capability matrix
- Bible verses: IMPLEMENTED via SQLite asset + search repository.
- Chapters: IMPLEMENTED.
- Books: IMPLEMENTED in schema-detection and location queries.
- Passages: PARTIALLY IMPLEMENTED via chapter and search reference parsing.
- Translations: UNKNOWN / NOT EVIDENT; this project has one bundled DB asset and no translation management layer.
- Cross references: NOT IMPLEMENTED.
- Strong’s references: NOT IMPLEMENTED.
- Hebrew references: NOT IMPLEMENTED.
- Greek references: NOT IMPLEMENTED.
- Dictionary information: NOT IMPLEMENTED.
- Concordance information: NOT IMPLEMENTED.
- Semantic context: NOT IMPLEMENTED.
- Embeddings: NOT IMPLEMENTED.
- Full-text search: PARTIALLY IMPLEMENTED / not using FTS5; simple SQL LIKE search is used.

### Conclusion
The project has a real local Bible retrieval foundation, but it is not a full Bible-aware AI retrieval system. It is best described as a bounded verse search foundation, not a full RAG or semantic Bible knowledge layer.

---

## 7. AUDIT OF AI CONTEXT PIPELINE

### Relevant files
- `lib/features/eden_ai/data/bible_context_retriever.dart`
- `lib/features/eden_ai/domain/ai_context_builder.dart`
- `lib/features/eden_ai/domain/eden_ai_models.dart`
- `lib/features/eden_ai/presentation/eden_ai_screen.dart`

### Current flow
The app has a local context-building model:

```text
User Question
      ↓
Bible lookup by search repository
      ↓
EdenAiContextItem list created from Bible verse results
      ↓
AIContextBuilder deduplicates and caps the items
      ↓
Research trace displayed in UI
      ↓
AI generation is intentionally blocked until backend is configured
```

### What actually works
- `AIContextBuilder.build()` accepts an `EdenAiRequest` and composes context items.
- It deduplicates by source type + label + content.
- It adds a research trail that records whether a Bible reference was detected and how many Scripture records were found.
- It displays the context preparation in `EdenAiScreen` when a context label is present.

### What is missing
- No actual retrieval from a server or provider.
- No RAG pipeline beyond local verse search.
- No embedding or semantic retrieval.
- No actual `context_items` persistence table in the local app DB.
- No prompt construction from user question + Bible context to a real provider.
- No `system prompt` or model-specific context injection.
- No usage-aware context window management.

### Status
AI CONTEXT PIPELINE: PARTIALLY IMPLEMENTED as a local, bounded retrieval builder, but not connected to a real AI service or production RAG layer.

---

## 8. AUDIT OF CITATIONS

### Relevant files
- `lib/features/eden_ai/data/eden_ai_gateway_client.dart`
- `lib/features/eden_ai/domain/eden_ai_models.dart`
- `supabase/migrations/202609060001_eden_core.sql`
- `lib/features/eden_ai/presentation/eden_ai_screen.dart`

### Findings
- `EdenAiGatewayClient` includes `EdenAiCitationEvent` and parses `'citation'` payloads from the stream.
- The client can emit a citation event to the UI if the server sends it.
- No citation tables or models are present in the Flutter app besides the event type.
- The Supabase migration file does not contain `ai_citations` tables. It creates `ai_conversations`, `ai_messages`, `research_sessions`, `research_session_items`, `ai_usage_events`, but no `ai_citations` table.
- There is no citation persistence or retrieval layer in the local user DB or Supabase schema.
- The UI does not display citations, source references, or rendered evidence cards.

### Status
CITATIONS: NOT IMPLEMENTED in a production sense.

### Deductions
- The event parser is a stubbed interface only.
- The actual downstream store and UI display do not exist.
- This is not a real citation system yet.

---

## 9. AUDIT OF RESEARCH TRAIL

### Relevant files
- `lib/core/database/user_database_service.dart`
- `lib/features/eden_ai/data/eden_ai_conversation_repository.dart`
- `lib/features/bible/presentation/deep_research_screen.dart`
- `lib/features/bible/presentation/scripture_explorer_screen.dart`
- `docs/EDEN_AI_RESEARCH_FLOW.md`

### What exists
- The local user database has `research_sessions` and `research_session_items` tables.
- `DeepResearchScreen` shows a research-domain summary and schema metadata categories.
- `ScriptureExplorerScreen` shows research domains available from the local Bible database.
- `AIContextBuilder` produces a `researchTrail` list used for local display only.

### What is missing
- No repository or service connects research events to a user session in a persisted, structured way.
- No table named `research_events` or equivalent is present in the migration.
- No AI generation events are stored.
- No source citations are stored against a research session.
- No timeline of retrieval/search events is persisted.
- No UI to review completed or failed research sessions is present.

### Status
RESEARCH TRAIL: PARTIALLY IMPLEMENTED as a local research-domain metadata screen and research tables, but not as a live, persisted AI research workflow.

---

## 10. AUDIT OF AI CONVERSATIONS

### Relevant files
- `lib/core/database/user_database_service.dart`
- `lib/features/eden_ai/data/eden_ai_conversation_repository.dart`
- `supabase/migrations/202609060001_eden_core.sql`

### What exists locally
The local user DB defines:
- `ai_conversations`
- `ai_messages`

and the repository implements:
- `createConversation()`
- `getConversations()`
- `renameConversation()`
- `deleteConversation()`
- `saveMessage()`
- `getMessages()`

The local schema includes:
- `id`
- `title`
- `mode`
- `created_at`
- `updated_at`
- `incognito`
- `context_summary`
- `sync_status`

and message rows include:
- `id`
- `conversation_id`
- `role`
- `content`
- `status`
- `created_at`

### What exists remotely in Supabase
`supabase/migrations/202609060001_eden_core.sql` creates `public.ai_conversations` and `public.ai_messages` with a user ownership model and RLS policies.

### What is missing
- No active UI for list/history/screens.
- No actual sync service between local and Supabase models.
- No `model` or `provider` column in the local conversation schema.
- No message metadata or citations attached to messages in the local DB.
- No streaming message persistence or response continuation semantics.
- No chat composer or message send screen in the active app UI.

### Status
AI CONVERSATIONS: PARTIALLY IMPLEMENTED locally; Supabase schema is present but not used by the active UI. The overall state is hybrid design only, not a working system.

---

## 11. AUDIT OF AI USAGE TRACKING

### Relevant files
- `supabase/migrations/202609060001_eden_core.sql`
- `docs/EDEN_AI_FEATURE_MATRIX.md`

### Supabase schema
`public.ai_usage_events` includes:
- `id`
- `user_id`
- `request_id`
- `conversation_id`
- `model`
- `input_tokens`
- `output_tokens`
- `latency_ms`
- `status`
- `created_at`

### What is missing in app code
- The app does not write to this table in any repository or service.
- No usage event service exists.
- No cost tracking or provider cost model is implemented.
- No token counting from a provider is implemented.
- No latency or status recording from a live AI request is present.
- No usage UI exists.

### Status
AI USAGE TRACKING: SCHEMA EXISTS, but runtime recording is not implemented.

---

## 12. AUDIT OF DATABASE + RLS

### Supabase migration inspected
`supabase/migrations/202609060001_eden_core.sql`

### Tables defined
- `public.profiles`
- `public.user_settings`
- `public.ai_conversations`
- `public.ai_messages`
- `public.research_sessions`
- `public.research_session_items`
- `public.notifications`
- `public.ai_usage_events`

### Schema features
- Primary keys use UUID default `gen_random_uuid()`.
- Foreign keys reference `auth.users(id)` and other tables.
- Indexes exist for conversations, messages, research sessions, notifications, and usage events.
- `public.profiles` has a `role` with a check constraint.
- `public.ai_conversations` includes `user_id`, `title`, `mode`, `context_summary`, `incognito`, `archived_at`, timestamps.
- `public.ai_messages` includes `metadata jsonb` and a role check constraint.
- `public.ai_usage_events` includes request status and token counts.

### RLS status
All tables are enabled for Row-Level Security.

### RLS policy summary
- `profiles_owner_select` / `profiles_owner_insert` / `profiles_owner_update` / `profiles_owner_delete`
- `settings_owner`
- `conversations_owner`
- `messages_owner`
- `sessions_owner`
- `session_items_owner`
- `notifications_owner`
- `usage_owner`
- admin selects for conversations, sessions, usage events

### Authorization risk assessment
- `public.is_admin()` uses `SECURITY DEFINER` and checks `public.profiles` role.
- `public.prevent_profile_role_change()` also uses `SECURITY DEFINER` to restrict role changes.
- `handle_new_user()` uses `SECURITY DEFINER` to insert into `public.profiles` after auth user insert.
- The policies enforce user ownership checks using `auth.uid()`, which is the correct pattern.
- There is no evidence of service-role keys in the Flutter app source.
- However, without a backend server with secure JWT verification, the schema alone does not guarantee a production-safe AI backend.

### Conclustion
The database and RLS design are more mature than the app runtime. The main limitation is that the app does not yet call these tables in a real feature flow, and there is no secure server implementation verifying JWTs and enforcing server-side role logic beyond the migration file.

---

## 13. AUDIT OF LOCAL DATABASE

### Relevant files
- `lib/core/database/user_database_service.dart`
- `lib/core/database/eden_database_service.dart`
- `lib/core/database/database_models.dart`

### Local DB details
- `UserDatabaseService.databaseName = 'eden_user_data.db'`
- version = 2
- open() uses `getApplicationDocumentsDirectory()` and stores the DB in the app documents directory.
- Schema includes reading progress, history, bookmarks, highlights, notes, research sessions, local search history, reading plans, sync queue, and AI conversation tables.

### Bible asset DB details
- `EdenDatabaseService` copies the bundled asset `assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0.db` into the app documents directory if needed.
- It opens the DB in read-only mode.
- It uses database introspection to detect likely Bible tables and columns.
- It supports diagnostics for sample verse query, tables, object introspection, and integrity.

### Strengths
- Local offline-first design is real.
- The project separates user state from Bible DB data.
- There is a sync queue table, suggesting a planned synchronization story.

### Weaknesses
- No actual sync implementation exists.
- No FTS5 or semantic retrieval layer exists.
- No AI context item table in local DB.
- The local DB is not yet designed as a production RAG store or vector index.

### Status
LOCAL DATABASE: WORKS for offline reading and local user data; not yet sufficient for a production-grade Bible-aware AI retrieval architecture.

---

## 14. AUDIT OF FLUTTER EDEN AI UI

### Relevant file
- `lib/features/eden_ai/presentation/eden_ai_screen.dart`

### What exists
- Entry screen at `/eden-ai`
- Branded title and description
- Local research context card when a context label exists
- Disclosure card explaining source distinction
- Auth actions: `Create an Eden account` and `Sign in`
- Continue-reading action back to `/bible`
- Loading states via `FutureBuilder` for local research preparation

### What is missing
- Question input box
- Send action
- Message thread
- Streaming responses
- Cancel action
- Error handling for generation failures
- Retry button
- Conversation history screen
- Citation display
- Research Trail display with persisted events
- Conversation management actions
- Empty conversation states with meaningful actions
- Mode selection for ask/study/research/compare/word study/deep study

### Status
The UI is an access gate and informational research-prep screen, not a live AI chat or research workspace.

---

## 15. AUDIT OF ROUTING

### Relevant file
- `lib/app/router.dart`

### Current routes
- `/home`
- `/bible`
- `/bible/search`
- `/bible/research`
- `/bible/explorer`
- `/eden-ai`
- `/settings`
- `/profile`
- `/notifications`
- `/auth/login`
- `/auth/register`

### Routing assessment
- Eden AI is reached via `/eden-ai`, with optional query parameter `context`.
- Authentication routes exist and are separate.
- There is no route guard or auth wrapper for AI actions.
- The app does not enforce a protected route architecture for Eden AI.
- The app uses a shell route for the main app and separate routes for auth screens.
- There is no deep-link or session route for conversation IDs or research sessions.

### Status
ROUTING is functional for navigation but not yet enforceable for real AI auth gating or stateful conversation navigation.

---

## 16. AUDIT OF CONFIGURATION

### Relevant files
- `pubspec.yaml`
- `lib/core/constants/app_config.dart`
- `android/app/src/main/AndroidManifest.xml`
- `android/build.gradle.kts`
- `README.md`
- `docs/...` documentation files

### Findings
- `pubspec.yaml` does not declare AI provider SDKs or backend server dependencies.
- `AppConfig` reads build-time values:
  - `SUPABASE_URL`
  - `SUPABASE_ANON_KEY`
  - `EDEN_GATEWAY_URL`
- There is no `.env` file nor `.env.example` file in the project root.
- Android manifest and Gradle are standard Flutter-generated configuration and not specific to an AI service.
- The configuration appears to be an early-stage app config pattern rather than a complete production deployment configuration.

### Secret handling
- No provider API key, service-role key, or AI secret is committed in source.
- The code expects external values via `String.fromEnvironment`, which is the correct pattern for build-time secrets in Flutter.

### Conclusion
The project has a minimal config foundation but no complete deployment configuration for a real AI backend or provider.

---

## 17. AUDIT OF DEPENDENCIES

### `pubspec.yaml`
Declared dependencies:
- `flutter`
- `cupertino_icons`
- `flutter_riverpod`
- `go_router`
- `path`
- `path_provider`
- `sqflite`
- `supabase_flutter`

### Dependency assessment
- Supabase: USED for auth and client initialization.
- HTTP: PARTIALLY USED via `HttpClient` in `EdenAiGatewayClient`.
- Streaming: PARTIALLY USED as client-side line parsing, but no backend streaming support is present.
- SQLite: USED for local Bible DB and user DB.
- FTS: NOT IMPLEMENTED.
- Embeddings/vector search: MISSING.
- AI providers: MISSING.
- JSON: USED for request and stream parsing.
- Secure storage: NOT IMPLEMENTED as a separate security package.
- Networking: PARTIALLY USED for the gateway call.

### Summary
The dependency set is consistent with a local-first Bible app and an unconfigured AI integration boundary. It does not include the actual AI provider or gateway runtime dependencies required to operate a real service.

---

## 18. AUDIT OF TESTS

### Relevant files
- `test/unit/ai_context_builder_test.dart`
- `test/unit/authentication_state_test.dart`
- `test/unit/authentication_test.dart`
- `test/unit/bible_reference_parser_test.dart`
- `test/unit/database_models_test.dart`
- `test/unit/eden_ai_models_test.dart`
- `test/widget/navigation_test.dart`

### What is actually tested
- AI context builder: the repository has a unit test using a fake retriever.
- Authentication state and auth logic have test files.
- Bible reference parsing and database model tests exist.
- Navigation widget tests exist.

### What is not covered
- No real AI gateway integration test.
- No streaming server tests.
- No provider API contract tests.
- No JWT validation tests.
- No RLS validation tests.
- No conversation persistence integration tests.
- No citation tests.
- No usage tracking tests.

### Validation run evidence
I executed:
- `flutter test`
- `flutter analyze`

The tool returned no output for either command. This indicates the analyzer/test command did not emit failure output in the current session. I cannot claim a full pass beyond the fact that the command ran without emitted errors in this environment.

---

## 19. NON-DESTRUCTIVE VALIDATION RESULTS

### Commands executed
- `flutter test`
- `flutter analyze`

### Result
- `flutter test`: command produced no output from the tool; no failure text was returned.
- `flutter analyze`: command produced no output from the tool; no error text was returned.

### Interpretation
There is no visible static or test failure information in the current session output, but there is also no evidence of a fully implemented AI backend or successful runtime AI validation. This project is early-stage and the validation does not cover a real secure AI service, which is the main missing system.

---

## 20. IDENTIFICATION OF PLACEHOLDERS

### Real production implementation
- Local Bible database, search repository, and app shell
- Supabase auth boundary and user DB schema
- User local database for reading progress/bookmarks/highlights/notes
- Display-only research metadata and local context builder

### Temporary/mock implementation
- The AI gateway is intentionally configured as an unconfigured stub when environment values are absent.
- `EdenAiGatewayClient` uses a generic HTTP pattern but no real gateway is connected.
- Local `AIContextBuilder` is a bounded local computation, not a real retrieval system.
- The app’s research screens are informational, not live systems.

### Planned but unimplemented functionality
- Secure gateway backend
- Real AI provider API integration
- Streaming support on the backend
- Conversation history and persistence sync
- Citations and research-trail persistence
- Usage tracking and rate limiting
- Semantic/Bible RAG systems

---

## 21. SECURITY RISKS

### Findings
- No provider secrets are present in Flutter source code.
- Configuration values are expected at build time via `String.fromEnvironment`, which is a safer pattern than hardcoded keys.
- The Supabase schema uses `SECURITY DEFINER` functions, which can be valid but require careful review.
- The app is not yet using server-side JWT validation because there is no server-side gateway implementation.
- There is no explicit rate limiting or abuse protection in the codebase.
- There is no real backend layer to authorize request bodies or enforce resource ownership.
- The app does not currently expose a service-role key to client code, but a future gateway must never do this.

### Risk rating
Security is not yet robust enough for production AI use because the backend is absent and token validation is not implemented in a server runtime.

---

## 22. MISSING IMPLEMENTATION

### CRITICAL
- Secure backend gateway behind Supabase JWT validation
- Real AI provider integration (OpenAI/Anthropic/etc)
- Real streaming backend and event contract
- Authenticated client-to-server request pipeline
- Real Bible retrieval + context assembly from search results into prompt construction
- Production conversation persistence and retrieval

### HIGH
- Citation table + storage + UI display
- Research-trail persistence and AI event logging
- Usage tracking and status capture
- RLS and server-side validation tests
- Retry, timeout, and rate-limit handling
- Deployment environment configuration

### MEDIUM
- Semantic/Bible retrieval improvements
- Cross-reference and lexicon adapters
- FTS5 or vector indexes
- Provider cost tracking and quota enforcement
- Better local-to-cloud sync semantics

### LOW
- Advanced note-taking features for AI outputs
- UI refinements for conversation/history browsing
- Advanced analytics and experiment tracking

---

## 23. TARGET ARCHITECTURE

The project needs a real architecture like the following:

```text
                    ┌──────────────────────┐
                    │    Flutter Client    │
                    └──────────┬───────────┘
                               │
                               │ Supabase JWT / session
                               ▼
                    ┌──────────────────────┐
                    │   Eden AI Gateway    │
                    │   (Secure backend)    │
                    └──────────┬───────────┘
                               │
                 ┌─────────────┴─────────────┐
                 ▼                           ▼
      ┌──────────────────┐       ┌──────────────────────┐
      │ Supabase DB      │       │ Bible Retrieval      │
      │ profiles, convo  │       │ local SQLite + FTS   │
      │ usage, citations │       │ cross refs / search  │
      └────────┬─────────┘       └──────────┬───────────┘
               │                            │
               └─────────────┬──────────────┘
                             ▼
                    ┌──────────────────┐
                    │ AI Provider API  │
                    │ OpenAI/Anthropic │
                    │ or equivalent    │
                    └────────┬─────────┘
                             ▼
                    ┌──────────────────┐
                    │ AI Response +    │
                    │ citations +      │
                    │ usage + events   │
                    └──────────────────┘
```

### Actual project state
The actual project today is much smaller than the target architecture and stops at the local Bible app plus an unconfigured AI client contract.

---

## 24. IMPLEMENTATION ROADMAP

### PHASE 1 — Secure backend foundation
- Files involved: `lib/app/providers/eden_ai_providers.dart`, `lib/core/constants/app_config.dart`, future server-side project files
- Existing functionality: config gating and client abstraction
- Missing functionality: actual backend runtime, auth verification, provider integration, routes
- Implementation required: create server gateway with secure API endpoints and JWT validation
- Database changes: none in the Flutter app; server DB access to existing Supabase tables
- Security: never expose service-role keys; validate JWTs and user ownership
- Validation: integration test against a real secure gateway

### PHASE 2 — Supabase JWT verification and auth flow
- Files involved: `supabase/migrations/202609060001_eden_core.sql`, `lib/features/authentication/*`
- Existing functionality: Supabase auth client and user profile schema
- Missing functionality: server-side token validation, secure user context propagation
- Implementation required: backend verifies JWT against Supabase JWT secret or auth library, checks `auth.uid()`
- Database changes: ensure profile and AI tables retain ownership semantics
- Security: lock users to their own records and no client-supplied user_id trust
- Validation: token expired, invalid token, cross-user access tests

### PHASE 3 — AI provider integration
- Files involved: future provider client package and backend API route files
- Existing functionality: provider-neutral gateway contract in Flutter
- Missing functionality: provider runtime, API key management, request/response schemas, model configuration
- Implementation required: provider integration for selected LLM with streaming support
- Database changes: usage tracking and request metadata tables
- Security: key management outside code, secret rotation, rate limiting
- Validation: real API smoke tests with minimal payloads

### PHASE 4 — Bible context retrieval
- Files involved: `lib/features/bible/data/*`, `lib/features/eden_ai/data/bible_context_retriever.dart`
- Existing functionality: chapter, verse, and search retrieval from the local Bible DB
- Missing functionality: contextual retrieval from relevant passages and structured metadata
- Implementation required: build real retrieval logic beyond simple query matching; add better passage selection and references
- Database changes: optional FTS or vector tables if needed
- Security: ensure data remains local and only uses authorized user contexts
- Validation: tests for reference parsing, passage retrieval, length caps

### PHASE 5 — Streaming
- Files involved: `lib/features/eden_ai/data/eden_ai_gateway_client.dart`
- Existing functionality: client parser stub and generic protocol design
- Missing functionality: server-side event streaming and UI consumption
- Implementation required: implement SSE/WebSocket or HTTP chunk streaming with cancellation handling
- Database changes: optional storing of partial response states
- Security: validate streaming connections and auth tokens
- Validation: end-to-end stream test with partial tokens and completion

### PHASE 6 — Conversations
- Files involved: `lib/features/eden_ai/data/eden_ai_conversation_repository.dart`, `lib/core/database/user_database_service.dart`
- Existing functionality: local schema and repo methods exist
- Missing functionality: live conversation UI and sync semantics
- Implementation required: connect UI to repository and backend, add metadata, model names, timestamps, ownership policies
- Database changes: add provider/model columns and message metadata if necessary
- Security: enforce user ownership checks, avoid unauthenticated writes
- Validation: conversation create-save-load-delete tests

### PHASE 7 — Citations
- Files involved: future server citations tables and UI rendering files
- Existing functionality: event parser concept exists, database tables absent
- Missing functionality: citation storage, retrieval, validation, rendering
- Implementation required: attach source references to message and response records
- Database changes: `ai_citations` table and references to conversation/message/verse
- Security: ensure only owning user can access citations
- Validation: verify citations connect to bible references and persist correctly

### PHASE 8 — Research Trail
- Files involved: `lib/core/database/user_database_service.dart`, future research service files
- Existing functionality: research tables and metadata screens
- Missing functionality: stored sessions/events for search, retrieval, citation, generation, errors
- Implementation required: create complete research event model and UI
- Database changes: tables for sessions, events, source provenance
- Security: user ownership and read/write restrictions
- Validation: lifecycle tests for create, append event, complete, archive

### PHASE 9 — Usage and rate limiting
- Files involved: `supabase/migrations/202609060001_eden_core.sql`, server gateway
- Existing functionality: usage schema exists with tokens and status fields
- Missing functionality: request instrumentation, billing/cost model, rate limiting, abuse prevention
- Implementation required: record input/output tokens and latency on each request
- Database changes: maybe add cost and provider fields
- Security: enforce quotas and block abusive requests
- Validation: request counts and status tests

### PHASE 10 — Testing and deployment
- Files involved: whole project test suite and build environment
- Existing functionality: minimal tests exist
- Missing functionality: provider and gateway integration tests, E2E validation, environment config verification
- Implementation required: add secure config, CI, and real-device validation
- Database changes: migration verification in staging
- Security: production secret management and environment checks
- Validation: end-to-end smoke tests on staging and prod-like env

---

## 25. REQUIRED DATABASE CHANGES

Only the changes that are actually necessary for a production-ready Eden AI are listed here.

### `public.ai_citations`
- Purpose: store source citations tied to AI messages/responses.
- Suggested columns:
  - `id uuid primary key default gen_random_uuid()`
  - `message_id uuid references public.ai_messages(id) on delete cascade`
  - `user_id uuid references auth.users(id) on delete cascade`
  - `source_type text not null`
  - `source_label text not null`
  - `content text not null`
  - `reference text`
  - `created_at timestamptz not null default now()`
- Index: on `message_id`, `user_id`, `created_at`
- RLS: owner-only select/insert/update/delete policies
- Reason: citations are a core requirement for Bible-grounded AI output.

### `public.research_events`
- Purpose: track research sessions, searches, context retrieval, AI steps, and errors.
- Suggested columns:
  - `id uuid primary key default gen_random_uuid()`
  - `session_id uuid references public.research_sessions(id) on delete cascade`
  - `user_id uuid references auth.users(id) on delete cascade`
  - `event_type text not null`
  - `event_data jsonb not null default '{}'::jsonb`
  - `created_at timestamptz not null default now()`
- Index: on `session_id`, `user_id`, `created_at`
- RLS: owner-only access
- Reason: need to persist research trail and provenance.

### `public.ai_messages`
- Add columns if needed:
  - `model text`
  - `provider text`
  - `status text`
  - `message_order integer`
  - `streaming boolean default false`
- Index: `conversation_id, created_at` already present; may add `user_id, conversation_id`
- Reason: production conversation persistence requires provider metadata and realtime status.

### `public.ai_usage_events`
- Add columns if needed:
  - `provider text`
  - `cost numeric`
  - `error_message text`
  - `request_status text`
- Index: by user and created_at already present
- RLS: owner read, admin read
- Reason: usage and cost tracking are required for production operations.

### `public.ai_conversations`
- Add columns if needed:
  - `model text`
  - `provider text`
  - `archived_at timestamptz`
  - `last_message_at timestamptz`
- Index: existing indexes are sufficient start, but additional composite indexes may be needed.
- Reason: conversation metadata should reflect the actual AI session and provider.

---

## 26. REQUIRED BACKEND

### Mandatory backend runtime
- A secure server-side API runtime using a framework like Node/Express, Deno, Bun, or any server stack that can validate Supabase JWTs and call a selected AI provider.
- This project currently has no backend runtime code.

### Endpoints required
- `POST /api/eden-ai/chat`
- `GET /api/eden-ai/conversations`
- `POST /api/eden-ai/conversations`
- `GET /api/eden-ai/conversations/:id/messages`
- `POST /api/eden-ai/citations`
- `GET /api/eden-ai/research-sessions`
- `POST /api/eden-ai/stream`

### Authentication and authorization
- Validate Supabase JWT and extract `sub` or `user_id`
- Ensure users can only access their own conversations and research sessions
- Enforce provider and request-specific access policies

### AI provider integration
- One real provider must be chosen and configured
- Implement request/response schema, timeout, retries, and error mapping
- Store usage events after each request

### Streaming mechanism
- SSE or WebSocket recommended
- Server sends incremental tokens and completion states
- UI handles `delta`, `citation`, `research_step`, and `completed` events

### Database access
- Use a backend service layer that reads and writes Supabase or Postgres data securely
- Validate all user IDs from JWT, not from client payload

### Environment variables
- `SUPABASE_URL`
- `SUPABASE_SERVICE_ROLE` or equivalent secure server-only secret
- `AI_PROVIDER_API_KEY`
- `AI_PROVIDER_MODEL`
- `EDEN_GATEWAY_URL` if the gateway is publicly accessible

### Rate limiting
- Request quotas, per-user limits, and abuse protection are required.

### Error handling
- 401, 403, 429, 5xx must be mapped to user-safe and debug-safe flows

### Deployment requirements
- Vercel, Supabase Edge Function, Cloud Run, Azure Function, or equivalent containerized server
- Secure env var management
- Monitoring and logging

---

## 27. REQUIRED FLUTTER CHANGES

These are the exact areas that will eventually need modification if the project is to become a working Eden AI app.

- `lib/app/providers/authentication_providers.dart`
- `lib/app/providers/eden_ai_providers.dart`
- `lib/app/router.dart`
- `lib/core/constants/app_config.dart`
- `lib/core/database/user_database_service.dart`
- `lib/features/eden_ai/data/eden_ai_gateway.dart`
- `lib/features/eden_ai/data/eden_ai_gateway_client.dart`
- `lib/features/eden_ai/data/eden_ai_conversation_repository.dart`
- `lib/features/eden_ai/data/bible_context_retriever.dart`
- `lib/features/eden_ai/domain/ai_context_builder.dart`
- `lib/features/eden_ai/domain/eden_ai_models.dart`
- `lib/features/eden_ai/presentation/eden_ai_screen.dart`
- `lib/features/authentication/data/supabase_authentication_repository.dart`
- `lib/features/authentication/presentation/authentication_screen.dart`
- Potentially new files for conversation UI, streaming UI, citation widgets, research trail widgets, and AI response components

These are not to be modified in this audit step; they are part of the future implementation plan.

---

## 28. OVERALL EDEN AI READINESS

- Authentication: 35%
- Gateway: 5%
- AI Provider: 0%
- Bible Retrieval: 45%
- RAG/Context: 30%
- Streaming: 15%
- Citations: 0%
- Research Trail: 25%
- Conversations: 35%
- Usage Tracking: 20%
- Database: 50%
- RLS/Security: 40%
- Testing: 30%
- Deployment: 0%

### OVERALL EDEN AI READINESS: 22%

This score is intentionally conservative because the project does not yet have a real backend gateway, provider integration, citations, or secure live AI workflow. It has a promising foundation, but it is not production-ready AI functionality.

---

## 29. WHAT MUST BE IMPLEMENTED NEXT

### 1) Secure backend gateway with Supabase JWT verification
1. What needs to be built
   - A real backend service that accepts Eden AI requests, validates Supabase JWTs, calls an LLM provider, and returns a streamed response.
2. Why it is needed
   - The app currently has only a client-side contract and no live backend to complete generation.
3. Which existing files it connects to
   - `lib/app/providers/eden_ai_providers.dart`
   - `lib/core/constants/app_config.dart`
   - `lib/features/eden_ai/data/eden_ai_gateway_client.dart`
   - `supabase/migrations/202609060001_eden_core.sql`
4. Which new files would eventually be needed
   - `server/index.ts` or equivalent
   - `server/routes/eden-ai.ts`
   - `server/lib/auth/supabase.ts`
   - `server/lib/providers/llm.ts`
   - `server/lib/streaming/sse.ts`
5. Database requirements
   - Use the existing Supabase tables for conversations, messages, usage events, and future citations.
6. Security requirements
   - Validate JWTs on every request, never trust client-supplied user IDs, never embed service-role keys in Flutter.
7. How it should be tested
   - Integration tests for valid JWT, invalid tokens, unauthorized access, and provider call success/failure.

### 2) AI provider integration and request schema
1. What needs to be built
   - A single provider adapter with request/response schema, model config, retries, and timeout handling.
2. Why it is needed
   - The current code has no provider implementation at all.
3. Which existing files it connects to
   - `lib/features/eden_ai/data/eden_ai_gateway.dart`
   - `lib/features/eden_ai/data/eden_ai_gateway_client.dart`
4. Which new files would eventually be needed
   - `server/lib/providers/openai.ts` or provider-specific adapter
   - `server/lib/ai/request-schema.ts`
   - `server/lib/ai/response-parser.ts`
5. Database requirements
   - Store model, provider, token counts, latency, and status in usage tracking tables.
6. Security requirements
   - Secret management outside source control, proper rate limits, and safe error handling.
7. How it should be tested
   - Unit tests for request building, retries, error mapping, and usage capture.

### 3) Real Bible context pipeline
1. What needs to be built
   - End-to-end retrieval of verse context and relevant Bible passages into an AI prompt.
2. Why it is needed
   - The project has local Bible search, but not a real context-to-prompt RAG flow.
3. Which existing files it connects to
   - `lib/features/bible/data/bible_search_repository.dart`
   - `lib/features/bible/data/bible_repository.dart`
   - `lib/features/eden_ai/data/bible_context_retriever.dart`
   - `lib/features/eden_ai/domain/ai_context_builder.dart`
4. Which new files would eventually be needed
   - `server/lib/retrieval/bible-context.ts`
   - `server/lib/retrieval/context-window.ts`
   - `server/lib/retrieval/reference-normalizer.ts`
5. Database requirements
   - Possibly add FTS or vector indexes if semantic retrieval is required.
6. Security requirements
   - Only use records belonging to the user’s authorized request context.
7. How it should be tested
   - Input variations for book/chapter/verse, reference detection, and context-capping behavior.

### 4) Conversation persistence and history
1. What needs to be built
   - A working conversation lifecycle with create, save, list, read, delete, and message metadata.
2. Why it is needed
   - Local tables exist, but there is no complete production flow connected to the UI or backend.
3. Which existing files it connects to
   - `lib/core/database/user_database_service.dart`
   - `lib/features/eden_ai/data/eden_ai_conversation_repository.dart`
   - `supabase/migrations/202609060001_eden_core.sql`
4. Which new files would eventually be needed
   - `lib/features/eden_ai/presentation/conversation_history_screen.dart`
   - `lib/features/eden_ai/data/ai_conversation_service.dart`
5. Database requirements
   - Add provider/model columns, metadata, and citation relationships if needed.
6. Security requirements
   - Enforce `user_id` ownership checks and restrict writes to authorized users.
7. How it should be tested
   - CRUD tests and access tests for user isolation.

### 5) Citations, research trail, and usage tracking
1. What needs to be built
   - Citation tables, research event tracking, and usage logging.
2. Why it is needed
   - These are required for grounded AI and production-quality compliance and debugging.
3. Which existing files it connects to
   - `supabase/migrations/202609060001_eden_core.sql`
   - `lib/features/eden_ai/data/eden_ai_gateway_client.dart`
4. Which new files would eventually be needed
   - `server/lib/usage/usage-tracker.ts`
   - `server/lib/research/research-events.ts`
   - `server/lib/citations/citation-service.ts`
5. Database requirements
   - Create citation and research-event tables; extend usage tables with provider, tokens, and cost.
6. Security requirements
   - Ensure only the owning user can read their citations and research data.
7. How it should be tested
   - Insert and query tests for ownership, event logging, and citation rendering.

---

## CONCLUSION

Eden is in a promising early stage. It has a functioning offline Bible app, a local SQLite architecture, a user database, and an intentionally blocked AI layer. However, the project does not yet contain a real backend gateway, provider integration, streaming pipeline, citations, research trail, or production AI persistence. The key requirement is not a UI redesign; it is the construction of a secure backend gateway behind the existing Flutter abstraction and a complete Bible-grounded context pipeline.

The project is not ready for live AI use, but the architectural skeleton is real enough to support a responsible implementation plan.

---

## FINAL STATUS
- Auth boundary: PARTIALLY IMPLEMENTED
- Local Bible retrieval: IMPLEMENTED
- AI gateway abstraction: PARTIALLY IMPLEMENTED
- Real AI backend: NOT IMPLEMENTED
- Real AI provider: NOT IMPLEMENTED
- Streaming: PARTIALLY IMPLEMENTED AS CLIENT CONTRACT ONLY
- Citations: NOT IMPLEMENTED
- Research trail: PARTIALLY IMPLEMENTED (design only)
- Conversations: PARTIALLY IMPLEMENTED (local schema only)
- Usage tracking: SCHEMA EXISTS, APP CODE NOT IMPLEMENTED
- Production readiness: LOW
