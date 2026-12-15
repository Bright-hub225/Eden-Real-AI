# Eden Bible - Phase 5 Final Acceptance Report

## 1. Executive verdict

**PARTIALLY ACCEPTED — RELEASE BLOCKED**

The application implementation is highly stable and passes its complete Flutter
suite, database integration tests, AI/context tests, and fresh-APK inspection.
Release is still blocked by repository and artifact conditions that cannot be
honestly resolved by source changes alone:

1. The authoritative database is not tracked by Git.
2. An identical second compact database copy exists under
   `assets/database/`.
3. A stale profile APK contains the removed legacy 777 MB database.
4. Database redistribution/licensing for the UK and imported data remains
   unresolved in the supplied metadata.
5. Backend Node/TypeScript/Vitest/live-provider verification remains unavailable
   in the current environment.

No user database or compact Bible database was modified.

## 2. Starting branch and HEAD

- Branch: `main`
- HEAD: `d1cf4c95e8833156e0a2891a241a2c9b6acee252`
- Starting worktree: heavily modified, with many tracked modifications and
  untracked reports, assets, source, tests, and build artifacts.
- No staged files were changed by this phase.
- No reset, clean, stash, checkout, revert, commit, or staging operation was
  performed.

## 3. Starting worktree state

The repository remained a dirty baseline matching the pre-Phase-5 audit. Existing
uncommitted Eden AI, Bible, database, settings, authentication, server, tests,
documentation, and asset changes were preserved.

## 4. Phase 1–4 audit results

| Phase | Result |
|---|---|
| Phase 1 database foundation | Implemented and integrity-tested; clean-checkout asset tracking and temporary-copy governance remain release concerns |
| Phase 2 KJV reading/navigation | Implemented; compact reader/search paths pass |
| Phase 3 HGIB and Strong's | Implemented and accepted for compact-supported fields |
| Phase 4 search/Eden AI | Implemented six-mode Flutter/server contracts; backend live execution remains unverified |

## 5. Database identity and integrity

Authoritative file:

`tools/database_audit/eden_bible_complete.db`

- Size: 56,283,136 bytes
- SHA-256:
  `DC787162D44783C6F234868407B28D9D65952551D960BF1F9359CE0678BE6ED1`
- Tables: nine compact tables
- `PRAGMA integrity_check`: `ok`
- `PRAGMA foreign_key_check`: no violations

Duplicate compact copy:

`assets/database/eden_bible_complete.db`

- Size: 56,283,136 bytes
- SHA-256:
  `DC787162D44783C6F234868407B28D9D65952551D960BF1F9359CE0678BE6ED1`

The duplicate has the correct identity but is not declared in `pubspec.yaml`.
The active Flutter asset is only `tools/database_audit/eden_bible_complete.db`.

## 6. Asset delivery and packaging

The correct asset is declared in `pubspec.yaml` and copied by
`EdenDatabaseService` into a SHA-qualified app-private runtime file.

The Android `MainActivity` streams the Flutter asset to staging storage,
validates SHA-256, and only then promotes it to runtime storage.

Release-blocking clean-checkout concern:

- `tools/database_audit/eden_bible_complete.db` is not tracked by Git.
- It was present in the working tree but is not part of a clean checkout from
  HEAD.
- No staging or commit was created by this phase.

Therefore, clean automated or developer builds cannot be guaranteed to contain
the authoritative asset unless the repository index owns the asset through an
authorized Git operation or a separately verified artifact pipeline.

## 7. Stale legacy database and APK residue

A legacy-named database remains:

`EDEN_BIBLE_FINAL_RESEARCH_1.0.db`

- Size: 417,484,800 bytes
- SHA-256:
  `11991734DAB04A9F05B697CDE0A581CCFC6CEA60FC050D89E61CBF6C94E466D6`

No legacy database was opened or copied by active Phase 5 code.

The stale profile APK contains:

`assets/flutter_assets/assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0.db`

The fresh debug APK contains only:

`assets/flutter_assets/tools/database_audit/eden_bible_complete.db`

The profile APK must not be distributed or recommended.

## 8. Temporary runtime copy pruning

Before this phase, `_replaceRuntimeDatabase` preserved outdated runtime copies
under `.replaced-*` names without bounded cleanup.

This phase added `_prunePreservedRuntimeCopies`, retaining only the newest
preserved runtime copy after successful replacement.

Verification:

- `prunes accumulated replaced runtime copies after successful recovery`: passed
- Existing incomplete-copy recovery test: passed

## 9. User database preservation

Verified unchanged:

- Database name: `eden_user_data.db`
- User database service version: 7
- Separate from `eden_bible_complete_*runtime*.db`
- User isolation test: passed
- Existing protected user record hash remained unchanged

No user migration or destructive operation was added.

## 10. Bible reader verification

Verified:

- 66 canonical books
- 1,189 chapters
- KJV reading through `kjv_verse.verse_text`
- Exact references and ranges
- Invalid reference rejection
- Chapter and verse navigation
- Reading-progress and user-record separation

## 11. Study Mode and Strong's verification

Verified compact mappings:

- KJV `kjv_verse.kjv_verse_id`
- `hgib_kjv_verse_map.kjv_verse_id`
- HGIB `hgib_verse_id`
- `VERSE`, `VERSE_TEXT`, `INTERLINEAR_WORD`
- `STRONGS_WORD`

Verified:

- Source token order by `INTERLINEAR_WORD.ID`
- English gloss by `INTERLINEAR_WORD.ENGLISH`
- Token transliteration by
  `INTERLINEAR_WORD.TRANSLITERATED_CONTEXTUAL_FORM`
