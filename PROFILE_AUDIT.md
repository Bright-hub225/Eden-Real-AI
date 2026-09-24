# Eden Bible Profile Feature Audit

**Audit type:** Read-only production architecture and implementation audit  
**Audited project:** Eden Flutter application  
**Audit date:** 2026-09-15  
**Scope:** Profile feature ecosystem and all connected authentication, storage, cache, study, settings, notification, and navigation paths

## 1. Executive Summary

The current Profile feature is a partially implemented account center built on Flutter, Riverpod, GoRouter, Supabase Auth/Postgres/Storage, and SQLite. The feature has more capability than the earlier audit: it now contains a canonical domain model, a local profile cache, cache fallback, display-name mutation, avatar upload/removal code, email/password update methods, study summary UI, and dedicated tests.

The implementation is **not production-ready yet**. The most serious verified issue is a current Supabase contract mismatch: the client selects `email` from `public.profiles`, while the local migration defines no `email` column in that table. Profile loading and all profile updates that return the selected row can fail against the supplied schema. The second major issue is study-summary isolation: the local study queries count rows without filtering by the authenticated user, despite the database tables having `user_id` columns.

The cache path exists, but remote failure is rethrown from `ProfileController.build()` even after a cache has been loaded into state. This means the intended cache-then-refresh behavior is not reliably exposed as a successful offline profile state. Avatar lifecycle ordering can also remove or overwrite an existing object before the profile-row update succeeds.

### Current maturity assessment

- **Architecture:** coherent and extendable, but contracts are not fully aligned.
- **Profile identity:** partially implemented.
- **Display-name editing:** implemented with validation and rollback behavior.
- **Avatar:** implemented in code, but backend deployment and failure lifecycle are not independently verified.
- **Account security:** email/password update methods exist; password reset exists in the concrete repository but is not exposed through the abstraction/UI. Account deletion, MFA, and explicit reauthentication are missing.
- **Offline profile:** partially implemented; cache exists but remote-error handling undermines the fallback contract.
- **Study overview:** implemented in UI, but counts are not user-scoped.
- **Testing:** improved, but repository integration, storage, migration, security, and reliable executable results remain insufficient.

## 2. Project Architecture

### Verified technology and structure

- Flutter/Dart project. Evidence: [pubspec.yaml](pubspec.yaml), [lib/main.dart](lib/main.dart).
- SDK constraints: Dart `>=3.5.0 <4.0.0`, Flutter `>=3.24.0`. Evidence: [pubspec.yaml](pubspec.yaml).
- Feature-first source structure under [lib/features](lib/features), with application providers under [lib/app/providers](lib/app/providers) and shared persistence under [lib/core/database](lib/core/database).
- Riverpod state management uses `Provider`, `StateNotifierProvider`, `AsyncNotifierProvider`, and `FutureProvider`. Evidence: [authentication_providers.dart](lib/app/providers/authentication_providers.dart), [profile_providers.dart](lib/app/providers/profile_providers.dart), [user_data_providers.dart](lib/app/providers/user_data_providers.dart).
- GoRouter uses a `ShellRoute` for the primary application shell. Evidence: [router.dart](lib/app/router.dart), [eden_shell.dart](lib/app/navigation/eden_shell.dart).
- Supabase is initialized from build-time `SUPABASE_URL` and `SUPABASE_ANON_KEY` values. Evidence: [main.dart](lib/main.dart), [app_config.dart](lib/core/constants/app_config.dart).
- Supabase Auth is the remote identity source; SQLite/sqflite stores local preferences, study data, AI data, and the new profile cache. Evidence: [supabase_authentication_repository.dart](lib/features/authentication/data/supabase_authentication_repository.dart), [user_database_service.dart](lib/core/database/user_database_service.dart).
- Settings use an account-scoped key convention in local SQLite. Evidence: [settings_repository.dart](lib/features/settings/data/settings_repository.dart).
- Theme is provided by the existing Eden Material 3 theme. Evidence: [app_theme.dart](lib/app/app_theme.dart).
- The project is mobile-first and has no verified web/desktop platform scaffolding in the reviewed tree.

### Dependency and data flow

```text
ProfileScreen
  -> authenticationStateProvider
  -> profileProvider / profileStudySummaryProvider
  -> ProfileController
  -> ProfileRepository / ProfileStorageRepository / ProfileCacheStore
  -> Supabase Auth, public.profiles, Supabase Storage, or SQLite
```

The architecture is appropriate for incremental work. The main risks are cross-layer contract drift, insufficient user scoping in study queries, and incomplete executable validation.

## 3. Profile Feature Inventory

