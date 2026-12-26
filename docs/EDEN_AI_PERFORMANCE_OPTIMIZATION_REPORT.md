# Eden AI Performance Optimization Report

## Executive result

The available evidence does not establish a current production bottleneck or show that the 4-5 second target has been achieved. The approximately 12-second wait is user-reported, but no matching request trace or current production timing sample was available.

Two code-path improvements were made without changing Eden's instructions, provider, retrieval standards, or answer review:

1. Study and Research requests can now display generated text as an explicitly unvalidated draft while the existing review and correction pipeline continues. The final accepted answer still replaces the draft.
2. For new conversations, local conversation and question persistence remains before answer processing, but remote cloud synchronization no longer blocks the client from consuming answer tokens. The sync queue is persisted locally and the existing sync operation runs in the background.

These changes improve progressive delivery and remove one avoidable serial wait. Neither change has a measured production latency result. The 1-2 second first-visible-text goal and 4-5 second simple-Ask goal remain **UNVERIFIED / NOT DEMONSTRATED**.

## Evidence and confidence

- **VERIFIED** means directly present in repository code, automated test output, or a recorded historical measurement.
- **LIKELY** means a plausible performance effect follows from the measured or inspected request path, but its production duration has not been established.
- **UNVERIFIED** means required production configuration, correlated logs, or a suitable sample was not available.

## Phase 1 - Baseline and request lifecycle

### Available latency measurements

| Evidence | Observed duration | Classification and limitation |
| --- | ---: | --- |
| Current wait reported by the user | Approximately 12 seconds | **USER-REPORTED**, not tied to a request ID or server trace. |
| Earlier simple Ask | 14.669 seconds | **VERIFIED HISTORICAL** end-to-end gateway duration in [the Phase 2B.1 evaluation](EDEN_AI_PHASE_2B_1_EVALUATION_REPORT.md); not a current measurement. |
| Earlier Romans 9 completed answers | 150.194-162.948 seconds | **VERIFIED HISTORICAL** end-to-end durations; small, old sample. |
| Earlier James 2 completed answers | 100.998-190.813 seconds | **VERIFIED HISTORICAL** end-to-end durations; small, old sample. |
| Earlier Calvinism/Arminianism completed answers | 129.974-169.173 seconds | **VERIFIED HISTORICAL** end-to-end durations; small, old sample. |
| Earlier Matthew 24 completed answers | 110.617-179.605 seconds | **VERIFIED HISTORICAL** end-to-end durations; small, old sample. |
| Earlier Jeremiah 29:11 completed answers | 48.575-58.899 seconds | **VERIFIED HISTORICAL** end-to-end durations; small, old sample. |

The historical report says those measurements include provider/runtime and OneBit cold-start variability. It does not provide stable cold-versus-warm groups, medians, or percentiles. They must not be treated as the current production baseline.

### Stage timing availability

The application already has request correlation and stage telemetry, but no current correlated production traces were available to retrieve. Therefore, no current numeric value can be responsibly assigned to:

- Flutter request preparation and local context construction.
- Backend preparation, task planning, Bible/original-language retrieval, or external research.
- Provider connection/response headers, time to first token, and token generation.
- Answer review, correction/re-review, or persistence.
- First visible Flutter text or complete answer delivery.

The relevant instrumentation is present in [Flutter performance tracing](../lib/features/eden_ai/data/eden_ai_performance_trace.dart), [the gateway client](../lib/features/eden_ai/data/eden_ai_gateway_client.dart), [backend request telemetry](../server/src/performance_telemetry.ts), and [provider streaming](../server/src/provider.ts). It records request IDs, backend stage durations, provider response headers and first/last text tokens, Flutter first received text and first rendered frame, and request completion. Instrumentation presence is **VERIFIED**; current production measurements and cross-layer traces are **UNVERIFIED**.

### Provider and deployment

- The server reads its OpenAI-compatible provider URL, model, and key from required runtime environment variables in [server configuration](../server/src/config.ts).
- [The example environment file](../server/.env.example) names an NVIDIA endpoint and a Nemotron model. This is an example, not evidence of the active production values.
- The historical evaluation describes reaching a public OneBit gateway and records intermittent startup and provider failures, while explicitly stating that the runtime model identifier was not independently verified.
- Current production provider/model, deployment host and region, cold-start behavior, and live credentials are **UNVERIFIED**. No secret values were inspected or copied into this report.

### Root-cause assessment

1. **No single current cause for the reported 12 seconds is established.** Without a current request trace, assigning the delay to provider generation, planning, retrieval, review, persistence, or deployment startup would be speculation.
2. **VERIFIED serial wait, LIKELY latency contributor:** before this change, the new-conversation event handler awaited local creation plus remote cloud synchronization before it could process subsequent answer-stream events. The remote operation was not necessary to durably queue the local conversation. Its actual contribution in production is unknown.
3. **VERIFIED quality-gate sequencing:** generated answers for evidence-sensitive requests proceed through the existing review and, when justified, correction/re-review path before the accepted answer is delivered. This contributes to full completion time by design, but its current duration is **UNVERIFIED**.
4. **VERIFIED parallel preparation:** study-context and memory retrieval are started concurrently in the controller. Bible context construction also batches retrieval work. These paths were not changed because no timing evidence showed they were the remaining bottleneck.
5. **LIKELY scaling risk, not a proven current bottleneck:** a cold long-term-memory lookup can load broad local/cloud conversation history; the repository currently caches successful history for five minutes. No memory limit was introduced because doing so could discard continuity.

