# Eden Supabase schema extraction and alignment report

**Extraction date:** 2026-12-18  
**Linked production project:** `vtewocbbdoascfqlgvch` (`Eden`)  
**Status:** Production extraction and comparison complete. A local reconciliation draft is under review and has not been applied to any database.

## 1. Connection and export

- The Supabase CLI linked-project marker is `supabase/.temp/project-ref`; it contains `vtewocbbdoascfqlgvch`. The CLI independently reported `Target: project Eden (vtewocbbdoascfqlgvch) · production` for both the dump and read-only catalog queries.
- The local `supabase/config.jsonc` labels the project `Eden`; the linked CLI project reference above is the production link actually used. No link/configuration was changed.
- Fresh CLI export: [`production-schema-extract-20261218.sql`](./production-schema-extract-20261218.sql)
- Command: `supabase db dump --remote --file supabase\production-schema-extract-20261218.sql`
- This is a schema-only CLI dump. It contains no `INSERT` or `COPY` data statements. It includes the `public` application schema and extension declarations, and does not recreate managed Auth or Storage tables/schemas.
- Read-only `supabase db query --remote --read-only` catalog checks were used for Auth triggers, Storage policies/bucket presence, extensions, RLS, and publications. No user records were queried; the only Storage-table check was a boolean test for the `avatars` bucket.
- No production SQL write, migration push/repair/reset, or authentication configuration change was made.

## 2. Production object inventory

### Tables and columns

| Table | Columns |
|---|---|
| `user_activity` | `id`, `user_id`, `event_type`, `reference`, `screen`, `metadata`, `created_at` |
| `ai_citations` | `id`, `message_id`, `conversation_id`, `user_id`, `citation_type`, `reference`, `source`, `source_type`, `start_offset`, `end_offset`, `metadata`, `created_at` |
| `ai_context_items` | `id`, `conversation_id`, `message_id`, `user_id`, `context_type`, `reference`, `title`, `content`, `provenance_type`, `provenance_source`, `source_identifier`, `confidence`, `metadata`, `created_at` |
| `ai_conversations` | `id`, `user_id`, `title`, `mode`, `status`, `is_incognito`, `model_name`, `message_count`, `last_message_preview`, `metadata`, `created_at`, `updated_at`, `archived_at` |
| `ai_messages` | `id`, `conversation_id`, `user_id`, `role`, `content`, `sequence_number`, `mode`, `is_incognito`, `metadata`, `created_at` |
| `research_questions` | `id`, `user_id`, `question`, `normalized_question`, `conversation_id`, `research_session_id`, `status`, `created_at` |
| `research_sessions` | `id`, `user_id`, `title`, `description`, `status`, `research_question`, `metadata`, `created_at`, `updated_at`, `completed_at` |
| `saved_insights` | `id`, `user_id`, `title`, `content`, `conversation_id`, `message_id`, `research_session_id`, `scripture_references`, `metadata`, `created_at`, `updated_at` |
| `ai_usage_events` | `id`, `user_id`, `conversation_id`, `event_type`, `model_name`, `input_tokens`, `output_tokens`, `total_tokens`, `latency_ms`, `success`, `error_code`, `metadata`, `created_at` |
| `admin_audit_log` | `id`, `admin_user_id`, `action`, `target_user_id`, `target_table`, `target_record_id`, `description`, `metadata`, `created_at` |
| `notifications` | `id`, `user_id`, `type`, `title`, `message`, `action_type`, `action_payload`, `is_read`, `created_at`, `read_at`, `expires_at` |
| `profiles` | `id`, `email`, `full_name`, `phone`, `country`, `avatar_url`, `role`, `is_active`, `onboarding_completed`, `preferred_translation`, `preferred_theme`, `bible_font_size`, `ui_font_size`, `line_spacing`, `verse_spacing`, `last_seen_at`, `created_at`, `updated_at`, `display_name`, `account_status` |
| `user_bookmarks` | `id`, `user_id`, `reference`, `translation`, `title`, `note`, `color`, `created_at`, `updated_at` |
| `user_highlights` | `id`, `user_id`, `reference`, `translation`, `color`, `start_verse`, `end_verse`, `note`, `created_at`, `updated_at` |
| `user_notes` | `id`, `user_id`, `reference`, `translation`, `title`, `content`, `note_type`, `is_pinned`, `metadata`, `created_at`, `updated_at` |
| `ai_response_feedback` | `id`, `user_id`, `message_id`, `conversation_id`, `rating`, `details`, `created_at`, `updated_at` |
| `reading_plan_items` | `id`, `plan_id`, `user_id`, `day_number`, `reference`, `title`, `completed`, `completed_at`, `created_at` |
| `reading_plans` | `id`, `user_id`, `name`, `description`, `plan_type`, `total_days`, `current_day`, `progress_percent`, `started_at`, `completed_at`, `is_active`, `metadata`, `created_at`, `updated_at` |
| `reading_progress` | `id`, `user_id`, `book`, `chapter`, `verse`, `translation`, `progress_percent`, `last_read_at`, `completed`, `created_at`, `updated_at` |
| `reading_streaks` | `user_id`, `current_streak`, `longest_streak`, `last_read_date`, `total_days_read`, `total_chapters_read`, `total_verses_read`, `updated_at` |
| `research_session_items` | `id`, `session_id`, `user_id`, `item_type`, `reference`, `title`, `content`, `source`, `provenance_type`, `source_identifier`, `metadata`, `created_at` |
| `user_devices` | `id`, `user_id`, `device_identifier`, `platform`, `device_name`, `app_version`, `os_version`, `push_token`, `notifications_enabled`, `last_seen_at`, `created_at`, `updated_at` |
| `user_settings` | `user_id`, `theme_mode`, `bible_font_size`, `ui_font_size`, `line_spacing`, `verse_spacing`, `default_translation`, `default_book`, `remember_last_position`, `show_verse_numbers`, `show_chapter_headings`, `daily_verse_notifications`, `reading_reminders`, `study_reminders`, `ai_notifications`, `sync_enabled`, `incognito_mode`, `updated_at` |