| Feature | Status | UI | State | Repository | Backend | Local DB | Tests |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Profile route | IMPLEMENTED | `/profile` screen | GoRouter shell | None | None | None | Widget coverage exists |
| Shell navigation | IMPLEMENTED | Profile destination | `EdenShell` route selection | None | None | None | Existing widget coverage |
| Signed-out state | IMPLEMENTED | Sign-in prompt | Auth state | Auth repository | Supabase Auth when configured | None | Widget coverage exists |
| Profile loading | IMPLEMENTED | Progress indicator | `AsyncNotifier` | Profile repository | `public.profiles` | Cache may load first | Partial |
| Missing profile row | IMPLEMENTED | Retry state | `Profile?` nullable result | `loadForUser` | `maybeSingle()` | Cache fallback may apply | Not directly covered |
| Profile identity model | PARTIALLY IMPLEMENTED | Header/account tiles | `Profile` | Mapper in domain model | Supabase row assumptions | Cache custom mapper | Model tests |
| Display-name edit | IMPLEMENTED | Dialog and validation | `ProfileController.updateDisplayName` | Supabase profile update | `display_name` write | Cache write | Provider/widget tests |
| Avatar display | IMPLEMENTED | HTTPS image or initials | Profile value | None | `avatar_url` | Cached URL | HTTP fallback widget test |
| Avatar upload | PARTIALLY IMPLEMENTED | Gallery picker | Controller method | Storage adapter then profile update | `avatars` bucket and Storage policies | Cache write | No storage integration test |
| Avatar removal | PARTIALLY IMPLEMENTED | Popup menu | Controller method | Storage removal then profile update | Storage object and profile row | Cache write | No storage integration test |
| Email display | IMPLEMENTED | Account tile/header | Auth state email | Auth repository | Auth user | Not cached in schema-safe path | Widget display only |
| Email change | PARTIALLY IMPLEMENTED | Security dialog | Auth repository method | `updateUser` | Supabase Auth | None | Not covered |
| Password change | PARTIALLY IMPLEMENTED | Security dialog | Auth repository method | `updateUser` | Supabase Auth | None | Not covered |
| Password reset | BACKEND ONLY | No Profile UI | Concrete repository method only | `resetPassword` | Supabase Auth | None | Not covered |
| Account deletion | MISSING | None | None | None | No verified workflow | None | None |
| MFA/reauthentication | MISSING | None | None | None | No verified workflow | None | None |
| Sign-out | IMPLEMENTED | Confirmation and progress | `AuthenticationStateController` | Auth repository | Supabase Auth | Study remains local | Existing widget path, limited failure tests |
| Account status | PARTIALLY IMPLEMENTED | Status chip | `Profile.accountStatus` | Profile mapper | `account_status` | Cache | Model tests |
| Role display | PARTIALLY IMPLEMENTED | Role chip | `Profile.role` | Profile mapper | `role` | Cache | Model tests |
| Study overview | PARTIALLY IMPLEMENTED | Counts and latest chapter | `profileStudySummaryProvider` | `UserStudyRepository.summary` | None | SQLite | Widget override only |
| Notifications link | IMPLEMENTED | Navigation tile/badge | Notification provider | Notification repository | Supabase notifications | None | Not Profile-specific |
| Settings link | IMPLEMENTED | Navigation tile | Settings provider | Settings repository | None | Account-scoped SQLite keys | Existing Settings tests/coverage outside Profile |
| Offline profile | PARTIALLY IMPLEMENTED | Existing error/missing UI | Cache plus remote load | Cache repository | Optional remote | `profile_cache` | Provider fake coverage, no migration test |
| Refresh | PARTIALLY IMPLEMENTED | Retry via invalidation | Provider invalidation | Repository reload | Supabase | Cache read/write | No direct refresh test |

## 4. Profile File Map

- [profile_screen.dart](lib/features/profile/presentation/profile_screen.dart): Profile UI, signed-in/signed-out/loading/error/missing states, display-name dialog, avatar picker/removal actions, security dialog, sign-out flow.
- [profile.dart](lib/features/profile/domain/profile.dart): Domain model, labels, normalization, Supabase-row mapper, JSON serialization, timestamps, equality, copy operation.
- [profile_error.dart](lib/features/profile/domain/profile_error.dart): Profile failure categories and authentication requirement classification.
- [profile_repository.dart](lib/features/profile/data/profile_repository.dart): Repository contract and Supabase profile reads/updates.
- [profile_cache_repository.dart](lib/features/profile/data/profile_cache_repository.dart): SQLite profile snapshot contract and implementation.
- [profile_storage_repository.dart](lib/features/profile/data/profile_storage_repository.dart): Supabase Storage upload/removal adapter.
- [profile_providers.dart](lib/app/providers/profile_providers.dart): Profile repository/cache/storage providers, profile AsyncNotifier, study summary provider.
- [authentication_repository.dart](lib/features/authentication/data/authentication_repository.dart): Auth abstraction, including email/password update methods.
- [supabase_authentication_repository.dart](lib/features/authentication/data/supabase_authentication_repository.dart): Supabase Auth mapping, registration, password reset, email/password updates, sign-out.
- [authentication_providers.dart](lib/app/providers/authentication_providers.dart): Auth state controller and auth event subscription.
- [user_database_service.dart](lib/core/database/user_database_service.dart): SQLite schema and version 5 `profile_cache` migration.
- [user_study_repository.dart](lib/features/study/data/user_study_repository.dart): Reading progress and study counts consumed by Profile.
- [settings_repository.dart](lib/features/settings/data/settings_repository.dart): Account-scoped application settings storage.
- [router.dart](lib/app/router.dart): `/profile`, `/settings`, auth, notifications, and shell routes.
- [eden_shell.dart](lib/app/navigation/eden_shell.dart): Bottom navigation and notification entry point.
- [202609060001_eden_core.sql](supabase/migrations/202609060001_eden_core.sql): Local source-of-truth migration for `public.profiles`, auth trigger, RLS, and related tables.
- [202609150002_profile_storage.sql](supabase/migrations/202609150002_profile_storage.sql): Avatar bucket and Storage policies.

## 5. UI/UX Audit

### Strengths

- Clear signed-out entry point and authenticated account header.
- Existing Material 3 components, Eden theme, constrained width, and scrollable content are reused.
- Avatar has secure-HTTPS gating and initials fallback.
- Profile has explicit loading, retry, missing-profile, save, sign-out, and avatar failure feedback.
- Study summary is concise rather than duplicating study-management screens.

