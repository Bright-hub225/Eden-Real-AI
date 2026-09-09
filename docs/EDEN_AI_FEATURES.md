# Eden AI feature status

| Feature | Status | Reason |
|---|---|---|
| Eden AI identity/access gate | IMPLEMENTED | Routed screen explains the authenticated feature boundary |
| Ask mode | DEFERRED | No secure gateway or auth state |
| Study mode | DEFERRED | No structured generation service |
| Research mode | DEFERRED | No retrieval/context builder |
| Compare mode | DEFERRED | No comparison workflow |
| Word Study mode | DEFERRED | Research data adapters are not implemented |
| Deep Study mode | DEFERRED | Research workspace and generator are not implemented |
| Conversation composer | UNAVAILABLE | Sending cannot be truthful without a configured backend |
| Streaming | PARTIALLY IMPLEMENTED | Interface exists; implementation is unconfigured |
| Conversation history | UNAVAILABLE | No AI conversation storage/repository |
| Incognito | DEFERRED | Prior in-memory toggle had no real persistence semantics |
| Local Bible grounding | DEFERRED | Search exists, but no AI context retriever is connected |
| Citations/context panel | DEFERRED | No response parser or citation resolver |
| Secure AI backend | UNAVAILABLE | Requires external server-side gateway configuration |
| Offline AI | UNAVAILABLE | Eden AI is online by design; Bible/local research remain available |
