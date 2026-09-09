# Eden Profile Space Production Readiness & Feature Discovery Audit

**Audit date:** 2026-09-08  
**Repository:** Eden Flutter application  
**Method:** Read-only static inspection of the live workspace. No Dart, SQL, YAML, JSON, server, or configuration source files were modified for this audit.  
**Evidence baseline:** The live source code is authoritative. The earlier `PROFILE_SCREEN_AUDIT.md` was used as context, but it is stale where it describes the pre-upgrade Profile implementation.

## 1. Executive Summary

The current Eden Profile Space is no longer only an avatar, name, email, and logout screen. The live implementation now provides a coherent personal account surface with:

- Signed-out and authenticated states.
- Supabase-backed profile loading.
- Display-name editing with validation, character limit, save progress, failure feedback, and immediate provider state replacement.
- Avatar URL rendering with initials fallback and image failure fallback.
- Read-only role presentation for the backend-supported `user`/`admin` roles.
- Safe presentation labels for known account statuses.
- Real navigation to Bible, Eden AI, Notifications, and Settings.
- Notification unread count surfaced from the existing notification provider.
- Explicit loading, generic error, missing-profile, retry, sign-out confirmation, and sign-out progress states.
- Responsive section width constraints and scrollable content.

The implementation is a good early production surface, but it is not yet a complete production account boundary. The principal blockers are architectural rather than decorative:

1. Most local study and AI cache tables are device-wide and do not carry an authenticated account ID. A second account on the same device may see previous local content.
2. Session expiry, auth restoration, logout failures, and account switching are not represented by a dedicated lifecycle state or tested end to end.
3. Profile repository/provider tests are still largely absent.
4. Avatar management is display-only. No Supabase Storage bucket or Storage policies were found.
5. Password change, email/phone change, active-session management, MFA, export, cloud/local deletion, and account deletion are not supported by the inspected client/backend contracts.
6. `account_status` is presented but is not constrained or visibly enforced as an authorization state.
7. Accessibility, text scaling, dark-theme, tablet, landscape, and long-content behavior are not covered by Profile-specific tests.

**Suggested current readiness score: 62/100.** This score reflects a solid authenticated happy path and a reasonable Riverpod/Supabase separation, offset by unresolved local ownership and account-lifecycle risks. It should be treated as an audit judgment, not a release certification.

The safest next production sequence is:

1. Decide and enforce local-data ownership/account-switch behavior.
2. Add repository/provider/session lifecycle tests.
3. Add explicit session-expiry and auth-transition handling.
4. Define backend contracts for any security, avatar, deletion, export, or session features before adding UI.
5. Add accessibility and responsive verification around the existing Profile surface.

## 2. Files Inspected

The audit directly inspected or verified the following **36 workspace files**, with additional repository search and read-only exploration by the audit agent:

### Existing audit and profile implementation

- `PROFILE_SCREEN_AUDIT.md` — previous audit; useful context but partially stale after the Profile upgrade.
- `lib/features/profile/presentation/profile_screen.dart` — current Profile UI and local action states.
- `lib/features/profile/domain/profile.dart` — current Profile model, status/role labels, and name normalization.
- `lib/features/profile/data/profile_repository.dart` — Supabase profile read/update boundary.
- `lib/app/providers/profile_providers.dart` — profile repository provider and `ProfileController`.

### Authentication and session

- `lib/app/providers/authentication_providers.dart` — `AuthenticationStateController` and auth provider.
- `lib/features/authentication/data/authentication_repository.dart` — auth abstraction and unconfigured implementation.
- `lib/features/authentication/data/supabase_authentication_repository.dart` — Supabase Auth adapter.
- `lib/features/authentication/domain/auth_user.dart` — Auth identity model.
- `lib/features/authentication/domain/authentication_state.dart` — auth status model.
- `lib/features/authentication/presentation/authentication_screen.dart` — login, registration, and password-reset request UI.
- `lib/main.dart` — Supabase initialization and application bootstrap.

### Navigation, theme, settings, and notifications

- `lib/app/router.dart` — GoRouter route registration.
- `lib/app/navigation/eden_shell.dart` — shell navigation and notification badge.
- `lib/app/app_theme.dart` — Eden light/dark theme definitions.
- `lib/app/app.dart` — `MaterialApp.router` and theme integration.
- `lib/features/settings/presentation/settings_screen.dart` — Settings UI.
- `lib/features/settings/application/settings_controller.dart` — Settings Riverpod controller.
- `lib/features/settings/data/settings_repository.dart` — SQLite Settings persistence and account key namespacing.
- `lib/features/settings/domain/settings_state.dart` — typed Settings state.
- `lib/app/providers/notification_providers.dart` — notification async state and unread count.
- `lib/features/notifications/data/notification_repository.dart` — Supabase notification access.
- `lib/features/notifications/presentation/notifications_screen.dart` — notification UI.

### Local data and Eden AI ownership

- `lib/core/database/user_database_service.dart` — SQLite schema and lifecycle.
- `lib/features/study/data/user_study_repository.dart` — local reading/study persistence.
- `lib/app/providers/user_data_providers.dart` — local study provider wiring.
- `lib/features/eden_ai/data/eden_ai_preferences_repository.dart` — local AI preference persistence.
- `lib/features/eden_ai/data/eden_ai_conversation_repository.dart` — local AI conversation persistence.
- `lib/features/eden_ai/data/eden_ai_gateway_client.dart` — authenticated AI gateway client.

### Supabase and server

- `supabase/migrations/202609060001_eden_core.sql` — profiles, notifications, user settings, AI/research tables, triggers, and RLS.
- `supabase/migrations/202609070002_eden_ai_phase1.sql` — AI citations and research events with RLS.
- `server/src/auth.ts` — Supabase JWT verification.
- `server/src/config.ts` — server environment configuration.
- `server/src/index.ts` — AI gateway routes and request handling.
- `server/src/persistence.ts` — service-role AI/research persistence.

### Tests

- `test/unit/profile_test.dart` — Profile model/status/name tests.
- `test/widget/profile_test.dart` — signed-out and signed-in Profile rendering tests.
- `test/widget/navigation_test.dart` — shell destination tests.
- `test/unit/authentication_test.dart` — unconfigured auth behavior.
- `test/unit/authentication_state_test.dart` — initial auth state.
- `test/unit/settings_test.dart` — Settings defaults/serialization/account namespacing.
- `test/widget/settings_test.dart` — Settings widget behavior.
- `test/widget/theme_integration_test.dart` — Settings-to-app theme behavior.

## 3. Architecture Map

### Profile read/update path

```text
Supabase Auth session
        |
        v
AuthenticationStateController
  authenticationStateProvider
        |
        v
ProfileController / profileProvider
  AsyncNotifier<Profile?>
        |
        v
ProfileRepository
        |
        v
SupabaseClient
  auth.currentUser
  public.profiles
        |
        v
Supabase RLS and database triggers
        |
        v
ProfileScreen
```