### Findings

- The screen still mixes personal account information with links to Bible, Eden AI, notifications, Settings, and About. This is acceptable as an account hub but does not fully resolve the earlier Profile-vs-app-navigation boundary finding.
- The avatar change action is an `InkWell` around a 96px avatar and a popup menu; the upload flow has no visible upload progress state while bytes are read/uploaded.
- `_pickAvatar(Profile profile)` receives a `Profile` argument but does not use it. This is a source-level quality issue.
- The security dialog keeps success/error messages inside the dialog and does not update the displayed email in the profile header after an email change unless an auth event causes a rebuild.
- The security dialog validates email only with `contains('@')`, which is intentionally lightweight but not a complete email validation contract.
- The Profile `email` field is not the UI source of truth; the header uses `authState.user!.email`.
- The Profile screen has no visible stale/offline indicator. A cached profile is not labeled as cached or stale.
- The `About Eden` privacy/security tile is informational text, not a security/privacy workflow.
- Study summary values are plain text and not navigable to the corresponding study surfaces.
- The screen is a single-column layout with a 680px max width. It should render on larger screens, but it does not provide a desktop/tablet composition with separated columns.
- The top-level `Scaffold`/shell app bar remains present, so Profile has no dedicated app-bar refresh action or title hierarchy.

## 6. Data Model Audit

### Current fields

`Profile` contains:

- `id: String` required
- `email: String?`
- `displayName: String?`
- `avatarUrl: String?`
- `role: String` required
- `accountStatus: String` required
- `createdAt: DateTime?`
- `updatedAt: DateTime?`
- `lastSeenAt: DateTime?`

It provides role/status labels, `isAdministrator`, `toJson`, `fromSupabaseMap`, `copyWith`, and equality/hashCode.

### Mapping behavior

- Canonical keys are `display_name` and `account_status`.
- The mapper also accepts legacy `full_name` and `is_active` keys at the mapper boundary.
- A non-string role is rejected.
- Non-string display name/avatar/email values are silently converted to null or defaults.
- Unknown account-status strings are retained but display as “Account status unavailable.”
- Missing account status defaults to `active`.
- Timestamps parse from strings and are normalized to UTC.
- `toJson` uses database-style names but is not used by the SQLite cache repository.

### Risks

- `email` is modeled on `Profile`, but the verified `public.profiles` migration does not define an email column. The domain model is therefore broader than the current schema contract.
- `copyWith` cannot explicitly clear nullable fields because null means “keep existing value.” This matters for future avatar removal or partial edits.
- `Profile.fromSupabaseMap` preserves compatibility with fields that should no longer be emitted by the current repository, which can hide contract drift during tests.
- Equality omits lifecycle timestamps, so timestamp-only changes do not compare as state changes.

## 7. Supabase Contract Audit

### Verified schema

The local migration defines `public.profiles` with:

- `id` referencing `auth.users(id)` with cascade delete
- `display_name`
- `avatar_url`
- `role` constrained to `user` or `admin`
- `account_status`
- `created_at`
- `updated_at`
- `last_seen_at`

The migration does **not** define `public.profiles.email`.

### Client reads and writes

`SupabaseProfileRepository.loadForUser` selects:

```text
id, display_name, avatar_url, role, account_status, email, created_at, updated_at, last_seen_at
```

`updateDisplayName`, `updateAvatarUrl`, and `removeAvatar` use the same select list after updating the profile row. Because `email` is absent from the local schema, these operations are at risk of returning a PostgREST column error and being mapped to a generic network failure.

Writes verified from source:

- `display_name` update
- `avatar_url` update or null
- `updated_at` update
- No client role or account-status write
- No profile-row delete operation

### Profile creation

The SQL trigger `public.handle_new_user()` creates a profile row after Auth user creation and copies `new.raw_user_meta_data ->> 'display_name'`. Registration now sends `display_name` metadata, so this part is aligned.

### RLS

The migration enables RLS and defines owner/admin profile select, insert, update, and delete policies. The client relies on the authenticated Supabase session and does not use service-role credentials.

### Storage

The second migration creates or updates a public `avatars` bucket and owner-folder policies for select/insert/update/delete. The client uses the path `$userId/avatar` and calls `getPublicUrl`.

Risks:

- The bucket is public, so avatar URLs are intentionally publicly readable.
- The client does not validate file size or MIME type before upload.
- `fileName` is passed into the controller but ignored; every user has one fixed object path.
- Upload occurs before the profile-row update. If the row update fails, the prior object can be overwritten while the database still points to the old URL.
- Storage and profile-row updates are not transactional.

## 8. Authentication Integration

### Registration

`SupabaseAuthenticationRepository.register` calls Supabase `signUp` and sends `display_name` metadata. The database trigger creates the profile row. Email is read from `auth.users` and mapped into `AuthUser`, not from `public.profiles`.

### Login and session restoration

`currentUser` maps `Supabase.auth.currentUser`. `AuthenticationStateController` initializes from the repository and subscribes to `authStateChanges` for the concrete Supabase repository.

### Profile synchronization

`ProfileController.build` watches authentication state and captures the authenticated user id. It checks the current user id after remote loading to avoid applying a result to a different session. This is a useful stale-user guard.

Limitations:

- The profile provider is not explicitly invalidated on every auth event; it depends on Riverpod dependency tracking and widget/provider lifecycle.
- Email changes are forwarded to Supabase Auth but there is no explicit refresh of `AuthUser` in the controller after the update.
- Session expiration from Profile exceptions calls `markSessionExpired`; other Auth errors are not mapped into a Profile-specific state.
- Account deletion and disabled/deleted-user recovery are not implemented.