- Lemma by `STRONGS_WORD.LEXICAL_FORM`
- Lemma transliteration by
  `STRONGS_WORD.TRANSLITERATED_LEXICAL_FORM`
- Raw morphology codes are not rendered as decoded grammar
- John 3:21 Greek interlinear acceptance reference remains covered

## 12. Bible search verification

Verified:

- Exact word
- Exact phrase
- Verse and range references
- Book aliases
- Invalid ranges
- Pagination
- Gibberish/no-result handling
- Misspelled phrase correction
- Unicode KJV text
- Canonical ordering

## 13. Eden AI six-mode verification

Flutter:

- Six public modes serialize correctly
- Ask, Study, Research, Compare, Word Study, and Deep Study are distinct
- Compare and Deep Study restore backward-compatibly
- Distinct Flutter workflow plans exist
- Mode control widget exposes all six modes

Backend source:

- `EdenMode` includes all six values
- Request contracts include Compare and Deep Study prompts
- Backend orchestration includes stages, budgets, and completion criteria
- Source retrieval includes six-mode handling

Runtime backend verification:

- **UNVERIFIED**
- Node executables were not available in the shell
- A server-local `node_modules` directory exists but no Node runtime
- TypeScript/Vitest could not be executed
- Live Supabase/OpenRouter/Nemotron credentials were not available

## 14. Citation integrity

Verified source-level behavior:

- KJV citations resolve against compact `kjv_verse`
- Verse text and canonical reference must match
- Invalid citations remain unverified
- External model citations use only supplied source markers
- Context items distinguish retrieved Scripture from model explanation

No fabricated Strong's, lemma, morphology, or cross-reference implementation was
added during Phase 5.

## 15. Offline functionality

Source-level and test verification passed:

- Database initialization
- KJV reading
- Search
- Study Mode
- Strong's lookup
- Bookmark/highlight/note/progress user data

Live internet-disabled device verification was not performed. Eden AI is
confirmed to require its online gateway and must not be claimed to work offline.

## 16. Performance and reliability

Current findings:

- Database open is coalesced
- Runtime copy is SHA-qualified
- Chapter and verse queries are targeted
- Search uses KJV text scans or bounded exact/approximate matching
- Context and history are bounded
- Replaced runtime copies are now pruned

No measured benchmark proves latency thresholds. No unbounded Bible loading or
duplicate runtime database opening was found in active code.

## 17. Test commands and exact results

Final focused release suite:

- **162 tests passed**
- Database lifecycle
- Compact inventory
- KJV repository
- Eden AI models/controller/context
- Eden AI and Study Mode widgets

Final full Flutter suite:

- **321 tests passed**
- **0 failed**

Flutter analyzer:

- No issues found

`git diff --check`:

- Passed

Android debug build:

- Passed
- APK:
  `build/app/outputs/flutter-apk/app-debug.apk`
- APK SHA-256:
  `FC0548D58C850BA618A398023CC0EDB9DD7B43D22BE88FFD61E419119BBEFC32`

Fresh APK database inspection:

- Exactly one `.db` entry
- Entry:
  `assets/flutter_assets/tools/database_audit/eden_bible_complete.db`
- Packaged size: 56,283,136 bytes
- Packaged SHA-256:
  `DC787162D44783C6F234868407B28D9D65952551D960BF1F9359CE0678BE6ED1`
- No legacy `.db` entry
- No duplicate Bible database entry

The stale profile APK still contains
`assets/flutter_assets/assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0.db`.

Backend TypeScript:

- Not executed; Node executable unavailable
- Live provider: not executed

## 18. APK and clean-checkout delivery assessment

Fresh debug APK:

- Correct and usable for database identity verification

Clean checkout:

- Not verified as reproducible until the authoritative database is tracked or
  resolved through an authorized build-artifact pipeline.

Stale profile APK:

- Not release-safe and must not be distributed

## 19. Licensing and redistribution status

The compact database's KJV license note says public domain outside the UK,
with Crown Letters Patent restrictions that may apply to UK printing/import.
Distribution obligations should be confirmed for the target market.

Database provenance also retains legacy source/license metadata. In the absence
of an explicit legal/release review, redistribution of the database and derived
Strong/interlinear data cannot be declared complete.

This is a legal/release blocker, not a technical inference.

## 20. Files changed in Phase 5

- `lib/core/database/eden_database_service.dart`
- `test/unit/eden_database_service_test.dart`
- `docs/EDEN_BIBLE_PHASE_5_FINAL_ACCEPTANCE_REPORT.md`

No database, APK, or user database file was deleted or overwritten.

## 21. Remaining limitations

Critical release blockers:

- Authoritative database untracked in Git
- Legacy 777 MB profile APK residue remains
- Distribution/licensing review unresolved
- Backend runtime/live provider unverified

High-priority but non-destructive:

- Duplicate identical compact DB copy in `assets/database/`
- Full live offline/network integration not run on a physical device

## 22. Final release recommendation

Do not distribute or publish a release build until:

1. The compact database is owned by the repository or a verified clean-build
   artifact pipeline.
2. The legacy profile APK is excluded from all release/distribution materials.
3. Licensing/redistribution obligations are resolved.
4. Backend TypeScript/Vitest and live provider integration are executed.

Core Flutter implementation, KJV reading, compact database integration,
Study Mode, Strong's lookup, search, Eden AI context, citation verification,
and full Flutter tests are ready for further stabilization.
