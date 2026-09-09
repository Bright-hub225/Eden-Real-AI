# Eden Profile Screen / Profile Space Audit

**Audit date:** 2026-09-07  
**Scope:** Existing Flutter profile/account experience and the authentication, settings, notifications, local-data, Supabase, and navigation components that participate in it.  
**Method:** Static inspection of the current workspace. No application source files were modified during this audit.

## 1. Executive Summary

Eden has a small, working profile slice centered on authenticated Supabase users. The Profile destination is registered at `/profile` inside the main `ShellRoute`. `ProfileScreen` observes `authenticationStateProvider`, shows a signed-out sign-in prompt when no authenticated user is available, and otherwise watches `profileProvider`. The provider loads the current user's row from the Supabase `profiles` table through `ProfileRepository`.

The current signed-in experience displays an avatar placeholder, display name, authenticated email, account status, an edit-display-name dialog, and a sign-out button. Display-name updates are persisted to Supabase. The profile row also contains `avatar_url` and `role`, but the Flutter profile model and repository do not load or display `role`; `avatar_url` is loaded into the model but never rendered or edited.

The implementation is a sound minimal vertical slice, but it is not a complete production account space. The largest verified gaps are missing profile-specific tests, limited error and action-state handling, no account deletion flow, no password-change flow from Profile, no avatar flow, no explicit session-expiry handling, no profile cache, no stale-request protection during account transitions, and no role-aware UI despite a server-controlled `user`/`admin` role model.

The existing architecture should be preserved for the next stage: Riverpod for state, Supabase Auth for identity/session management, direct owner-scoped Supabase access for profile data, and separate local SQLite Settings. The current evidence does not justify adding a new state-management system, profile API, database, or dependency.

## 2. Profile Files Discovered

### Primary profile files

| File | Verified responsibility |
|---|---|
| `lib/features/profile/presentation/profile_screen.dart` | Profile UI, signed-out gate, profile loading/error rendering, display-name dialog, sign-out callback. |
| `lib/features/profile/domain/profile.dart` | `Profile` model with `id`, `displayName`, `avatarUrl`, and `accountStatus`. |
| `lib/features/profile/data/profile_repository.dart` | Loads and updates the authenticated user's Supabase `profiles` row. |
| `lib/app/providers/profile_providers.dart` | Riverpod repository and `FutureProvider<Profile?>` wiring. |
| `lib/app/router.dart` | Registers `/profile` in the shell routes. |
| `lib/app/navigation/eden_shell.dart` | Exposes Profile as a primary navigation destination and notification access. |

### Authentication/session files

| File | Verified responsibility |
|---|---|
| `lib/app/providers/authentication_providers.dart` | Provides auth repository and `AuthenticationStateController`. |
| `lib/features/authentication/domain/auth_user.dart` | Auth identity model containing email, optional display name, and optional ID. |
| `lib/features/authentication/domain/authentication_state.dart` | Authentication status, user, and error message model. |
| `lib/features/authentication/data/authentication_repository.dart` | Auth abstraction and unconfigured-build implementation. |
| `lib/features/authentication/data/supabase_authentication_repository.dart` | Supabase sign-in, registration, sign-out, password-reset request, and auth event mapping. |
| `lib/features/authentication/presentation/authentication_screen.dart` | Login/register UI and forgot-password request. |
| `lib/main.dart` | Initializes Supabase when configuration is available and starts Riverpod/EdenApp. |

### Related settings, notification, and local-data files

| File | Verified responsibility |
|---|---|
| `lib/features/settings/presentation/settings_screen.dart` | Persistent app settings UI, including theme, Bible reading, reset, and explicit local-only sync status. |
| `lib/features/settings/application/settings_controller.dart` | Riverpod settings state and auth-bound local settings repository selection. |
| `lib/features/settings/data/settings_repository.dart` | SQLite `user_preferences` persistence and account-ID namespacing. |
| `lib/features/settings/domain/settings_state.dart` | Typed settings state. |
| `lib/features/notifications/presentation/notifications_screen.dart` | Notification inbox UI. |
| `lib/features/notifications/data/notification_repository.dart` | Supabase notification reads and read-state updates. |
| `lib/app/providers/notification_providers.dart` | Notification list and unread-count Riverpod providers. |
| `lib/core/database/user_database_service.dart` | Device-local SQLite database and user-data schema. |
| `lib/features/eden_ai/data/eden_ai_preferences_repository.dart` | Separate local Eden AI translation preference. |
| `lib/features/eden_ai/data/eden_ai_gateway_client.dart` | Sends authenticated AI requests using the current Supabase access token. |

### Backend/schema files

| File | Verified responsibility |
|---|---|
| `supabase/migrations/202609060001_eden_core.sql` | Defines `profiles`, `user_settings`, `notifications`, role protection, profile creation trigger, and RLS policies. |
| `supabase/migrations/202609070002_eden_ai_phase1.sql` | Defines additional owner-scoped Eden AI tables/policies. |
| `server/src/auth.ts` | Verifies bearer Supabase JWTs for the AI gateway. |
| `server/src/index.ts` | Exposes the AI gateway and health/CORS behavior; no profile endpoint is defined. |
| `server/src/persistence.ts` | Server-side service-role persistence for AI/research operations; no profile CRUD is defined. |

### Tests inspected

| File | Profile relevance |
|---|---|
| `test/widget/navigation_test.dart` | Verifies that the Profile primary destination is visible. It does not open or exercise Profile behavior. |
| `test/unit/authentication_state_test.dart` | Verifies initial unauthenticated state. |
| `test/unit/authentication_test.dart` | Verifies unconfigured authentication fails explicitly. |
| `test/unit/settings_test.dart` | Verifies settings defaults/serialization/account-key isolation. |
| `test/widget/settings_test.dart` | Verifies settings controls. |
| `test/widget/theme_integration_test.dart` | Verifies Settings-driven app theme. |