### Current read flow

**FACT**  
**File:** `lib/app/providers/authentication_providers.dart`  
`AuthenticationStateController` starts as unauthenticated and, when using `SupabaseAuthenticationRepository`, listens to Supabase auth-state events.

**FACT**  
**File:** `lib/app/providers/profile_providers.dart`  
`ProfileController.build()` watches `authenticationStateProvider`. If there is no authenticated user, it returns `null`; otherwise it calls `ProfileRepository.load()`.

**FACT**  
**File:** `lib/features/profile/data/profile_repository.dart`  
`ProfileRepository.load()` reads `SupabaseClient.auth.currentUser`. It selects the current user's row from `profiles` using `eq('id', user.id)` and maps `id`, `display_name`, `avatar_url`, `role`, and `account_status`.

**FACT**  
**File:** `lib/features/profile/presentation/profile_screen.dart`  
`ProfileScreen` gates on authenticated state, then renders loading, error, missing-profile, or signed-in content from `profileProvider`.

### Current update flow

```text
Edit profile button
        |
        v
_EditDisplayNameDialog
  Form + TextFormField
        |
        v
ProfileController.updateDisplayName()
        |
        v
ProfileRepository.updateDisplayName()
        |
        v
Supabase profiles update where id = auth.currentUser.id
        |
        v
Returned Profile becomes AsyncData directly
```

The earlier audit described provider invalidation after update. That is no longer current: the live `ProfileController` applies the returned `Profile` directly to provider state.

### Related connections

- **Authentication:** Profile visibility depends on `authenticationStateProvider`; sign-out delegates to `AuthenticationStateController`.
- **Settings:** Profile links to `/settings`; Settings remains authoritative for theme, Bible reading, and local preference controls.
- **Notifications:** Profile reads `unreadNotificationCountProvider` and navigates to `/notifications`; it does not duplicate notification storage or read operations.
- **Bible:** Profile links to `/bible`; reading data itself remains in the Bible/study features.
- **Eden AI:** Profile links to `/eden-ai`; AI conversations and AI request controls remain in Eden AI.
- **Local data:** Profile does not currently display local study statistics or claim local content is account-owned.
- **Navigation:** Profile is a shell destination at `/profile`; no Profile subroutes exist.
- **Supabase:** Profile data is direct owner-scoped Supabase access through a repository; no custom Profile server endpoint exists.

## 4. Current Feature Inventory

Status vocabulary used below:

- **VERIFIED EXISTING** — directly implemented and confirmed in live source.
- **PARTIALLY IMPLEMENTED** — some related behavior exists, but the complete production capability does not.
- **MISSING** — no implementation was found in the inspected workspace.
- **NOT VERIFIED** — the repository does not establish whether an external/deployed capability exists.
- **SAFE TO ADD NOW** — can be added without inventing backend behavior, assuming tests and product approval.
- **REQUIRES BACKEND WORK** — needs Supabase schema, Storage, Edge Function, server, or deployed-policy work.
- **REQUIRES PRODUCT DECISION** — technical work depends on an unresolved ownership or behavior policy.
- **SHOULD NOT BE ADDED** — unsafe, duplicative, or unsupported in the current architecture.

| Area | Feature | Status | Evidence | Current assessment |
|---|---|---|---|---|
| Identity | Auth email | VERIFIED EXISTING | `AuthUser.email`; Supabase Auth mapping | Read-only in Profile. |
| Identity | Auth user ID | VERIFIED EXISTING | `AuthUser.id`; repository owner filter | Used as Supabase owner key. |
| Identity | Auth display-name metadata | VERIFIED EXISTING | Registration metadata in `SupabaseAuthenticationRepository` | Separate from `profiles.display_name`; synchronization policy is not defined. |
| Identity | Profile display name | VERIFIED EXISTING | `Profile.displayName`; profile query | Read and edit supported. |
| Identity | Avatar URL | VERIFIED EXISTING | `profiles.avatar_url`, `Profile.avatarUrl` | Display-only; no management flow. |
| Identity | Avatar upload/replace/remove | MISSING / NOT VERIFIED | No client operation, Storage migration, or Storage policy found | REQUIRES BACKEND WORK before UI action. |
| Identity | Account status | PARTIALLY IMPLEMENTED | `profiles.account_status`; `accountStatusLabel` | Presented, not enforced or constrained beyond default. |
| Identity | Role | VERIFIED EXISTING | `profiles.role` check; Profile role mapping | Read-only presentation; not a client authorization source. |
| Identity | Created date/member since | VERIFIED EXISTING IN DB, MISSING IN CLIENT | `profiles.created_at` exists but not selected/mapped | SAFE TO ADD only after product value and formatting decision. |
| Identity | Last active/seen | VERIFIED EXISTING IN DB, MISSING IN CLIENT | `profiles.last_seen_at` exists but no client use | REQUIRES product/privacy decision and reliable write policy. |
| Identity | Verification state | MISSING / NOT VERIFIED | No profile verification field or UI found | REQUIRES backend/product definition. |
| Profile editing | Display-name edit | VERIFIED EXISTING | `_EditDisplayNameDialog`, `ProfileController.updateDisplayName` | Happy path and local validation implemented. |
| Profile editing | Trim and length validation | VERIFIED EXISTING | `Profile.normalizeDisplayName`; max 80 | Repository boundary validates too. |
| Profile editing | Save progress | VERIFIED EXISTING | `_EditDisplayNameDialogState._isSaving` | Duplicate save is disabled while active. |
| Profile editing | Save failure | PARTIALLY IMPLEMENTED | Inline dialog error on thrown update | Error category is generic; no retry button or typed classification. |
| Profile editing | Save success feedback | VERIFIED EXISTING | Profile SnackBar after dialog returns true | Returned state is applied directly. |
| Profile editing | Avatar display | VERIFIED EXISTING | `_ProfileAvatar`, `Image.network` | Accepts HTTP/HTTPS URLs and falls back safely. |
| Profile editing | Avatar type/size validation | MISSING | No upload path | REQUIRES Storage/upload design. |
| Account | Sign out | VERIFIED EXISTING | Auth repository/controller and Profile action | Confirmation, progress, and generic failure feedback exist. |
| Account | Password reset email | VERIFIED EXISTING ELSEWHERE | Concrete `resetPassword`; auth screen | Not exposed from Profile; belongs to Authentication/Security. |
| Account | Authenticated password change | MISSING | No abstraction method or UI | REQUIRES auth contract/product decision. |
| Account | Email change | MISSING / NOT VERIFIED | No client flow or repository method | REQUIRES secure Auth workflow. |
| Account | Phone change | MISSING / NOT VERIFIED | No phone model or auth flow | REQUIRES backend/Auth support. |
| Account | Account deletion | MISSING | No complete Auth deletion endpoint/workflow | REQUIRES trusted backend lifecycle; do not add client-only row deletion. |
| Account | Account recovery | PARTIALLY IMPLEMENTED | Password reset email request | Failure handling and completion flow are incomplete. |
| Security | Session restoration | PARTIALLY IMPLEMENTED | Supabase auth event stream | Initial app state is immediately unauthenticated until event arrives. |
| Security | Session expiration | MISSING / NOT VERIFIED | No explicit expiry state or reauth route | REQUIRES auth lifecycle design. |
| Security | Active sessions/devices | MISSING | No model/table/API | REQUIRES backend/Auth capability. |
| Security | MFA/2FA | MISSING / NOT VERIFIED | No client/backend implementation found | REQUIRES Supabase/project capability and product decision. |
| Security | App lock/biometrics | MISSING | No package or secure-storage flow | REQUIRES threat model; not a Profile-only feature. |
| Security | Security activity | MISSING | No security-event table/UI | REQUIRES backend event source. |
| Privacy/data | Privacy preferences | MISSING | No profile/privacy provider | REQUIRES product and data-policy decision. |
| Privacy/data | Cloud export | MISSING | No export contract/endpoint | REQUIRES versioned export design and likely backend work. |
| Privacy/data | Local data management | PARTIALLY IMPLEMENTED | Settings reset only affects four preference keys | General local content deletion/export absent. |
| Privacy/data | Cloud data deletion | MISSING | Supabase cascades exist but no user workflow | REQUIRES coordinated deletion contract. |
| Privacy/data | Account switching | PARTIALLY IMPLEMENTED / HIGH RISK | Auth state changes exist; local tables are unscoped | REQUIRES ownership policy and migration/cleanup work. |
| Product nav | Settings link | VERIFIED EXISTING | Profile `context.go('/settings')` | Correctly avoids duplication. |
| Product nav | Notifications link/unread count | VERIFIED EXISTING | `unreadNotificationCountProvider`, `/notifications` | Reuses authoritative provider. |
| Product nav | Bible/study link | VERIFIED EXISTING | `/bible` | No fake account statistics are shown. |
| Product nav | Eden AI link | VERIFIED EXISTING | `/eden-ai` | AI remains feature-owned. |
| Product nav | Bookmarks/notes/highlights/history | MISSING AS PROFILE LINKS | Existing features/storage may exist, but Profile links were not added | SAFE TO ADD only with clear routes and ownership policy. |
| Support/legal | About/version | VERIFIED EXISTING | `AppConfig.appVersion`, Settings, Profile About section | About page/legal content is not present. |
| Support/legal | Help/support/contact | MISSING / NOT VERIFIED | No concrete Profile destination found | REQUIRES product/content destination. |
| Support/legal | Privacy Policy/Terms/licenses | MISSING / NOT VERIFIED | No concrete implementation found | REQUIRES legal content/product decision. |