### Other objects

- **Views (9):** `admin_activity_statistics`, `admin_ai_statistics`, `admin_ai_usage_statistics`, `admin_notification_statistics`, `admin_platform_statistics`, `admin_research_statistics`, `admin_user_directory`, `admin_user_overview`, `admin_user_statistics`. All are defined with `security_invoker=true`.
- **Public functions (6):**
  - `handle_new_user() RETURNS trigger`
  - `is_admin() RETURNS boolean`
  - `prevent_role_escalation() RETURNS trigger`
  - `set_updated_at() RETURNS trigger`
  - `sync_profile_email() RETURNS trigger`
  - `write_admin_audit_log(p_action text, p_target_table text, p_target_id text, p_metadata jsonb) RETURNS void`
- **RPCs in production:** None of the four application RPC names currently used by Eden (`replace_eden_ai_message_turn`, `save_eden_ai_investigation_checkpoint`, `finalize_eden_ai_research`, `admin_broadcast_notification`) exists in the exported public functions.
- **Enums:**
  - `ai_message_role`: `user`, `assistant`, `system`
  - `app_role`: `customer`, `admin`, `researcher`
  - `conversation_status`: `active`, `archived`, `deleted`
  - `notification_type`: `system`, `daily_verse`, `reading`, `study`, `research`, `ai`, `security`, `account`, `announcement`
  - `research_session_status`: `active`, `completed`, `archived`
  - `sync_status`: `pending`, `synced`, `failed`, `conflict`
- **Extensions:** `pg_stat_statements` 1.11 (`extensions`), `pgcrypto` 1.3 (`extensions`), `uuid-ossp` 1.1 (`extensions`), and `supabase_vault` 0.3.1 (`vault`). PostgreSQL's `plpgsql` 1.0 is installed in `pg_catalog`.
- **Triggers:** 16 public triggers are present and included in the export:
  `ai_conversations_updated_at`, `bookmarks_updated_at`, `highlights_updated_at`, `notes_updated_at`, `profiles_updated_at`, `protect_profile_role`, `reading_plans_updated_at`, `reading_progress_updated_at`, `reading_streaks_updated_at`, `research_sessions_updated_at`, `saved_insights_updated_at`, `user_bookmarks_updated_at`, `user_devices_updated_at`, `user_highlights_updated_at`, `user_notes_updated_at`, `user_settings_updated_at`.
  Catalog inspection also found Auth-managed `auth.users` triggers `on_auth_user_created -> handle_new_user` and `on_auth_user_email_changed -> sync_profile_email`; these are intentionally not recreated from the dump. Two timestamp triggers each exist on `user_bookmarks`, `user_highlights`, and `user_notes`.