### Sign-out

The Profile UI confirms sign-out and shows a disabled/progress state. The controller signs out through the existing authentication abstraction and sets unauthenticated state. Local study data is intentionally retained on-device.

## 9. SQLite / Cache Audit

### Schema

`UserDatabaseService.version` is now 5. Fresh databases create `profile_cache`; existing databases get it through `CREATE TABLE IF NOT EXISTS` when upgraded from older versions.

`profile_cache` columns:

- `user_id` primary key
- `display_name`
- `avatar_url`
- `role`
- `account_status`
- `email`
- `created_at`
- `updated_at`
- `last_seen_at`

### Cache flow

1. `ProfileController.build` loads cache by authenticated user id.
2. If present, it assigns cached data to provider state.
3. It requests the remote profile.
4. A non-null remote profile is saved back to cache.
5. The provider returns remote data or cached data when remote returns null.

### Gaps

- A remote exception is rethrown, so a cache-loaded state may still end as an error state instead of a clearly usable offline state.
- No stale timestamp or offline indicator is exposed in the UI.
- Cache invalidation on sign-out is not performed; user scoping prevents direct cross-user reads, but old account data remains on device.
- Cache is not cleared on account deletion because account deletion is absent.
- The cache repository stores `email`, but current profile rows cannot safely supply it from the verified schema.

## 10. Riverpod / State Audit

### Providers

- `profileRepositoryProvider`: nullable Supabase repository based on build configuration.
- `profileStorageRepositoryProvider`: nullable Storage adapter based on build configuration.
- `profileCacheRepositoryProvider`: SQLite-backed `ProfileCacheStore`.
- `profileProvider`: `AsyncNotifierProvider<ProfileController, Profile?>`.
- `profileStudySummaryProvider`: `FutureProvider<UserStudySummary>`.

### Mutation behavior

- Display-name updates optimistically set a trimmed name, call the repository, cache successful data, and restore the previous profile on failure.
- Avatar upload/removal preserve the previous profile on failure, but do not expose explicit uploading/deleting state to the UI.
- Duplicate display-name submissions are prevented by the dialog's `_isSaving` flag.
- Avatar duplicate actions are not disabled while a prior operation is in progress.

### Risks

- `state = AsyncData(cached)` inside `build()` is an unusual side effect and may create confusing AsyncNotifier lifecycle behavior.
- Remote exceptions after cache load are not downgraded to cached success.
- Profile and study providers are independent; sign-out does not explicitly invalidate the study summary provider.
- Storage and profile repository operations are coupled in the controller rather than represented by a richer operation state model.

## 11. Profile Editing Audit

### Display-name flow

```text
_EditDisplayNameDialog
  -> Profile.normalizeDisplayName
  -> ProfileController.updateDisplayName
  -> ProfileRepository.updateDisplayName
  -> public.profiles.display_name
  -> Profile.fromSupabaseMap
  -> SQLite profile_cache
  -> AsyncData/Profile UI
```

Validation trims whitespace, rejects blank values, and rejects values longer than 80 characters. The dialog disables duplicate submissions, shows progress, and displays a generic failure message. The provider restores the previous profile on repository failure.

The flow is structurally sound, but the repository's returned-row select includes the nonexistent `email` column, so the end-to-end operation is not verified against the local schema.

## 12. Avatar Audit

### Existing behavior

- Display accepts only parsed HTTPS URLs with a non-empty host.
- Missing, HTTP, invalid, loading, or failed images fall back to initials.
- Gallery selection uses `image_picker` with image quality 85 and max dimensions 1024x1024.
- Storage path is `$userId/avatar` in bucket `avatars`.
- Successful upload obtains a public URL, updates `profiles.avatar_url`, writes cache, and refreshes UI.
- Removal deletes the Storage object, clears `profiles.avatar_url`, writes cache, and refreshes UI.

### Missing or unverified behavior

- No file-size limit.
- No MIME/content sniffing beyond the picker and default `image/jpeg` content type.
- No progress indicator for network upload.
- No integration test against Storage policies.
- No verified deployment/application of the migration to a live Supabase project.
- No transactional coordination between Storage and database update.
- No orphan cleanup if profile update fails after upload.
- No explicit offline queue for avatar changes.

## 13. Security / Account Audit

| Capability | Status | Evidence |
| --- | --- | --- |
| Email display | IMPLEMENTED | Auth user email in `ProfileScreen` |
| Sign out | IMPLEMENTED | `AuthenticationStateController.signOut` |
| Session restoration | IMPLEMENTED | Supabase `currentUser` and auth event stream |
| Password reset | BACKEND ONLY | Concrete `resetPassword` method; not in interface/UI |
| Email change | PARTIALLY IMPLEMENTED | Security dialog and `updateUser` |
| Password change | PARTIALLY IMPLEMENTED | Security dialog and `updateUser` |
| Reauthentication | MISSING | No explicit flow |
| MFA | MISSING | No implementation |
| Account deletion | MISSING | No implementation |
| Role display | PARTIALLY IMPLEMENTED | UI chip; schema restricts role values |
| Account status display | PARTIALLY IMPLEMENTED | UI chip; no status-management UI |

Security concern: the public avatar bucket makes profile images readable by URL. This may be acceptable for public avatars, but it is a product/privacy decision not documented in the client UI.

## 14. Study Summary Audit

`ProfileScreen` watches `profileStudySummaryProvider`, which calls `UserStudyRepository.summary()`.

The summary exposes:

- bookmark count
- highlight count
- note count
- latest reading book/chapter when progress exists

The repository also contains reading history, bookmarks, highlights, notes, research-session context, and AI-related local database tables. Profile does not duplicate their management screens.

### Critical data-integrity finding

`summary()` executes unrestricted counts:

```sql
SELECT COUNT(*) FROM bookmarks
SELECT COUNT(*) FROM highlights
SELECT COUNT(*) FROM notes
```

It does not filter by `user_id`. The same repository's `latestProgress()` also queries the latest row without a user filter. Because the schema includes `user_id` columns, a multi-account device can show one account's study activity in another account's Profile summary. This is a HIGH finding.

## 15. Profile vs Settings Boundary

### Profile-appropriate content

- Identity/header
- Display name
- Email display
- Account status and role
- Account security entry point
- Sign-out
- Concise study summary

### Settings-appropriate content

- Theme mode
- Verse-number display
- Remember-last-position
- Reminder preference
- Reset application settings

The separate [settings_screen.dart](lib/features/settings/presentation/settings_screen.dart) and account-scoped [settings_repository.dart](lib/features/settings/data/settings_repository.dart) are authoritative for application preferences. Profile still includes a Settings navigation tile and an About/privacy informational tile, but it does not duplicate the settings controls.

## 16. Navigation Audit

- Profile route: `/profile` in [router.dart](lib/app/router.dart).
- Profile is a shell destination in [eden_shell.dart](lib/app/navigation/eden_shell.dart).
- Signed-out users can navigate to `/profile` but receive a sign-in prompt rather than profile operations.
- Profile links to `/bible`, `/eden-ai`, `/settings`, and `/notifications`.
- Notifications is outside the shell route tree and is pushed from the shell/profile.
- No explicit route guard prevents direct route entry; UI-level auth state gates profile content.
- No profile subroutes or deep-link-specific profile routes are defined.
- Back navigation uses standard GoRouter/Flutter navigation; no special profile restoration logic is present.

## 17. Error / Edge Case Matrix

| Scenario | Actual source behavior | Status |
| --- | --- | --- |
| 1. Valid profile | Authenticated UI loads `profileProvider`; repository requests profile row; UI renders identity and sections. Current select-list schema mismatch can break the request. | PARTIALLY WORKING |
| 2. No profile row | `maybeSingle()` returns null; controller returns null; `_MissingProfile` shows retry. | IMPLEMENTED |
| 3. Supabase unavailable | If configuration is absent, repository is null and controller can return null; UI shows missing profile. If configured but network fails, error is surfaced. | PARTIALLY WORKING |
| 4. Internet unavailable | Cache is read first, but remote `ProfileException` is rethrown; cached state is not reliably presented as successful offline state. | BROKEN/PARTIAL |
| 5. Cache exists, remote fails | Cache is assigned to state, then build rethrows; final AsyncNotifier result may be error. No stale indicator. | HIGH RISK |
| 6. No cache | Remote result or error controls UI; missing row shows retry. | IMPLEMENTED |
| 7. Profile update succeeds | Optimistic state, remote update, cache write, AsyncData. Current returned-row `email` select may fail. | PARTIALLY WORKING |
| 8. Profile update fails | Previous profile restored when one exists; dialog shows generic error. | IMPLEMENTED |
| 9. Session expires | Profile exception can call `markSessionExpired`; UI becomes signed out after auth state update. | PARTIALLY IMPLEMENTED |
| 10. User signs out | Auth state becomes unauthenticated; Profile UI becomes signed out; local study/profile cache remains on device. | IMPLEMENTED with retention risk |
| 11. User signs back in | Auth state restores; provider is expected to rebuild from auth dependency and user-scoped cache. | PARTIALLY VERIFIED |
| 12. Account inactive | Account status displays if remote row loads; no enforcement or management flow is present. | PARTIALLY IMPLEMENTED |
| 13. Invalid avatar URL | Non-HTTPS/invalid URL uses initials; failed HTTPS image uses error fallback. | IMPLEMENTED |
| 14. Fresh database | Version 5 schema creates `profile_cache` and existing tables. | IMPLEMENTED from source |
| 15. Existing database upgrade | Version <5 creates `profile_cache` with `IF NOT EXISTS`; prior version 4 migration logic runs first. | IMPLEMENTED from source, migration execution untested |

## 18. Performance Audit

- Profile remote loading is one profile query per provider build, subject to Riverpod lifecycle/invalidation.
- Profile update queries update and select the full profile row.
- Cache load is one SQLite query by primary key.
- Study summary performs `latestProgress()` plus three separate count queries. It is acceptable for small local data, but all counts are currently unfiltered and potentially scan entire tables.
- Avatar upload reads the selected image into memory and uploads bytes; max image dimensions are limited, but no file-size check exists.
- `Image.network` loads remote avatar directly without an explicit image cache policy in the Profile widget.
- The Profile screen watches notification count and study summary in addition to profile state, causing independent rebuilds.
- No profiling evidence was available; performance conclusions are source-based only.

## 19. Accessibility Audit

- Signed-out and form controls have visible text labels.
- Avatar image has semantic label `Profile photo`; avatar fallback itself is not explicitly labeled as a profile image.
- Avatar change has a `Semantics` button label; popup menu has a tooltip.
- Material `ListTile`, `Button`, `Switch`, and `TextField` controls provide generally appropriate touch targets.
- Status is represented by text and icon, not color alone.
- Text scaling should work through normal Material text widgets, but no large-font test was found.
- Keyboard/focus behavior is partly supported by the display-name dialog; security dialog has no explicit autofocus or focus traversal test.
- Contrast depends on the existing Eden theme; no automated contrast test was found.
- Bottom navigation uses custom `InkWell` buttons rather than `NavigationBar`; semantic roles and minimum hit area should be verified on physical devices.