No profile repository test, profile provider test, profile widget test, role test, avatar test, profile-update test, logout-flow test, or account-deletion test was found.

## 3. Current Profile Features

| Feature | Existing? | File/implementation quality | Notes |
|---|---:|---|---|
| Profile primary navigation | Yes | `eden_shell.dart` and `router.dart`; functional | `/profile` is the fifth shell destination. |
| Signed-out profile state | Yes | Simple and clear | Shows placeholder avatar, sign-in copy, and sign-in button. |
| Authenticated profile gate | Yes | Functional but dependent on auth state | Requires `AuthenticationStatus.authenticated` and a non-null user. |
| Authenticated email display | Yes | Read-only and correctly sourced from AuthUser | Email is not edited through Profile. |
| Display-name display | Yes | Functional when profile row exists | Falls back to `Your Eden profile` when absent/blank. |
| Display-name editing | Yes | Supabase update through repository | Dialog trims input and rejects empty values at UI level; repository itself does not validate empty input. |
| Profile update persistence | Yes | Direct Supabase update | Updates only `display_name` and `updated_at`; returned row is not applied directly, provider is invalidated instead. |
| Avatar display | No | Model field only | `avatar_url` is selected and mapped but Profile always renders a generic `CircleAvatar`. |
| Avatar editing/upload | No | NOT VERIFIED as available anywhere | No storage bucket, picker, upload method, or UI path was found. |
| Account status display | Yes | Basic read-only `ListTile` | Displays raw `account_status` text from the profile row. |
| Role display | No | Server/schema support exists; client mapping absent | Schema allows `user` and `admin`; Profile model does not expose it. |
| Role editing | No | Correctly absent | Role changes are protected server-side and should not be client-editable. |
| Sign out | Yes | Delegates to auth controller | No Profile-specific confirmation or in-progress state. |
| Password reset request | Yes elsewhere | Auth screen only | `SupabaseAuthenticationRepository.resetPassword` is concrete-only and not exposed by the auth interface or Profile. |
| Password change | No | NOT VERIFIED | No authenticated change-password method or Profile action was found. |
| Account deletion | No | NOT VERIFIED | No complete Auth deletion contract, client flow, or server endpoint was found. |
| Preferences | Yes elsewhere | Settings owns them separately | Profile does not duplicate Settings controls. |
| Notification inbox | Yes elsewhere | Separate route/provider/repository | Profile does not contain notification controls. |
| Local study data | Yes elsewhere | SQLite | Profile does not expose data management or account-scoped content controls. |
| Session/device history | No | NOT VERIFIED | No session-history or device-management model/table/UI found. |
| Privacy/legal/support | No Profile feature | NOT VERIFIED | No Profile-specific links or flows found in the inspected implementation. |

## 4. Profile Data Flow

### Read flow

```text
Supabase Auth session
        |
        v
AuthenticationStateController
        |
        v
authenticationStateProvider
        |
        v
ProfileScreen watches auth state and profileProvider
        |
        v
profileProvider watches auth state
        |
        v
ProfileRepository.load()
        |
        v
SupabaseClient.auth.currentUser
        |
        v
from('profiles')
  .select('id, display_name, avatar_url, account_status')
  .eq('id', user.id)
  .maybeSingle()
        |
        v
Profile._fromRow()
        |
        v
ProfileScreen signed-in UI
```

### Update flow

```text
ProfileScreen display-name dialog
        |
        v
ProfileRepository.updateDisplayName(name)
        |
        v
Supabase profiles update where id = current auth user ID
        |
        v
Returned profile row is mapped to Profile
        |
        v
ProfileScreen invalidates profileProvider
        |
        v
Profile is fetched again
```

### Verified data ownership

- Authentication identity is represented by `AuthUser` and comes from Supabase Auth.
- Profile fields are represented by `Profile` and come from Supabase `public.profiles`.
- Settings are represented by `SettingsState` and persisted locally in SQLite `user_preferences`; authenticated settings keys use `account:<Supabase user UUID>:` namespacing.
- Notifications are represented by `EdenNotification` and loaded from Supabase `notifications`.
- Study and Eden AI local content is stored in the device-wide SQLite database. Profile-specific account scoping for those tables is not present in `UserDatabaseService`.
- Profile data is not cached in SQLite or another local repository based on the inspected files.

## 5. Authentication Analysis

### Current session model

`AuthenticationStateController` starts unauthenticated. When using `SupabaseAuthenticationRepository`, it subscribes to `authStateChanges` and maps Supabase auth events to `AuthenticationState`. `SupabaseAuthenticationRepository.currentUser` maps the current Supabase user to `AuthUser`.

`main.dart` initializes Supabase only when `AppConfig.hasSupabaseConfig` is true. Otherwise, `UnconfiguredAuthenticationRepository` is used. The unconfigured repository returns no current user, rejects sign-in/register with a `StateError`, and has a no-op sign-out.

### Verified authentication features

- Email/password sign-in exists.
- Email/password registration exists, with optional `display_name` metadata.
- Supabase auth-state events are observed.
- Sign-out exists.
- Password reset email request exists in the concrete Supabase repository and authentication screen.
- Authentication errors are placed in `AuthenticationState.message` and displayed by the authentication screen.

### Gaps and risks

