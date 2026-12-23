# Eden AI — Phase 2B.2.1 Provider, Runtime and Deployment Alignment

## 1. Executive verdict

**BLOCKED / EXTERNAL PROVIDER CREDENTIAL ISSUE**

The provider authentication problem is understood at a high-confidence level:

- The backend constructs the NVIDIA OpenAI-compatible chat-completions request correctly.
- The endpoint is the NVIDIA host.
- The local private environment supplies a non-empty, structurally usable Bearer credential.
- The credential does not have JWT dot-separated structure or an `nvapi-` prefix.
- One minimal authenticated chat-completion request returned HTTP 401.
- The provider safe response identified `Unauthorized` and, in the earlier full diagnostic, `Invalid JWT serialization: Missing dot delimiter(s)`.
- The configured local model resolves to the NVIDIA Ultra family.

The provider remains unavailable until a valid NVIDIA API credential is supplied by the authorized runtime operator. No credential was changed or printed.

## 2. Local environment audit

The private environment source was `C:\Users\Personal\Downloads\eden-real-ai.env`. It is outside the repository and was not copied or modified.

Variable presence:

| Item | Present | Empty | Quotes/Whitespace |
|---|---:|---:|---|
| `PORT` | Yes | No | None |
| `SUPABASE_URL` | Yes | No | None |
| `SUPABASE_ANON_KEY` | Yes | No | None |
| `SUPABASE_SERVICE_ROLE_KEY` | Yes | No | None |
| `OPENAI_API_KEY` | Yes | No | None |
| `OPENAI_MODEL` | Yes | No | None |
| `OPENAI_BASE_URL` | Yes | No | None |
| `OPENAI_REVIEW_MODEL` | No | N/A | N/A |
| `EDEN_ALLOWED_ORIGIN` | Present | Yes | None |
| `TAVILY_API_KEY` | No | N/A | N/A |

Environment loading:

- `server/src/main.ts` calls `loadConfig()` directly.
- There is no dotenv loader in `main.ts`.
- Node receives environment values from process environment.
- `loadConfig` trims API, model, URL and required text values.
- No process source duplicated or rewrote secret values.
- No surrounding quotes or whitespace were found in the audited private environment.

The missing `EDEN_ALLOWED_ORIGIN` is only an issue for a local server start; it is separate from provider authentication.

## 3. Provider request lifecycle

The exact request chain is:

1. `loadConfig()` validates `OPENAI_BASE_URL`.
2. The configured model is trimmed.
3. `resolveProviderModel()` recognizes NVIDIA hostname.
4. `streamProviderAnswer()`:
   - trims the base URL and model;
   - trims the API key;
   - validates URL/model/key presence;
   - appends `/chat/completions`;
   - sends a Bearer authorization header;
   - sends JSON with `model`, `messages`, `stream`.
5. NVIDIA receives the request.
6. The provider returns HTTP 401.
7. `parseProviderError()` captures safe provider type/message.

Base URL:

- Host: `integrate.api.nvidia.com`
- Endpoint: `/v1/chat/completions`

Authorization:

- Header form is `Authorization: Bearer <configured-key>`
- Header construction is not evidence of JWT serialization because the provider key is an opaque API credential.

## 4. 401 evidence

Minimal provider test:

- HTTP status: `401`
- Duration: `1212 ms`
- Safe provider title: `Unauthorized`
- Earlier complete safe diagnostic:
  - `ProviderError`
  - HTTP `401`
  - Detail: `Invalid JWT serialization: Missing dot delimiter(s)`

One minimal request was made. No repeated provider calls were made after the authentication result.

Root-cause classification:

- Incorrect Bearer header construction: **NOT CONFIRMED**
- Incorrect base URL: **NOT CONFIRMED**
- Invalid key format or wrong credential: **CONFIRMED POSSIBLE / EXTERNAL LIKELY**
- Wrong model: **NOT CONFIRMED AS THE 401 CAUSE**
- Local environment quote/newline alteration: **NOT CONFIRMED**
- Provider-side account/key state: **NOT VERIFIED; requires authorized provider account inspection**