- **Constraints:** 23 primary keys, 37 foreign keys, 1 unique constraint, and 1 check constraint. There are also 5 unique indexes: `ai_messages_sequence_idx`, `reading_plan_items_unique_idx`, `reading_progress_unique_idx`, `user_bookmarks_unique_idx`, `user_devices_unique_idx`.
- **Indexes (53):** `admin_audit_admin_idx`, `admin_audit_created_idx`, `admin_audit_target_idx`; `ai_citations_message_idx`, `ai_citations_reference_idx`; `ai_context_conversation_idx`, `ai_context_message_idx`, `ai_context_user_idx`; `ai_conversations_mode_idx`, `ai_conversations_recent_idx`, `ai_conversations_status_idx`, `ai_conversations_user_idx`; `ai_messages_conversation_idx`, `ai_messages_role_idx`, `ai_messages_sequence_idx`, `ai_messages_user_idx`; `ai_usage_conversation_idx`, `ai_usage_type_idx`, `ai_usage_user_idx`; `idx_ai_response_feedback_user_created`; `notifications_created_idx`, `notifications_type_idx`, `notifications_unread_idx`, `notifications_user_idx`; `profiles_active_idx`, `profiles_email_idx`, `profiles_last_seen_idx`, `profiles_role_idx`; `reading_plan_items_unique_idx`, `reading_plan_items_user_idx`, `reading_plans_user_idx`, `reading_progress_unique_idx`, `reading_progress_user_idx`; `research_items_session_idx`, `research_items_user_idx`, `research_questions_status_idx`, `research_questions_user_idx`, `research_sessions_user_idx`; `saved_insights_session_idx`, `saved_insights_user_idx`; `user_activity_created_idx`, `user_activity_reference_idx`, `user_activity_type_idx`, `user_activity_user_event_idx`, `user_activity_user_idx`; `user_bookmarks_unique_idx`, `user_bookmarks_user_idx`; `user_devices_unique_idx`, `user_devices_user_idx`; `user_highlights_reference_idx`, `user_highlights_user_idx`; `user_notes_reference_idx`, `user_notes_user_idx`.
- **RLS:** Enabled on all 23 public tables: `admin_audit_log`, `ai_citations`, `ai_context_items`, `ai_conversations`, `ai_messages`, `ai_response_feedback`, `ai_usage_events`, `notifications`, `profiles`, `reading_plan_items`, `reading_plans`, `reading_progress`, `reading_streaks`, `research_questions`, `research_session_items`, `research_sessions`, `saved_insights`, `user_activity`, `user_bookmarks`, `user_devices`, `user_highlights`, `user_notes`, `user_settings`.
- **Policies (40):**
  - `user_activity`: `activity_admin_read`, `activity_owner`
  - `admin_audit_log`: `admin_audit_admin_only`
  - `ai_citations`: `ai_citations_admin_select`, `ai_citations_owner`
  - `ai_context_items`: `ai_context_admin_select`, `ai_context_owner`
  - `ai_conversations`: `ai_conversations_admin_select`, `ai_conversations_owner`
  - `ai_messages`: `ai_messages_admin_select`, `ai_messages_owner`
  - `ai_response_feedback`: `ai_response_feedback_admin_select`, `ai_response_feedback_owner_insert`, `ai_response_feedback_owner_select`, `ai_response_feedback_owner_update`
  - `ai_usage_events`: `ai_usage_owner`
  - `user_bookmarks`: `bookmarks_owner`
  - `user_devices`: `devices_owner`
  - `user_highlights`: `highlights_owner`
  - `user_notes`: `notes_owner`
  - `notifications`: `notifications_admin_delete`, `notifications_admin_insert`, `notifications_owner`, `notifications_update_owner`
  - `reading_plan_items`: `plan_items_owner`
  - `reading_plans`: `plans_owner`
  - `reading_progress`: `progress_owner`
  - `reading_streaks`: `streak_owner`
  - `research_session_items`: `research_items_admin_select`, `research_items_owner`
  - `research_questions`: `research_questions_admin_select`, `research_questions_owner`
  - `research_sessions`: `research_sessions_admin_select`, `research_sessions_owner`
  - `saved_insights`: `saved_insights_admin_select`, `saved_insights_owner`
  - `profiles`: `profiles_admin_select`, `profiles_select_own`, `profiles_update_own`
  - `user_settings`: `user_settings_owner`
