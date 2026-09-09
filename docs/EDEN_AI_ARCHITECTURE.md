# Eden AI architecture

## Product flow
Eden AI is designed as a Bible research companion:

ASK -> FIND -> VERIFY -> STUDY -> CONNECT -> SAVE

## Boundaries

- `EdenAiGateway`: provider-neutral secure generation contract.
- Future `BibleContextRetriever`: bounded local retrieval from the canonical Bible repository/search repository.
- Future `AIContextBuilder`: normalizes only relevant local records and labels them as Scripture, database data, or AI explanation.
- Future local conversation repository: persists normal authenticated conversations in the user database and excludes incognito conversations.

## Security
Flutter must call a server-side gateway. Provider secrets, service-role keys, and private AI tokens must never be shipped in the APK. Build-time Supabase values are not an AI provider credential.

## Current state
The gateway is intentionally unconfigured. The app therefore exposes an access gate and does not display disabled chat controls. This prevents a UI claim that cannot currently execute.

## Enablement order
1. Add real authentication state.
2. Add secure gateway implementation.
3. Add bounded local retrieval/context builder.
4. Add conversation/message persistence and sync queue records.
5. Add history, context chips, citations, retry, stop, regenerate, and research-session actions.
6. Enable each control only after its underlying service is tested.