- `AuthenticationRepository` does not expose password reset, password change, current session metadata, or account deletion.
- `AuthenticationStateController.signOut()` awaits the repository and then sets unauthenticated, but does not expose a signing-out state. Profile therefore cannot disable its action or show progress during sign-out.
- `signOut()` has no local `try/catch` in the controller. A Supabase sign-out failure can escape to the Profile callback without Profile-specific feedback.
- Profile provider invalidation is driven by `ref.watch(authenticationStateProvider)` changing, but there is no explicit account ID check or stale-request cancellation visible in the provider.
- The controller's auth stream assignment is direct; no error handler is visible on the stream subscription. Auth stream failure behavior is NOT VERIFIED.
- Session expiration behavior for a profile request is NOT VERIFIED. The inspected Profile UI treats all provider errors as a generic Retry action and does not route or coordinate reauthentication.
- Email is read-only in Profile, which is appropriate for the current contract. No email-change flow was found.
- Phone number support is NOT VERIFIED; no phone field or phone authentication method was found in the inspected code.

## 6. Database / Backend Analysis

### Supabase `profiles` table

`supabase/migrations/202609060001_eden_core.sql` defines:

```text
profiles
  id uuid primary key references auth.users(id) on delete cascade
  display_name text
  avatar_url text
  role text not null default 'user' check (role in ('user', 'admin'))
  account_status text not null default 'active'
  created_at timestamptz not null default now()
  updated_at timestamptz not null default now()
  last_seen_at timestamptz
```

The `handle_new_user` trigger creates a profile row after an Auth user is created and copies `raw_user_meta_data ->> 'display_name'`. Profile reads and updates are therefore expected to use the Auth user's UUID as the owner key.

### RLS and role protection

The migration enables RLS and defines:

- `profiles_owner_select`: owner or admin can select.
- `profiles_owner_insert`: only the current owner can insert.
- `profiles_owner_update`: owner or admin can update, with the same ownership check.
- `profiles_owner_delete`: owner or admin can delete the profile row.
- `prevent_profile_role_change` trigger: a non-admin cannot change `role`.
- `is_admin()` helper: checks the current user's profile role.

These are strong, relevant protections for the current owner-scoped client access. They do not by themselves implement complete Auth account deletion; deleting a profile row is not equivalent to deleting the `auth.users` identity.

### Profile API/backend surface

The Flutter client calls Supabase directly through `SupabaseClient`; no custom profile REST or server endpoint was found. `server/src/index.ts` is an Eden AI gateway and does not expose profile operations. `server/src/persistence.ts` uses a server-side service-role client for AI/research persistence, not Profile CRUD.

### Local database implications

`UserDatabaseService` creates device-local tables for preferences, reading progress/history, bookmarks, highlights, notes, research, sync queue, and AI conversations/messages. The inspected schema has no user ID column on these local tables. Settings have a repository-level account namespace, but general study and AI content remains device-wide based on the visible schema. A future profile/account lifecycle must not claim that all local data is account-isolated without additional work.

## 7. Role Analysis

### Verified roles

The only verified application roles are `user` and `admin`, constrained in Supabase `profiles.role`. No customer/agent role model was found. No separate customer or agent profile fields were found.

### Current client behavior

- `Profile` does not contain `role`.
- `ProfileRepository` does not select `role`.
- `ProfileScreen` does not display role or role-specific content.
- No admin-only Profile controls were found.
- The server-side role-change trigger prevents ordinary users from changing their role.

### Review implications

**FACT:** The backend has a role distinction and admin-aware RLS.  
**GAP:** The client has no read-only role presentation or role-aware navigation in Profile.  
**RISK:** Adding admin controls solely because a client sees a role would be unsafe; authorization must remain enforced by Supabase policies/server logic.  
**REVIEW:** Decide whether displaying a read-only role/status badge adds user value. Do not add client-side role editing or treat a client role value as authorization.

## 8. UI / UX Professionalism Audit

### Information hierarchy

**FACT:** The signed-in screen presents avatar, name, email, a small group of profile list tiles, and a sign-out button.  
**GAP:** There is no explicit page title, section label, role/verification hierarchy, or separation between account identity and account actions.  
**RISK:** The screen reads as a functional placeholder rather than a complete account space.  
**REVIEW:** The next design stage should define the account information hierarchy using only supported data and actions.

### Visual system

**FACT:** Profile uses standard Material widgets, the app theme, 28 logical pixels of outer padding, a 36-pixel avatar radius, and existing Eden color-scheme values for the avatar background.  
**GAP:** The screen has no custom profile header treatment, role/status visual language, avatar image treatment, grouped sections, or reusable profile-specific components.  
**RISK:** It may feel generic and visually less intentional than the rest of Eden as the product grows.  
**REVIEW:** Preserve Eden's existing blue/ink/canvas theme and Material 3 conventions; do not introduce a separate visual system without evidence.

### Loading, empty, and error states

**FACT:** Initial profile loading shows a centered `CircularProgressIndicator`. Provider errors show only a centered `Retry` button. A missing row renders the signed-in shell with email but no profile list tiles.  
**GAP:** There is no explanatory error message, retry context, offline distinction, missing-profile recovery, skeleton state, or visible save progress.  
**RISK:** Users cannot tell whether the account is unavailable, the profile row is missing, the network failed, or the build lacks Supabase configuration.  
**REVIEW:** Define safe, user-facing categories for loading/error/empty states and ensure they do not expose raw backend exceptions.

### Editing experience

**FACT:** Display-name editing uses an `AlertDialog` with an autofocus `TextField`, maximum length 80, Cancel, and Save. Empty input is ignored after the dialog closes.  
**GAP:** There is no inline validation message, character guidance, save-in-progress state, double-submit protection, success feedback, or direct application of the returned updated model.  
**RISK:** Slow requests can appear inactive, and an update failure gives only a generic SnackBar.  
**REVIEW:** Keep validation and persistence in the repository/controller boundary as well as the UI; define whether blank names are allowed by product policy.

### Avatar/profile image