- **Grants:** 127 explicit grant statements: 32 table/view targets, 3 sequences, and 6 functions each granted to `anon`, `authenticated`, and `service_role`, plus schema usage grants. Twelve default-privilege statements grant `ALL` on new tables, sequences, and functions to `postgres`, `anon`, `authenticated`, and `service_role`.
- **Realtime:** `supabase_realtime` exists but has no published tables. `supabase_realtime_messages_publication` contains the managed `realtime.messages` table. In particular, `public.notifications` is not in the application realtime publication.
- **Storage:** The `avatars` bucket is absent and catalog inspection found no policies in schema `storage`. Managed Storage infrastructure was not included in the schema dump.

## 3. Comparison with `production-schema-snapshot-20261218-final.sql`

The fresh CLI export is **byte-for-byte identical** to the existing final snapshot (63,954 bytes; 2,204 lines). The structural diff is empty: no production changes to public objects, extension declarations, policies, grants, or exported triggers since that snapshot.

The other pre-existing `production-schema-snapshot*.sql` files are preserved. The zero-byte retry snapshots were not overwritten or removed.

## 4. Eden contract compatibility

### Backend (`server/src/persistence.ts`)

| Operation / expected contract | Production finding | Required correction |
|---|---|---|
| Create/read `ai_conversations` using `id`, `user_id`, `title`, `mode`, `updated_at`, `is_incognito` | Columns exist; `is_incognito` is `boolean NOT NULL DEFAULT false`. | No schema correction for these fields. |
| Insert/read `ai_messages` using role/content/metadata/conversation/user/sequence | All columns exist; `sequence_number` is `integer NOT NULL`; the sequence index exists. | No functional correction identified. Retain the current integer-compatible application value range. |
| Insert `ai_citations` using `citation_type`, `reference`, `source`, `source_type`, offsets and metadata | All expected columns exist. | No correction identified. |
| Insert `ai_usage_events` using event/model/token/latency/success/error/metadata fields | All expected columns exist; `id` is identity-generated. `request_id` and provider are carried in JSON metadata, not dedicated columns. | No correction identified. |
| Start/resume research with `research_sessions.conversation_id` | `conversation_id` is missing. | Add the nullable UUID column and FK to `ai_conversations`; use `ON DELETE CASCADE` only after confirming intended cleanup semantics. |
| Load/save research checkpoints using `investigation_state` and `investigation_revision` | Both columns are missing. | Add `jsonb NOT NULL DEFAULT '{}'` and `bigint NOT NULL DEFAULT 0` additively. |
| Record events in `research_events` | Table is missing. | Add table with session/user FKs, `event_type`, `event_data`, and owner-only RLS; include the migration's session/user indexes. |
| Save checkpoint items in `research_investigation_items` | Table is missing. Existing `research_session_items` is a different contract (`reference/content/source`, not `item_key/payload`). | Add the separate expected table, FKs, owner policy, and unique `(session_id,item_type,item_key)` constraint. Do not repurpose the existing table. |
| RPC `replace_eden_ai_message_turn(uuid,uuid,bigint,text,text,text,text)` | Missing. | Add the existing intended routine with validated ownership and explicit execution limited to `service_role`. |
| RPC `save_eden_ai_investigation_checkpoint(uuid,uuid,bigint,jsonb,jsonb)` | Missing. | Add the routine after its columns/table/policy are present; enforce ownership/revision checks and grant only to `service_role`. |
| RPC `finalize_eden_ai_research(uuid,uuid,bigint,jsonb,jsonb)` | Missing. | Add after the checkpoint routine; preserve its atomic completion/revision checks and `service_role`-only execution. |