## 5. UI/UX Audit

### Current hierarchy

**FACT**  
**File:** `lib/features/profile/presentation/profile_screen.dart`  
The authenticated page hierarchy is:

1. Avatar or initials fallback.
2. Display name.
3. Auth email.
4. Account status chip.
5. Role chip.
6. Edit Profile action.
7. Account section.
8. Your Eden section with Bible, Eden AI, and Notifications links.
9. Preferences section linking to Settings.
10. About Eden section with version and security context.
11. Sign-out action.

**ASSESSMENT**  
This is functional and more deliberate than the former placeholder. It is closer to a personal Eden account space than a generic identity card because it gives the user pathways into the actual Bible, AI, notification, and preference surfaces. It is not yet premium/production-complete because Security, Privacy/Data, support/legal, and trustworthy account lifecycle states are represented only minimally or not at all.

### Visual language

**FACT**  
**Files:** `lib/app/app_theme.dart`, `lib/features/profile/presentation/profile_screen.dart`  
Profile uses Eden's existing Material 3 theme, blue seed color, canvas/surface colors, theme-derived text, Cards, Chips, ListTiles, and existing rounded-card language. It does not introduce a new palette or decorative gradient system.

**STRENGTH:** The screen is visually consistent with Eden rather than creating a disconnected template.

**GAP:** The global card radius is 20px, and Profile uses multiple cards/section bands. This is coherent with the current theme but may be softer and less dense than a mature account/settings surface. This is a design refinement, not a correctness defect.

### Layout and responsiveness

**FACT**  
`ListView` makes the page scrollable. `_CenteredContent` applies a 680px maximum width to major sections. Padding is 20px horizontal and 32px bottom.

**VERIFIED LIMITATION:** The max-width constraint is applied to each major child, not to one shared page column. It is a reasonable tablet guard but not a fully tested responsive layout system.

**NOT VERIFIED:** No Profile-specific tests demonstrate narrow phones, landscape, tablets, large text, long names, long email addresses, or very large notification counts.

### Typography and text

**FACT:** The Profile uses `headlineSmall`, `bodyMedium`, `labelLarge`, ListTile title/subtitle styles, and uppercase section labels.

**GAP:** There is no explicit overflow strategy for long names/emails. Flutter text may wrap in many contexts, but this is not tested. Uppercase section labels with letter spacing may expand under localization or text scaling.

**RECOMMENDATION**  
Why: Account identity is user-controlled content.  
Current support: Scrollable layout and normal Flutter text wrapping.  
Required work: Add text-scaling and long-content widget tests; decide whether email/name should wrap or ellipsize in the header.

### Avatar behavior

**FACT:** `_ProfileAvatar` validates that the parsed URL has a host and either `http` or `https`, then loads it with `Image.network`. `_AvatarFallback` provides initials and image-error/loading fallback.

**NEEDS REVIEW:** HTTPS is not required; remote HTTP avatar URLs can be insecure on supported platforms. The database value is server-controlled only through current RLS, but the client should generally require HTTPS for profile imagery in production.

**MISSING:** Choose image, replace, remove, crop, content-type, size, storage ownership, and upload progress behavior.

### Account status and role

**FACT:** `Profile.accountStatusLabel` maps `active`, `suspended`, and `disabled`; unknown values become `Account status unavailable`. Role labels distinguish `Administrator` from `Eden user`.

**GAP:** The database only defaults `account_status` to `active`; it does not show a check constraint for the complete set of status values. The client presents status but does not enforce it. An account marked suspended/disabled may still be treated as authenticated by the client unless another backend policy blocks access.

**SECURITY RULE:** The role chip must never be used as authorization. Supabase RLS, triggers, and server checks remain authoritative.

### Actions and navigation

**STRENGTH:** Profile links to existing feature surfaces rather than copying their controls. Settings remains the home for preferences; Notifications remains the home for inbox/read state; Eden AI remains the home for AI behavior.

**GAP:** Some visible text implies privacy/security protection but does not open a real privacy/security feature. It is informational, not a functional privacy center.

### Empty and error states

**FACT:** Loading, generic error, missing profile, signed-out, save failure, and sign-out failure states exist.

**GAP:** Error state classification is generic. A session-expired response, unauthorized profile request, offline network error, malformed response, and missing row all need different production behavior even if they share a safe UI fallback.