The key had no surrounding whitespace or quotes. It was 73 characters, base64-like, no dots, and did not have the common `nvapi-` prefix. That format is inconsistent with the provider credential format expected by the existing deployment assumptions, but it is not proof of every possible provider credential format.

## 5. Model alignment

Repository constants:

- `NVIDIA_NEMOTRON_MODEL = nvidia/nemotron-3-ultra-550b-a55b`

Private configuration:

- Base URL: NVIDIA hostname
- Model family: NVIDIA Ultra
- Model carries `:free`
- `resolveProviderModel()` strips `:free` for the exact Ultra model

Resolved local model:

- `nvidia/nemotron-3-ultra-550b-a55b`

Historical documentation:

- `.env.example` and earlier gateway setup documentation refer to `nvidia/nemotron-3.5-lightning-30b-a3b`.
- Current source code intentionally has Ultra as a provider constant.

Public provider model catalog:

- `/v1/models` was accessible.
- Both Ultra and 3.5 Lightning Nemotron model IDs were listed.
- This confirms the private Ultra ID exists on the provider catalog, not that the private credential is authorized to use it.

Intended model:

- Historical documentation: 3.5 Lightning.
- Current private environment/resolution: Ultra.
- Public deployment: NOT VERIFIED.
- Provider-reported model: NOT VERIFIED beyond catalog membership.

No model was changed during this investigation.

## 6. OneBit deployment alignment

Public evidence:

- The authoritative OneBit hostname is `icyfirefly-214ef.app.onebit.ng`.
- `/health` currently returned HTTP 503 with an OneBit “Starting your app” response.
- Public headers do not expose source revision, runtime model or environment configuration.
- Public health cannot establish deployed commit alignment.

NOT VERIFIED:

- OneBit deployed repository.
- OneBit deployed branch.
- OneBit deployed Git revision.
- Presence of the latest backend source.
- Deployed `OPENAI_API_KEY`.
- Deployed `OPENAI_BASE_URL`.
- Deployed `OPENAI_MODEL`.
- Deployed `OPENAI_REVIEW_MODEL`.
- Provider-reported model.

No OneBit change or deployment was performed.

## 7. Supabase alignment

The CLI confirms the Eden Supabase project exists and is linked/active in prior read-only evidence.

This investigation does not alter Supabase:

- No remote migration.
- No table change.
- No temporary test record was left by the provider investigation.

## 8. Minimal provider test

One controlled provider test was run:

- Endpoint host: `integrate.api.nvidia.com`
- Path: `/v1/chat/completions`
- Resolved model family: NVIDIA Ultra
- Method: POST
- Stream: false
- HTTP: 401
- Duration: 1212 ms
- Provider title: Unauthorized

No additional provider calls were made after the 401.

## 9. Persistence reassessment

Stage 6 was not executed because provider generation remains blocked.

No live normal assistant persistence, answer review, re-review or history retrieval can be verified until a valid provider credential is available.

No local success is claimed against the deployed gateway.

## 10. Remaining blockers

1. Valid NVIDIA API credential required.
2. Authorized provider account/key status not accessible.
3. Public OneBit runtime model not exposed.
4. Public OneBit source revision not exposed.
5. Public OneBit environment values not accessible.
6. Public OneBit service currently sleeping or unavailable.
7. Phase 2B.2 live normal persistence is not conclusively re-established.

## 11. Recommended next actions

1. Authorized operator supplies a valid NVIDIA API key in the OneBit secret/configuration manager.
2. Operator confirms the intended model: historical 3.5 Lightning or current Ultra.
3. Operator confirms `OPENAI_BASE_URL=https://integrate.api.nvidia.com/v1`.
4. Re-run one minimal provider test once.
5. If successful, verify provider-reported model and one live generation.
6. Only then test latest local and public normal/incognito persistence.
7. Do not modify database schema or theological reasoning.

## 12. Acceptance

**BLOCKED / EXTERNAL CREDENTIAL REQUIRED**

The authentication problem is now understood: the provider rejects the configured credential with 401 and JWT serialization detail.

This investigation passes the diagnostic objective but cannot mark the runtime PASS until:

- A valid credential is available.
- Provider generation succeeds.
- Runtime model/reporting alignment is established.
- Public deployment alignment is verified.