### Flutter application

| Feature / expected contract | Production finding | Required correction |
|---|---|---|
| Profile reads/updates: `id`, `display_name`, `avatar_url`, `role`, `account_status`, timestamps | All selected/updated columns exist. RLS and the `protect_profile_role` trigger are present. | No structural correction. Align signup display-name metadata (below). |
| Auth signup passes `user_metadata.display_name` | The Auth trigger exists, but `handle_new_user()` reads `raw_user_meta_data->>'full_name'` and populates `profiles.full_name`; it does not populate `profiles.display_name`. | Choose one canonical key: update the trigger to map `display_name` (while preserving existing `full_name` compatibility), or change the client metadata contract. This needs a DB migration or client code change; verify a new signup creates the expected profile display name. |
| Notification list/read updates | `notifications.id/title/message/is_read/created_at/read_at` exist and policies are present. | CRUD schema alignment is good. |
| Notification broadcast RPC `admin_broadcast_notification(p_title,p_message)` | Missing. The current migration inserts into `notifications.notification_type`, but production has enum column `notifications.type`; there is no `notification_type` column. | Add/adapt the RPC to insert `type = 'announcement'`; preserve admin check and input validation, and grant only as intended. No client signature change is needed. |
| Notification `.stream()` | `notifications` is not in `supabase_realtime`. | Add it to the publication in a migration; verify a user-scoped notification stream receives insert/update events. |
| AI feedback upsert on `(user_id,message_id)` | Table, columns, unique constraint, check constraint, index, RLS, and owner policies match the client payload. | No structural correction identified. |
| AI folder/history cloud sync (`ai_folders`, conversation `folder_id`) | `ai_folders` table and `ai_conversations.folder_id` are absent. | Add table/FK/index/RLS as below; no code change if the schema follows the current mapper. |
| Investigation progress query (`research_sessions.investigation_state`, `conversation_id`) | Both queried columns are missing. | Align with the backend research migration described above. |
| Avatar upload/public URL/delete in bucket `avatars` | Bucket is missing; no Storage policies exist. | Storage is excluded from the core migration. Public avatar reads require separate approval; until then the optional private-bucket draft is not compatible with `getPublicUrl()` and must not be applied as a substitute. |
| Reading plans, reading/settings preferences, and offline Bible/user data | Current Flutter repositories use the local SQLite database for these flows; no direct Supabase `.from()`/`.rpc()` call was found for them. | No current remote-schema requirement. Do not infer cloud sync from similarly named production tables. |

## 5. Missing objects and security/RLS work

### Required missing objects

- **Tables:** `public.ai_folders` (`id`, `user_id`, `name`, `created_at`, `updated_at`); `public.research_events` (`id`, `session_id`, `user_id`, `event_type`, `event_data`, `created_at`); `public.research_investigation_items` (`id`, `session_id`, `user_id`, `item_type`, `item_key`, `payload`, `created_at`, `updated_at`).
- **Columns:** `public.ai_conversations.folder_id`; `public.research_sessions.conversation_id`, `investigation_state`, `investigation_revision`.
- **Functions/RPCs:** `replace_eden_ai_message_turn`, `save_eden_ai_investigation_checkpoint`, `finalize_eden_ai_research`, `admin_broadcast_notification`.
- **Constraints:** same-owner composite FKs: `(ai_conversations.user_id, folder_id)` to `ai_folders(user_id,id)`; `(research_sessions.user_id, conversation_id)` to `ai_conversations(user_id,id)`; and `(user_id,session_id)` to `research_sessions(user_id,id)` for both research child tables. The migration checks for pre-existing mismatches and aborts without altering rows. Research items also have unique `(session_id,item_type,item_key)`.
- **Indexes:** `idx_ai_folders_user_name` (unique on `(user_id, lower(name))`); unique support indexes on `(user_id,id)` for folder, conversation, and research-session FK targets; `idx_ai_conversations_folder` on `(user_id,folder_id,archived_at,updated_at DESC)`; `idx_research_sessions_user_conversation_status`; `idx_research_events_session`; `idx_research_events_user`. The original duplicate `idx_research_investigation_items_session` was omitted because the unique constraint already indexes the same key.
- **Policies:** add `ai_folders_owner`, `research_events_owner`, and `research_investigation_items_owner` for `authenticated`. The production `ai_conversations_owner` policy is left intact; cross-owner folder references are instead prohibited by the composite FK. There are no `DROP POLICY` statements in the core migration. The optional Storage draft uses `eden_avatars_owner_*` names, adds no public-read policy, and does not change an existing bucket's visibility.
- **Policy replacement audit:** the core migration drops/replaces no policy. `ai_conversations_owner` (production: owner-only `USING`/`WITH CHECK`) and `ai_conversations_admin_select` (production: admin read) are both retained. New policies apply only to newly introduced tables; no existing permissive policy is OR-combined with a new one on those tables. Folder and research ownership is additionally enforced by FKs, independent of RLS. The optional Storage draft adds four owner-only policies with new names and contains no `DROP POLICY`; public access remains ungranted.
- **Realtime publication:** add `public.notifications` to `supabase_realtime`.