**FACT:** `avatar_url` exists in the database and is mapped in `Profile`.  
**GAP:** The UI never uses it; no upload, storage, image error, placeholder initials, crop, size validation, or deletion behavior was found.  
**RISK:** A future image feature could create storage/security work that is not represented by the current contract.  
**REVIEW:** Treat avatar support as a separate backend/storage decision, not a UI-only addition.

### Navigation and actions

**FACT:** Profile is a primary shell destination; sign-in pushes `/auth/login`; notifications are available from the shell app bar; Settings is a separate primary destination.  
**GAP:** Profile has no navigation to account/security/settings subareas, no back-specific behavior, and no account deletion/support/legal destinations.  
**RISK:** Adding many empty routes would increase complexity without functionality.  
**REVIEW:** Keep the current route until a real sub-feature justifies nested routes.

### Accessibility and responsive behavior

**FACT:** Material `ListView`, `ListTile`, `FilledButton`, `OutlinedButton`, `TextField`, and semantic icon widgets provide baseline platform semantics. The screen is scrollable and avoids fixed-width layouts.  
**GAP:** Profile-specific semantic labels, explicit status semantics, text-scaling tests, large-screen max-width constraints, keyboard/focus tests, and image semantics are NOT VERIFIED. The shell uses custom `InkWell` navigation buttons with no explicit minimum-size assertion.  
**RISK:** Large text or assistive technology behavior may be acceptable by default but is not demonstrated by tests.  
**REVIEW:** Test text scaling, contrast in both themes, focus order, and touch targets before calling the profile production-ready.

### Dark/light themes

**FACT:** Profile reads colors from `Theme.of(context).colorScheme` and text themes, so it is theme-aware. Eden defines light and dark themes in `lib/app/app_theme.dart`, and `EdenApp` consumes the persisted Settings theme.  
**GAP:** No Profile-specific dark-theme widget test was found.  
**RISK:** Contrast of status text and future status badges is unverified.  
**REVIEW:** Validate contrast and dynamic text in both theme modes.

## 9. Technical Architecture Audit

### Strengths

- Riverpod is already the application state-management choice.
- Profile domain, data, provider, and presentation responsibilities are separated.
- Authentication identity and profile row are distinct concepts.
- The repository uses the current Supabase Auth UUID as the owner selector.
- Supabase RLS and a role-protection trigger are present.
- Profile does not attempt to edit server-controlled role data.
- No new package, local table, or custom server endpoint is required for the current profile slice.
- `TextEditingController` is disposed after the dialog flow completes; the authentication screen disposes its controllers in `dispose()`.

### Technical gaps

- `profileProvider` is a plain `FutureProvider<Profile?>` with no explicit account identity in its state.
- Auth changes cause a rebuild/recomputation, but stale asynchronous response handling is NOT VERIFIED.
- The provider may return `null` when Supabase is unavailable or when no repository is configured; the UI does not distinguish those cases from a missing profile row.
- Repository mapping uses string interpolation for IDs/status and direct nullable casts for profile fields. Unexpected backend types can cause runtime cast errors; schema enforcement reduces but does not eliminate this risk.
- `updateDisplayName` trims the value but does not reject empty input in the repository. The UI prevents empty updates, but callers/tests can bypass that UI rule.
- The screen invalidates `profileProvider` after saving instead of updating provider state from the returned `Profile`; this adds another network read and can briefly show stale/loading state.
- Update and sign-out operations have no explicit operation controller, cancellation, or disabled state.
- Raw auth error text is surfaced in the authentication screen via `AuthenticationState.message`; Profile catches update exceptions and uses a safe generic message. Profile session-expiry categorization is NOT VERIFIED.
- There is no profile-specific abstraction for status/verification labels, which leaves raw database values exposed in the UI.
- The profile repository has no test seam shown in the current tests.

### Performance

**FACT:** Profile performs one bounded profile query on provider evaluation and does not load images or large collections.  
**GAP:** Every successful name edit invalidates and re-fetches the profile; no cache or refresh policy is defined.  
**RISK:** Low at current scale, but repeated edits or future profile sections could create unnecessary requests.  
**REVIEW:** Prefer one authoritative provider/controller state and apply successful returned data directly when the profile feature grows.

## 10. Security Audit

### SAFE / ACCEPTABLE

- **Owner scoping:** Profile reads and writes filter by the authenticated Supabase user's UUID.
- **RLS:** `profiles`, `user_settings`, `notifications`, and AI tables have owner-oriented policies in the inspected migrations.
- **Role protection:** A database trigger blocks unauthorized profile role changes.
- **Role editing absence:** The client does not expose a role-editing control.
- **Password field handling:** Login/register password input uses `obscureText: true`; passwords are not placed in `AuthUser`, `Profile`, or Settings state.
- **Client secret boundary:** The Flutter code inspected uses Supabase publishable/anonymous configuration; the server's service-role key is read from server environment configuration in `server/src/config.ts`. No service-role key was found in the Flutter profile code.
- **Account deletion not falsely claimed:** No incomplete client-only deletion button was found.
- **AI token boundary:** The AI client sends the current access token to the configured gateway; provider API credentials are server-side in the inspected architecture.

### NEEDS REVIEW

- Profile requests do not visibly handle session expiration separately from generic provider errors.
- The app stores extensive personal study/AI data in local SQLite, and general local tables do not contain an account ID. Cross-account local-data isolation is NOT VERIFIED.
- `avatar_url` exists in the schema without an inspected storage policy or upload flow. Any future avatar implementation requires storage ownership rules and content validation.
- Profile updates rely on database RLS and triggers; no client-side authorization should be treated as sufficient.
- `account_status` is displayed as raw text. The product meaning and allowed values are NOT VERIFIED beyond the database default.
- Logging/redaction behavior for Supabase errors is NOT VERIFIED.