## 20. Responsive Design Audit

- Profile uses a `ListView` with 20px horizontal padding and a 680px `ConstrainedBox`.
- Summary uses `Wrap`, which helps narrow widths.
- Account and action sections remain single-column cards at all widths.
- No tablet, desktop, web, orientation, or text-scale tests were found.
- The architecture is adaptable because content is feature-local and constrained, but the current composition does not exploit wide layouts.
- Very large text or long email/display names may increase tile height but no overflow evidence was generated.

## 21. Test Coverage

### Tests found

- [test/unit/profile_test.dart](test/unit/profile_test.dart): model labels, normalization, and failure authentication classification.
- [test/widget/profile_test.dart](test/widget/profile_test.dart): signed-out state, authenticated content, and HTTP avatar fallback.
- [test/profile_model_test.dart](test/profile_model_test.dart): canonical mapping and normalization.
- [test/profile_repository_test.dart](test/profile_repository_test.dart): mapper behavior, malformed data, and legacy fields; it does not instantiate a real Supabase repository.
- [test/profile_provider_test.dart](test/profile_provider_test.dart): cache fallback, display-name update, and rollback using fakes.
- [test/profile_widget_test.dart](test/profile_widget_test.dart): signed-out and loaded Profile using provider overrides.
- [test/widget_test.dart](test/widget_test.dart): general Eden home shell.

### Missing coverage

- Real Supabase repository request/update behavior with a controllable client or integration environment.
- `ProfileCacheRepository` against an in-memory SQLite database and version upgrade.
- Storage upload/removal and orphan/failure behavior.
- Email/password security dialog and Auth repository validation.
- Avatar upload progress, duplicate actions, and picker cancellation.
- Remote failure after cached load.
- User-switch race behavior.
- Multi-account study-summary isolation.
- Account status enforcement, session expiry, and sign-out cache retention.
- Full test-suite result is not green/verified: the focused combined run reported the first test loading and exited with code 1; analyzer/test command output was also affected by the Windows Flutter startup-lock/batch-wrapper behavior.

## 22. Code Quality

### Positive findings

- Repository and cache interfaces now permit fake-based provider testing.
- UI does not directly issue Supabase queries.
- Profile mapping is centralized.
- Auth and profile providers remain separate.

### Findings

- `ProfileScreen` is a large file containing multiple private widgets and workflows; it remains readable but is a high-change surface.
- The profile repository selects a column absent from the local schema, which is both a correctness and code-contract issue.
- `_pickAvatar(Profile profile)` has an unused parameter.
- `ProfileStorageRepository.removeAvatar` uses `.then((_) {})`, which is less clear than an async method and does not communicate result semantics.
- Error mapping collapses most PostgREST/network failures into a generic network message.
- `Profile.fromSupabaseMap` silently defaults some malformed values, which can conceal backend data corruption.
- Cache and remote models use slightly different field handling, including email that cannot currently come from `public.profiles`.
- No explicit operation-state model exists for avatar upload/removal or security updates.

## 23. Dependencies

Profile depends on:

- Flutter Material UI
- Riverpod/flutter_riverpod
- GoRouter for navigation
- Supabase Flutter for Auth, PostgREST, and Storage
- SQLite/sqflite and path/path_provider through the profile cache/database service
- `image_picker` for avatar selection
- Authentication providers and `AuthUser`
- Notification provider for unread count
- User study repository for summary counts
- Eden theme through the app's Material theme

Potentially risky dependency boundaries:

- Supabase profile query assumes a column not present in the checked-in migration.
- Public Storage bucket is a privacy/product dependency.
- Profile summary depends on shared local study tables whose queries are not user-filtered.

## 24. Regression Risk

### High risk

- Profile repository select-list correction will affect profile loading and update flows.
- SQLite version 5 migration is shared by all local study/settings/AI consumers.
- Authentication interface changes affect all repository implementations and fakes.
- Study-summary filtering must be changed carefully because study data is shared with Home and Eden AI context.
- Storage bucket policies affect production avatar access and ownership.

### Medium risk

- Auth state changes can invalidate Profile and shell UI.
- Profile cache retention can affect account switching on shared devices.
- Image picker/plugin behavior is platform-specific.

### Protected surfaces

The audit found no Profile-specific reason to modify Bible database contents, Bible reader logic, Eden AI logic, notification storage, or Settings preference definitions. Future Profile work should avoid those surfaces except for narrow navigation or summary integration.

## 25. Findings

### P-001 — CRITICAL — Profile query selects nonexistent schema column

- **Area:** Supabase contract
- **File/symbol:** [profile_repository.dart](lib/features/profile/data/profile_repository.dart), `SupabaseProfileRepository.loadForUser`, `updateDisplayName`, `updateAvatarUrl`, `removeAvatar`
- **Evidence:** Client select list includes `email`; [202609060001_eden_core.sql](supabase/migrations/202609060001_eden_core.sql) defines `public.profiles` without `email`.
- **Problem:** PostgREST can reject the select/update-returning query because the selected column is not in the table.
- **Consequence:** Profile loading and mutations may fail even with a valid authenticated profile.

### P-002 — HIGH — Study summary is not user-isolated

