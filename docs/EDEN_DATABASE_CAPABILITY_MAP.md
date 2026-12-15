# Eden database capability map

The canonical database is read-only and is copied to an app-managed, versioned runtime file so database updates are picked up after an app upgrade. This map distinguishes populated data from data that is safe and supported to use as AI evidence. Schema presence or a row-level `VERIFIED` flag alone does not establish independent source verification or redistribution rights.

The bundled database was inspected read-only through SQLite on 2026-10-29. Its Scripture adapter was exercised against the real KJV rows. Selected lexical and research tables are available through Eden AI Research, subject to the limitations below.

| Capability | Bundled data observed | AI status and gate |
|---|---|---|
| Bible text | `book`, `chapter`, `verse`, `bible_text`, and `translation` tables; KJV reference and text search work | **Implemented** for local KJV retrieval. Verse and range citations must resolve to complete database records, and every supplied verse must exactly match the selected database text before being shown as verified. This is not claim-level entailment validation. |
| Books and chapters | Normalized book/chapter relations and lookup indexes | **Implemented** through the Bible repository. |
| FTS5 | FTS is detected at runtime; normalized text search is the fallback | **Runtime-detected**; an FTS table is not assumed to be available in every database edition. |
| Strong's | Populated `strong_entry`, `bible_strong_link`, and study occurrence/search tables | **Deferred**. Some rows carry `VERIFIED`, but the associated `source_file` records mark licensing as unknown; the adapter and exact source lineage are not validated. |
| Hebrew/Greek | Populated original-word records identify Hebrew and Greek source IDs | **Deferred**. The source catalog names OSHB and UGNT, but source archives/licensing are not verified for this bundled copy. |
| Morphology | Populated morphology records and linked occurrence tables | **Deferred**. A populated table and status flag do not replace source and licensing review. |
| Lexicon | 11,847 `lexicon_entry` rows; records are marked `VERIFIED` and identify Hebrew/Greek source IDs | **Limited Research retrieval**. The related source-file records mark licensing unknown; definitions are supplied only in Research lexical contexts, with provenance/coverage limitations retained, and must not be treated as independently verified. Resolve licensing, attribution, and entry-to-occurrence relationships before broader use. |
| Cross references | 310,487 rows in `research_cross_reference`, all attributed to `DERIVED_EDEN`; `study_cross_references` is empty | **Deferred**. The populated table is an Eden-derived lexical graph, not the OpenBible.info reference dataset. Validate derivation and relation quality before presenting it as cross-reference evidence. |
| Geography | Source metadata describes a curated place layer | **Deferred** until populated entities, relations, and source provenance are verified. |
| People and topics | No supported Eden AI retrieval adapters identified | **Deferred**; do not infer availability from unrelated schema objects. |
| Semantic embeddings | No embedding/vector retrieval adapter or dataset is used by Eden AI | **Unavailable** until supplied and reviewed. |

`research_source` records source descriptions and declared licenses; `source_file` separately records imported-file provenance. For the inspected lexical/original-language imports, `source_file.license_status` is `LICENSE UNKNOWN - VERIFY BEFORE REDISTRIBUTION`, despite some catalog declarations and row verification statuses. Resolve that discrepancy before enabling those data in AI responses or distributing derived results.

The database Diagnostic screen remains useful for checking the exact schema and row counts of a database edition. It does not by itself establish source authenticity, semantic accuracy, or licensing.