### Security and policy requirements

- All current public tables have RLS enabled. The backend uses a service-role client, which bypasses RLS; therefore the migration uses composite FKs to enforce that folder and research child rows have the same `user_id` as their referenced parent even for service-role inserts. The backend additionally checks conversation/session ownership before service-role writes. RPC ownership and revision predicates remain mandatory.
- `ai_conversations_owner` currently permits authenticated owners; `ai_conversations_admin_select` separately permits admin reads. The migration replaces neither policy. Since permissive policies combine with OR, it does not try to add a second conversation policy as a folder restriction; the FK is the cross-role invariant.
- `ai_folders.updated_at` and `research_investigation_items.updated_at` have `set_updated_at` triggers. Research-session timestamps are maintained by the existing production trigger and checkpoint/finalize RPC. Client folder changes also send `updated_at`.
- Keep checkpoint/edit RPCs unavailable to `PUBLIC`, `anon`, and `authenticated`; grant only to `service_role`. Their `SECURITY DEFINER` routines pin `search_path` to `pg_catalog` and schema-qualify application objects. The broadcast RPC is granted to `authenticated` (not `service_role`) only after checking `is_admin()` and validating inputs; its `search_path` is also `pg_catalog`.
- Preserve the existing profile role/activation guard and the owner policy. Signup metadata alignment must not permit setting `role` or `is_active`.
- Existing explicit and default grants are broad (`ALL` includes `anon`/`authenticated`); RLS and routine checks currently provide the row/function boundary. New routines must explicitly revoke unwanted execution, and the default function privileges should be reviewed so future `SECURITY DEFINER` routines are not implicitly executable by anonymous users.
- Public avatar access requires a separate explicit decision. The separate optional private-storage draft creates a private bucket only if absent, never updates visibility on conflict, and limits reads/writes to the authenticated owner. The existing app's `getPublicUrl()` requirement means avatar display testing remains blocked until public access is approved or the app is changed to use signed URLs.
- `ai_response_feedback` policies are defined for `PUBLIC` rather than only `authenticated`; current `auth.uid()` predicates deny anonymous rows, but narrowing the policy roles is a defense-in-depth option.
- The export shows duplicate `set_updated_at` triggers on bookmarks, highlights, and notes. They are non-blocking but can be consolidated in a separately reviewed cleanup; do not combine this with required alignment work.

## 6. Migration conflicts and replay risks

The repository contains 12 migrations. Their presence does not establish that they were applied to production. Do not blindly replay them.

