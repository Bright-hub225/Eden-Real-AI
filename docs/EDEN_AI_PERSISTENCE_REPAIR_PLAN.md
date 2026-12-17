# Eden AI Persistence Repair Plan

## Scope and evidence labels

This report compares every checked-in Supabase migration relevant to Eden AI with the current gateway persistence code, traces persistence effects on streaming, inspects the local conversation/citation lifecycle, and records the local Bible database integration. It is an audit and repair plan only.

- **VERIFIED IN CURRENT SOURCE**: directly present in the workspace source or checked-in migration.
- **VERIFIED BY READ-ONLY DATABASE INSPECTION**: observed in the existing inventory test's read-only SQLite queries.
- **SNAPSHOT ONLY**: taken from a pre-existing generated database report, not freshly checked here.
- **NOT VERIFIED**: requires a live Supabase schema, provider, or other unavailable runtime.
- **PROPOSED REPAIR**: a recommendation, not an implemented change.

No Supabase connection or database write was made. No migration, source test, or build was run for this persistence audit. A previous targeted local-database inventory in this session was read-only and passed; its results are distinguished below from migration evidence.

## 1. Executive summary

1. **VERIFIED IN CURRENT SOURCE:** the three SQL files under `supabase/migrations/` define the relevant schema. `202609150002_profile_storage.sql` changes the avatars storage bucket/policies and does not alter Eden AI tables.
2. The original audit snapshot identified mismatches involving `is_incognito`, message sequencing, research events, usage, and citations. The incognito and usage findings have since been superseded by Section 15; the remaining findings are not revalidated by this repair.
3. **NOT VERIFIED:** whether the deployed Supabase database differs from the checked-in migrations. The environment has no `SUPABASE_URL`, service-role key, Supabase access token, or `DATABASE_URL`; no `supabase` CLI or `psql` was available; `server/.env` is absent. Only the name `.env.example` was observed and its contents were not read. No live query was attempted.
4. The persistence unit tests use mocked Supabase clients and explicitly assert several payloads that conflict with the migration schema. The gateway tests inject a fake persistence implementation. They are not migration compatibility tests.
5. The local citation verifier can verify generated references against supplied KJV context and the bundled database, but citations are held in controller/message memory. The local conversation schema stores message text/status only; reopening a conversation does not restore citations. The server has a `saveCitation` method, but the gateway does not call it, and its payload conflicts with the citation migration.
6. **VERIFIED BY READ-ONLY DATABASE INSPECTION:** the bundled local research tables contain populated but uneven datasets. There are 11,847 lexicon rows but only 2 Greek entries in the inventory distribution, and 8,674 morphology rows all reported as Hebrew/Aramaic. A John 3:16 join returned 27 Strong-linked occurrences but zero entries satisfying the test's same-language `VERIFIED` join. These are coverage cautions, not a global accuracy verdict.
7. Recommended sequence: first have an authorized operator inspect the deployed schema and migration history; then select a canonical contract; then repair backend payloads and tests additively. Add local durable citation storage only if citations are required to survive conversation reload.

## 2. Migration inventory and actual schema

### Migration files inspected

- [202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql): defines conversations, messages, research sessions/items, and usage events, among other core tables.
- [202609070002_eden_ai_phase1.sql](../supabase/migrations/202609070002_eden_ai_phase1.sql): adds two nullable usage columns and defines citations and a separate research-events table.
- [202609150002_profile_storage.sql](../supabase/migrations/202609150002_profile_storage.sql): only creates/configures the avatars storage bucket and policies; it does not alter Eden AI tables.

No other `*.sql` migration files were found in the workspace. The definitions below describe the checked-in migration schema only, not the live deployment.

### Table definitions

All IDs described as `uuid` use `gen_random_uuid()` defaults where noted. Timestamps are `timestamptz`. Unless noted, no additional uniqueness or check constraints are defined beyond primary/foreign keys.

#### `public.ai_conversations` — core migration

| Column | Type | Nullability/default | Key/constraint |
|---|---|---|---|
| `id` | `uuid` | `NOT NULL`, `DEFAULT gen_random_uuid()` | Primary key |
| `user_id` | `uuid` | `NOT NULL` | FK `auth.users(id) ON DELETE CASCADE` |
| `title` | `text` | `NOT NULL` | None |
| `mode` | `text` | `NOT NULL` | No mode check constraint |
| `context_summary` | `text` | `NOT NULL DEFAULT ''` | None |
| `incognito` | `boolean` | `NOT NULL DEFAULT false` | None |
| `archived_at` | `timestamptz` | Nullable | None |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()` | None |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()` | None |