- **Area:** Study/Profile integration
- **File/symbol:** [user_study_repository.dart](lib/features/study/data/user_study_repository.dart), `summary`, `latestProgress`
- **Evidence:** Counts query entire `bookmarks`, `highlights`, and `notes` tables; latest progress has no `user_id` predicate, while [user_database_service.dart](lib/core/database/user_database_service.dart) defines `user_id` columns.
- **Problem:** Profile summary is not scoped to the current authenticated account.
- **Consequence:** Shared-device account switching can expose another account's study counts or latest reading.

### P-003 — HIGH — Cache fallback is not a reliable offline success state

- **Area:** Offline/cache behavior
- **File/symbol:** [profile_providers.dart](lib/app/providers/profile_providers.dart), `ProfileController.build`
- **Evidence:** Cached data is assigned to state, but a remote `ProfileException` is rethrown.
- **Problem:** The provider can end in an error state after a cache was found.
- **Consequence:** Offline profile access can still show the error screen instead of cached identity.

### P-004 — HIGH — Avatar upload can overwrite the old object before profile update succeeds

- **Area:** Avatar lifecycle
- **File/symbol:** [profile_providers.dart](lib/app/providers/profile_providers.dart), `uploadAvatar`; [profile_storage_repository.dart](lib/features/profile/data/profile_storage_repository.dart)
- **Evidence:** Upload uses fixed `$userId/avatar` with `upsert: true`, then updates `profiles.avatar_url` in a separate operation.
- **Problem:** The storage write and profile-row write are not transactional.
- **Consequence:** A failed row update can leave the old database URL pointing to an overwritten object; failures can also leave lifecycle inconsistency.

### P-005 — MEDIUM — Avatar bucket is public without documented privacy decision

- **Area:** Storage/security
- **File/symbol:** [202609150002_profile_storage.sql](supabase/migrations/202609150002_profile_storage.sql)
- **Evidence:** Bucket is created with `public = true`; public select policy exists.
- **Problem:** Any user with the URL can read profile images.
- **Consequence:** This may violate expected account privacy if avatars are intended to be private.

### P-006 — MEDIUM — Account security is only partially exposed

- **Area:** Authentication/security
- **File/symbol:** [supabase_authentication_repository.dart](lib/features/authentication/data/supabase_authentication_repository.dart), `_AccountSecurityDialog` in [profile_screen.dart](lib/features/profile/presentation/profile_screen.dart)
- **Evidence:** Email/password update methods exist; password reset is concrete-only; no reauthentication, MFA, deletion, or security test exists.
- **Problem:** The UI presents a limited security surface without a complete account lifecycle.
- **Consequence:** Users have inconsistent recovery/security expectations and no deletion/protection workflow.

### P-007 — MEDIUM — Cache can retain prior-account identity on device

- **Area:** Local privacy/session lifecycle
- **File/symbol:** [profile_cache_repository.dart](lib/features/profile/data/profile_cache_repository.dart), `clear`; [profile_providers.dart](lib/app/providers/profile_providers.dart)
- **Evidence:** Cache has `clear`, but sign-out does not call it; local study data is explicitly retained.
- **Problem:** Old profile snapshots remain on the device after sign-out.
- **Consequence:** A shared device can retain discoverable identity metadata, even though user ids scope reads.

### P-008 — MEDIUM — Profile state lacks explicit avatar/security operation states

- **Area:** Riverpod/state/UI
- **File/symbol:** [profile_providers.dart](lib/app/providers/profile_providers.dart), [profile_screen.dart](lib/features/profile/presentation/profile_screen.dart)
- **Evidence:** Only `AsyncValue<Profile?>` is exposed; avatar and security actions use local dialog/try-catch behavior.
- **Problem:** Uploading, deleting, and security mutations do not have shared loading/duplicate-operation state.
- **Consequence:** Repeated taps or navigation during an in-flight operation are not consistently controlled.

### P-009 — MEDIUM — Current test suite does not verify actual repository/storage contracts

- **Area:** Testing
- **File/symbol:** Profile test files under [test](test)
- **Evidence:** Repository/provider tests use fakes or direct mapper calls; no Storage, SQLite migration, or real Supabase query contract test exists. Combined focused execution exited with code 1 while loading.
- **Problem:** The most failure-prone boundaries are not executable-verified.
- **Consequence:** P-001, cache fallback, Storage policy, and multi-account data issues can regress undetected.

### P-010 — LOW — Profile navigation remains mixed with feature navigation

- **Area:** Product/UI boundary
- **File/symbol:** `_SignedInProfile` in [profile_screen.dart](lib/features/profile/presentation/profile_screen.dart)
- **Evidence:** “Your Eden” contains Bible study, Eden AI, and Notifications; Preferences links Settings.
- **Problem:** Profile remains partly an account center and partly a feature launcher.
- **Consequence:** Domain ownership is less clear for future desktop/web and account workflows.

### P-011 — LOW — Email/profile model contract is internally ambiguous

- **Area:** Domain model
- **File/symbol:** [profile.dart](lib/features/profile/domain/profile.dart)
- **Evidence:** `Profile.email` exists and `toJson` emits it, but email is auth-owned and absent from `public.profiles`; cache persists it separately.
- **Problem:** There are two implied sources of truth for email.
- **Consequence:** Email can become stale or cause invalid remote assumptions.

### P-012 — INFO — Audit command verification is incomplete

- **Area:** Tooling
- **Evidence:** `flutter analyze` produced no observable result through the terminal integration; earlier focused Profile execution reported `00:00 +0: loading ...` and exited with code 1. `git status --short` did show the current modified/untracked set.
- **Problem:** A passing analyzer/full test result cannot be claimed from this environment.
- **Consequence:** Runtime/build confidence remains limited.

