# Eden AI gateway setup

The Flutter client uses `EdenAiGateway` and `EdenAiGatewayClient`. The client sends an authenticated Supabase access token to a server-side HTTPS endpoint configured with:

```text
--dart-define=EDEN_GATEWAY_URL=https://<trusted-eden-backend>/ai/stream
```

The gateway must verify the Supabase JWT, enforce ownership/rate limits/input and context limits, call the provider using server-only secrets, and stream newline-delimited JSON events. Supported event types are `token`, `research_step`, `citation`, and `completed`.

Provider secrets, service-role keys, database passwords, and signing secrets must exist only in the backend deployment environment. The Flutter app remains in the honest unconfigured state until Supabase and the gateway URL are both supplied.