### HIGH-RISK if implemented without a backend contract

- Client-only account deletion that removes `profiles` but leaves `auth.users` or other cloud/local data.
- Client-side role editing or admin controls without server authorization.
- Password handling in Profile state, logs, ordinary SQLite, or Supabase profile JSON.
- Avatar uploads without an owner-scoped storage policy, size/type validation, and deletion policy.
- Treating local device-wide study/AI data as safely account-specific during account switching.

## 11. User Flow Audit

| Flow | Status | Verified behavior / gap |
|---|---|---|
| 1. Open Profile signed out | Partially complete | Route opens and shows sign-in prompt. The route is not auth-guarded. |
| 2. Open Profile signed in | Complete for current scope | Auth state gates the screen and profile provider loads the row. |
| 3. View profile | Partially complete | Email, display name, placeholder avatar, and account status are shown. Role/avatar URL are not shown. |
| 4. Profile row missing | Partially complete | Email remains visible, but no recovery/create-profile explanation is shown. |
| 5. Initial profile loading | Complete but minimal | Centered progress indicator only. |
| 6. Profile network/backend failure | Partially complete | Retry button appears; error cause and offline/session distinction are absent. |
| 7. Edit display name | Complete for happy path | Dialog validates non-empty result at UI boundary and repository persists to Supabase. |
| 8. Cancel edit | Complete | Dialog closes without update. |
| 9. Display-name validation failure | Partially complete | Empty result is silently ignored; repository-level validation is absent. Other validation constraints are NOT VERIFIED. |
| 10. Save profile slowly | Needs improvement | No saving indicator or explicit duplicate-submit guard. |
| 11. Save profile failure | Partially complete | Generic SnackBar; no inline retry or field-level error. |
| 12. Change profile photo | Missing | No picker, upload, storage policy, or UI. |
| 13. Change password | Missing from Profile | Password reset request exists only on auth screen; authenticated change-password flow is NOT VERIFIED. |
| 14. Logout | Partially complete | Delegates to auth controller; no confirmation, progress, failure UI, or disabled state. |
| 15. Delete account | Missing | No complete backend/Auth lifecycle. |
| 16. Change preferences | Complete elsewhere | Settings owns theme/reading preferences; Profile does not duplicate them. |
| 17. View notifications | Complete elsewhere | Shell notification button/provider/repository handle inbox/read state. |
| 18. Network failure while signed out | Complete at basic gate | No profile request is made when there is no authenticated user. |
| 19. Reopen/reload app | Partially complete | Supabase session restoration is delegated to Supabase/auth event behavior; profile restoration is fetched remotely. Explicit profile persistence/cache is absent. |
| 20. Switch accounts | Needs review | Auth state changes should rebuild dependent providers, but explicit stale-request and local-data isolation behavior is NOT VERIFIED. |
| 21. Session expires | Needs review | No explicit Profile routing/re-authentication path was found. |
| 22. Admin/user difference | Missing client experience | Backend role exists; Profile does not expose or use it. |

## 12. Test Coverage Audit

### Existing relevant tests

- `test/widget/navigation_test.dart`: verifies the shell exposes a Profile destination and Notifications tooltip.
- `test/unit/authentication_state_test.dart`: verifies the initial authentication state is unauthenticated.
- `test/unit/authentication_test.dart`: verifies unconfigured authentication fails explicitly.
- `test/unit/settings_test.dart`: verifies settings defaults, serialization, and account-key isolation.
- `test/widget/settings_test.dart`: verifies settings controls reflect provider state.
- `test/widget/theme_integration_test.dart`: verifies Settings theme integration.

### Missing profile tests

The following important tests were not found:

- `Profile` model mapping/default behavior.
- `ProfileRepository.load()` with authenticated user, no user, missing row, malformed row, and Supabase failure.
- `ProfileRepository.updateDisplayName()` with valid, empty, whitespace-only, overlong, and backend-failure inputs.
- Correct owner UUID filtering and RLS failure behavior.
- `profileProvider` behavior across signed-out, signed-in, logout, and account-switch transitions.
- Signed-out Profile widget and sign-in navigation.
- Profile loading, missing-row, error, retry, and loaded states.
- Display-name dialog save/cancel/empty-input behavior.
- Save progress and duplicate action prevention.
- Update success feedback and update failure feedback.
- Sign-out success, failure, and in-progress behavior.
- Session-expiry behavior.
- Role/status presentation if added later.
- Avatar rendering and image failure if added later.
- Accessibility semantics and text scaling for Profile.
- Light/dark theme and small/large viewport layout for Profile.

## 13. Existing Feature Inventory

