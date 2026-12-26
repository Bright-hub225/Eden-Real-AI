# Eden AI security

- The Flutter application contains the Supabase URL, the public anon key, and the configured `EDEN_GATEWAY_URL`. It sends prompts to the Eden gateway over HTTPS with the current Supabase access token; it does not contain the provider key or Supabase service-role key.
- The backend verifies Supabase JWT issuer and audience, validates request bodies and attachment bounds, applies configured CORS and in-memory rate/concurrency limits, and keeps provider credentials in server environment configuration.
- The backend Supabase client uses the service-role credential, which bypasses RLS. Backend persistence therefore scopes conversation, message, citation, and research-session operations by the authenticated user ID; privileged research RPCs validate user/session ownership. Migrations define owner RLS policies and composite ownership constraints for user-facing records. These are source-level findings; the deployed policy state has not been inspected or tested.
- Per-user rate and concurrency limits are process-local. The optional global active-request cap is also process-local and is unset unless explicitly configured; these limits are not distributed across replicas.
- The bundled canonical Bible database is read-only and is not used as conversation storage.
- Incognito skips local and cloud conversation and research persistence. Usage telemetry can still record non-content request metadata (user ID, model, token counts, latency, and request ID); it does not store the prompt or answer.
- Attachments are validated and extracted server-side under configured size/type limits. Uploaded bytes are not written to conversation storage.
- Do not log access tokens, full prompts, full responses, or provider errors containing sensitive data. Gateway telemetry uses a field allowlist; JWT verification failures now log only a structured error category and name.
- The backend keeps Scripture, database evidence, external research, and AI interpretation distinct. Citation provenance checks establish source identity/text matching, not independent proof that a source entails a generated claim.
