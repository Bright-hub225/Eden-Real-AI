# Eden AI feature matrix

| Feature | Status | Evidence / blocker |
|---|---|---|
| Eden AI route and identity | IMPLEMENTED | `/eden-ai` opens the branded access screen |
| Authentication gate | IMPLEMENTED | Register, sign-in, and continue-reading actions are routed |
| Authentication state | PARTIALLY IMPLEMENTED | Typed Riverpod state boundary exists; repository/provider is unconfigured |
| Ask mode | BLOCKED BY BACKEND | No secure gateway implementation |
| Study mode | BLOCKED BY BACKEND | No structured AI request/response service |
| Research mode | BLOCKED BY BACKEND | No retrieval/context builder connected to gateway |
| Compare mode | MISSING | No comparison workflow or provider |
| Word Study mode | BLOCKED BY DATABASE | No verified populated Strong's/lexicon adapter |
| Deep Study mode | MISSING | No structured research workspace |
| Bible context attachment | MISSING | No typed navigation context flow |
| Verse-to-Eden context route | PARTIALLY IMPLEMENTED | Reader passes a typed query context label; local preparation is displayed, generation remains gated |
| Scripture Explorer | PARTIALLY IMPLEMENTED | Real verse and surrounding passage are shown; only populated runtime domains are listed |
| Local Bible retrieval | PARTIALLY IMPLEMENTED | `LocalBibleContextRetriever` retrieves bounded Scripture/text results through the existing search repository |
| Context builder | PARTIALLY IMPLEMENTED | `AIContextBuilder` deduplicates, caps, labels Scripture context, and emits a research trail |
| Structured responses | MISSING | No response-block model/parser |
| Scripture citations | MISSING | No citation resolver or interactive response renderer |
| Conversation persistence | PARTIALLY IMPLEMENTED | Versioned local tables and repository exist; active workspace wiring is deferred |
| Conversation history | MISSING | No history screen or search |
| Incognito persistence | NOT SAFE TO IMPLEMENT YET | Current gateway/backend cannot guarantee required semantics |
| Streaming | PARTIALLY IMPLEMENTED | Provider-neutral stream interface only |
| Stop/retry/regenerate | MISSING | No active generation service/state |
| AI research drawer | MISSING | No implemented AI destinations to populate it safely |
| Research-session integration | PARTIALLY IMPLEMENTED | User DB tables exist, but no session repository/UI |
| Offline AI | UNAVAILABLE | AI is online by design; local Bible remains available |
| Privacy disclosure | IMPLEMENTED | Access screen and privacy documentation distinguish AI from sources |
| Provider secrets in client | IMPLEMENTED | No provider/service-role secrets found in Flutter source |
| AI usage counters | NOT SAFE TO IMPLEMENT YET | No server-provided usage data |