| Area | Feature | Existing? | Authoritative implementation | Status |
|---|---|---:|---|---|
| Identity | Current Auth user email/ID | Yes | Supabase Auth -> `AuthUser` | Implemented. |
| Identity | Auth display-name metadata | Yes | Supabase registration metadata -> `AuthUser.displayName` | Exists but Profile display uses `profiles.display_name`. Synchronization policy is NOT VERIFIED. |
| Profile | Profile row | Yes | Supabase `profiles` | Implemented for current fields. |
| Profile | Display-name read | Yes | `ProfileRepository.load()` | Implemented. |
| Profile | Display-name update | Yes | `ProfileRepository.updateDisplayName()` | Implemented for happy path. |
| Profile | Avatar URL data field | Yes | Supabase schema and `Profile.avatarUrl` | Data is mapped but unused in UI. |
| Profile | Avatar UI/upload | No | NOT VERIFIED | Missing. |
| Profile | Account status | Yes | Supabase `account_status` -> Profile -> ListTile | Basic read-only display. |
| Profile | Role | Backend only | Supabase `profiles.role` | Client mapping/display absent. |
| Account | Sign out | Yes | Auth controller/repository | Implemented without Profile action state. |
| Account | Password reset request | Yes elsewhere | `SupabaseAuthenticationRepository.resetPassword()` and auth screen | Not exposed in Profile. |
| Account | Password change | No | NOT VERIFIED | Missing. |
| Account | Email change | No | NOT VERIFIED | Missing. |
| Account | Phone change | No | NOT VERIFIED | Missing. |
| Account | Account deletion | No | NOT VERIFIED | Missing and requires trusted lifecycle. |
| Settings | Theme | Yes | Riverpod Settings + SQLite | Separate from Profile. |
| Settings | Reading preferences | Yes | Riverpod Settings + SQLite | Separate from Profile. |
| Settings | Local account namespacing | Yes for settings | `SettingsRepository.storageKey()` | Does not prove all local user data is isolated. |
| Notifications | Inbox | Yes | Supabase notifications + Riverpod | Separate route. |
| Notifications | Unread badge | Yes | `unreadNotificationCountProvider` | Derived from loaded provider state. |
| Privacy | Data controls | No | NOT VERIFIED | Missing. |
| Security | App lock/biometrics | No | NOT VERIFIED | Missing. |
| Support/legal | Profile links | No | NOT VERIFIED | Missing. |
| Activity | Profile/account activity | No | NOT VERIFIED | Missing. |

## 14. Missing / Incomplete Functionality

These are evidence-based gaps, not a proposed final design:

1. Profile-specific automated test coverage.
2. Explicit authenticated profile loading/error/empty-state distinctions.
3. Save and sign-out operation states.
4. Repository-level display-name validation.
5. Success feedback or direct state update after a successful profile edit.
6. Stale-response/session-transition protection.
7. Read-only role representation, if the product requires users to understand their account type.
8. Avatar support, subject to a real storage/upload contract.
9. Authenticated password-change flow, if required by product policy.
10. Complete account-deletion contract and coordinated cleanup.
11. Session expiry and reauthentication handling.
12. Profile data-management/privacy actions, if required by the product.
13. Profile-specific accessibility and responsive-layout verification.
14. Clear policy for local study/AI data when users sign out or switch accounts.

The following are explicitly **NOT VERIFIED** rather than assumed missing outside the inspected workspace behavior: legal/support destinations, app-wide analytics, crash reporting, platform permission flows, Supabase storage configuration, and production deployment configuration.

## 15. Issues by Priority

### P0 — Critical

No confirmed P0 defect was found in the current Profile code from static inspection.

Potential P0 conditions requiring verification before release:

- **P0 candidate:** cross-account leakage if device-local study/AI data is presented as account-owned during account switching. The current SQLite schema is device-wide for many tables; the actual product logout/account-switch policy is NOT VERIFIED.
- **P0 candidate:** any future client-only account deletion that fails to delete the Auth identity and associated cloud/local data. No such implementation currently exists.

### P1 — High

1. **No profile-specific tests.** Authenticated profile loading, editing, logout, error handling, and account transitions are unprotected by regression tests.
2. **No explicit session-expiry handling.** A profile request failure does not visibly distinguish expired auth from network/backend failure or route the user to reauthentication.
3. **No operation-state protection.** Profile edit and sign-out have no progress/disabled state, so slow networks and repeated taps are not explicitly handled.
4. **Incomplete account lifecycle.** Password change, account deletion, email change, phone change, and session/device management are not available from the profile space.
5. **Unverified account-switch isolation.** Provider refresh behavior exists indirectly through auth state watching, but stale requests and all local data ownership are not proven.

### P2 — Medium

1. **Profile model omits backend role.** The schema supports `user`/`admin`, but the client cannot present read-only role context or test role-aware behavior.
2. **Avatar field is unused.** `avatar_url` is part of the database/model contract but has no visible behavior.
3. **Minimal error and empty states.** Retry-only UI does not explain missing profile rows, offline conditions, or session problems.
4. **Repository validation gap.** Empty display names can reach the repository if it is called outside the current dialog.
5. **Extra fetch after update.** The returned updated Profile is discarded and the provider is invalidated, causing another request.
6. **Raw account status presentation.** Status values are not normalized into accessible, product-defined labels.
7. **Profile accessibility/responsiveness is untested.** Baseline Material semantics exist, but text scaling, contrast, focus order, and large-screen behavior are not verified.

### P3 — Low

1. The current profile presentation is visually sparse and uses a generic placeholder avatar.
2. There is no Profile-specific component decomposition beyond private signed-in/signed-out widgets.
3. There is no explicit profile header/section organization or contextual account metadata.
4. No profile refresh affordance or cache policy is documented.

## 16. File-by-File Findings

### `lib/features/profile/presentation/profile_screen.dart`

- **Purpose:** Renders signed-out and signed-in Profile states and starts display-name editing.
- **Important classes/methods:** `ProfileScreen.build`, `ProfileScreen._editDisplayName`, `_SignedOutProfile`, `_SignedInProfile`.
- **Dependencies:** Flutter Material, Riverpod, GoRouter, authentication/profile providers, `AuthenticationState`, `Profile`.
- **Implemented:** Auth gate, provider loading/error/data branches, sign-in navigation, display-name dialog, update call, provider invalidation, sign-out button.
- **Incomplete:** No avatar rendering, role/status semantics beyond raw status, password/security/data actions, deletion, save/logout progress, confirmation, success state, or session-expiry handling.
- **Potential problems:** Generic retry-only errors; no loading state while saving; sign-out callback does not await or catch failure; update uses a second fetch; blank name is silently ignored; `profile == null` has no recovery explanation.
- **Security:** Does not expose role editing or passwords. Owner authorization is delegated to repository/Supabase.
- **UX:** Functional but sparse; no explicit screen title or account sections.
- **Future review:** Add focused widget tests before changing the visual structure.