## 6. Accessibility Audit

### VERIFIED / baseline strengths

- Material `ListTile`, `TextFormField`, `FilledButton`, `OutlinedButton`, `Chip`, and `IconButton` provide baseline semantics.
- Sign-in, edit profile, retry, notification, settings, and sign-out actions have visible text labels or tooltips.
- Profile image has semantic label `Profile photo` when an image is loaded.
- Status and role use icon plus text, not color alone.
- Content is scrollable, reducing clipping risk on small screens.
- Dialog text field has autofocus and a text input action.
- Save and sign-out controls visibly communicate progress through label/icon changes.

### NOT VERIFIED / needs tests

- Screen-reader order across header, chips, sections, and nested ListTiles.
- Whether the initials fallback has an appropriate semantic label; it renders text but no explicit avatar semantics.
- Whether loading/error transitions are announced meaningfully.
- Minimum touch targets for custom shell `_DestinationButton` `InkWell` controls.
- Large text at Android accessibility font scales.
- Keyboard navigation and focus traversal on desktop/web/test environments.
- Contrast for all generated ColorScheme combinations in light and dark themes.
- Long localized strings, long names, long emails, and right-to-left layout.
- Whether the Badge unread count is announced usefully by screen readers.

### RECOMMENDATION

Add focused accessibility widget tests around semantic labels, text scaling, minimum action sizes, dark/light themes, and error/save state transitions. Do not claim full accessibility compliance from Material defaults alone.

## 7. State Management Audit

### Current state

**FACT**  
**File:** `lib/app/providers/profile_providers.dart`  
Profile uses Riverpod `AsyncNotifierProvider<ProfileController, Profile?>`.

- `build()` watches authentication state.
- No auth user returns `null`.
- Authenticated state calls the repository.
- `updateDisplayName()` calls the repository and replaces state with the returned Profile.
- Failed update sets `AsyncError` and rethrows to the dialog.

**FACT**  
**File:** `lib/features/profile/presentation/profile_screen.dart`  
The UI manages only local UI-operation state for the edit dialog and sign-out button. Profile loading/error/data state belongs to Riverpod.

### Strengths

- No new state-management framework was introduced.
- Successful update state is applied without an unnecessary second fetch.
- Provider is naturally invalidated/rebuilt when its watched auth dependency changes.
- UI does not store passwords, tokens, or secrets.
- Dialog and sign-out operation state prevents duplicate actions.

### Gaps/race conditions

- The provider state is not explicitly keyed to an account ID; it depends on auth-state invalidation and the repository's current Supabase user.
- A profile load may be in flight while auth changes. The visible code does not explicitly prove that a late result cannot be applied to a new account's UI state.
- There is no operation-level state for session expiry or reauthentication.
- `ProfileController.updateDisplayName()` sets `AsyncData(previous)` before awaiting. This keeps old content visible but does not expose a formal `saving` status to other consumers.
- If an update fails, provider becomes `AsyncError`; the dialog catches the error and remains open, but the next screen build can show the generic profile error if the dialog is dismissed or a rebuild occurs.
- `ProfileController` does not classify Supabase exceptions. Network, unauthorized, missing row, and malformed response are indistinguishable at the UI boundary.
- `AuthenticationStateController.signOut()` has no intermediate signing-out status and does not catch repository errors internally.
- Notification and Settings providers watch auth state but have no explicit account-transition tests.

### Account switching

Current behavior is likely:

1. Auth state changes.
2. Dependent providers rebuild.
3. Profile repository reads the current Supabase user.
4. Local Settings select account-namespaced keys.
5. Local study/AI repositories continue to read the same device-wide rows.

This is not sufficient evidence of safe full account switching. The provider graph may refresh correctly while local content remains exposed across accounts.

## 8. Authentication Audit

### VERIFIED

**Files:** `lib/app/providers/authentication_providers.dart`, `lib/features/authentication/data/supabase_authentication_repository.dart`, `lib/features/authentication/presentation/authentication_screen.dart`

- Email/password sign-in exists.
- Email/password registration exists.
- Registration sends optional `display_name` metadata.
- Supabase Auth events update auth state.
- Sign-out exists.
- Password reset email request exists on the concrete Supabase repository.
- Passwords are entered in obscured text fields and are not part of Profile/Settings models.
- Auth provider selection falls back to an explicit unconfigured repository when compile-time Supabase configuration is absent.

### PARTIALLY IMPLEMENTED

- Session restoration depends on Supabase's later auth-state event while the controller initially reports unauthenticated.
- Password reset has no visible error handling in `_resetPassword`.
- Sign-out success/error state is handled locally by Profile, not represented centrally in authentication state.
- The auth abstraction does not expose password reset, password change, reauthentication, session metadata, or account deletion.

### MISSING / NOT VERIFIED

- Explicit session expiry classification and reauthentication route.
- MFA/2FA.
- Session/device list and revocation.
- Email/phone verification UI.
- Suspicious-login/security-event workflow.
- Authenticated password change.
- Complete account deletion.

## 9. Security Audit

### SAFE

- Profile read/update queries use the authenticated Supabase user's UUID.
- Supabase RLS is enabled on `profiles`, `user_settings`, notifications, AI, research, citations, and usage tables in the inspected migrations.
- `profiles_owner_select`, `profiles_owner_insert`, `profiles_owner_update`, and `profiles_owner_delete` policies exist.
- A database trigger prevents unauthorized role changes.
- The client does not expose role editing.
- Profile and Settings models contain no passwords, tokens, refresh tokens, or provider secrets.
- Eden AI provider API keys are server-side in environment configuration; the Flutter client uses the gateway and access token.
- No client-only account deletion is falsely presented.
- Profile errors shown to users are generic rather than raw Supabase responses.

### NEEDS REVIEW

- `account_status` is informational in client code. The migration does not show a check constraint for allowed statuses, and no policy visibly blocks suspended/disabled users from all authenticated operations.
- Avatar URL display permits HTTP as well as HTTPS. Require HTTPS or document a trusted URL policy before production avatar usage.
- Profile provider account-transition behavior is not explicitly stale-result protected or tested.
- Password reset exceptions may escape the auth screen without user-safe feedback.
- Local SQLite study and AI tables have no user ID/account namespace. This is the primary account-boundary risk.
- Supabase Storage configuration/policies for avatars are absent from inspected migrations. External dashboard configuration is NOT VERIFIED.
- Error logging/redaction policy is NOT VERIFIED.
- Database-level tests for `is_admin()` and the role-protection trigger are not present in the Flutter/server test inventory.

### HIGH RISK

- Treating device-wide local notes, bookmarks, highlights, reading progress, research, or AI cache as belonging to the currently signed-in account.
- Implementing account deletion as `DELETE FROM profiles` or a client-only profile-row delete.
- Adding role-based controls based only on the client role string.
- Adding avatar upload without Storage ownership policies, file validation, size limits, and cleanup.
- Storing passwords or unlock secrets in Profile state, SQLite preferences, logs, analytics, or cloud profile JSON.

