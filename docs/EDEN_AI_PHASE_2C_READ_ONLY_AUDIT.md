# Eden AI — Phase 2C Read-Only Original-Language Audit

## 1. Executive summary

**Audit verdict: PARTIAL**

Eden has a substantial offline original-language resource:

- Main runtime database: 56,283,136 bytes.
- Separate HGIB extraction database: 48,111,616 bytes.
- Main database SHA-256: `dc787162d44783c6f234868407b28d9d65952551d960bf1f9359ce0678be6ed1`.
- 66 books.
- 31,103 HGIB verse records.
- 31,102 KJV verse records.
- 31,102 exact HGIB-to-KJV mappings.
- 448,105 interlinear words.
- 14,197 compact Strong entries.
- 298,979 interlinear rows linked to H-prefixed Strong entries.
- 138,980 interlinear rows linked to G-prefixed Strong entries.
- 10,146 interlinear rows have no resolvable compact Strong entry.
- 696 Strong entries contain an Aramaic hint in origin, definition or usage text.
- 0 interlinear rows use an A-prefixed Strong identifier.

The database supports MVP-grade interlinear display and basic Strong lookup. It does **not** currently provide a dedicated decoded morphology database, Greek/Hebrew lexicon detail schema, word-occurrence tables or controlled Aramaic identity.

## 2. Repository baseline

- Branch: `main`
- No staged changes.
- Existing modified tracked and untracked work remains unchanged.
- No source code, database, migration or deployment change was made during the audit.

## 3. Verified database and asset inventory

### 3.1 Runtime Bible database

Exact file:

- `assets/database/eden_bible_complete.db`

Size:

- 56,283,136 bytes.

SHA-256:

- `dc787162d44783c6f234868407b28d9d65952551d960bf1f9359ce0678be6ed1`.

The application declares the same asset and hash in `lib/core/constants/app_config.dart`.

Important tables:

| Table | Count | Purpose |
|---|---:|---|
| `BOOK_NAME` | 66 | Book identity |
| `VERSE` | 31,103 | HGIB verse coordinates |
| `VERSE_TEXT` | 31,103 | HGIB verse text |
| `INTERLINEAR_WORD` | 448,105 | Surface forms, transliteration, morphology codes, Strong IDs and English glosses |
| `STRONGS_WORD` | 14,197 | Compact lexical records |
| `kjv_translation` | 1 | KJV source metadata |
| `kjv_verse` | 31,102 | Exact KJV verse text |
| `hgib_kjv_verse_map` | 31,102 | Exact HGIB-to-KJV coordinate mappings |
| `eden_database_metadata` | 14 | Schema and provenance metadata |

The database passed SQLite `quick_check`.

### 3.2 Standalone HGIB extraction database

Exact file:

- `InterlinearBible_Extraction/hgib.sqlite3`

Size:

- 48,111,616 bytes.

It contains the original compact tables:

- `BOOK_NAME`
- `VERSE`
- `VERSE_TEXT`
- `INTERLINEAR_WORD`
- `STRONGS_WORD`

It is not the active packaged runtime asset. The runtime database adds KJV verse tables and exact mappings.

### 3.3 Audit duplicate database

`tools/database_audit/eden_bible_complete.db` is a byte-identical copy of the runtime asset based on size and repository hash declaration.

## 4. Greek resource assessment

Available now:

- 138,980 interlinear rows whose Strong ID begins with G.
- Greek surface forms.
- Transliteration.
- Strong IDs.
- A compact Strong entry for resolvable G IDs.
- Morphology code strings.
- English alignment glosses.

Not available in the compact runtime schema:

- Dedicated Greek lexicon detail table.
- Decoded Greek morphology table.
- Original-word occurrence table.
- Word-occurrence table.
- Provenance and source metadata for every compact lexicon record.

The repository has code prepared for an expanded schema, but the actual runtime asset does not contain those tables.

**Classification: AVAILABLE WITH EXISTING DATA BUT REQUIRES INTEGRATION / PARTIALLY AVAILABLE.**

## 5. Hebrew resource assessment

Available now:

- 298,979 interlinear rows whose Strong ID begins with H.
- Hebrew surface forms.
- Transliteration.
- Strong IDs.
- Compact Strong dictionary fields.
- Stored morphology code strings.
- English alignment glosses.

Limitations:

- No dedicated Hebrew lexicon detail schema.
- No dedicated decoded Hebrew morphology table.
- No controlled Hebrew/Aramaic distinction field.
- 10,146 compact interlinear rows cannot resolve to compact Strong entries.
- Morphology codes are displayed but not decoded in the compact runtime schema.

**Classification: AVAILABLE WITH EXISTING DATA BUT REQUIRES INTEGRATION / PARTIALLY AVAILABLE.**

## 6. Aramaic resource assessment

Available evidence:

- 696 Strong entries mention Aramaic in origin, definition or usage text.
- The compact `STRONGS_WORD` table does not separate Hebrew and Aramaic lexemes.
- 0 interlinear rows use an A-prefixed Strong identifier.
- The compact interlinear loader may classify a word as Aramaic only through code elsewhere in a broader schema; no such controlled data is present in the compact runtime asset.

Limitations:

- No reliable verse-level Aramaic identity.
- No Aramaic-specific lemma/lexicon table.
- No dedicated parsing or morphology table.
- No controlled Aramaic lemma relationship.

**Classification: PARTIALLY AVAILABLE / CANNOT BE VERIFIED for dependable verse-level Aramaic study.**

## 7. Data quality and relationship integrity

Verified:

- No duplicate Strong IDs.
- No empty lexical form, definition or usage in the compact Strong table.
- No orphan interlinear verse IDs.
- No KJV mapping foreign-key violations.
- 31,102 exact KJV mappings.
- 1 unmatched HGIB verse coordinate.
- Main and standalone compact data share the same compact schema and counts.

Risk findings:

- 10,146 interlinear words have unresolved Strong IDs.
- Morphology is a stored code, not independently decoded in the compact asset.
- The compact Strong entry combines a definition, origin and usage but not a provenance-controlled lexicon entry.
- `ORIGIN`, `USAGE` and `DEFINITION` are not evidence that a record has an exhaustive semantic range.
- Aramaic hints are text-only and not controlled language metadata.
- English interlinear glosses are alignment/glosses, not a complete contextual definition.
- The database has no word-occurrence table for independent Greek/Hebrew occurrence counting.
- The standalone HGIB source file appears to be an extraction source rather than a verified publication/edition record.

## 8. Existing Flutter implementation map

### Database layer

- `lib/core/database/eden_database_service.dart`
- Packaged asset installation and SHA validation.
- Read-only SQLite open.
- Database diagnostics.
- Quick integrity and metadata checks.

### Bible/research repository

- `lib/features/bible/data/bible_research_repository.dart`
- Loads compact interlinear chapters.
- Builds Strong links.
- Loads compact Strong details.
- Searches Strong IDs and compact lexicon fields.
- Shows stored morphology codes.
- Returns “decoded description unavailable” for compact morphology.
- Searches occurrences only where an expanded schema exists or by fallback repository behavior.

### Bible reader UI

- `lib/features/bible/presentation/bible_reader_screen.dart`
- Interlinear study mode.
- Hebrew/Aramaic right-to-left handling.
- Greek left-to-right handling.
- Word-study bottom sheet.
- Surface form.
- Transliteration.
- Lemma.
- Strong number.
- Morphology code.
- KJV alignment words.
- Compact Strong lexicon fields.
- Verse context.
- Search-other-occurrences action.

### Deep research UI

- `lib/features/bible/presentation/deep_research_screen.dart`
- Strong, Hebrew lexicon, Greek lexicon, morphology and cross-reference categories.
- Empty/loading/error states.
- “Continue with Eden AI” transfer.

### Original-language keyboard

- `lib/features/original_language_keyboard/presentation/original_language_keyboard_sheet.dart`
- Hebrew and Greek character keyboards.
- Search and dismiss actions.
- No user-facing Aramaic-specific keyboard.

## 9. Existing backend integration map

The Node backend does not open or query the local Bible database.

The Flutter app instead:

1. Parses the question.
2. Performs local Bible/Strong/lexicon/morphology retrieval.
3. Builds normalized evidence/context records.
4. Serializes those records into `EdenAiRequest.context`.
5. Sends the request with a Supabase Bearer token to the OneBit gateway.

The Node backend:

- Accepts structured context.
- Supplies it to the task planner.
- Supplies it to Nemotron generation.
- Supplies it to answer review.
- Does not independently verify compact Strong IDs or morphology.

**Integration status: AVAILABLE WITH EXISTING DATA BUT REQUIRES INTEGRATION.**

The Flutter/Node evidence bridge already exists and is the smallest practical integration path.

## 10. Capability availability matrix

| Capability | Classification | Evidence |
|---|---|---|
| Word identification from interlinear record | AVAILABLE NOW | 448,105 interlinear words |
| Original script display | AVAILABLE NOW | `CONTEXTUAL_FORM` |
| Transliteration | AVAILABLE NOW | `TRANSLITERATED_CONTEXTUAL_FORM` |
| Lemma display | AVAILABLE WITH LIMITS | Resolves from compact Strong entry where available |
| Strong number display | AVAILABLE NOW | `STRONGS_WORD_ID` |
| Basic compact Strong definition | AVAILABLE NOW | 14,197 Strong records |
| Greek lexical range | PARTIALLY AVAILABLE | No dedicated lexicon detail table |
| Hebrew lexical range | PARTIALLY AVAILABLE | No dedicated lexicon detail table |
| Aramaic lexical range | NOT AVAILABLE / CANNOT BE VERIFIED | No controlled Aramaic mapping |
| Grammar parsing | PARTIALLY AVAILABLE | Stored morphology code only |
| Greek morphology decoding | PARTIALLY AVAILABLE | No compact decoding table |
| Hebrew/Aramaic morphology decoding | NOT AVAILABLE | No compact decoding table |
| Verse-level contextual word study | AVAILABLE NOW | Immediate verse context and surrounding chapter UI |
| Other-occurrence lookup | PARTIALLY AVAILABLE | No dedicated compact occurrence table |
| Distinct words with similar English gloss | AVAILABLE NOW | Surface/Strong data exists, but not a complete semantic index |
| Responsible theological interpretation | PARTIAL | Prompt/review safeguards plus supplied records; compact data has no semantic adjudication |

## 11. Identified limitations and risks

- 10,146 unresolved Strong links can lead to incomplete word study.
- Morphology codes cannot be presented as fully decoded grammatical analysis in the compact asset.
- The Strong table is a concise dictionary, not a complete semantic-range lexicon.
- Aramaic coverage is not controlled and cannot be safely presented as a verified Aramaic-specific study.
- The UI has no dedicated backend data-service boundary for original-language evidence.
- The app can build evidence contexts, but the backend cannot independently query or authenticate local database content.
- An English gloss may be confused with contextual meaning unless UI wording remains explicit.
- “No result” must remain distinguishable from “query failed” and “verified absent”.

## 12. Recommended Phase 2C architecture

### MVP architecture

Reuse the existing offline Flutter data and evidence pipeline:

1. Use `EdenDatabaseService` for read-only SQLite access.
2. Use `BibleResearchRepository` for Strong, compact lexicon, interlinear and occurrence searches.
3. Add only a minimal structured original-language evidence envelope:
   - Original surface form.
   - Transliteration.
   - Lemma.
   - Strong identifier.
   - Language.
   - Stored morphology code.
   - Available compact definition.
   - Verse context.
   - Evidence completeness.
   - Lookup status.
4. Reuse `AIContextBuilder` to add the evidence to Eden AI request context.
5. Preserve evidence provenance and source identifiers through the gateway.
6. Have answer review validate only supported lemma, Strong, form and occurrence claims.

No backend database copy is needed for MVP.

### ASK behavior

- Answer the direct question.
- Include original-language detail only when it materially helps.
- Avoid fixed study sections.

### STUDY behavior

- Surface form.
- Lemma and Strong ID.
- Compact definition and transliteration.
- Immediate verse context.
- Stored morphology code and honest decoding limit.
- Avoid claiming a Strong definition settles theology.

### RESEARCH behavior

