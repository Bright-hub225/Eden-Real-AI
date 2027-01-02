# Eden AI gateway setup

The Flutter client uses `EdenAiGateway` and `EdenAiGatewayClient`. It sends the authenticated Supabase access token to the server route `/api/eden-ai/stream`. Configure the full endpoint at Flutter build time:

```text
--dart-define=EDEN_GATEWAY_URL=https://icyfirefly-214ef.app.onebit.ng/api/eden-ai/stream
```

The Android client posts directly to this complete streaming endpoint; it does not append the route path.

The server requires these runtime environment variables:

- `PORT`
- `SUPABASE_URL`
- `SUPABASE_SERVICE_ROLE_KEY`
- `OPENROUTER_API_KEY`
- `OPENROUTER_MODEL_ASK` (optional; defaults to `google/gemini-2.5-flash-lite`)
- `OPENROUTER_MODEL_STUDY` (optional; defaults to `openai/gpt-5-mini`)
- `OPENROUTER_MODEL_RESEARCH` (optional; defaults to `deepseek/deepseek-v3.2`)
- `OPENROUTER_MODEL_COMPARE` (optional; defaults to `openai/gpt-5-mini`)
- `OPENROUTER_MODEL_REVIEW` (optional; defaults to `openai/gpt-5-mini`)
- `OPENROUTER_REVIEW_TIMEOUT_MS` (optional; defaults to 30000 ms)
- `OPENROUTER_MAX_OUTPUT_TOKENS_PLANNING` (optional; defaults to 1200)
- `OPENROUTER_MAX_OUTPUT_TOKENS_REVIEW` (optional; defaults to 3000)
- `OPENROUTER_MAX_OUTPUT_TOKENS_CORRECTION` (optional; defaults to 5000)
- `OPENROUTER_MAX_OUTPUT_TOKENS_ASK` (optional; defaults to 4096)
- `OPENROUTER_MAX_OUTPUT_TOKENS_STUDY` (optional; defaults to 8192)
- `OPENROUTER_MAX_OUTPUT_TOKENS_RESEARCH` (optional; defaults to 8192)
- `OPENROUTER_MAX_OUTPUT_TOKENS_COMPARE` (optional; defaults to 6144)
- `EDEN_MAX_CONCURRENT_REQUESTS` (optional process-wide admission cap; unset by default)
- `EDEN_MAX_CONCURRENT_REQUESTS_PER_USER` (optional; defaults to 2)
- `EDEN_REQUESTS_PER_MINUTE_PER_USER` (optional; defaults to 20)
- `EDEN_ALLOWED_ORIGIN`
- `TAVILY_API_KEY` (optional; required for live external-source retrieval)
- `TAVILY_BASE_URL` (optional; defaults to `https://api.tavily.com`)

Set these in the backend's secret/configuration manager. Keep `OPENROUTER_API_KEY` and the Supabase service-role key on the server; do not put them in Flutter build arguments, source files, or logs. The OpenRouter URL is pinned by the server to `https://openrouter.ai/api/v1`; there is no configurable provider URL. Legacy `OPENAI_*` variables are ignored. Nemotron model IDs are rejected as primary models and no automatic fallback is active. `EDEN_ALLOWED_ORIGIN` must be one explicit origin, without a path or wildcard.

Eden AI uses OpenRouter for every provider request. Ask remains conversational, Study and Compare retain their dedicated workflows, Research uses its own model, and Review uses the independently configured review model. The mode model variables accept OpenRouter model IDs only. Changing a provider URL or model in a legacy environment variable or the unfinished database model settings cannot route generation to NVIDIA. Nemotron remains out of this phase and is not called automatically.

## Server-side per-mode model configuration

The untracked `supabase/migrations/202612290001_eden_ai_server_model_config.sql` is not applied by this change. Its admin model field accepts OpenRouter model identifiers and rejects Nemotron, but it is administrative metadata and is not used to select generation models. `OPENROUTER_MODEL_*` remains authoritative for model selection. The database `enabled` flag remains an administrative kill switch; database refresh failures retain the last successfully loaded state, or use the enabled environment default if no state has loaded.

The backend verifies an admin Supabase JWT, checks `profiles.role = 'admin'`, and exposes `/api/admin/ai-config` for read/update/history/rollback operations. The API never accepts provider credentials. Enabling or updating an admin model validates it through the pinned OpenRouter adapter; Nemotron model IDs are rejected before network access. Admin model values do not change active generation models. Configurations refresh every 15 seconds.

The server verifies the Supabase JWT, enforces configurable per-user rate and concurrency limits, validates request and context sizes, calls the pinned OpenRouter chat-completions endpoint, and streams newline-delimited JSON events. `EDEN_MAX_CONCURRENT_REQUESTS` optionally caps active requests per gateway process; excess requests receive an explicit HTTP 429 response and are not queued. The per-user and optional process-wide limits are in-memory and apply separately to each process/replica, not as a distributed quota. Leave the process-wide limit unset until provider and database capacity have been measured, then configure it consistently with the deployment's instance sizing. The protocol includes `started`, `conversation`, `sources`, provisional `draft_token`, final `token`/`final_answer`, `research_step`, `citation`, `heartbeat`, and one terminal `completed` or `error` event. Research may stream a deterministic-plan draft while optional task understanding and evidence gathering continue; `draft_token` is not a completed or fully researched answer. The final answer is emitted only after answer review and any required correction/re-review, replacing the provisional text in the client.

