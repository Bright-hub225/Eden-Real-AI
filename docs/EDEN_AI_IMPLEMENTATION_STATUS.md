# Eden AI implementation status

## Implemented

- Eden AI route and branded access screen.
- Authentication-gated entry with working register, sign-in, and continue-reading navigation.
- Provider-neutral `EdenAiGateway` interface.
- Typed `AuthenticationState` and Riverpod authentication-state boundary.
- Supabase Auth repository with session restoration, auth-state changes, email/password login, registration, reset-password, and logout when configured.
- Secure gateway client boundary using a Supabase bearer token and build-time public endpoint configuration.
- Supabase migration with owner-scoped RLS, profile trigger, protected roles, and admin read policies.
- Typed `EdenAiRequest`, provenance-aware context items, and AI exception types.
- Versioned local `ai_conversations` and `ai_messages` schema plus repository boundary.
- Local `BibleContextRetriever` using the existing bounded Bible search repository.
- `AIContextBuilder` with typed provenance, deduplication, context limits, and research trail.
- Offline Scripture Explorer for real verse context and verified runtime research-domain availability.
- Verse actions for Ask Eden AI and Research This with typed route context.
- Deterministic widget-test provider overrides that avoid production database I/O.
- Explicit source-disclosure language.
- No client-side AI/provider secrets.
- AI audit, architecture, privacy, research-flow, feature matrix, and data-flow documentation.

## Partially implemented

- Streaming contract exists, but no backend produces stream events.
- Authentication repository boundary exists, but no configured provider/session.
- Local research-session tables exist, but no repository/UI integration.
- Strong's, lexical, morphology, and cross-reference retrieval remain unavailable because verified adapters are not implemented.
- The local conversation repository can persist normal conversations and messages, but the active UI does not invoke it yet.

## Missing

- History, rename, delete, search, and export.
- Typed navigation context attachment.
- Interactive citation parsing and response rendering.
- Query classification beyond bounded Bible reference/text retrieval.
- Structured AI response blocks and citation resolver.
- Retry, stop, regenerate, timeout, rate-limit, and network state handling.
- Research drawer, research workspace, follow-up actions, and response save actions.

## Blocked by backend

- Actual AI generation.
- Authenticated AI access.
- Streaming responses.
- Server usage/rate-limit information.
- Cloud conversation synchronization.

## Blocked by database

- Strong's, Hebrew/Greek, morphology, lexicon, cross-reference, geography, and topic grounding until populated schema capabilities are verified and adapted.

## Safety decision

The active UI intentionally exposes no composer, mode selector, history button, incognito toggle, or response actions while their underlying services are absent. This prevents dead controls and false claims. Bible reading, local search, and local study remain available independently.