### `lib/features/profile/domain/profile.dart`

- **Purpose:** Profile data model.
- **Important class:** `Profile`.
- **Implemented fields:** `id`, nullable `displayName`, nullable `avatarUrl`, `accountStatus`.
- **Incomplete:** Does not represent schema `role`, timestamps, verification, or other account metadata.
- **Potential problems:** No validation, value normalization, equality, or status abstraction.
- **Security:** Does not contain password/token fields, which is appropriate.
- **Future review:** Add only fields supported by a defined product/backend contract; keep role immutable from the client.

### `lib/features/profile/data/profile_repository.dart`

- **Purpose:** Supabase profile read/update adapter.
- **Important methods:** `load`, `updateDisplayName`, private `_fromRow`.
- **Implemented:** Uses `auth.currentUser`; owner UUID filter; `maybeSingle`; display-name update with timestamp; row mapping.
- **Incomplete:** No explicit validation contract, profile creation/recovery, avatar operation, role mapping, error categorization, retry policy, cache, or account identity parameter.
- **Potential problems:** Empty display name is not rejected here; direct casts may throw on malformed response; update returns a model that the UI discards.
- **Security:** Relies appropriately on authenticated Supabase client and RLS. No service-role access is present.
- **Future review:** Add repository tests and safe response mapping before expanding fields.

### `lib/app/providers/profile_providers.dart`

- **Purpose:** Provides `ProfileRepository?` and `profileProvider`.
- **Important symbols:** `profileRepositoryProvider`, `profileProvider`.
- **Implemented:** Disables repository when Supabase config is absent; watches auth state; avoids load when no auth user.
- **Incomplete:** No explicit account-keyed family/provider, invalidation on logout, stale-result guard, refresh policy, or error categorization.
- **Potential problems:** A provider request may outlive an auth transition; behavior is not covered by tests.
- **Future review:** Test signed-out/login/logout/account-switch transitions and session expiry.

### `lib/app/providers/authentication_providers.dart`

- **Purpose:** Auth repository/provider/controller.
- **Important class/methods:** `AuthenticationStateController`, `signIn`, `register`, `signOut`, `dispose`.
- **Implemented:** Riverpod `StateNotifier`, Supabase auth event subscription, sign-in/register state transitions, sign-out delegation, subscription cancellation.
- **Incomplete:** No signing-out status, reset-password abstraction, password change, deletion, or profile invalidation coordinator.
- **Potential problems:** Sign-out failures are not converted into an auth error state in the visible controller method.
- **Future review:** Define account lifecycle states before Profile adds destructive/security actions.

### `lib/features/authentication/data/authentication_repository.dart`

- **Purpose:** Auth abstraction and unconfigured behavior.
- **Implemented:** Current user, sign-in, register, sign-out contract; explicit failure for unconfigured sign-in/register.
- **Incomplete:** Password reset/change and deletion are outside the abstraction.
- **Future review:** Extend only when a real UI/backend contract exists.

### `lib/features/authentication/data/supabase_authentication_repository.dart`

- **Purpose:** Supabase Auth adapter.
- **Important methods:** `currentUser`, `authStateChanges`, `signIn`, `register`, `resetPassword`, `signOut`, `_mapUser`.
- **Implemented:** Supabase Auth integration and metadata mapping.
- **Incomplete:** Authenticated password change, deletion, session metadata/device management.
- **Security:** Uses Supabase Auth and does not store password values in domain models.
- **Future review:** Keep raw password handling within auth operations and never pass it through Profile state.

### `lib/features/authentication/presentation/authentication_screen.dart`

- **Purpose:** Login/register/forgot-password UI.
- **Implemented:** Obscured password field, controller disposal, auth submission, password reset request.
- **Incomplete:** Field-level validation, Profile security entry points, reset failure feedback, and authenticated password change.
- **Future review:** Avoid duplicating auth forms in Profile; route to a shared auth/security flow.

### `lib/app/router.dart`

- **Purpose:** GoRouter route registry.
- **Implemented:** `/profile` in shell; `/auth/login` and `/auth/register` outside shell; `/notifications` outside shell.
- **Incomplete:** No Profile child routes or route guard.
- **Future review:** Add child routes only for real feature pages.

### `lib/app/navigation/eden_shell.dart`

- **Purpose:** Main shell, primary navigation, notification badge.
- **Implemented:** Profile destination and `/profile` navigation; notifications access; theme-aware shell.
- **Incomplete:** No profile-specific badge/status or auth-aware destination behavior.
- **Future review:** Preserve primary navigation while Profile expands.

### `lib/features/settings/presentation/settings_screen.dart`

- **Purpose:** App preferences, data reset, sync/about status.
- **Implemented:** Theme, verse-number, remember-position controls; disabled reminder control with explanation; reset confirmation; local-only synchronization wording; version display.
- **Profile implication:** Settings is separate from Profile and already owns preferences. Avoid duplicating theme/reading controls in Profile.
- **Future review:** Link account actions only when their backing contracts exist.

### `lib/features/settings/application/settings_controller.dart` and `lib/features/settings/data/settings_repository.dart`

- **Purpose:** Persistent Riverpod settings and SQLite adapter.
- **Implemented:** Auth UUID-based settings key namespacing and reset behavior.
- **Profile implication:** This is evidence that account identity matters for local ownership, but it does not scope all local study/AI tables.
- **Future review:** Coordinate logout/account switching before adding profile data-management actions.

