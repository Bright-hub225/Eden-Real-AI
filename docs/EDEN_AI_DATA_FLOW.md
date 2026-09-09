# Eden AI data flow

## Current working flow

User opens Eden AI

-> Eden AI access screen

-> Register or sign in route, or return to offline Bible

No prompt is sent, no conversation is created, and no AI response is fabricated because authentication and the secure gateway are not configured.

The local preparation flow is functional independently:

Question -> `LocalBibleContextRetriever` -> bounded Scripture context -> `AIContextBuilder` -> typed request/trail

## Target enabled flow

User question or typed verse context

-> authenticated session check

-> request classifier

-> bounded local Bible/search retrieval

-> `AIContextBuilder` with provenance labels

-> server-side `EdenAiGateway`

-> structured response blocks

-> citation resolver against canonical Bible data

-> explicit user action to save to local study/research session

## Data boundaries

- Canonical Bible SQLite remains read-only.
- User-created notes, bookmarks, highlights, progress, and future AI history belong in the separate user database.
- Provider secrets remain server-side.
- Scripture/database facts must render separately from AI explanation.
- Incognito must bypass local history and sync only after persistence semantics are implemented and tested.