## 10. Database / Backend Capability Audit

### Supabase profile schema

**File:** `supabase/migrations/202609060001_eden_core.sql`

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

The migration also defines:

- `handle_new_user()` to create a profile after Auth user creation.
- `is_admin()` security-definer helper.
- `prevent_profile_role_change()` trigger.
- Owner/admin profile RLS policies.
- Cascades from `auth.users` to `profiles` and other cloud user-owned records.

### Capability matrix

| Feature | Current backend support | Current client support | Safe to implement now? | Required work / classification |
|---|---|---|---:|---|
| Load own profile | Yes: `profiles`, Auth UUID, RLS | Yes | Yes | Existing path; add tests and typed errors. |
| Update display name | Yes: owner update policy | Yes | Yes | Existing; strengthen error/session tests. |
| Display role | Yes: constrained DB field | Yes | Yes | Read-only only; never use as client authorization. |
| Display account status | Field exists, default exists; allowed set not constrained | Yes | Partially | Product/security decision on semantics and enforcement. |
| Display avatar URL | Column exists | Yes | Yes, display-only | Require trusted HTTPS/storage policy review. |
| Upload/replace/remove avatar | No Storage bucket/policy found | No | No | Requires Supabase Storage bucket, owner policies, validation, cleanup, and client picker/package decision. |
| Created date | Column exists | No | Maybe | Map field and define user-facing meaning/time zone. |
| Last active/seen | Column exists | No | No | Requires reliable server/client update policy and privacy decision. |
| Password reset | Supabase Auth method exists | Auth screen only | Yes in Authentication | Add abstraction/error handling; do not duplicate in Profile. |
| Password change | No exposed abstraction/client flow | No | No | Requires Auth API flow, reauthentication policy, UI, tests. |
| Email change | No client flow verified | No | No | Requires secure Auth confirmation/recovery policy. |
| Phone change | No support found | No | No | Requires Auth/provider capability and policy. |
| Account deletion | Cascades exist after Auth deletion, but no deletion operation | No | No | Requires trusted Edge Function/server workflow, reauth, local cleanup, failure recovery. |
| Cloud data export | User-owned tables exist, no export contract | No | No | Requires versioned bounded export and delivery mechanism. |
| Local data export | SQLite tables exist, ownership ambiguous | No | No | Requires ownership decision and export schema. |
| Active sessions | No table/API | No | No | Requires Auth/project API capability. |
| MFA | No implementation found | No | No | Requires Supabase/Auth capability and product decision. |
| Security events | No profile security-event table | No | No | Requires backend event source. |
| Notification inbox link | Notifications table/RLS/provider exist | Yes | Yes | Already implemented; test provider transitions. |
| Notification preferences | No preference delivery/scheduler contract | No | No | Requires product and platform notification work. |
| Theme/reading preferences | Local SQLite repository | Settings only | Yes as link | Keep authoritative in Settings. |
| AI preferences | Local AI translation preference | Eden AI only | Yes as link | Keep AI-specific controls in Eden AI unless policy changes. |
| Role editing | Trigger blocks unauthorized changes | No | Should not | Never expose ordinary client role editing. |

### Server capability

**Files:** `server/src/auth.ts`, `server/src/index.ts`, `server/src/persistence.ts`

The server exposes the Eden AI stream and health behavior. It verifies Supabase JWTs, uses service-role persistence for server-side AI/research records, checks user/conversation ownership, and applies request/concurrency controls. It does not expose profile CRUD, account deletion, export, session management, or avatar operations.

## 11. Account Lifecycle Audit

### Scenario A — Register -> profile created

**Current behavior:** `SupabaseAuthenticationRepository.register()` calls `auth.signUp()` with optional display-name metadata. The Supabase `handle_new_user` trigger inserts a `profiles` row using the Auth user's ID and metadata display name.

**Status:** PARTIALLY IMPLEMENTED but structurally supported.

**Safe:** The owner relationship and trigger are appropriate.

**Missing:** Client handling for trigger failure, delayed profile availability, missing row recovery, and registration/session confirmation states.

**Production expectation:** Registration should not present a complete Profile until Auth and profile creation are confirmed or a clear provisioning state exists.

### Scenario B — Login -> profile loaded

**Current behavior:** Auth state becomes authenticated; `ProfileController.build()` loads the current user's profile.

**Status:** VERIFIED happy path; PARTIALLY IMPLEMENTED lifecycle.

**Missing:** Explicit auth-restoration loading state, typed session errors, stale-result protection, profile fetch timeout/retry policy.

### Scenario C — User edits profile

**Current behavior:** Form validates 1-80 trimmed characters; controller calls owner-scoped repository update; returned Profile replaces state; success SnackBar appears.

**Status:** VERIFIED EXISTING for display name.

**Missing:** Typed backend error states, repository tests, offline classification, audit event, and avatar/other field support.

### Scenario D — User logs out

**Current behavior:** Profile confirms, disables the button while `AuthenticationStateController.signOut()` is awaited, catches failure, and shows a generic SnackBar. Auth controller then sets unauthenticated if repository sign-out succeeds.

**Status:** PARTIALLY IMPLEMENTED.

**Risk:** No central signing-out state or local account-data cleanup/partition behavior. The UI copy explicitly says local study remains on the device.

### Scenario E — Another user logs in on the same device

**Current behavior:** Auth-dependent providers should rebuild; Settings selects an account-specific namespace. Local study/AI repositories and tables remain device-wide.

**Status:** HIGH-RISK / REQUIRES PRODUCT DECISION.

**Production expectation:** Either namespace/migrate all account-owned local data, clear it on account transition, or explicitly define the device as single-user and prevent misleading account presentation.

### Scenario F — Session expires

**Current behavior:** NOT VERIFIED as a dedicated flow. A profile request may become an async error; auth event behavior may eventually update state.

**Status:** MISSING explicit handling.

**Production expectation:** Detect auth/unauthorized errors, invalidate account-bound providers, route to reauthentication, and preserve only data that is safe to retain.

### Scenario G — Network disappears during Profile load

**Current behavior:** Provider enters error and shows generic Profile retry state.

**Status:** PARTIALLY IMPLEMENTED.

**Missing:** Offline classification, last-known-safe profile policy, retry backoff, connectivity integration, and test.

### Scenario H — Network disappears while saving

**Current behavior:** Dialog remains open, resets saving state, and displays generic inline error.

**Status:** PARTIALLY IMPLEMENTED and reasonably safe.

**Missing:** Error classification, retry action, idempotency/conflict policy, and test.

### Scenario I — Profile row missing

**Current behavior:** Provider returns `null`; UI says the profile could not be loaded and offers retry.

**Status:** PARTIALLY IMPLEMENTED.

**Missing:** Safe repository-level repair/create operation, provisioning state, and decision whether a missing profile is an auth/backend incident.

