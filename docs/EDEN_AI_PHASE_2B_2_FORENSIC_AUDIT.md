# Eden AI — Phase 2B.2 Read-Only Forensic Audit

## Repository baseline

- Branch: `main`
- Staged changes: none
- Existing modified tracked files: 15
- Existing untracked files: 10
- No source or migration edit was made during the read-only audit.

## Request lifecycle

1. Flutter submits the Eden gateway request with an optional request ID.
2. The gateway verifies the Bearer JWT against Supabase JWKS.
3. `resolveConversation`:
   - returns `null` for incognito.
   - validates an existing owner-scoped conversation or creates a normal conversation.
4. `startResearch`:
   - returns `null` for incognito.
   - validates or creates research-session state for normal requests.
5. Normal user-message persistence obtains the highest sequence number and inserts the user message.
6. Context, task planning, retrieval and generation execute.
7. Nemotron generation streams provider tokens.
8. Answer review executes for evidence-sensitive requests; low-risk Ask bypasses independent review locally.
9. Correction/re-review runs only when the existing integrity gates require it.
10. For normal requests, the accepted answer is persisted through `saveMessage(..., "assistant", ...)`.
11. Review citations and usage telemetry are persisted separately.
12. Research finalization, if applicable, occurs before completion.

Relevant implementation:

- Request lifecycle: `server/src/index.ts`
- Supabase operations: `server/src/persistence.ts`
- Provider boundary: `server/src/provider.ts`
- Telemetry: `server/src/performance_telemetry.ts`

## Normal versus incognito

Normal mode:

- Creates or resolves `ai_conversations`.
- Creates or resumes `research_sessions`.
- Inserts user messages with sequence numbers.
- Persists assistant messages.
- Persists citations and usage where applicable.
- Executes research event persistence.

Incognito mode:

- `resolveConversation` returns `null`.
- `startResearch` returns `null`.
- It does not create normal conversation or research-session rows.
- It can still stream provider answers and complete.

## Live reproduction

One controlled live comparison was run with ephemeral Supabase identities.

Normal Ask:

- HTTP 200.
- The gateway streamed 61 answer characters.
- The stream returned `stage=answer_review`.
- The conversation lookup found one normal conversation.
- One user message existed at sequence number 1.
- Zero assistant messages existed.

Incognito control:

- HTTP 200.
- The gateway received 57 answer characters.
- The stream completed normally.
- Zero normal conversation rows and zero normal messages existed.

The result confirms an answer-incomplete normal-persistence failure. It does not expose the exact thrown Supabase operation, provider call, or deployed revision.

## Database alignment findings

The backend expects:

- `ai_conversations.id`, `user_id`, `title`, `mode`, `is_incognito`, timestamps.
- `ai_messages.conversation_id`, `user_id`, `role`, `content`, `sequence_number`, `metadata`.
- `research_sessions.conversation_id`, ownership and investigation fields.
- `research_events.session_id`, `user_id`, `event_type`, `event_data`.
- `replace_eden_ai_message_turn` for edit-turn replacement.

Migrations contain the corresponding canonical columns and ownership constraints. However, sequence numbering uses a non-atomic lookup plus insert. The migration adds an index, not a demonstrated unique constraint on `(conversation_id, sequence_number)`.

This is a real concurrency risk, but it is not proven as the live answer-review failure.

## Root-cause status

**ROOT CAUSE PARTIALLY CONFIRMED**

Confirmed:

- Normal mode does not persist the assistant answer in the reproduced run.
- Incognito completes independently.
- Normal mode creates the conversation and user message before provider/review failure.
- The live public error loses the underlying operation and database/provider diagnostic.

Not confirmed:

- Whether the exact failure is answer review, assistant-message insert, citation insert, research event, usage telemetry or deployed-version mismatch.
- The exact Supabase error code.
- The exact provider call count or runtime model.
- The deployed OneBit commit aligned with the local source.

## Severity

- High: normal conversations can disappear or leave partial state.
- High: public error stage is ambiguous.
- Medium: sequence-number concurrency is not protected atomically.
- Medium: provider call and runtime model identity are not fully observable.

## Minimal next implementation

Implement:

1. Structured stage and provider-call outcome telemetry.
2. Exact attempted/successful/failed/timed-out provider counters.
3. Safe error classification for persistence and provider failures.
4. Explicit persistence substage records for user insert, assistant insert, citation insert and finalization.
5. No false completion if required persistence fails.

Do not change sequence schema or answer review before the exact live operation is observable.