## Phase 2 - Safe optimization opportunities

- Preserve existing parallel retrieval and context preparation; avoid changing evidence coverage without per-stage measurements.
- Use the existing correlated telemetry to determine whether planning, retrieval, provider TTFT, review, or persistence dominates a representative warm and cold sample.
- Measure conversation-history retrieval size and duration before considering bounded history or summaries; do not silently truncate memory.
- Compare provider connection/header and first-token times before changing clients, model settings, provider, or deployment.
- Keep generation, review, correction, and re-review dependencies sequential where the later stage validates the earlier output.

## Phases 3-4 - Changes implemented

### Progressive, explicitly provisional delivery

- For non-low-risk requests, the backend emits generated text as `draft_token` events while generation proceeds.
- The existing reviewed/accepted answer continues through the final `token` event after validation. The low-risk simple-Ask path is unchanged.
- Flutter parses draft events, labels the text as a draft under validation, and replaces it with the final accepted text. Failed requests keep the draft visibly unvalidated.
- The Study/Research progress indicator is a compact status line. The former evidence-count panel remains removed.
- No intelligence-guide text, mode instructions, model, retrieval coverage, evidence checks, or review/correction rules were weakened or removed.

This reduces the wait to *some visible generated content* only after the request reaches answer generation. It does not make planning, retrieval, or provider first-token latency disappear, and it does not present a draft as validated.

### New-conversation persistence

- Conversation creation still writes the local record and sync queue before continuing.
- The user question is still persisted locally.
- Cloud sync is then started in the background rather than awaited before consuming the response stream. Existing retryable local queue behavior is retained, and background failures are logged.
- This removes the remote sync from the first-token processing critical path for new conversations. The wall-clock improvement is **UNVERIFIED**.

### Completion timeout

The Flutter stream idle timeout is five minutes, matching the gateway's workflow budget. This prevents a valid long-running answer from being prematurely abandoned by the client; it is a completion safeguard, not a speed optimization.

## Phase 5 - Validation and answer quality

### Checks run

- `flutter test test/unit/eden_ai_controller_test.dart`: **PASS**, 32 tests. Includes provisional-to-final replacement, the new-conversation sync non-blocking regression, persistence failures, and citation verification cases.
- `flutter analyze` on the changed Flutter files: **PASS**, no issues.
- Backend `tsc --noEmit -p tsconfig.json`: **PASS**.
- Backend Vitest: **NOT RUN SUCCESSFULLY**. Vite/esbuild could not start on this Windows environment (`spawn UNKNOWN`), so the Vitest suites reported failures before collecting tests. The separate Node `node:test` files are also auto-discovered by Vitest and report “No test suite found.” The security restriction was not bypassed.
- `git diff --check`: **PASS**.

### Quality comparison

No before/after live provider benchmark or matched-answer quality comparison was possible. The available automated tests show that the provisional display is replaced by the final answer and existing citation/controller behavior still passes; they do not establish theological, lexical, or citation parity across live generated answers.

Greek/Hebrew/Aramaic retrieval, Strong's identifiers, morphology, Scripture retrieval, mode distinctions, evidence validation, and review/correction logic were not changed. Accordingly, no quality degradation is indicated by code changes, but comprehensive post-change answer quality is **UNVERIFIED** until the same controlled prompts are run before and after with human review.

## Phase 6 - Outcome and remaining work

| Goal | Result |
| --- | --- |
| First visible text in approximately 1-2 seconds | **UNVERIFIED**; draft delivery begins only after planning/retrieval and provider generation starts. |
| Simple Ask completion in approximately 4-5 seconds | **NOT DEMONSTRATED**; simple Ask provider behavior was not changed and no current live timing was available. |
| Progressive Study/Research content without representing drafts as validated | Implemented; automated Flutter transition test passes, backend runtime test remains blocked. |
| Preserve answer intelligence and evidence standards | No relevant prompt, model, retrieval, or review rules were changed; broad live quality parity remains unverified. |

To establish whether the target is achievable, collect a small privacy-safe sample of current production traces with request IDs and stage durations, separately label cold and warm requests, and measure first visible text and complete accepted-answer delivery. Include simple Ask, multi-Scripture, theological, follow-up, Greek/Hebrew/Strong's, complex Study, and Academic Research cases. Compare citations, evidence and human-reviewed correctness alongside timings. Do not include credentials or expose private user prompts in telemetry.

Provider/runtime variability, deployment cold starts and region latency, current production model identity, exact live call counts, and the remaining full-answer latency are external or production-observability limitations. No provider change, deployment, or infrastructure addition was made.