### Scenario J — Supabase unexpected response

**Current behavior:** Repository uses direct nullable casts and string interpolation. Unexpected field types can throw; UI shows a generic error path.

**Status:** NEEDS REVIEW.

**Production expectation:** Validate/mapping errors should be categorized without exposing raw response details; malformed data should not silently become an elevated role or active account.

### Scenario K — Account deleted

**Current behavior:** No client deletion flow. Database cascades cloud rows when the Auth user is deleted, but no trusted operation performs the Auth deletion.

**Status:** MISSING.

**Production expectation:** Do not expose deletion until reauthentication, trusted deletion, cloud cascade verification, local cleanup, session termination, and partial-failure recovery are defined.

### Scenario L — App reinstalled

**Current behavior:** SQLite database and local files are platform-managed; Supabase Auth persistence behavior is delegated to Supabase SDK. No explicit migration/export/recovery flow is present.

**Status:** NOT VERIFIED.

**Production expectation:** Document whether local study is recoverable, account-owned, device-owned, or intentionally lost on reinstall.

## 12. Local Data Ownership Audit

### Device-local schema

**File:** `lib/core/database/user_database_service.dart`

The SQLite schema contains:

- `user_preferences`
- `reading_progress`
- `reading_history`
- `bookmarks`
- `highlights`
- `notes`
- `research_sessions`
- `research_session_items`
- `local_search_history`
- `reading_plans`
- `reading_plan_progress`
- `sync_queue`
- `ai_conversations`
- `ai_messages`

The visible local study and AI tables do not contain an authenticated user ID. `user_preferences` is account-namespaced in `SettingsRepository` using `account:<user-id>:<key>`, but this convention is not applied to the other tables.

### Cloud ownership

The Supabase migrations do include `user_id` on cloud AI/research/notification tables and owner RLS. Eden AI's server-side persistence is stronger than its local cache ownership.

### Production implication

**HIGH RISK:** If multiple Auth users use one installation, local content may cross account boundaries. This affects:

- Bookmarks.
- Highlights.
- Notes.
- Reading progress/history.
- Research sessions.
- Reading plans.
- AI conversations/messages.
- Sync queue payloads.

The current Profile screen does not show statistics from these tables, which avoids one misleading presentation. The sign-out copy says local study remains on the device, but that is not a complete account-isolation policy.

**REQUIRES PRODUCT DECISION:** Is Eden's local database device-owned, account-owned, or single-user-per-installation?

**REQUIRES BACKEND/DATABASE WORK:** If account-owned, add a migration/ownership model, migration tests, logout/account-switch cleanup, and sync-queue ownership rules before exposing account activity or data controls.

## 13. Test Coverage Audit

### Existing tests

| Area | Exists? | Current quality | Evidence |
|---|---:|---|---|
| Profile model | Yes | Basic role/status/name normalization | `test/unit/profile_test.dart` |
| Profile signed-out UI | Yes | Basic rendering | `test/widget/profile_test.dart` |
| Profile signed-in UI | Yes | Basic structure/labels | `test/widget/profile_test.dart` |
| Profile repository load | No | Missing | No repository test found. |
| Profile repository update | No | Missing | No Supabase adapter test found. |
| Provider auth interaction | No | Missing | No account-transition provider test found. |
| Loading state | No | Missing | No profile loading widget test found. |
| Error/retry state | No | Missing | No profile error/retry test found. |
| Missing profile | No | Missing | No `Profile? == null` widget test found. |
| Edit validation | Indirectly | Model normalization only | Dialog validation is not directly tested. |
| Save progress | No | Missing | No dialog async test found. |
| Save failure | No | Missing | No failure injection test found. |
| Save success | No | Missing | No provider/update integration test found. |
| Sign-out success | No | Missing | No Profile sign-out test found. |
| Sign-out failure | No | Missing | No failure injection test found. |
| Session expiry | No | Missing | No test found. |
| Account switch | No | Missing | No test found. |
| Role display | Yes | Basic | Signed-in widget test checks Administrator. |
| Avatar fallback/error | No | Missing | No image behavior test found. |
| Accessibility | No | Missing | No semantics/text-scale test found. |
| Light/dark Profile | No | Missing | Theme tests cover app theme, not Profile layout. |
| Tablet/landscape | No | Missing | No responsive Profile test found. |
| Navigation links | Partial | Shell navigation exists; Profile action destinations not tested | Existing navigation tests do not exercise every Profile link. |
| Settings | Yes | Existing separate coverage | Settings unit/widget/theme tests. |
| Authentication | Yes | Basic | Auth initial/unconfigured tests; not Profile lifecycle. |
| Notifications | No focused provider tests found | Missing | Notification behavior is not strongly covered. |
| RLS/Storage | No Flutter tests | NOT VERIFIED | Requires deployed Supabase/database test environment. |

### Recommended tests

- Repository mapping with null and unexpected fields.
- Authenticated owner-ID query/update behavior.
- Missing row and unconfigured Supabase behavior.
- Profile provider transitions for account A -> signed out -> account B.
- Late account-A response cannot populate account-B state.
- Session-expiry/unauthorized error classification.
- Display-name validation, save progress, failure, retry, and success.
- Sign-out confirmation, progress, success, and failure.
- Avatar valid URL, invalid URL, loading, error, and HTTPS policy.
- Semantics, large text, long names/emails, light/dark, narrow width, tablet width, and landscape.
- Deployed Supabase RLS, role trigger, status policy, and Storage policy tests.

## 14. Production Readiness Score

Scores are judgments based on the inspected source, not automated certification.

| Dimension | Score | Rationale |
|---|---:|---|
| Architecture | 78/100 | Clear Profile domain/data/provider/UI separation and preserved Riverpod/Supabase architecture; lifecycle coordination is incomplete. |
| UI/UX | 72/100 | Coherent account surface with sections, real links, fallback states, and Eden theme; security/privacy/support areas are thin and some copy is informational only. |
| Functionality | 68/100 | Profile loading, name editing, avatar display, role/status, links, and logout work; major account operations are absent. |
| Security | 65/100 | Strong RLS/owner queries/role trigger and secret boundaries; local ownership, status enforcement, avatar Storage, and lifecycle controls are unresolved. |
| Authentication | 62/100 | Sign-in/register/sign-out/reset exist; session restoration/expiry, reauth, MFA, and account operations are incomplete. |
| Error handling | 58/100 | Loading/retry/save/sign-out failures exist; typed classification and session-aware recovery are missing. |
| Accessibility | 55/100 | Material baseline semantics and text labels exist; Profile-specific verification is absent. |
| Performance | 76/100 | Bounded profile request, no large local aggregation, direct update state; image/network/error caching and rebuild behavior are not measured. |
| Testing | 38/100 | New basic model/widget coverage exists; repository, provider lifecycle, backend, accessibility, and failure tests are missing. |
| Account lifecycle | 35/100 | Registration/profile trigger and logout exist; switching, expiry, deletion, recovery, and cleanup are incomplete. |
| Data/privacy | 35/100 | Settings namespace exists and cloud RLS is strong; local study/AI ownership is unresolved and no export/deletion controls exist. |
| Backend readiness | 55/100 | Profiles/RLS/role protection/cloud user ownership exist; Storage, deletion, session, export, and privacy contracts do not. |

