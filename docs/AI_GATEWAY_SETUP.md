# Eden AI gateway setup

The Flutter client uses `EdenAiGateway` and `EdenAiGatewayClient`. It sends the authenticated Supabase access token to the server route `/api/eden-ai/stream`. Configure the full endpoint at Flutter build time:

```text
--dart-define=EDEN_GATEWAY_URL=https://icyfirefly-214ef.app.onebit.ng/api/eden-ai/stream
```

The Android client posts directly to this complete streaming endpoint; it does not append the route path. The app's warm-up check derives `https://icyfirefly-214ef.app.onebit.ng/health` from the configured gateway URL.

The server requires these runtime environment variables:

- `PORT`
- `SUPABASE_URL`
- `SUPABASE_SERVICE_ROLE_KEY`
- `OPENAI_API_KEY`
- `OPENAI_MODEL`
- `OPENAI_BASE_URL`
- `OPENAI_REVIEW_MODEL` (optional; defaults to `OPENAI_MODEL`)
- `OPENAI_REVIEW_TIMEOUT_MS` (optional; defaults to 30000 ms)
- `EDEN_MAX_CONCURRENT_REQUESTS` (optional process-wide admission cap; unset by default)
- `EDEN_MAX_CONCURRENT_REQUESTS_PER_USER` (optional; defaults to 2)
- `EDEN_REQUESTS_PER_MINUTE_PER_USER` (optional; defaults to 20)
- `EDEN_ALLOWED_ORIGIN`
- `TAVILY_API_KEY` (optional; required for live external-source retrieval)
- `TAVILY_BASE_URL` (optional; defaults to `https://api.tavily.com`)

Set these in the backend's secret/configuration manager. Do not put provider keys or the Supabase service-role key in Flutter build arguments, source files, or logs. `OPENAI_BASE_URL` must be an HTTP(S) URL; plain HTTP is accepted only for loopback development. `EDEN_ALLOWED_ORIGIN` must be one explicit origin, without a path or wildcard.

For the current Nemotron deployment, set `OPENAI_MODEL=nvidia/nemotron-3.5-lightning-30b-a3b`, `OPENAI_BASE_URL=https://integrate.api.nvidia.com/v1`, and place the NVIDIA API key in the server-only `OPENAI_API_KEY` variable. If this NVIDIA model is configured with a `:free` suffix, the gateway removes the suffix only for the NVIDIA Nemotron 550B model; other OpenAI-compatible providers retain their configured model IDs. NVIDIA requests omit `stream_options`, which is not part of that endpoint's strict request schema. The gateway uses an OpenAI-compatible chat-completions API; it does not give the model web-search capability. External source retrieval is a separate Tavily integration described below.

The server verifies the Supabase JWT, enforces configurable per-user rate and concurrency limits, validates request and context sizes, calls the configured OpenAI-compatible provider, and streams newline-delimited JSON events. `EDEN_MAX_CONCURRENT_REQUESTS` optionally caps active requests per gateway process; excess requests receive an explicit HTTP 429 response and are not queued. The per-user and optional process-wide limits are in-memory and apply separately to each process/replica, not as a distributed quota. Leave the process-wide limit unset until provider and database capacity have been measured, then configure it consistently with the deployment's instance sizing. The protocol includes `started`, `conversation`, `sources`, provisional `draft_token`, final `token`/`final_answer`, `research_step`, `citation`, `heartbeat`, and one terminal `completed` or `error` event.

The gateway package requires Node.js 20.16 or later. File attachments are limited to three files, 8 MiB each and 10 MiB total; the JSON request body limit is 15 MiB. Configure the hosting ingress/proxy to accept at least that request size and to allow the gateway's streamed response. The server validates allowed extensions, MIME types, byte signatures, UTF-8 text, DOCX archive size, and image dimensions. Uploaded bytes are held in memory for extraction and are not written to conversation storage or permanent disk. Extracted text is capped before being sent to the configured provider.

PDF, DOCX, and UTF-8 TXT files are text-extracted server-side. Images and scanned PDF pages are OCR-processed using English Tesseract data; only extracted text is sent to the text chat-completions provider. OCR downloads its English language data from the Tesseract.js CDN unless `TESSDATA_PATH` points to a locally provisioned language-data directory. Production servers must either allow outbound HTTPS to that CDN or package and configure the language data locally. Scanned files can be partially read; the assistant response explicitly discloses unreadable or truncated content.

Completed Eden AI responses can be previewed and saved as DOCX or PDF from the chat screen. Bible diagram requests are grounded in KJV verses returned by the app's local Bible database; the provider supplies a constrained schematic specification, and the app renders the labeled diagram and exports PNG/PDF. Diagram placements are visual reconstructions, not measurements. Exact text and references shown with a diagram come from the local KJV records, and unsupported model references are not accepted.

`server/.env.example` documents the current NVIDIA model ID and endpoint; `server/.env` is not included in the repository. The gateway uses text chat-completions messages; it does not send image inputs or assume the selected Nemotron endpoint supports vision.

Live web retrieval is performed server-side through Tavily Search when `TAVILY_API_KEY` is configured. The key must remain in the backend secret manager. Research mode always searches; other modes search automatically for questions that appear to need current, historical, academic, or explicitly researched evidence. Search has a seven-second timeout and returns at most six HTTPS results. When search is unconfigured, fails, or finds no usable result, the stream includes that status and the model is told not to claim successful retrieval. Retrieved source title, publisher host, URL, and checked-at time are shown with the answer and persisted with the conversation; links open in the device browser.

Tavily search results are discovery leads, not independently verified sources. Search ranking and snippets may be incomplete or inaccurate. Eden AI prompts the model to prefer primary, academic, and institutional materials and cite retrieved items by their displayed `[S#]` labels, but neither search nor generated citations guarantee source quality or claim-level verification. Users preparing teaching or preaching should open and verify cited sources themselves. A Tavily key and service account are required for live retrieval; without them, external citations are not retrieved.

The gateway accepts a provider answer only after its stream ends with `[DONE]` and has no non-`stop` `finish_reason`; length-limited, filtered, tool-call, or prematurely closed streams are reported as incomplete. Each connected NDJSON request ends with one terminal `completed` or `error` event. `completed` means the validated answer is complete; if answer persistence could not be confirmed, the event carries a `persistenceStatus` and the Flutter client keeps the answer while showing a save warning. A clean connection close without a terminal event is treated as incomplete, never as success.

The Flutter client only marks a model-extracted Scripture reference verified after the reference resolves against the local Bible database and every supplied verse exactly matches the retrieved text and translation. This confirms reference and text provenance, not that the passage entails the model's claim. External source links are displayed separately from verified Bible-reference chips.

When local Bible retrieval fails, the client sends an explicit retrieval-failure status rather than treating the failure as an empty search result. The gateway instructs the model to acknowledge the unavailable lookup, avoid inferring that no relevant passage exists, and continue answering from available model knowledge without inventing Scripture citations. The selected Bible translation is passed to the gateway when available; the gateway does not silently substitute KJV when it is absent.

The endpoint's `/health` route reports process health; it does not prove that a provider request or Supabase operation succeeds. Validate the deployment with an authenticated request and monitor safe provider error metadata server-side. Local configuration and behavior can be checked with `npm test` and `npm run build` from `server`.

The Flutter app requires `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `EDEN_GATEWAY_URL` at build time as applicable. It remains gated when the gateway URL is absent. Never use a service-role key or provider key as a Flutter define.
