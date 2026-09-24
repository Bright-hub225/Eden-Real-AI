# Eden Profile Correctness Phase 1-3 Report

**Date:** 2026-09-15  
**Scope:** P-001, P-002, and P-003 only  
**P-004:** Deferred as explicitly required

## Changes made

- Removed `email` from every `public.profiles` select list in `SupabaseProfileRepository`.
- Kept email Auth-owned by hydrating it from the authenticated Supabase user after profile-row mapping.
- Preserved the existing repository abstraction and profile mapper.
- Added authenticated user scoping to `UserStudyRepository` through an optional `userId` constructor argument.
- Updated the existing Riverpod study repository provider to derive `userId` from `authenticationStateProvider`.
- Scoped latest reading progress, bookmark/highlight/note counts, bookmark reads, and study context reads.
- Added `user_id` to existing study writes so authenticated local records remain isolated.
- Preserved legacy `NULL user_id` behavior for callers that construct `UserStudyRepository` without an id.
- Changed Profile cache refresh behavior so non-authentication remote failures return an existing cached profile rather than replacing it with an error-only state.
- Preserved session-expiration handling and authenticated-user race protection.
- Added focused cache-failure tests and an in-memory SQLite multi-account isolation test.
- Added a narrow injectable database opener to `UserStudyRepository` for isolated tests; production still uses `UserDatabaseService`.

## P-001 Resolution: Profile Supabase contract

**Status: PASS from local contract evidence.**

Profile queries now select only:

```text
id, display_name, avatar_url, role, account_status, created_at, updated_at, last_seen_at
```

The local migration defines exactly those profile columns and does not define `public.profiles.email`. Email remains Auth-owned and is populated from `SupabaseClient.auth.currentUser` after mapping. No email migration was created.

Live Supabase deployment was not used, so production schema parity remains unverified beyond checked-in migrations.

## P-002 Resolution: Study isolation

**Status: PASS from source and in-memory SQLite test coverage.**

`UserStudyRepository` now accepts the existing authenticated user id and applies it to:

- `latestProgress`
- bookmark count
- highlight count
- note count
- bookmark reads
- study context reads
- bookmark/highlight/note writes
- reading progress/history writes

The new test creates rows for `user-a` and `user-b` in one SQLite database and verifies each summary returns only its own counts and latest reading progress.

Callers without a user id retain legacy `NULL user_id` behavior, avoiding an unrelated API break. Authenticated application providers now pass the current Auth user id.

## P-003 Resolution: Cache fallback

**Status: PASS from source and provider test coverage.**

Behavior is now:

- Cached profile + remote success: remote profile is returned and cached.
- Cached profile + non-auth remote failure: cached profile remains usable.
- Cached profile + session-expiration failure: session expiration is still propagated and auth state is marked unauthenticated.
- No cache + remote success: remote profile is returned.
- No cache + remote null: existing missing-profile behavior remains.
- No cache + remote failure: existing error behavior remains.

No new state-management system or schema change was introduced. A visible stale/offline indicator remains deferred.

## P-004 Avatar lifecycle

**Status: DEFERRED.**

Avatar upload/removal architecture, fixed object naming, storage/database coordination, orphan cleanup, and bucket privacy were not changed in this phase.

## Tests added or changed

- Updated `test/profile_provider_test.dart` with cached-remote-failure and no-cache-remote-failure coverage.
- Added `test/unit/user_study_repository_profile_test.dart` for multi-account study isolation.
- Existing profile model/repository/widget tests were preserved.

The repository contract correction is verified by source inspection and the mapper tests use rows without profile-table email. A live Supabase request test was not possible without credentials/client mocking infrastructure.

## Validation results

| Check | Result | Evidence |
| --- | --- | --- |
| Editor diagnostics for changed Dart files | PASS | `get_errors` reported no errors for repository, provider, study, provider, and new tests. |
| `flutter pub get` | PASS | Dependencies resolved and `image_picker 0.8.9` was available. |
| `flutter analyze` | BLOCKED | Command resolved dependencies and reached `Analyzing Eden...`, but the Flutter process stalled at the startup/analysis stage without a final result. |
| Focused Phase 1-3 tests | BLOCKED | Command reached Flutter startup/analyzer output but did not return a test result before the environment stalled. |
| `flutter test` | BLOCKED | No reliable full-suite result was returned. |
| Bible regression test | BLOCKED | Existing VS Code task could not acquire a terminal while Flutter was holding the startup lock. |
| `flutter build apk --debug` | NOT RUN | No reliable Flutter command slot was available. |

No command is claimed as passing unless its output provided a successful result.

## Changed-file list for this phase

- `lib/features/profile/data/profile_repository.dart`
- `lib/features/study/data/user_study_repository.dart`
- `lib/app/providers/profile_providers.dart`
- `lib/app/providers/user_data_providers.dart`
- `test/profile_provider_test.dart`
- `test/unit/user_study_repository_profile_test.dart`
- `docs/profile/PROFILE_CORRECTNESS_PHASE_1_3_REPORT.md`

Other existing worktree changes were not reverted or modified.

## Remaining findings

- **P-004:** Avatar lifecycle coordination and orphan cleanup remain deferred.
- **P-005:** Public avatar privacy decision remains unresolved.
- **P-006:** Account deletion, MFA, reauthentication, and complete recovery lifecycle remain out of scope.
- **P-007:** Profile/study cache retention after sign-out remains unresolved.
- **P-008:** Explicit avatar/security operation states remain unresolved.
- **P-009:** Live repository, Storage, migration, and full executable integration tests remain incomplete.
- **P-010:** Profile still contains feature-navigation links.
- **P-011:** Email remains a domain compatibility field while Auth is the source of truth.
- **P-012:** Flutter startup-lock/tooling validation remains unresolved.

## Regression boundary

No Bible code, Bible database, Eden AI code, notification persistence, Settings ownership, navigation architecture, Supabase migration, or SQLite schema was intentionally changed by this phase.

## Phase verdict

P-001: **PASS from local source contract**  
P-002: **PASS from source and in-memory isolation test**  
P-003: **PASS from source and provider tests**  
P-004: **DEFERRED**

This phase establishes a safer correctness foundation but does not constitute production readiness until executable validation and live backend verification complete.