**Overall: 62/100.**

The score is held below production-complete primarily by account ownership/lifecycle risk, not by the visual Profile screen.

## 15. Existing Capabilities

The following are **VERIFIED EXISTING** in the live source:

1. Auth email and Auth user ID.
2. Supabase Auth sign-in, registration, auth event listening, and sign-out.
3. Password-reset email request in the authentication surface.
4. Profile row creation trigger after Auth registration.
5. Owner/admin profile RLS policies.
6. Database protection against unauthorized role changes.
7. Profile loading by authenticated UUID.
8. Display-name update with repository and UI validation.
9. Immediate provider state update after a successful display-name update.
10. Avatar URL display with initials/loading/error fallback.
11. Read-only Administrator/Eden user role presentation.
12. Known account-status labels with unknown-value fallback.
13. Signed-out, loading, error, missing-profile, saving, and sign-out states.
14. Links to Bible, Eden AI, Notifications, and Settings.
15. Notification unread count from the existing provider.
16. Settings account-key namespacing.
17. Cloud AI/research ownership through Supabase user IDs and RLS.
18. Eden theme integration for light/dark/system modes.

## 16. Missing Capabilities

The following are **MISSING** or incomplete in the inspected workspace:

- Avatar selection/upload/replacement/removal.
- Avatar Storage bucket/policies in repository migrations.
- Authenticated password change.
- Email and phone change.
- Session/device management.
- MFA/2FA.
- Security event history.
- Explicit session expiry/re-authentication flow.
- Complete account deletion.
- Cloud export.
- Local export.
- Local data deletion/clear-by-category.
- Account-owned local study/AI data isolation.
- Profile repository/provider lifecycle tests.
- Profile accessibility/responsive tests.
- Typed profile/auth error categories.
- Profile repair/provisioning behavior for missing rows.
- Legal/support/help destinations.
- Product-defined privacy controls.

## 17. Unique Eden Feature Opportunities

These are opportunities grounded in existing Eden features, not claims that they already exist in Profile.

### Safe, distinctive directions

1. **Your Eden as a doorway, not a dashboard.** Keep Bible study, Eden AI, and Notifications as linked domains rather than duplicating them. The current implementation already follows this pattern.
2. **Study identity without fabricated metrics.** Once local ownership is resolved, a Profile “Your journey” summary could expose real reading days, saved passages, notes, or AI activity. Until then, do not present device-wide counts as account-owned.
3. **AI privacy and history control.** Eden AI has local conversations plus cloud user-owned conversations/research/citations/usage. A future Profile privacy area could explain and manage those layers only after retention/deletion contracts are defined.
4. **Bible-centered personalization.** Profile can link to Settings for theme, verse numbers, remembered position, and future reading preferences. It should not duplicate those controls.
5. **Trustworthy account identity.** Read-only role and account status are useful when labels are defined and authorization remains server-side. Created date may be a useful addition if product wants account identity context.
6. **Account ownership clarity.** A distinctive mature experience would clearly explain what is device-local versus connected to the Eden account, especially before sign-out or account switching.
7. **Notification context.** The existing unread count can make the Profile feel alive without recreating the inbox or notification system.

### Not currently safe to claim

- Personalized reading statistics.
- “Saved passages” totals.
- AI usage totals in Profile.
- Cross-device study sync.
- Account-wide data export.
- Account deletion.
- Security history or trusted devices.

These require verified ownership and backend contracts first.

## 18. Recommended Information Architecture

A safe conceptual structure based on current evidence is:

```text
Profile / Your Eden
├── Header
│   ├── Avatar or initials
│   ├── Display name
│   ├── Auth email
│   ├── Account status
│   └── Read-only role
├── Account
│   ├── Display name / Edit profile
│   ├── Email (read-only)
│   └── Account status
├── Your Eden
│   ├── Bible study -> /bible
│   ├── Eden AI -> /eden-ai
│   └── Notifications + unread count -> /notifications
├── Preferences
│   └── Settings -> /settings
├── About Eden
│   ├── Version
│   └── Security context (informational only)
└── Account action
    └── Confirmed sign out
```

### Future sections only after capability work

```text
Security
├── Change password
├── Sessions/devices
├── MFA
└── Security activity

Privacy & Data
├── Account data
├── Device-local data
├── Export
└── Delete account

Support
├── Help
├── Contact
├── Privacy Policy
└── Terms

Your Eden Journey
├── Reading progress
├── Saved content
└── AI activity
```

## 19. Feature Prioritization

| Feature | Value | Technical difficulty | Backend required? | Security risk | Priority |
|---|---|---:|---:|---:|---|
| Profile lifecycle tests | High | Low/medium | No, except deployed-policy tests | Low | P0 |
| Local ownership/account-switch policy | Critical | High | SQLite migration/cleanup likely | High | P0 |
| Session expiry/re-auth handling | High | Medium | Auth/project behavior | Medium/high | P1 |
| Typed profile/auth errors | High | Medium | No initially | Low | P1 |
| Missing-profile provisioning/repair | Medium | Medium | Supabase insert/RLS confirmation | Medium | P1 |
| HTTPS-only avatar display | Medium | Low | No if display-only | Low | P1 |
| Accessibility/responsive tests | High | Low/medium | No | Low | P1 |
| Password change | High | Medium | Auth capability/policy | High | P1 after contract |
| Avatar upload | Medium | Medium/high | Supabase Storage and policies | High | P1 after backend |
| Account deletion | High | High | Trusted Edge Function/server | Very high | P1 after backend |
| Cloud/local data export | High | High | Export contract/delivery | High | P1/P2 after ownership |
| Created date display | Low/medium | Low | Existing column | Low | P2 |
| Last-seen display | Low | Medium | Reliable server update/privacy | Medium | P2 |
| Profile refresh/cache policy | Medium | Low/medium | No | Low | P2 |
| Help/About/legal routes | Medium | Medium | Content/legal approval | Low | P2 |
| Activity statistics | Medium/high | Medium/high | Ownership model first | Medium | P2 after ownership |
| Session/device list | High | High | Auth/backend capability | High | P2 after backend |
| MFA | High | High | Supabase/project capability | High | P2 after decision |
| App lock/biometrics | Medium | High | Secure storage/platform work | High | P3/product decision |
| Client role editing | None for ordinary users | Medium | Authorization backend | Critical | Do not add |
| Duplicate Settings controls | Low | Low | No | Medium | Do not add |
| Duplicate notification inbox | Low | Medium | Existing system | Medium | Do not add |
| Fake activity/stat cards | Negative | Low | No | High trust risk | Do not add |
| Client-only account deletion | Negative/high risk | Low | Missing trusted lifecycle | Critical | Do not add |