Each user request has one enforced provider-call budget: Ask 8, Study 14, Research 20, and Compare 6 calls. Calls are claimed centrally before dispatch; retries and correction/review calls consume the same budget. Answer generation, review, and any required correction/re-review capacity are reserved ahead of optional planning. Budget exhaustion stops further calls and preserves any usable answer already generated. Research review-gap revisions remain capped at three iterations.

Output limits are enforced centrally by stage. Planning defaults to 1200 tokens, Review to 3000, and correction to 5000. Answer-generation defaults are 4096 for Ask, 8192 for Study, 8192 for Research, and 6144 for Compare. Each listed output-token environment variable can override its default within the gateway's validated range. Provider responses ending with a non-`stop` finish reason remain incomplete/partial rather than being treated as successful complete answers.

OpenRouter requests require parameter-compatible provider routes and disable provider fallbacks while retaining Eden's explicitly selected model. Usage events persist per-call token counts and OpenRouter's reported `usage.cost` as `cost_usd` when it is a finite non-negative number. Missing or invalid cost is stored as `null`; zero remains a real reported value. No model-price estimate is substituted. Per-call usage remains nested in `ai_usage_events.metadata.provider_calls` and is correlated by the parent request ID.

The gateway package requires Node.js 20.16 or later. File attachments are limited to three files, 8 MiB each and 10 MiB total; the JSON request body limit is 15 MiB. Configure the hosting ingress/proxy to accept at least that request size and to allow the gateway's streamed response. The server validates allowed extensions, MIME types, byte signatures, UTF-8 text, DOCX archive size, and image dimensions. Uploaded bytes are held in memory for extraction and are not written to conversation storage or permanent disk. Extracted text is capped before being sent to the configured provider.

PDF, DOCX, and UTF-8 TXT files are text-extracted server-side. Images and scanned PDF pages are OCR-processed using English Tesseract data; only extracted text is sent to the text chat-completions provider. OCR downloads its English language data from the Tesseract.js CDN unless `TESSDATA_PATH` points to a locally provisioned language-data directory. Production servers must either allow outbound HTTPS to that CDN or package and configure the language data locally. Scanned files can be partially read; the assistant response explicitly discloses unreadable or truncated content.

Completed Eden AI responses can be previewed and saved as DOCX or PDF from the chat screen. Bible diagram requests are grounded in KJV verses returned by the app's local Bible database; the provider supplies a constrained schematic specification, and the app renders the labeled diagram and exports PNG/PDF. Diagram placements are visual reconstructions, not measurements. Exact text and references shown with a diagram come from the local KJV records, and unsupported model references are not accepted.

`server/.env.example` documents the OpenRouter key and per-mode model defaults; `server/.env` is not included in the repository. The gateway uses text chat-completions messages and does not send image inputs.

Live web retrieval is performed server-side through Tavily Search when `TAVILY_API_KEY` is configured. The key must remain in the backend secret manager. Research mode always searches; other modes search automatically for questions that appear to need current, historical, academic, or explicitly researched evidence. Search has a seven-second timeout and returns at most six HTTPS results. When search is unconfigured, fails, or finds no usable result, the stream includes that status and the model is told not to claim successful retrieval. Retrieved source title, publisher host, URL, and checked-at time are shown with the answer and persisted with the conversation; links open in the device browser.

Tavily search results are discovery leads, not independently verified sources. Search ranking and snippets may be incomplete or inaccurate. Eden AI prompts the model to prefer primary, academic, and institutional materials and cite retrieved items by their displayed `[S#]` labels, but neither search nor generated citations guarantee source quality or claim-level verification. Users preparing teaching or preaching should open and verify cited sources themselves. A Tavily key and service account are required for live retrieval; without them, external citations are not retrieved.

The gateway accepts a provider answer only after its stream ends with `[DONE]` and has no non-`stop` `finish_reason`; length-limited, filtered, tool-call, or prematurely closed streams are reported as incomplete. Each connected NDJSON request ends with one terminal `completed` or `error` event. `completed` means the validated answer is complete; if answer persistence could not be confirmed, the event carries a `persistenceStatus` and the Flutter client keeps the answer while showing a save warning. A clean connection close without a terminal event is treated as incomplete, never as success.

The Flutter client only marks a model-extracted Scripture reference verified after the reference resolves against the local Bible database and every supplied verse exactly matches the retrieved text and translation. This confirms reference and text provenance, not that the passage entails the model's claim. External source links are displayed separately from verified Bible-reference chips.

When local Bible retrieval fails, the client sends an explicit retrieval-failure status rather than treating the failure as an empty search result. The gateway instructs the model to acknowledge the unavailable lookup, avoid inferring that no relevant passage exists, and continue answering from available model knowledge without inventing Scripture citations. The selected Bible translation is passed to the gateway when available; the gateway does not silently substitute KJV when it is absent.

The endpoint's `/health` route reports process health; it does not prove that a provider request or Supabase operation succeeds. Validate the deployment with an authenticated request and monitor safe provider error metadata server-side. Local configuration and behavior can be checked with `npm test` and `npm run build` from `server`.

The Flutter app requires `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `EDEN_GATEWAY_URL` at build time as applicable. It remains gated when the gateway URL is absent. Never use a service-role key or provider key as a Flutter define.