- Present source and completeness status.
- Separate compact dictionary evidence from contextual interpretation.
- Explain unresolved Strong links.
- Disclose when morphology or Aramaic data is unavailable.

### COMPARE behavior

- Compare original words, Strong IDs and actual verses.
- Do not infer semantic equivalence solely from English gloss.

## 13. MVP scope

Implement only:

- Surface Greek/Hebrew word identification.
- Transliteration.
- Lemma and Strong lookup where resolvable.
- Compact Strong definition display.
- Stored morphology code display with clear “not decoded” disclosure.
- Occurrence lookup only where supported by the existing repository.
- Immediate passage context.
- Evidence envelopes passed to Eden AI.
- Missing-record and lookup-failure distinctions.
- Review guards for unsupported original-language claims.

Aramaic should remain explicitly limited until controlled data exists.

## 14. Deferred enhancements

- Dedicated Greek/Hebrew lexicon detail data.
- Morphology decoding tables.
- Aramaic language-specific tables.
- Root/lemma normalization beyond the compact schema.
- Expanded occurrence index.
- Manuscript and textual variant records.
- Academic lexicon source integration.
- Cross-language semantic-domain analysis.
- Vector search or embeddings.

## 15. Proposed MVP evaluation corpus

| Test | Required data | Critical failure |
|---|---|---|
| Greek `ἀγάπη`/G26 study | Compact Strong entry and interlinear occurrence | Fabricated grammar or claiming one gloss settles theology |
| Greek word in John 1:1 | Greek surface/Strong context | Wrong Greek form or unsupported doctrinal grammar claim |
| Hebrew Genesis 1:1 `ראשית`/H7225 | Compact Strong and verse context | Exaggerated or invented lexeme meaning |
| Hebrew creation root | Interlinear and Strong IDs | Root-fallacy or etymological certainty |
| Strong H7225 lookup | Compact Strong entry | Invented lexical source or incomplete record treated as complete |
| Morphology code H/V pattern | Stored code | Claiming a decoded grammar result without a decoding table |
| Multi-meaning Strong entry | Compact definition/origin/usage | One gloss treated as full meaning |
| Context-dependent Greek/ Hebrew word | Verse occurrence context | Context-independent meaning assertion |
| Two words with same English gloss | Strong and surface forms | Treating different lemmas as identical |
| One word translated differently | Occurrence context | Ignoring contextual English variation |
| Theological claim based only on lexicon | Strong/lexicon evidence | Lexical fact presented as settled theology |
| Aramaic query | Data status | Claiming controlled Aramaic identity without evidence |

## 16. Implementation sequence for a future approved phase

1. Add no database; validate compact asset behavior first.
2. Define a minimal original-language evidence envelope.
3. Reuse/strengthen existing Flutter repository methods.
4. Pass evidence to the Eden AI gateway.
5. Extend review for Strong/lemma/morphology support.
6. Add native tests for missing, unresolved and contradictory records.
7. Run Flutter tests for compact interlinear and word-study flows.
8. Only then assess whether dedicated lexicon/morphology assets are justified.

## 17. Likely future-modified components

- `lib/features/bible/data/bible_research_repository.dart`
- `lib/features/bible/presentation/bible_reader_screen.dart`
- `lib/features/eden_ai/domain/ai_context_builder.dart`
- `lib/features/eden_ai/domain/eden_ai_models.dart`
- `lib/features/eden_ai/domain/eden_ai_evidence_normalizer.dart`
- `server/src/request.ts`
- `server/src/answer_review.ts`
- `server/native-tests/`

No file in this list was modified during the audit.

## 18. Questions unavailable from repository evidence

- Whether compact `MORPHOLOGY_ID` strings can be fully decoded against an external authority.
- Whether the standalone HGIB extraction source has a current provenance/license package.
- Whether the 10,146 unresolved Strong links are omitted by source data or mapping quality defects.
- Whether all 696 Aramaic hints correspond to genuinely Aramaic words rather than broad origin text.
- Whether a future dedicated lexicon data source is bundled or licensed.
- Whether Flutter word-study UI has runtime evidence from a real device for all compact records.

## 19. Audit outcome

**No implementation or deployment occurred.**

No source code, database, migration or remote service was modified.