## 20. ADD NOW

These are **SAFE TO ADD NOW** without inventing unsupported backend operations:

1. Add repository tests for profile load/update, owner identity, mapping, validation, missing rows, and failures.
2. Add Profile provider tests for signed-out, loading, error, account A/B transitions, and stale-result behavior.
3. Add widget tests for missing profile, retry, edit save/failure/progress, sign-out confirmation/failure, avatar fallback, dark mode, large text, and narrow/tablet layouts.
4. Require HTTPS for displayed remote avatars, unless a deliberate trusted HTTP policy exists.
5. Add typed/safe error categorization around authentication/profile repository operations.
6. Add explicit account-ID identity checks to profile provider/controller state if Riverpod lifecycle testing shows late-result risk.
7. Improve password-reset error handling in the existing Authentication surface, without duplicating it in Profile.
8. Add a real About/legal/support destination only after content exists; do not add empty routes.
9. Add created-date display only if product wants it and the timestamp format/time-zone policy is approved.
10. Keep Profile links to Settings, Notifications, Bible, and Eden AI as the current domain boundaries.

## 21. ADD AFTER BACKEND WORK

These are valuable but **REQUIRE BACKEND WORK** or deployed-policy work:

1. Avatar upload/replace/remove with Supabase Storage bucket, owner policies, content/size limits, cleanup, and client picker behavior.
2. Account deletion through a trusted Edge Function or server workflow that performs reauthentication, Auth deletion, cloud cascade verification, local cleanup, and failure recovery.
3. Cloud data export with a versioned schema and safe delivery mechanism.
4. Authenticated password change if the supported Supabase Auth flow and reauthentication policy are approved.
5. Email/phone change with confirmation and recovery behavior.
6. Session/device management if the deployed Auth capability provides reliable session enumeration/revocation.
7. MFA/2FA and security activity.
8. Cloud/local study synchronization and account-owned local data migration.
9. Privacy/data retention controls for AI conversations, citations, research, and usage records.
10. Notification preferences or reminder scheduling after the delivery model, permissions, and ownership are defined.

## 22. PRODUCT DECISION REQUIRED

1. Is local Eden data device-owned, account-owned, or single-user-per-installation?
2. What should logout do to local study, notes, bookmarks, highlights, research, reading plans, AI cache, and sync queue?
3. Should a user who signs into a second account see the previous user's local content?
4. Is `account_status` informational only, or should suspended/disabled states restrict Auth/profile/AI access?
5. Should Profile show membership/created date and last-seen information?
6. Is avatar management important enough to add Storage and image-picker complexity?
7. Does the product require authenticated password change or only password-reset email?
8. Is account deletion required for launch and who owns the trusted deletion workflow?
9. What cloud/local data must export include, and what is the retention policy?
10. Should AI usage/history controls be part of Profile, Eden AI, or a dedicated privacy area?
11. Are legal/help/support links required at launch?
12. What locales, text scales, and accessibility targets are release requirements?
13. Does the product need customer/agent roles? Current evidence only supports `user` and `admin`.

## 23. DO NOT ADD

- Do not add client-side role editing or admin controls based only on the role string.
- Do not add account deletion as a profile-row delete.
- Do not add fake activity or reading-stat cards from device-wide tables.
- Do not duplicate Settings controls inside Profile.
- Do not duplicate the Notifications inbox inside Profile.
- Do not expose passwords, tokens, service-role keys, AI provider keys, or refresh tokens in Profile state/UI.
- Do not add avatar upload before Storage ownership policies exist.
- Do not add session/device UI without a reliable backend source.
- Do not label local data as synchronized/account-owned until the ownership model is implemented.
- Do not add app lock/biometrics as a cosmetic toggle without a threat model and secure storage lifecycle.
- Do not add empty support/legal/security routes solely to fill the page.

## 24. Risks

### Critical account-boundary risk

The most serious verified risk is device-wide local content across Auth users. The local SQLite schema does not attach user IDs to study/AI rows. Settings keys are namespaced, but reading progress, bookmarks, notes, highlights, research, plans, sync queue, and local AI conversations are not visibly namespaced.

### Session risk

Auth state starts unauthenticated and later receives Supabase events. Profile/session UI can transiently show signed-out state during restoration. Explicit session-expiry and reauthentication behavior is absent.

### Status enforcement risk

The client displays `active`, `suspended`, and `disabled` labels, but the database does not visibly constrain all possible values and the client does not enforce account status. Authorization must not depend on the Profile chip.

### Avatar security risk

Avatar URLs are remote and permit HTTP. Storage ownership/configuration is not present in the inspected migrations. Any upload feature without Storage policies would be unsafe.

### Test confidence risk

Current tests validate basic rendering and model helpers, not Supabase interaction, provider lifecycle, account switching, errors, accessibility, or deployed RLS behavior.

### Data lifecycle risk

There is no coordinated account deletion/export/cleanup policy. Adding those controls without one could create incomplete deletion or data leakage.

## 25. Questions Requiring Product Decisions

- What exactly is the Eden account boundary?
- Is Eden designed for one account per device, or multiple accounts per installation?
- Is local study intended to survive logout, and if so, under what identity?
- Which personal study data should sync to the authenticated account?
- Which AI content is local-only versus cloud-owned?
- Is account status a display label or an access-control state?
- Are `created_at` and `last_seen_at` user-facing information?
- Is a profile photo core to Eden's identity, or is initials fallback sufficient?
- Does Eden need account deletion for its target markets/launch policy?
- Does Eden need GDPR/CCPA-style export/deletion/retention workflows?
- Should the Profile surface link to help/legal content or should that remain in Settings/About?
- Is administrator status a user-facing role label or purely an internal authorization concept?
- What is the supported accessibility/text-scale target?
- What should happen to pending sync queue operations on logout or account switch?

## 26. Final Production-Readiness Assessment

The live Profile Space is a meaningful improvement over the original placeholder and is architecturally aligned with Eden's current codebase. Its strongest qualities are:

- It reuses Riverpod, Supabase Auth, RLS, Settings, Notifications, Bible, and Eden AI instead of duplicating them.
- It exposes only capabilities that currently exist.
- It handles display-name validation and visible async action states.
- It presents role and status as read-only information.
- It avoids fabricating personal statistics from unowned local data.
- It uses a calm, theme-aware, scrollable Material 3 layout.

It should not yet be called a production-complete Profile/account system because the account lifecycle and local ownership model are unresolved. The most important next step is not adding more cards or routes. It is deciding whether local Eden data belongs to the device or the authenticated account, then enforcing that decision across SQLite, auth transitions, sync queue behavior, and deletion/export flows.

**Final assessment:** suitable for an early-access or controlled single-device/single-account release; not ready to serve as a fully trusted multi-account production account boundary. **Current score: 62/100.**