| Migration | Conflict / risk against current production |
|---|---|
| `202609060001_eden_core.sql` | Base DDL describes older shapes (`profiles.role` text, notification field names, older AI fields). `CREATE TABLE IF NOT EXISTS` will not reconcile existing tables. Its function/policy definitions differ from current production and can create overlapping permissive policies. |
| `202609070002_eden_ai_phase1.sql` | `research_events` is still absent. Existing `ai_citations` already has a different/current column set from the migration's legacy `source_label/content` definition; `CREATE TABLE IF NOT EXISTS` will leave it unchanged. Policy names/semantics must be reconciled, not appended blindly. |
| `202609150002_profile_storage.sql` | Its `avatars` bucket and four policies are absent in production. It uses an upsert that changes bucket visibility on conflict; review the public-read decision before use. |
| `202611200001_eden_ai_folders.sql` | `ai_folders` and `ai_conversations.folder_id` are absent. The folder-owner policy and conversation folder-ownership check are required additions. |
| `202611200002_eden_ai_message_sequence.sql` | Production already has `ai_messages.sequence_number integer NOT NULL` and a unique sequence index. The migration adds/backfills a `bigint` column only if absent and performs an `UPDATE`; verify rather than replay. Its additional composite index is not present. |
| `202611230001_eden_ai_response_feedback.sql` | Production table shape, unique key, check, index and policies already exist. Re-running its unconditional `CREATE POLICY` statements fails on duplicate policy names. |
| `202611240001_eden_ai_edit_message_turn.sql` | `replace_eden_ai_message_turn` is missing. The intended function can be added after a signature/permission review; it is not present merely because the migration exists locally. |
| `202611300001_eden_notifications_broadcast.sql` | `admin_broadcast_notification` is missing and publication has no tables. Its insert targets nonexistent `notifications.notification_type` instead of production's `notifications.type`. It also replaces the existing `protect_profile_role` trigger implementation; do not replay without separating and reconciling that change. |
| `202612090001_eden_ai_progressive_investigations.sql` | Production lacks the three checkpoint columns/table and checkpoint RPC. The migration also contains an index drop and creates a redundant same-column index alongside a unique constraint; revise before use. |
| `202612090002_eden_ai_separate_research_sessions.sql` | Contains only `DROP INDEX IF EXISTS public.idx_research_sessions_user_conversation`; that index is absent from the current inventory, so the migration is a no-op on this schema. |
| `202612160001_eden_ai_atomic_research_finalization.sql` | `finalize_eden_ai_research` is missing and depends on the checkpoint objects/RPC; apply only after the reconciled foundation and permissions are in place. |
| `202612170001_eden_ai_incognito_column_contract.sql` | Production already has canonical `is_incognito` on conversations/messages and no legacy `incognito` in `ai_conversations`. The migration contains a branch that drops `incognito` if both columns exist and performs a table lock/update. It conflicts with the explicit no-drop/no-production-change constraints and must not be run as-is. |

## 7. Proposed implementation order (not performed)

1. Reconcile migration history and current schema outside production; produce reviewed additive migrations instead of replaying the 12 files.
2. Add `ai_folders`, `ai_conversations.folder_id`, the FK/indexes, and owner/folder-ownership RLS.
3. Add research session checkpoint columns plus `research_events` and `research_investigation_items`, constraints, non-redundant indexes, and owner policies.
4. Add and permission the checkpoint, finalization, and edit-turn RPCs; keep service-only routines service-only.
5. Add the admin broadcast RPC using production's `notifications.type` enum and publish `notifications` to `supabase_realtime`.
6. Align signup metadata with the existing Auth profile trigger. Keep the optional avatar Storage draft separate; obtain explicit public-access approval or update the app to signed URLs before implementing the final Storage migration.
7. Test on an isolated local/staging Supabase database: apply migrations in order, compare schema, test expected columns/constraints/RPC results, exercise RLS as anon/authenticated/admin/service role, and verify Storage/publication behavior. Run backend unit tests/build and focused Flutter tests.
8. Only after review, migrate to the intended deployment environment under explicit approval. No production push is authorized by this report.

## 8. What remains before Postman testing

- Implement/review the local additive migrations and the notification/signup contract corrections.
- Apply them only to an isolated local or staging project and verify the resulting schema and RLS.
- Pass backend build/tests and Flutter tests for profile/signup, AI folder sync, research persistence/finalization, feedback, notification broadcast/realtime, and avatar upload/delete.
- Configure Postman against the approved test environment with test credentials (not production secrets in this report); verify authenticated and admin-only flows plus failure cases for unauthenticated/other-user access.
- Confirm production deployment approval and a safe rollback/backup plan before any production change. No Postman run or production mutation was performed in this extraction phase.

