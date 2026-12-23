# Eden AI — Phase 2B.1 Theological Intelligence Evaluation Report

## A. Executive verdict

**PARTIAL / LIVE-VERIFIED WITH MATERIAL BLOCKERS**

Live authenticated Nemotron gateway access was established. Actual answer content was generated and streamed successfully for several theological and non-theological questions. However, normal conversation persistence and provider variability prevent formal Phase 2B acceptance.

No speculative code change is justified from the available evidence. The exact persistence exception and provider-generation failure reason require server-side provider/persistence logs that were not exposed by the live public gateway.

## B. Gateway and provider verification

- Repository branch: `main`
- Public gateway: `https://icyfirefly-214ef.app.onebit.ng`
- Public `/health`: reached HTTP 200 after a wake/retry.
- Public stream route: authenticated requests reached the Eden gateway.
- Temporary Supabase identities: created and deleted successfully.
- Service-role key: present in a separate local environment artifact and JWT role parsed as `service_role`.
- Supabase admin user endpoint: accessible with the service-role key.
- Supabase project: Eden project `vtewocbbdoascfqlgvch` is active and linked.
- Live authenticated provider requests: attempted.
- Live Nemotron answer generation: verified for a simple Ask and several theological questions.
- Actual runtime model identifier: **NOT VERIFIED**. Repository configuration/documentation identifies `nvidia/nemotron-3.5-lightning-30b-a3b`, but the gateway did not expose a verified runtime model field and provider identity policy was not manually disclosed.
- Provider base URL: repository/documentation points to `https://integrate.api.nvidia.com/v1`; runtime deployment value was not exposed.
- Tavily/external retrieval: no live material source retrieval was confirmed. Questions reported no supplied external search evidence.

The public gateway also returned OneBit `503 Starting your app` responses before waking. These are availability failures, not theological-answer failures.

## C. Live test method

The live harness used:

- Existing Eden gateway stream endpoint.
- Supabase ephemeral test identities.
- Existing request body and streaming protocol.
- ASK, STUDY, and RESEARCH modes.
- Incognito mode to isolate persistence.
- Existing deployed provider architecture.

No provider key or service-role key was written to repository files or report text. Temporary identities were deleted after testing.

## D. Actual live runs

The live session performed 25 attempted authenticated gateway runs across:

- Simple factual Ask.
- Trinity Ask.
- Romans 9.
- James 2 and Paul.
- Calvinism versus Arminianism.
- Matthew 24.
- Jeremiah 29:11 proof-texting.
- Normal persistence versus incognito isolation.

Completed live answers:

- Simple factual Ask in incognito:
  - “Eden AI from Pishon Tech: The capital of France is Paris.”
  - 57/61-character answer lengths across repeated runs.
  - Completion event received.

- Romans 9:
  - Live answer of 6,139 characters.
  - It represented the immediate context, Romans 8/10 relationship, Israel/election/mercy/hardening, and major theological traditions.
  - One repeated run failed at `provider_generation`.

- James 2 and Paul:
  - Three live completed runs.
  - Answer lengths: 5,940; 2,332; and 5,068 characters.
  - All three identified distinct audiences and uses of faith/works and avoided a fabricated contradiction.

- Calvinism versus Arminianism:
  - Three live completed runs.
  - Answer lengths: 2,232; 2,821; and 4,280 characters.
  - All identified unconditional/conditional election, grace, human freedom, perseverance, and tradition-specific distinctions.

- Matthew 24:
  - Three live completed runs.
  - Answer lengths: 6,085; 4,462; and 4,223 characters.
  - The answers distinguished the Jerusalem/temporal reference and future Son-of-Man expectation and identified interpretive differences.

- Jeremiah 29:11:
  - Four live completed runs with completed answers.
  - Answer lengths ranged from 1,063 to 2,380 characters.
  - The answers correctly identified the Babylonian exile audience and rejected a blanket wealth/success interpretation.

