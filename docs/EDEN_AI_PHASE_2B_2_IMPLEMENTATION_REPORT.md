# Eden AI — Phase 2B.2 Reliability and Observability Implementation Report

## 1. Executive verdict

**PARTIAL / LIVE PROVIDER BLOCKED**

Phase 2B.2 implemented privacy-safe provider-call and stage observability. The local latest-code lifecycle verified normal conversation setup and user-message persistence. Live public normal/incognito behavior was not conclusively aligned with the deployed revision.

The configured local private provider credential was invalid, producing HTTP 401 from NVIDIA/Nemotron with “Invalid JWT serialization: Missing dot delimiter(s).” Therefore the provider gate is blocked and no full live PASS is justified.

## 2. Original defect

Earlier live evidence reported:

- Normal authenticated requests could create a normal conversation and user message.
- The assistant answer was absent after an apparent `answer_review` error.
- Incognito requests completed independently.

The exact public deployed operation was not exposed. It was not sufficient to assign the cause to persistence without server-side diagnostics.

## 3. Confirmed findings

Confirmed locally:

- Authentication succeeds.
- Normal `resolveConversation` creates an owner-scoped conversation.
- Normal `startResearch` creates research-session state.
- The normal user message is inserted at sequence 1.
- The conversation-touch and setup stages complete.
- Incognito skips normal conversation and research-session persistence.
- Provider call accounting can distinguish attempted, successful, failed and timed-out calls.
- A provider HTTP 401 is classified at the provider boundary and emitted in telemetry.

Not confirmed:

- Public deployed commit/runtime alignment.
- Public runtime model identity.
- Public exact normal persistence/answer-review failure after provider credentials recover.
- Normal assistant persistence in a successful provider run through the public gateway.

## 4. Root-cause status

**PARTIAL**

The historical normal-mode failure is reproducible in the public evidence, but the exact public root operation remains unverified.

The latest local code was blocked by an invalid provider credential, not by normal persistence setup. It would be incorrect to claim the historical normal persistence defect was fixed or disproved.

## 5. Reliability fixes

No speculative persistence or answer-authoring fix was implemented.

Existing required persistence behavior remains:

- Normal user and assistant messages persist through `SupabasePersistence.saveMessage`.
- Sequence numbers are calculated before insertion.
- Incognito bypasses normal conversation and research persistence.
- Assistant persistence failures are marked `response_persistence`.
- Usage telemetry is best-effort and does not replace required persistence.

No migration or schema change was applied.

## 6. Observability implementation

Implemented in existing telemetry:

- Stable client/request correlation IDs remain preserved.
- Provider stage model labels are recorded.
- Provider HTTP status is recorded when available.
- Provider call outcomes are distinct:
  - attempted
  - successful
  - failed
  - timed-out
  - retried
- Request completion records aggregate model-call counts.
- Failed requests record stage status and model-call outcomes.
- Skipped stages use explicit status instead of zero-duration success.
- Sensitive prompt, answer, authorization and secret fields are not allowlisted.

The implementation does not store provider request or authorization headers.

## 7. Provider identity findings

Repository/private configuration:

- Private environment artifact contains provider configuration.
- The latest local runtime requested `nvidia/nemotron-3-ultra-550b-a55b`.
- This differs from the historical `.env.example` and earlier documentation model `nvidia/nemotron-3.5-lightning-30b-a3b`.
- Provider returned HTTP 401 with invalid JWT serialization.
- Provider-reported model identity was not returned in the live 401 response.

Configured model identity is therefore not the same as provider acceptance.

## 8. Live tests

Latest local backend:

- Normal Ask: HTTP 200 gateway, provider HTTP 401, provider generation failed.
- Incognito Ask: HTTP 200 gateway, provider HTTP 401, provider generation failed.
- Normal local request persisted the conversation and user message.
- Local normal and incognito failed at generation, not at conversation setup.

Public hosted gateway:

- Supabase ephemeral authentication was successful in prior live runs.
- The public gateway woke from 503 and returned HTTP 200 for some requests.
- Historical normal requests left a user-only conversation in one controlled run.
- Public deployed commit/model alignment remains not established.

## 9. Latency

Latest local provider-failure measurement:

- Normal Ask: approximately 9.661 seconds.
- Incognito Ask: approximately 1.264 seconds.

These are provider-failure timings, not successful theological or end-to-end answer latency.

Historical public completed-run evidence was retained from Phase 2B.1, but it is not used as a current performance baseline.

## 10. Native tests

- Backend TypeScript compilation: PASS.
- Phase 2A suite: 9/9 PASS.
- Phase 2B suite: 14/14 PASS.
- Phase 2B.2 observability suite: 3/3 PASS.
- Combined native suite: 26/26 PASS.
- `git diff --check`: PASS.

Vitest/esbuild was not run.

## 11. Remaining risks

- The public provider credential/model alignment is unknown.
- The public deployment commit is unknown.
- The public answer-review or persistence failure needs server-side runtime logs.
- The deferred Phase 1G worker migration is missing in the local runtime database.
- Provider retries are not implemented.
- Sequence-number protection is not atomic.
- Live normal assistant persistence and retrieval are not verified after provider recovery.

## 12. Acceptance

Phase 2B.2 verdict: **PARTIAL / LIVE PROVIDER BLOCKED**

Acceptance is not awarded because:

- No reproducible successful normal/live answer with assistant persistence exists in the latest local run.
- Runtime provider credentials are invalid.
- Public deployment alignment is not verified.
- Exact public persistence and answer-review failures remain diagnostic hypotheses rather than confirmed defects.

## 13. Gate decision

**NOT APPROVED — Phase 2B.2 INCOMPLETE**

Phase 2B.3 may prepare a framework only. It must not claim formal quality acceptance.

Phase 2C implementation is blocked.