### `lib/app/providers/notification_providers.dart`, `lib/features/notifications/data/notification_repository.dart`, and `lib/features/notifications/presentation/notifications_screen.dart`

- **Purpose:** Authenticated notification inbox and unread count.
- **Implemented:** Supabase owner-filtered notification access through RLS, read/read-all updates, Riverpod async state, shell badge.
- **Profile implication:** Notifications already have a separate product surface; Profile should not duplicate the inbox.
- **Future review:** Verify account-switch invalidation and failure states before linking notification preferences to Profile.

### `lib/core/database/user_database_service.dart`

- **Purpose:** Device-local SQLite schema and connection lifecycle.
- **Implemented:** Preferences, study, research, sync queue, and AI tables.
- **Profile implication:** No general user ID columns are visible on local tables; local data deletion/account switching requires an explicit policy.
- **Future review:** Do not claim full account isolation from Settings namespacing alone.

### `supabase/migrations/202609060001_eden_core.sql`

- **Purpose:** Core Supabase schema, profile trigger, role protection, and RLS.
- **Implemented:** Profile ownership, admin role check, role-change trigger, Auth-to-profile creation trigger, user settings, notifications.
- **Incomplete for Profile:** No complete Auth deletion workflow, avatar storage policy, session-history table, or profile verification contract is visible.
- **Future review:** Treat this migration as the authorization source of truth for profile operations.

### `server/src/auth.ts`, `server/src/index.ts`, and `server/src/persistence.ts`

- **Purpose:** Eden AI gateway authentication and persistence.
- **Profile implication:** No profile/account endpoint is present. The server's service-role credentials are server-only and must remain outside Flutter.
- **Future review:** Do not add a profile server endpoint unless Supabase direct owner-scoped access is insufficient for a specific privileged operation such as coordinated account deletion.

## 17. Architecture Map

```text
Profile UI
  ProfileScreen
    - signed-out / signed-in rendering
    - display-name dialog
    - sign-out action
        |
        v
State management
  authenticationStateProvider
  profileProvider
        |
        v
Controller/provider layer
  AuthenticationStateController
  profileRepositoryProvider
        |
        v
Repository layer
  ProfileRepository
  SupabaseAuthenticationRepository
        |
        v
Backend/API
  SupabaseClient
    - auth.currentUser
    - public.profiles table
    - direct owner-scoped queries/updates
        |
        v
Authentication/backend policy
  Supabase Auth session
  profiles RLS policies
  profiles_owner_* policies
  prevent_profile_role_change trigger
  handle_new_user trigger
```

Related but separate paths:

```text
SettingsScreen -> settingsProvider -> SettingsController -> SettingsRepository -> SQLite user_preferences
NotificationsScreen -> notificationsProvider -> NotificationRepository -> Supabase notifications
```

## 18. Questions / Unknowns

The following could not be verified from the inspected project files and should remain explicit questions for the next review:

1. Is `avatar_url` backed by a Supabase Storage bucket, and what are its storage policies?
2. Are there production values or migrations outside this workspace that define more profile fields or account statuses?
3. What is the intended meaning of `account_status` and its complete allowed-value set?
4. Should ordinary users see a read-only `user`/`admin` role label?
5. Is there a product distinction between account display name and Auth user metadata display name?
6. Does Supabase session persistence/refresh configuration meet the supported Android lifecycle requirements?
7. What should happen to device-local study, notes, bookmarks, highlights, and AI conversations on logout, account switch, reinstall, or account deletion?
8. Is there an approved account-deletion backend/edge-function workflow not present in this repository?
9. Are password change, MFA, email change, phone number, or device/session management supported by the Supabase project configuration?
10. Are legal, support, privacy, export, or data-retention requirements documented outside the inspected files?
11. Are there accessibility acceptance targets or supported screen-reader/text-scale ranges for Eden?
12. Are there production analytics/crash-reporting rules governing profile errors and sensitive-data redaction?
13. Is the notification model intended to be inbox-only, local reminders, push notifications, or a combination?

## 19. Recommendations for Next-Stage Review

These are review inputs, not a final Profile design:

1. Preserve the existing Auth/Profile/Settings separation. Do not duplicate Settings controls inside Profile.
2. Start with profile repository/provider/widget tests and account-transition tests before a visual rewrite.
3. Define a small profile state contract that distinguishes authenticated identity, profile row missing, loading, update-in-progress, update failure, and session expiry.
4. Add repository-level input validation for editable profile fields, independent of dialog behavior.
5. Decide whether role is informational only; keep all authorization in Supabase policies/server logic.
6. Treat avatar support as a backend/storage feature with ownership, file validation, failure, replacement, and deletion rules.
7. Do not expose account deletion until Auth deletion, cloud cascade, local cleanup, session termination, and partial-failure recovery are defined.
8. Decide whether password management belongs in a shared security route rather than being duplicated in Profile.
9. Establish the local-data account-switch policy before presenting Profile as the complete account boundary.
10. Add accessibility and responsive tests around the final design: semantics, text scaling, contrast, touch targets, keyboard/focus behavior, tablet width, and landscape.
11. Keep notifications and preferences in their existing domains; add Profile links only when the destination behavior is real.
12. Use safe user-facing error categories and avoid displaying raw Supabase responses, tokens, passwords, or service-role configuration.
13. Run `flutter analyze` and the full relevant Flutter test suite after the second-stage implementation. This audit did not modify source code or run a source-changing workflow.

## Audit Conclusion

The current Profile implementation is a narrow but coherent Supabase-backed account summary with display-name editing and sign-out. It is not yet a production-complete profile/account space, primarily because its surrounding lifecycle, failure handling, security/account-management contracts, and test coverage are incomplete. The strongest next step is to resolve the verified ownership/session questions and add focused tests before selecting the final visual and feature design.