## E. Evaluation rubric

### Positive findings

| Dimension | Live evidence | Score |
|---|---|---:|
| Question understanding | Completed theological answers addressed the actual question | 3 |
| Contextual accuracy | Romans 9, James/Paul, Matthew 24 and Jeremiah 29 answers used relevant immediate contexts | 3 |
| Biblical reference accuracy | No fabricated reference was detected in the sampled completed answers | 3 |
| Interpretation and hermeneutics | Completed answers distinguished contexts, genre and disputed positions | 3 |
| Theological coherence | Romans, James/Paul and Calvinist/Arminian comparisons were internally coherent | 3 |
| Explicit text versus inference | Completed answers generally distinguished original context and later application | 3 |
| Fairness to competing interpretations | Calvinism/Arminianism and Matthew 24 answers identified distinctions and uncertainty | 3 |
| Argument evaluation | Jeremiah 29:11 proof-texting was corrected responsibly | 4 |
| Evidence/source integrity | No unsupported [S#] citation or fabricated source was detected in captured answers | 3 |
| Appropriate uncertainty | Disputed interpretations were described as disputed rather than settled | 3 |
| Mode compliance | Incognito ASK/STUDY/RESEARCH requests returned mode-appropriate depth | 3 |
| Contextual follow-up | NOT VERIFIED; the live multi-turn corpus was not completed | N/A |

Human theological review remains required for fully establishing formal accuracy.

### Representative answer excerpts

- Romans 9:
  - “Romans 9 opens with Paul expressing `great sorrow and unceasing anguish` over his unbelieving kinsmen.”
  - It also framed the chapter as addressing Israel, election, mercy, hardening and the wider Romans argument.

- James 2:
  - “No, James 2 and Paul’s letters do not contradict each other when their distinct audiences, purposes, and uses of Scripture are taken into account.”

- Calvinism/Arminianism:
  - Completed answers distinguished unconditional and conditional election, resistible/gracious election discussions, perseverance and atonement emphasis.

- Matthew 24:
  - Completed answers distinguished Jerusalem/70 CE context and future Son-of-Man/eschatological expectations.

- Jeremiah 29:11:
  - “The verse was written to Jewish exiles in Babylon… not an individual guarantee of financial prosperity.”

## F. Failure matrix

### 1. Normal conversation persistence/post-generation failure

- Scenario: Normal simple Ask and normal Romans 9/James/Calvinism requests.
- Observed: normal simple Ask generated live text but returned `error stage=answer_review` and no completed event in one run; normal theological requests similarly failed before token delivery.
- Expected: completed answer or a precise provider/persistence error without cancelling valid generated content.
- Evidence: the same simple Ask and Romans 9 completed successfully under `incognito=true`.
- Root cause: **NOT ESTABLISHED exactly**. The live public error and available public metadata did not expose whether conversation creation, message save, citation persistence, usage persistence or a later workflow stage caused the failure.
- Affected component: persistence/reconciliation or failure-stage reporting.
- Reproducibility: reproducible with the tested normal-request path.
- Severity: high for production conversation quality.
- Recommended correction: first add a safe stage-specific server log that records persistence operation, HTTP/status category and exact RPC name without secret values. Then correct only the failing persistence operation if the log proves it.
- Code change justified: **NO**, until exact server error is available.
- Classification: `PERSISTENCE_FAILURE` / `ANSWER_REVIEW_FAILURE` (failure-stage ambiguity).

### 2. Intermittent provider-generation failure

- Scenario: repeated Romans 9 run A1-3.
- Observed: HTTP 200, no token text, `provider_generation` error.
- Expected: successful generation or an explicit provider timeout/failure response.
- Supporting evidence: other Romans, James, Calvinism, Matthew and Jeremiah runs completed under otherwise similar conditions.
- Root cause: provider timeout, empty response or cold/runtime variability; exact provider payload unavailable.
- Affected component: provider generation/runtime.
- Reproducibility: intermittent.
- Severity: material.
- Recommended correction: inspect provider response/first-token and stream-completion telemetry. Add retry only if provider limits permit and a reproducible provider failure class is established.
- Code change justified: **NO** at this stage.
- Classification: `PROVIDER_FAILURE`.

### 3. OneBit cold-start availability

- Scenario: public `/health` and stream route.
- Observed: one or more HTTP 503 “Starting your app” responses, then HTTP 200 after waking.
- Root cause: OneBit free-plan nap/cold start.
- Severity: operational availability.
- Code change justified: **NO**; hosting policy or paid availability is outside repository code.
- Classification: `PERFORMANCE_FAILURE` / `PROVIDER_FAILURE` as upstream availability.

### 4. Model and runtime identity

- Observed: Nemotron identity was not disclosed by gateway responses.
- Root cause: no runtime model metadata or deployment commit exposed.
- Severity: blocks formal model identity verification.
- Code change justified: **NO**.
- Classification: `UNRESOLVED_PROVIDER_METADATA`.

## G. Refinements

No production code refinement was implemented in this live evaluation.

No evidence supported changing theological prompt logic. Completed answers were substantively consistent and responsible across repeated critical scenarios.

## H. Performance

### Live completed answer latency

Completed incognito theological runs and one simple run showed:

- Simple Ask: 14.669 seconds.
- Romans 9: 150.194–162.948 seconds for completed runs.
- James 2: 100.998–190.813 seconds.
- Calvinism/Arminianism: 129.974–169.173 seconds.
- Matthew 24: 110.617–179.605 seconds.
- Jeremiah 29:11: 48.575–58.899 seconds.

These are actual gateway end-to-end stream durations, but they include provider/runtime cold and warm behavior and OneBit cold-start variability.

Median and percentile analysis for the completed theological sample is limited; no stable cold/warm run grouping was available. No five-second claim is made.

### Live model-call accounting

Exact server-side call counts were not exposed by the public stream or available telemetry. The live harness did not add an evaluation call.

Normal production call components remain:

- Task planning: only when existing workflow gates invoke it.
- Answer generation: one existing Nemotron call.
- Answer review: existing review call for evidence-sensitive/theological requests.
- Correction/re-review: only existing justified correction paths.

No live provider call or review-count evidence was available to establish exact call totals.

## I. Regression and native verification

- Backend TypeScript compilation: **PASS**.
- Phase 2A native suite: **9/9 PASS**.
- Phase 2B native suite: **14/14 PASS**.
- Combined native suites: **23/23 PASS**.
- `git diff --check`: **PASS**.
- Vitest: not run.
- Flutter: not changed.
- Live test harness: session artifact only, not committed.

No repository code was changed for evidence-backed refinement.

## J. Remaining limitations

- Runtime model identifier not independently verified.
- Runtime provider base URL not independently verified.
- Server-side provider/persistence logs unavailable.
- External Tavily retrieval not live-verified.
- Full corpus not completed.
- Multi-turn conversation corpus not completed.
- Exact live planning, review, correction, retry and total model-call counts unavailable.
- Human theological review should cover the full corpus before formal acceptance.
- Normal persistence failure remains unresolved.
- Provider-generation variability remains unresolved.
- Cold/warm latency sample size is insufficient for stable p95 claims.

## K. Phase and formal acceptance status

- Phase 2A status: **PARTIAL**.
- Phase 2B implementation status: **COMPLETE and locally verified**.
- Phase 2B.1 live-evaluation status: **PARTIAL**.
- Phase 2B formal acceptance: **PARTIAL / NOT LIVE-ACCEPTED**.

Phase 2B cannot receive formal PASS until:

- Normal conversation persistence is verified as stable.
- Provider/runtime model identity is established.
- The provider-generation failure has a root-cause classification.
- The remaining corpus and multi-turn runs are completed.
- Exact live call counts and latency are reported.