RLS is enabled. `conversations_owner` permits owner-scoped operations; an admin select policy is also defined. An index orders a user's conversations by `updated_at DESC`.

#### `public.ai_messages` — core migration

| Column | Type | Nullability/default | Key/constraint |
|---|---|---|---|
| `id` | `uuid` | `NOT NULL`, `DEFAULT gen_random_uuid()` | Primary key |
| `conversation_id` | `uuid` | `NOT NULL` | FK `ai_conversations(id) ON DELETE CASCADE` |
| `user_id` | `uuid` | `NOT NULL` | FK `auth.users(id) ON DELETE CASCADE` |
| `role` | `text` | `NOT NULL` | Check: `user`, `assistant`, or `system` |
| `content` | `text` | `NOT NULL` | None |
| `metadata` | `jsonb` | `NOT NULL DEFAULT '{}'::jsonb` | None |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()` | None |

RLS is enabled with an owner policy that also checks the parent conversation belongs to the same user. The migration indexes `(conversation_id, created_at)`. There is **no `sequence_number` column** in the checked-in schema.

#### `public.ai_citations` — AI phase migration

| Column | Type | Nullability/default | Key/constraint |
|---|---|---|---|
| `id` | `uuid` | `NOT NULL`, `DEFAULT gen_random_uuid()` | Primary key |
| `message_id` | `uuid` | `NOT NULL` | FK `ai_messages(id) ON DELETE CASCADE` |
| `user_id` | `uuid` | `NOT NULL` | FK `auth.users(id) ON DELETE CASCADE` |
| `source_type` | `text` | `NOT NULL` | None |
| `source_label` | `text` | `NOT NULL` | None |
| `content` | `text` | `NOT NULL` | None |
| `reference` | `text` | Nullable | None |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()` | None |

There is no `conversation_id`, `citation_type`, `source`, or `metadata` column in this migration. Indexes cover `(message_id, created_at)` and `(user_id, created_at DESC)`. The RLS policy requires the citation's message to belong to the same user.

#### `public.research_sessions` — core migration

| Column | Type | Nullability/default | Key/constraint |
|---|---|---|---|
| `id` | `uuid` | `NOT NULL`, `DEFAULT gen_random_uuid()` | Primary key |
| `user_id` | `uuid` | `NOT NULL` | FK `auth.users(id) ON DELETE CASCADE` |
| `title` | `text` | `NOT NULL` | None |
| `description` | `text` | `NOT NULL DEFAULT ''` | None |
| `status` | `text` | `NOT NULL DEFAULT 'active'` | Check: `active`, `completed`, or `archived` |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()` | None |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()` | None |
| `completed_at` | `timestamptz` | Nullable | None |

RLS is enabled with owner and admin-select policies. An index covers `(user_id, updated_at DESC)`.

#### `public.research_session_items` — core migration

| Column | Type | Nullability/default | Key/constraint |
|---|---|---|---|
| `id` | `uuid` | `NOT NULL`, `DEFAULT gen_random_uuid()` | Primary key |
| `session_id` | `uuid` | `NOT NULL` | FK `research_sessions(id) ON DELETE CASCADE` |
| `user_id` | `uuid` | `NOT NULL` | FK `auth.users(id) ON DELETE CASCADE` |
| `item_type` | `text` | `NOT NULL` | None |
| `item_key` | `text` | `NOT NULL` | No default |
| `content` | `jsonb` | `NOT NULL DEFAULT '{}'::jsonb` | None |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()` | None |

RLS is enabled with a policy requiring the parent research session to belong to the same user. There is no `metadata`, `reference`, `title`, `source`, `provenance_type`, or `source_identifier` column in this definition.

#### `public.research_events` — AI phase migration

| Column | Type | Nullability/default | Key/constraint |
|---|---|---|---|
| `id` | `uuid` | `NOT NULL`, `DEFAULT gen_random_uuid()` | Primary key |
| `session_id` | `uuid` | `NOT NULL` | FK `research_sessions(id) ON DELETE CASCADE` |
| `user_id` | `uuid` | `NOT NULL` | FK `auth.users(id) ON DELETE CASCADE` |
| `event_type` | `text` | `NOT NULL` | None |
| `event_data` | `jsonb` | `NOT NULL DEFAULT '{}'::jsonb` | None |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()` | None |

RLS requires ownership of the referenced research session. Indexes cover `(session_id, created_at)` and `(user_id, created_at DESC)`. The gateway does not write to this table in the current source.

#### `public.ai_usage_events` — core plus AI phase migrations

