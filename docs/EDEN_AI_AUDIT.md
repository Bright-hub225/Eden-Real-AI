# Eden AI audit

## Existing Architecture
Eden AI is a feature folder with a presentation screen, a provider, and a provider-neutral gateway interface. The gateway contract exposes streaming answers by prompt and `EdenAiMode`.

## Existing Screens
There is one routed screen at `/eden-ai`. Authentication has separate login/register routes.

## Existing Widgets
The active screen contains a branded header, source-disclosure card, authentication actions, and a continue-reading action. The former disabled composer, mode dropdown, message bubble, and in-memory incognito controls were removed from the active UI because they had no working backend.

## Existing Providers
`edenAiGatewayProvider` returns `UnconfiguredEdenAiGateway`. No authentication-state provider currently exists.

## Existing Repositories
No AI conversation, history, research-session, or Supabase repository exists. The local user database has research-session tables, but no AI conversation tables or repository methods.

## Existing Services
No network client, secure AI gateway client, connectivity service, cancellation service, or response parser exists.

## Existing Models
`EdenAiMode` and the in-memory `EdenAiMessage` model exist. There are no persisted conversation, message, context, citation, or research-result models.

## Existing Routes
`/eden-ai`, `/auth/login`, and `/auth/register` exist. There are no history, conversation, or AI settings routes.

## Authentication
Authentication is an unconfigured repository boundary. Eden AI must remain gated until a real authenticated provider is connected.

## AI Gateway
The provider-neutral streaming interface exists, but the implementation intentionally throws an explicit configuration error. No provider API is called.

## Database Integration
No AI retrieval layer is connected. BibleRepository and BibleSearchRepository exist separately and can become the local retrieval boundary later. No Bible content is sent to an AI service.

## Bible Integration
No Ask About This context flow currently exists. The Bible reader has local verse actions for bookmark, highlight, and notes only.

## Research Integration
Deep Research currently reports detected schema categories. No research session or AI context attachment exists.

## Conversation History
UNAVAILABLE. No persistence or history screen exists.

## Streaming
PARTIALLY IMPLEMENTED. A stream interface exists, but no configured backend produces stream events.

## Error Handling
The unconfigured gateway produces a `StateError`; provider-specific AI exception types and user-facing retry handling are not implemented.

## Incognito Mode
PLACEHOLDER/REMOVED FROM ACTIVE UI. The prior toggle changed only in-memory state and did not persist or sync anything. It must return only with real conversation persistence semantics.

## Network Handling
UNAVAILABLE. No connectivity provider or AI network client exists.

## Security
No AI keys, service-role keys, or provider tokens are embedded. A secure server-side gateway is required before enabling generation.

## Accessibility
The active gate uses semantic text, labelled navigation buttons, and standard Material controls. The disabled chat composer was removed from the active experience because it implied unsupported behavior.

## Empty States
The active state explains the ASK -> FIND -> VERIFY -> STUDY -> CONNECT -> SAVE direction and offers working register, login, and offline Bible actions. It does not pretend an empty conversation exists.

## Placeholder Features
Conversation sending, modes that change generation behavior, history, citations, context panel, response actions, follow-ups, research sessions, and secure AI generation are deferred until their underlying services exist.

## Mock Data
No fake messages, responses, citations, usage data, or conversation records are present.

## Dead Buttons
The former disabled Send button, disabled composer, mode selector, clear action, and incognito toggle were dead or misleading because no authenticated backend existed. They are not shown in the unauthenticated active state.

## Missing Features
Authentication state, secure gateway, local AI conversation storage, retrieval/context builder, citations, history, research-session integration, offline handling, retry/cancellation, and AI-specific tests.

## Recommended Improvements
Implement authentication state first, then a secure backend client behind `EdenAiGateway`, a bounded local `BibleContextRetriever`, `AIContextBuilder`, user-database conversation tables, and provider-driven conversation state. Enable each UI action only when its service is real and tested.

## Status
- Access gate: IMPLEMENTED
- Provider-neutral gateway contract: PARTIALLY IMPLEMENTED
- AI generation: UNAVAILABLE
- Conversation persistence: UNAVAILABLE
- History: UNAVAILABLE
- Incognito persistence semantics: DEFERRED
- Local Bible grounding: DEFERRED
- Secure backend: UNAVAILABLE
