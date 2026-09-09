# Eden database capability map

The canonical database is read-only. Capabilities below are determined from the runtime diagnostic report rather than inferred from names alone.

| Capability | Status in code | Verification rule |
|---|---|---|
| Bible text | Adapter implemented | Requires populated table with compatible book/chapter/verse/text columns and successful verse query |
| Books and chapters | Adapter implemented | Distinct values are discovered from the actual verse table |
| FTS5 | Runtime-detected | Requires an actual FTS5 virtual-table definition in `sqlite_master` |
| Strong's | Deferred | Requires populated, related Strong's columns/tables |
| Hebrew/Greek | Deferred | Requires populated original-language records |
| Morphology | Deferred | Requires populated morphology records attached to occurrences |
| Lexicon | Deferred | Requires populated lexical definitions |
| Cross references | Deferred | Requires populated related-verse records and provenance where available |
| Geography | Deferred | Requires populated place entities/relationships |
| People | Deferred | Requires populated person entities/relationships |
| Topics | Deferred | Requires populated topic entities/relationships |
| Semantic embeddings | Unavailable until supplied | No embedding/vector dependency or dataset is bundled |

The running Database Diagnostic screen is the source of truth for exact table names, columns, row counts, and populated status for this database edition. No unsupported capability is represented as working research data.