| Column | Type | Nullability/default | Key/constraint |
|---|---|---|---|
| `id` | `uuid` | `NOT NULL`, `DEFAULT gen_random_uuid()` | Primary key |
| `user_id` | `uuid` | `NOT NULL` | FK `auth.users(id) ON DELETE CASCADE` |
| `request_id` | `text` | Nullable | None |
| `conversation_id` | `uuid` | Nullable | FK `ai_conversations(id) ON DELETE SET NULL` |
| `model` | `text` | Nullable | None |
| `input_tokens` | `integer` | Nullable | None |
| `output_tokens` | `integer` | Nullable | None |
| `latency_ms` | `integer` | Nullable | None |
| `status` | `text` | `NOT NULL` | No check constraint |
| `provider` | `text` | Nullable; added by phase migration | None |
| `error_message` | `text` | Nullable; added by phase migration | None |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()` | None |

RLS allows owner/admin selection. The migration does not define `event_type`, `model_name`, `total_tokens`, `success`, `error_code`, or `metadata`. The owner policy is select-only; server writes use the service-role client.

## 3. Backend persistence operation inventory

`SupabasePersistence` is the concrete gateway implementation. The only production call sites found are in [index.ts](../server/src/index.ts); `main.ts` constructs the server and persistence. No other module calls its methods. The Supabase client uses the configured service-role key, while user IDs passed to methods come from the gateway's verified Supabase token.

| Operation / call site | Read/write and payload | Migration contract | Failure timing and handling |
|---|---|---|---|
| `resolveConversation` / `index.ts` before provider | Incognito returns `null`. Existing ID: `SELECT id FROM ai_conversations WHERE id = ? AND user_id = ?`. New: inserts `user_id`, `title`, `mode`, `is_incognito`; reads returned `id`. | Existing-ID select fields exist. New insert's `user_id` UUID, title/mode text exist; migration calls the boolean `incognito`, not `is_incognito`. Other row fields have defaults. | Wraps Supabase error as `SupabasePersistenceError`; missing existing conversation becomes `AccessDeniedError`. Runs before provider and before response headers. Generic persistence error becomes HTTP 502 / “AI provider unavailable”; no token stream. |
| `getNextSequenceNumber` / `saveMessage` | Selects `sequence_number` by conversation/user, descending, limit 1; calculates max+1. | `ai_messages.sequence_number` is absent. | Select failure throws wrapped persistence error. On the first user-message save, this occurs before provider generation. |
| `saveMessage` / `index.ts` before and after generation | Inserts `user_id`, `conversation_id`, `role`, `content`, `sequence_number`, `metadata`; then updates conversation `updated_at`. Migration has matching IDs, role/content/metadata, and timestamp update; it has no `sequence_number`. `role` check permits `user`/`assistant`. | Partial match; sequence field is a confirmed mismatch. `metadata` is JSONB. `created_at` is defaulted by SQL. | Before provider for user message; after all provider tokens for assistant message. A pre-header error prevents tokens. A post-token error causes an NDJSON error instead of completion. |
| `saveCitation` (no production caller found) | Reads `id, conversation_id, user_id` from `ai_messages` by message/user. Inserts `message_id`, `conversation_id`, `user_id`, `citation_type`, `reference`, optional `source`, `source_type`, and `metadata.content/label`. | The ownership read fields exist. The citation insert does not match `ai_citations`: `source_label` and `content` are required; `conversation_id`, `citation_type`, `source`, and `metadata` are absent. | Wraps select/insert failures; missing/foreign-owned message becomes `AccessDeniedError`. No current stream impact because `index.ts` never calls it. |
| `startResearch` / `index.ts` before provider | Incognito returns `null`; otherwise inserts `user_id`, `title`, `description`, `status='active'`, returns session ID. | All inserted columns exist; status is allowed. Other timestamps/ID have defaults. | Runs before provider/headers. Error prevents generation and is returned as generic 502 unless it is an access/validation error. |
| `recordResearchEvent` / `emitResearch` in `index.ts` | Reads session `id` by `id,user_id`, then inserts into `research_session_items`: `session_id`, `user_id`, `item_type`, `metadata`, `content`, `reference`, `title`, `source`, `provenance_type`, `source_identifier`. | `session_id`, `user_id`, `item_type`, `content` exist, but required `item_key` is omitted; several payload columns are absent. `content` is supplied as a string/stringified JSON although column type is JSONB; this may be valid JSONB scalar syntax but is not the declared object-shaped event contract. | `emitResearch` writes a `research_step` event to the HTTP response, then awaits persistence. Called after HTTP headers and `started`, before the token loop. Failure is caught and emits a generic NDJSON `error`; provider request setup has already occurred, but provider tokens are not yet consumed/forwarded. |
| `finalizeResearch` / `index.ts` | Calls `finalize_eden_ai_research` once with the verified user, Research session, completed checkpoint state/items, and expected revision. | The additive finalization migration locks and validates the owned Research session, invokes the checkpoint RPC, and updates `status`, `completed_at`, and `updated_at` in the same PostgreSQL transaction. Exact retries at the immediately preceding revision are idempotent; stale or conflicting calls raise a revision conflict. | Runs after assistant-message and required citation persistence, before the final answer token. RPC failure emits the existing error response and prevents the final token and completion events; there is no separate completion fallback update. |
| `recordUsage` / `index.ts` | Inserts `user_id`, `request_id`, `conversation_id`, `model`, `provider`, `input_tokens`, `output_tokens`, `latency_ms`, `status`, and `error_message`. | Matches the columns declared by the core and AI phase migrations. Production migration state and write authorization are not verified. | Success usage insert occurs after required conversation/research persistence. Usage remains best-effort and does not invalidate a completed answer. |
| `safeRecordFailure` / catch in `index.ts` | Calls the same `recordUsage` with `status='failed'`, null token counts, and generic error text. | Matches the same migration contract. | Failure remains best-effort; a second failure is logged without replacing the original request error. |

`resolveConversation` and `saveMessage` also enforce ownership by filtering on the verified `user_id`. `touchConversation`, completion, and research-session reads/updates include user filters. `saveCitation` checks message ownership. The service-role client bypasses RLS, so deriving `user_id` only from verified claims and retaining these ownership predicates is important.

### Stream ordering and persistence effect

The gateway order is: authenticate/rate-limit/parse -> resolve conversation -> save user message -> start research session -> make provider request -> write response headers and `started` -> persist initial research events -> consume provider output -> persist assistant message and required citations -> atomically persist the final investigation checkpoint and Research-session completion -> record usage -> emit the final answer token -> persist/emit the completed checkpoint event -> emit `generation_completed` and `completed`.

Errors before headers return a JSON error (generic 502 for persistence errors). Errors after headers return `{type:"error"}` and no `completed`. A failed assistant or citation write prevents atomic finalization. A failed finalization has no best-effort session-completion update; interruption checkpoint handling remains separate from successful completion. Failure telemetry is best-effort.

## 4. Schema compatibility matrix

Classifications compare checked-in SQL with current persistence source, not a live database.

| Contract item | Classification | Evidence and impact if live DB matches migrations |
|---|---|---|
| Conversation `incognito` vs database `is_incognito` | **SUPERSEDED BY SECTION 15** | The gateway retains `incognito` in its request contract and uses `is_incognito` only in the database payload. |
| `ai_messages.sequence_number` | **CONFIRMED MISMATCH** | Backend selects/orders/inserts a column absent from migration. User-message persistence fails before provider tokens; assistant save would also fail if reached. Existing persistence tests mock the column. |
| `research_session_items.item_key` | **CONFIRMED MISMATCH** | Migration requires non-null `item_key` with no default; event writer omits it. The writer also includes columns not in the migration. |
| `research_events` table | **CONFIRMED MISMATCH** | Phase migration defines `research_events(event_type,event_data)` but no server operation writes to it. `recordResearchEvent` instead targets `research_session_items`. These are distinct tables, not aliases. |
| `event_type` | **CONFIRMED MISMATCH** | It is required by `research_events`, but the writer targets another table. The usage writer also sends `event_type` to `ai_usage_events`, where it is not defined. |
| `model_name` vs usage `model` | **CONFIRMED MISMATCH** | Server inserts `model_name`; SQL defines `model`. |
| `total_tokens` | **CONFIRMED MISMATCH** | Server inserts it; SQL has input/output counts only. |
| `success` vs required `status` | **CONFIRMED MISMATCH** | Server inserts a boolean `success` and omits the required text `status`. |
| Usage `request_id`, `provider`, `error_message` | **CONDITIONALLY COMPATIBLE** | Columns exist, but the writer puts these values only inside an undeclared `metadata` object instead of their defined columns. Since these columns are nullable, omission alone may not reject an insert, but loses the intended indexed/queryable values. |
| Citation `source_type` | **CONFIRMED MATCH** | Both schema and payload include `source_type`. |
| Citation `citation_type` | **CONFIRMED MISMATCH** | Payload adds `citation_type`, absent from migration. |
| Citation `source_label` | **CONFIRMED MISMATCH** | Migration requires it; payload omits it and places a label in `reference`/metadata instead. |
| Citation `content` | **CONFIRMED MISMATCH** | Migration requires top-level text `content`; payload nests it in metadata and omits the column. |
| Citation `conversation_id` | **CONFIRMED MISMATCH** | Payload includes it; migration has no such column. It can be derived by joining `message_id` to `ai_messages` if needed. |
| Research session creation/status/completion | **CONFIRMED MATCH** | `user_id`, `title`, `description`, `status`, `completed_at`, and `updated_at` align with migration types/defaults/status check. |
| Conversation/message ownership reads and `updated_at` update | **CONFIRMED MATCH** | Referenced columns and user filters exist in migrations. |
| Deployed Supabase schema | **NOT VERIFIED** | No authorized live inspection connection is available in this environment. |

These are confirmed source-to-migration mismatches. They are not proof that the deployed database has those same definitions or that a live request currently fails.

## 5. Confirmed mismatches and operational impact

The highest-risk mismatch chain, **if** migrations are the deployed schema, is:

1. A new regular conversation fails at `ai_conversations.is_incognito` before provider generation.
2. An existing regular conversation would fail on `ai_messages.sequence_number` when the user message is saved.
3. If those are addressed, initial `recordResearchEvent` writes to `research_session_items` with no required `item_key` and unknown columns. The response has already emitted `started`; the client receives an error before any token deltas.
4. If generation reaches the end, incompatible usage persistence can make the request fail after tokens were streamed and before the `completed` event.
5. Incognito skips conversation and research-session persistence, but success usage is still attempted; usage mismatch can still prevent normal completion.

`saveCitation` has a confirmed schema mismatch but no current gateway caller, so it does not presently block the normal stream through `index.ts`. It is not a working durable citation path until both the payload and call lifecycle are aligned.

## 6. Live-schema verification status

**NOT VERIFIED:** no live Supabase schema was queried. Safe inspection prerequisites were absent: the inspected Supabase/database environment variables were unset, no `supabase` CLI or `psql` executable was available, and `server/.env` was absent. Only the filename `.env.example` was observed; it was not opened. No environment values or credentials were printed.

Therefore:

- The schema dictionary and compatibility matrix above are for the three checked-in migrations.
- The applied migration list, production columns, indexes, policies, and rows remain unknown.
- Do not deploy a repair based only on this report. An authorized deployment owner should perform a read-only schema/migration-history check, then compare it to source.

## 7. Citation lifecycle assessment

1. **Retrieval:** `LocalBibleContextRetriever` obtains KJV verses through `BibleSearchRepository`; results are labeled as local Bible records.
2. **Context construction:** `AIContextBuilder` bounds/deduplicates evidence and passes context to the gateway. The provider receives formatted context and instructions not to invent citations.
3. **Generation/streaming:** the provider streams plain text tokens. The gateway does not emit a citation event or call `saveCitation`. The Flutter gateway can decode a `citation` event, but no corresponding server write was found; the controller does not use that event as the citation source.
4. **Parsing:** on completion, `EdenAiChatController._completeAssistant` parses references from the assembled answer text.
5. **Verification:** `EdenAiCitationEvidenceVerifier` requires a citation to be supported by trusted local Scripture context and requested translation. The controller then resolves the reference locally and verifies exact supplied verse text/range against the database. Unsupported or mismatching citations remain marked unverified.
6. **In-memory UI:** verified/unverified citations are attached to the current `EdenAiChatMessage` and rendered for citation navigation.
7. **Local persistence:** `_completeAssistant` saves only message ID, conversation ID, role, content, status, and timestamp through `EdenAiConversationRepository`. `user_database_service.dart` defines no local citation table/column.
8. **Reload:** `_loadMessages` reconstructs role/text/status only. Citation lists default to empty and are neither reloaded nor reverified from stored evidence.
9. **Server persistence:** `SupabasePersistence.saveCitation` exists but has no production caller, and its payload mismatches the migration as shown above.

**Conclusion:** citations do **not** survive local conversation reload in the current schema/path; they exist in memory after generation only. Verification is meaningful for KJV verse evidence at generation time, but no durable evidence/citation record links the answer to that verification.

## 8. Local Bible database integration

### Access and repository wiring

- `AppConfig.databaseAsset` identifies `assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0.db`.
- `EdenDatabaseService.open()` resolves/copies the bundled asset and opens the application copy with `readOnly: true`.
- `BibleSearchRepository` supports normalized reference lookup, FTS when available, and fallback text search. `LocalBibleContextRetriever` is wired into `AIContextBuilder` by `eden_ai_providers.dart`.
- `BibleResearchRepository` separately implements Strong's, Hebrew/Greek lexicon, morphology, cross-reference, topic, place, study-note, and deep-research operations. `DeepResearchScreen` uses this repository. Eden AI's context builder does not; the “Continue with Eden AI” action passes the query, not the screen's result objects.
- User-created notes/bookmarks/highlights use `UserStudyRepository` in a separate local user database and are sent to Eden AI only when their UI checkboxes are enabled. They are not verified Scripture.

### Populated data versus available code

**VERIFIED BY READ-ONLY DATABASE INSPECTION:** the existing `test/unit/bible_research_database_inventory_test.dart` was previously run against the asset with `OpenDatabaseOptions(readOnly: true)` and passed. Observed counts:

| Table | Rows / observed distribution |
|---|---:|
| `research_source` | 6 |
| `bible_strong_link` | 318,993 |
| `strong_entry` | 14,197: 8,674 Hebrew/Aramaic; 5,523 Greek |
| `study_strongs` | 14,089: 8,674 Hebrew/Aramaic; 5,415 Greek |
| `study_strong_occurrence` | 374,069 |
| `lexicon_entry` | 11,847: 11,845 Hebrew; 2 Greek |
| `morphology_record` | 8,674; observed language distribution only Hebrew/Aramaic |
| `original_language_verse` | 31,102 |
| `original_word_occurrence` | 355,850: 227,196 Hebrew; 128,654 Greek |
| `research_cross_reference` | 310,487 |
| `research_topic` / `research_topic_verse` | 10 / 4,781 |
| `bible_place` / `verse_place` | 40 / 10,354 |
| `study_verse_notes` | 6,959 |

The inventory did not count full `bible_text`, `translation`, or `word_occurrence` tables. A selected Strong's H7225 join did verify Genesis 1:1 KJV text. A John 3:16 query found 27 Strong-linked occurrence rows but zero rows in a same-language join requiring `strong_entry.verification_status='VERIFIED'`. Sample `original_language_verse` and `original_word_occurrence` records include fallback/not-exact-token status labels. Cross-reference samples identify `LEXICAL_STRONG_OVERLAP` as derived, not a published cross-reference source. Counts do not establish that every row is verified or complete.

The inventory's five `source_file` records are marked `LICENSE UNKNOWN - VERIFY BEFORE REDISTRIBUTION`; a separate KJV `research_source` record says `Public Domain`. Review provenance/licensing before redistribution or presenting research metadata as a licensed source. No legal conclusion is made here.

**SNAPSHOT ONLY:** `schema_report.txt` reports `integrity_check = ok` and `user_version = 2000`; these values were not re-run during the persistence audit.

## 9. Test coverage assessment

| Test | What it exercises | What it does not establish |
|---|---|---|
| `server/src/persistence.test.ts` | Stubs the Supabase client chain and asserts conversation, citation, usage, sequence, and error payloads. | Does not connect to Postgres or apply/inspect migrations. Its expectations for `is_incognito`, `sequence_number`, citation fields, and usage fields repeat the implementation payload and conflict with checked-in SQL. |
| `server/src/index.test.ts` | Uses a fake `GatewayPersistence` and fake provider to test streaming order, failure events, and that the route does not call `saveCitation` for model-generated references. | Does not exercise actual persistence, SQL columns, RLS, or citation writes. Its fake research/usage methods are no-ops. |
| `server/src/request.test.ts` | Request validation and prompt/message construction. | No database persistence. |
| `test/unit/eden_ai_controller_test.dart` | Uses fake conversation repository and fake citation resolver; tests controller completion, failure, citation verification behavior. | Does not test `UserDatabaseService` schema or citation reload from SQLite. |
| `test/unit/bible_research_database_inventory_test.dart` | Read-only access to the actual packaged Bible/research database, counts, samples, joins, and foreign keys. | Does not test Supabase schema, local user-conversation database, or runtime AI integration. |

No migration-backed Supabase integration test or direct `EdenAiConversationRepository` database-reload test was found. No test/build was run for this audit.

## 10. Repair recommendations and exact files

Do not choose migrations versus code from the current source mismatch alone. First obtain the deployed schema and migration history. Then use one canonical contract.

| Proposed repair | Change location | Guidance |
|---|---|---|
| Reconcile conversation insert | Backend: `server/src/persistence.ts`; tests: `server/src/persistence.test.ts` | If the checked-in migration schema is canonical, omit `is_incognito` for non-incognito rows and rely on `incognito DEFAULT false`. Do not add a redundant column without evidence the deployed contract requires it. |
| Reconcile message ordering | Backend: `server/src/persistence.ts`; optionally a **new additive migration** under `supabase/migrations/`; tests | Decide whether sequence numbers are a real requirement. If not, use the existing timestamp ordering with a deterministic tie-breaker. If required by deployed consumers, add/backfill an additive column and index in a new migration; do not recreate `ai_messages`. |
| Choose one research event store | Backend: `server/src/persistence.ts`, `server/src/index.ts`; tests | The migration already defines `research_events(session_id,user_id,event_type,event_data)`. Prefer writing lifecycle events there. If `research_session_items` is also used for evidence items, populate its required `item_key` and JSON content shape, and keep the two purposes distinct. |
| Align usage records | Backend: `server/src/persistence.ts`; tests | Map to declared `request_id`, `conversation_id`, `model`, `input_tokens`, `output_tokens`, `latency_ms`, `status`, `provider`, and `error_message`. Only add an additive migration for extra analytics fields if an actual query/report requires them. |
| Align citation payload | Backend: `server/src/persistence.ts`; tests; `server/src/index.ts` only if a real call path is added | Use `message_id`, `user_id`, `source_type`, `source_label`, `content`, and `reference`. Derive conversation through the message instead of duplicating `conversation_id` unless the live schema/use case justifies a new nullable column. Do not write citations until the persisted message ID and verification ownership are defined. |
| Persist local citations across reload | Flutter: `lib/core/database/user_database_service.dart`, `lib/features/eden_ai/data/eden_ai_conversation_repository.dart`, `lib/features/eden_ai/presentation/eden_ai_controller.dart`; tests | If durable local citations are required, add an additive local SQLite schema version/table linked to `ai_messages`, and load/save citation reference, translation, source, and verification state. Preserve existing messages during upgrade. |
| Surface persistence failures by responsibility | Backend: `server/src/index.ts`, `server/src/persistence.ts`; tests | Decide which writes are required for an answer versus telemetry. Conversation/message durability errors may be explicit request failures; research/usage telemetry should not silently turn already-streamed valid text into a failed answer, but failures must be logged/observable. Make this policy explicit and test event order. |
| Keep migration compatibility executable | Tests: `server/src/persistence.test.ts`, `server/src/index.test.ts`; add migration-backed integration test; optionally add new migration | Retain fast mocked unit tests, but add an integration test against a disposable Postgres database initialized by all migrations. Never run it against production. |

No Flutter change is required merely to correct Supabase columns, except the optional local citation-persistence repair and any event/client contract needed to expose durable citations. `request.ts` does not itself write database records; change it only if the persistence/stream contract is intentionally versioned.

## 11. Recommended repair sequence

1. **Read-only deployment verification:** an authorized operator obtains the live schema and applied migration list. Do not use credentials from an unverified source or print them.
2. **Contract decision record:** designate the live/checked-in schema contract as canonical. Classify conversations/messages/research/usage/citations separately; preserve any undocumented production columns.
3. **Disposable integration baseline:** apply checked-in migrations only to a disposable local/test database, not production, and prove each actual persistence operation against that schema. Capture SQLSTATE/table/column failures without user data.
4. **Backend alignment:** update payloads/queries or add a new forward-only migration based on the verified canonical contract. Add unit assertions for required/forbidden columns and a real migration-backed integration test.
5. **Error policy and ordering:** make required conversation persistence, research audit events, usage telemetry, and citations distinct failure classes. A failed telemetry write must not be silently represented as successful telemetry or accidentally invalidate already-streamed answer text.
6. **Citation durability decision:** first align the server citation schema/payload and establish the server message ID lifecycle. Separately add local SQLite persistence only if offline/reopened chats must retain citation chips.
7. **Staging acceptance:** deploy additive migration and backend together to staging; verify create/continue conversation, message ordering, research event, usage record, citation write/read, incognito, and rollback behavior before production.

## 12. Migration safety and rollback considerations

- Do not edit an already-applied migration to make it appear compatible. Add a new forward migration only after checking the applied migration history and live columns.
- Do not drop/recreate conversations, messages, citations, research sessions, or usage tables. Do not delete user rows.
- Prefer nullable additions, safe defaults, and backfills that are idempotent and bounded. For a sequence column, compute a stable backfill per conversation and keep old messages readable.
- For event-table changes, retain the old table/columns during the compatibility window. Avoid dual-writing unless there is an explicit deduplication/idempotency key and a clean cutoff.
- For usage, keep old columns during a transition if they already exist in production; stop writing them only after downstream reports/consumers are checked.
- For citations, add columns only if needed, nullable first where appropriate, and backfill from existing metadata only when the data is actually present and unambiguous. Do not fabricate `source_label` or verification status.
- Supabase migrations are generally forward-oriented. Treat rollback as an application rollback to code that still tolerates the expanded schema; do not drop new columns as an emergency rollback.
- Test upgrades from an empty database and from a representative pre-repair schema copy. Use masked/anonymized data in staging and do not copy credentials into test artifacts.
- Keep RLS and owner predicates intact. Service-role backend writes bypass RLS; continue deriving `user_id` only from the verified JWT and constrain reads/updates/deletes by that user.
- Maintain a deployment compatibility window for old Flutter clients and mixed gateway versions. Do not couple a database change to the four-mode redesign in this repair phase.

## 13. Acceptance tests

### Migration-backed gateway persistence

- Create a conversation using only migration-defined columns and verify `incognito=false` via the SQL default.
- Read an existing conversation only when its `id` and `user_id` match; reject another user's/missing conversation.
- Save user and assistant messages with valid roles and metadata; reject invalid role; preserve deterministic read order without undeclared columns.
- Start/complete/archive research sessions with allowed status values; reject invalid status.
- Insert and read a research event using exactly one chosen table/shape; ensure required columns are supplied and JSONB has the intended object shape.
- Insert success and failure usage rows with required `status`; verify request ID, model/provider, latency, token values, and error message are queryable in their declared columns.
- Insert/read citation rows with required `source_type`, `source_label`, and `content`; enforce message/user ownership; no undeclared column payload.
- Verify RLS policies under an authenticated user and service-role operations under the application's verified user ID.

### Stream/error behavior

- Force each persistence operation to fail before provider setup, after response headers, after token output, and before `completed`; assert the documented client event and no false completion.
- Verify telemetry-only write failure is observable and does not retroactively label a validated answer as failed, if that is the selected policy.
- Verify `safeRecordFailure` and research archival failures are logged/metriced safely without exposing provider secrets or user content.
- Verify incognito does not create conversation/research rows and the selected usage policy is explicit.

### Flutter citation/reload behavior

- Generate a citation supported by exact KJV evidence; persist it; reopen the conversation and verify it is restored as verified only after the stored evidence is rechecked.
- Test unsupported reference, incomplete range, wrong translation, changed verse text, legacy conversation without citation rows, and migration from local database version 5.
- Confirm conversation history and existing messages survive a local database upgrade unchanged.

## 14. Limitations and final status

- **NOT VERIFIED:** deployed Supabase schema, migration history, policies/indexes applied remotely, and live persistence outcomes.
- **VERIFIED IN CURRENT SOURCE:** checked-in migrations and server code have the column/table differences in Section 4.
- **VERIFIED BY READ-ONLY DATABASE INSPECTION:** local Bible research counts and sample joins recorded in Section 8; these do not inform Supabase schema.
- **NOT VERIFIED:** full KJV/translation row counts, global lexical verification distributions, and whether every derived local relation is semantically accurate.
- **VERIFIED IN CURRENT SOURCE:** local citations are in-memory and are not restored from the current SQLite message schema.
- At the time of the original audit, the working tree was already non-clean. That audit did not edit or revert existing source, migrations, database records, or user changes.

## 15. Incognito contract implementation update

This addendum supersedes the earlier incognito and usage-payload findings only; the remaining audit findings and production limitations above are unchanged.

- `incognito` remains the application/request property. Incognito requests bypass conversation persistence; persisted conversations are explicitly written with `is_incognito=false`.
- `202612170001_eden_ai_incognito_column_contract.sql` is a new forward-only migration. It handles the legacy-only, canonical-only, neither-column, and both-columns states; conflicting values in the both-columns state stop the migration. It has not been applied to any database.
- The current `recordUsage` payload matches the checked-in core and phase migration columns. This does not establish that production has those migrations applied or explain any production usage-write failure.
- Usage-write failures now include the Supabase code and a bounded error message with common tokens, email addresses, phone-like numbers, UUIDs, and duplicate-key values redacted. Request payloads and Supabase error details are not logged; the original request failure remains primary.
- The production usage failure's actual cause remains unknown without its Supabase code/message and verified production schema/RLS state. The writer uses the configured service-role client; the owner policies in the checked-in migrations are select-only, so a non-service-role runtime key would not be permitted to insert.
- Deploy the migration before the updated gateway for installations that may still have only `incognito`; coordinate the change so the legacy gateway is not serving traffic after the column rename. The supplied production schema already has `is_incognito`, so the migration will retain that column and enforce `NOT NULL DEFAULT false`. Do not reverse the migration as an application rollback.