## 9. Local implementation status

An additive core reconciliation draft is at [`202612180001_eden_production_reconciliation.sql`](./migrations/202612180001_eden_production_reconciliation.sql). It contains:

- `ai_folders`, `ai_conversations.folder_id`, folder RLS and lookup indexes.
- Research session conversation/checkpoint columns.
- `research_events`, `research_investigation_items`, authenticated-owner RLS policies, and composite ownership FKs that remain effective for service-role writes.
- `replace_eden_ai_message_turn`, `save_eden_ai_investigation_checkpoint`, `finalize_eden_ai_research`, and `admin_broadcast_notification`.
- Notification realtime publication membership.
- No Storage changes. The separate optional [private avatar Storage draft](./optional/eden_avatar_storage_private.sql) does not enable public access or modify visibility for an existing bucket.
- Auth signup profile mapping for `display_name` while preserving `full_name`.

The core migration has no `DROP POLICY`, `DROP TABLE`, `TRUNCATE`, `DELETE FROM`, or `DROP COLUMN` statements. It preflights existing folder/session cross-owner references and raises an error rather than changing data. It was not applied to any database.

The Flutter cloud mapper writes `folder_id` as a direct production column and can read either that column or legacy metadata. Cloud upserts now reject payloads whose `user_id` differs from the active repository user. Backend `startResearch` verifies conversation ownership before service-role insertion; event writes already verify session ownership, and both are reinforced by database FKs. Focused backend tests cover foreign conversation/session rejection; a schema-contract test checks composite FKs, RPC grants/validation, preserved policy boundaries, Auth metadata, notification enum/publication handling, and Storage separation.

### RPC review

| RPC | Authorization and validation | Transaction/grant decision |
|---|---|---|
| `replace_eden_ai_message_turn` | Locks the conversation owned by `p_user_id`, validates required identifiers/text and integer-backed sequence range, then locks the matching user and assistant messages. | Single function transaction; execute only by `service_role`; fixed `pg_catalog` search path; no client-supplied SQL identifiers. |
| `save_eden_ai_investigation_checkpoint` | Requires an owned session, matching state ID, nonnegative/nonoverflowing revision, object state/array items, allowed item type, nonempty key, and object payload. Conditional revision update prevents stale writes. Composite FKs independently enforce event/item owner identity. | Checkpoint update and item upserts are one function transaction; execute only by `service_role`; fixed `pg_catalog` search path. |
| `finalize_eden_ai_research` | Locks the user's session, validates completed-state ID and item-array shape, checks active status/revision, and delegates item validation/writes to the checkpoint RPC. | Status transition and checkpoint/item writes are atomic; execute only by `service_role`; fixed `pg_catalog` search path. |
| `admin_broadcast_notification` | Checks `public.is_admin()` (JWT identity), validates trimmed title/message lengths, and inserts the production `notifications.type` enum value `announcement`. | Function transaction inserts recipient notifications together; granted to `authenticated` only, explicitly revoked from `PUBLIC`, `anon`, and `service_role`; fixed `pg_catalog` search path. |

All four are `SECURITY DEFINER`; application objects are schema-qualified. The three backend persistence RPCs are callable only from the trusted gateway's service-role client, with row ownership checked inside the functions. RLS is not treated as a control for service-role calls.

### Verification

- Flutter focused `test/unit/eden_ai_conversation_repository_test.dart`: **7 passed**.
- Full `flutter test`: exited **1**; the harness offloaded the long output and the output artifact was unavailable for identifying a failing test. No full-suite pass is claimed.
- Backend `npm run build`: **passed**.
- Type-check of `persistence.test.ts` and `schema_contract.test.ts`: **passed**.
- Focused Vitest execution: **blocked before test collection** by Windows esbuild `spawn UNKNOWN`; an earlier attempt under load timed out fetching the SSR transform. No database test result is claimed.
- Static migration-contract checks: **passed** (same-owner FKs, no policy drops/destructive statements/Storage DDL in core, fixed search paths and grants, private bucket insert-only-if-absent, and notification publication addition).
- No migration was applied to local, staging, or production databases.