## 26. Missing Features

### Required for a complete Profile

- Correct the current profile query/schema contract and verify it against Supabase.
- User-scope study summary queries and verify account switching.
- Reliable cache fallback with explicit stale/offline state.
- Tested avatar lifecycle, including failure ordering and Storage deployment.
- Complete security lifecycle appropriate to product requirements: recovery UI, reauthentication where required, and a documented account-deletion policy/workflow.
- Real repository/cache/storage/provider/widget execution results.

### Nice-to-have

- Dedicated profile sub-screen or account center rather than a single large file.
- Navigable study summary tiles.
- Upload progress and image metadata/size validation.
- Explicit email state refresh after confirmed Auth email change.
- Better structured error messages and operation-state models.

### Future consideration

- MFA.
- Private signed avatar URLs if avatars should not be public.
- Desktop/web multi-column profile layout.
- Profile activity, privacy settings, data export, and account data clearing.
- Localization of Profile strings.

## 27. Verification Results

| Command/check | Result | Evidence |
| --- | --- | --- |
| Editor diagnostics on reviewed files | PASS | No errors reported by `get_errors` for reviewed Dart files. |
| `git status --short` | PASS | Returned current modified/untracked file list; no files were changed by this audit. |
| `flutter analyze` | BLOCKED/UNVERIFIED | Invocation produced no observable result through the terminal integration; prior runs encountered the Flutter startup lock/batch-wrapper issue. |
| `flutter test` | BLOCKED/FAIL | Full current result was not observable; the focused Profile run previously exited code 1 after reporting only that the first test was loading. |
| `flutter test --coverage` | NOT RUN | No reliable full-suite runner result available. |
| `flutter build apk --debug` | NOT RUN | No build validation performed for this read-only audit. |
| Supabase live schema | NOT VERIFIED FROM LOCAL SOURCE | Only checked-in SQL migrations were available; no live project connection was used. |

## 28. Current Implementation Boundary

### Already working from source

- Profile route and shell navigation.
- Signed-out, loading, error, and missing-profile UI states.
- Canonical profile mapper and role/status display.
- Display-name validation and mutation structure.
- SQLite profile cache schema/repository.
- Avatar fallback, picker, Storage adapter, and removal code paths.
- Auth event subscription, sign-out, password reset method, and email/password update methods.
- Study summary UI wiring.

### Partially working

- End-to-end Supabase profile loading/mutations because of the `email` column mismatch.
- Offline cache fallback because remote errors are rethrown.
- Avatar lifecycle because Storage/database operations are separate and untested.
- Security because only email/password updates are exposed.
- Study summary because queries are not user-scoped.
- Test coverage because boundary tests and executable results are incomplete.

### Missing

- Account deletion.
- MFA.
- Explicit reauthentication.
- Verified live Storage deployment.
- Full profile privacy/data lifecycle.
- Reliable full-suite/build verification.

### Unverified

- Actual live Supabase schema beyond checked-in migrations.
- Runtime behavior with valid Supabase credentials.
- Android picker/Storage behavior on device.
- SQLite upgrade execution on an existing user database.
- Full analyzer, test, coverage, and APK results.

### Must not be touched without separate approval

- Bible database and reader schema.
- Existing study table structures and AI data model.
- Auth/RLS policy behavior beyond explicit Profile contract work.
- Package/application IDs and unrelated server changes.
- Existing Settings ownership and storage keys.

## 29. Recommended Next Phase

### Phase 1 — Contract correctness

Resolve the Profile/Auth email source-of-truth boundary and remove the nonexistent `public.profiles.email` assumption from the remote contract, or explicitly add and migrate such a field only after a backend decision. Verify profile load and all update-returning queries against the actual Supabase schema.

### Phase 2 — Data isolation and cache semantics

Make study summary/progress queries account-scoped. Change cache-then-refresh behavior so cached data is a deliberate usable state when refresh fails, with a visible stale/offline indicator. Test fresh and upgraded SQLite databases.

### Phase 3 — Avatar lifecycle

Decide whether avatars are public or private. Test the deployed Storage policies, add upload/removal progress and failure cases, and define a failure-safe object naming/cleanup strategy before expanding UI.

### Phase 4 — Account security

Define supported email confirmation, password reset, reauthentication, deletion, and MFA policy with the backend. Expose only workflows that are actually supported and test Auth state synchronization after each operation.

### Phase 5 — Boundary tests and validation

Add repository contract tests, cache migration tests, Storage adapter tests, provider offline/race tests, security dialog tests, and multi-account study tests. Run analyzer, full tests, coverage, and debug APK from a terminal that returns reliable exit/output.

### Phase 6 — UI refinement

After correctness is proven, separate account identity/security from feature navigation, add operation progress/stale indicators, and test large text, narrow phones, tablets, and wide layouts.

## 30. Final Audit Verdict

# NEEDS TARGETED FIXES

The architecture does not require major rework. The Profile feature has a usable foundation and meaningful implementation coverage. However, it is not ready for production sign-off because the checked-in Supabase schema and current client select list disagree, study summaries are not account-isolated, offline cache fallback is not reliable on remote failure, and executable test/analyzer evidence is incomplete. These are targeted correctness and verification issues, not a reason to replace the existing architecture.

## Audit confirmation

- Audit completed: YES.
- Root report created: [PROFILE_AUDIT.md](PROFILE_AUDIT.md).
- Application source modified by this audit: NO.
- Database/Supabase/YAML/routes modified by this audit: NO.
- Existing implementation changes from prior worktree state were observed and reported, not reverted.
