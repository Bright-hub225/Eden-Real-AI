# Eden AI security

- The Flutter client contains no OpenAI, Anthropic, Gemini, Supabase service-role, or private provider credentials.
- `EdenAiGateway` is provider-neutral and currently unconfigured; no prompt leaves the app.
- A future gateway client must authenticate the user, use HTTPS, enforce timeout/cancellation/retry policy, and keep provider secrets server-side.
- The included Supabase migration enables RLS on user-facing tables, binds records to `auth.uid()`, protects profile roles with a database trigger, and exposes admin reads only through a server-enforced role check.
- Canonical Bible data remains read-only and is never used as a writable conversation store.
- User-created AI conversations belong in the separate user database and must carry sync/deleted state before cloud synchronization.
- Incognito must skip local conversation persistence and sync; this behavior is not enabled until the conversation repository is active.
- Do not log access tokens, full prompts, full responses, or provider errors containing sensitive data.
- Backend policy must distinguish Scripture, database evidence, external research, and AI interpretation.
