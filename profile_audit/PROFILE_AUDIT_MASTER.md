# Eden Profile and Architecture Audit (Master Report)

## 1. Executive summary

This is a read-only audit of the current Eden Bible application architecture and Profile feature. The project is a Flutter + Dart app using Riverpod for state management, GoRouter for routing, Supabase for online auth/profile data, and SQLite for local study and settings data.

The app is not a Firebase project. The online backend is Supabase.

The current Profile feature is present but narrow in scope. It is a signed-in profile screen with a display-name edit action, account status/role chips, sign-out, and links to notifications, settings, Bible study, and Eden AI. It is not yet a full professional profile system for a Bible study product.

This audit distinguishes between implemented, partially implemented, placeholder, broken, dead/unused, and missing features.

## 2. Project discovery

### Framework and language

- Flutter + Dart application.
- Evidence: [pubspec.yaml](../pubspec.yaml), [lib/main.dart](../lib/main.dart), [lib/app/app.dart](../lib/app/app.dart).

### Flutter/Dart version

- Dart SDK: >=3.5.0 <4.0.0
- Flutter: >=3.24.0
- Evidence: [pubspec.yaml](../pubspec.yaml)

### Project name

- App name: Eden Bible
- Evidence: [lib/app/app.dart](../lib/app/app.dart)

### Package / application IDs

- Android package: com.example.eden_bible
- Evidence: [android/app/build.gradle.kts](../android/app/build.gradle.kts)

### Android configuration

- This is a standard Flutter Android app using the Flutter Gradle plugin and Kotlin/Java setup.
- Evidence: [android/app/build.gradle.kts](../android/app/build.gradle.kts)

### iOS configuration

- No explicit iOS app configuration was found in the reviewed source.
- NOT DETERMINED FROM AVAILABLE SOURCE whether iOS is intentionally omitted or not yet scaffolded.

### Web configuration

- No web platform config or web folder was found in the inspected structure.
- NOT DETERMINED FROM AVAILABLE SOURCE whether web is planned but not yet scaffolded.

### Desktop configuration

- No desktop platform scaffold was found in the reviewed source.

### Build flavors / environments

- Environment is driven by dart-defines, especially `SUPABASE_URL` and `SUPABASE_ANON_KEY`.
- Evidence: [lib/core/constants/app_config.dart](../lib/core/constants/app_config.dart), [README.md](../README.md), [lib/main.dart](../lib/main.dart)

### State management architecture

- Primary state management is Riverpod using `Provider`, `StateNotifierProvider`, and `AsyncNotifierProvider`.
- Evidence: [lib/app/providers/authentication_providers.dart](../lib/app/providers/authentication_providers.dart), [lib/app/providers/profile_providers.dart](../lib/app/providers/profile_providers.dart), [lib/app/providers/user_data_providers.dart](../lib/app/providers/user_data_providers.dart)

### Navigation / routing architecture

- Navigation uses GoRouter with a `ShellRoute` and several screen routes.
- Evidence: [lib/app/router.dart](../lib/app/router.dart), [lib/app/navigation/eden_shell.dart](../lib/app/navigation/eden_shell.dart)

### Dependency injection approach

- Dependency injection is primarily handled through Riverpod providers.
- No custom service locator or DI container was found.

### Repository / service architecture

- Repositories exist for auth, profile, notifications, settings, and study data.
- Evidence: [lib/features/authentication/data](../lib/features/authentication/data), [lib/features/profile/data](../lib/features/profile/data), [lib/features/settings/data](../lib/features/settings/data), [lib/features/study/data](../lib/features/study/data)

### Local database / storage architecture

- Local storage is SQLite through `sqflite`.
- Bible DB is packaged as a bundled database asset.
- User data DB is created in the app documents directory.
- Evidence: [lib/core/database/eden_database_service.dart](../lib/core/database/eden_database_service.dart), [lib/core/database/user_database_service.dart](../lib/core/database/user_database_service.dart), [pubspec.yaml](../pubspec.yaml)

### Firebase / backend architecture

- No Firebase SDK or Firebase configuration was found.
- The backend is Supabase-based.
- Evidence: [lib/main.dart](../lib/main.dart), [supabase/migrations/202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql)

### Authentication architecture

- Auth uses an `AuthenticationRepository` abstraction with a Supabase implementation.
- Auth state is managed by `AuthenticationStateController`.
- Evidence: [lib/features/authentication/data/authentication_repository.dart](../lib/features/authentication/data/authentication_repository.dart), [lib/features/authentication/data/supabase_authentication_repository.dart](../lib/features/authentication/data/supabase_authentication_repository.dart), [lib/app/providers/authentication_providers.dart](../lib/app/providers/authentication_providers.dart)

### API / network architecture

- Remote API calls are handled through the Supabase client.
- No custom REST layer was found.

### Offline-first architecture

- Partially offline-first: Bible text is packaged locally, and study settings are stored in SQLite.
- Profile data is not locally cached as a canonical user record.
- Evidence: [lib/core/database/user_database_service.dart](../lib/core/database/user_database_service.dart), [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart)

### Theme / design system

- There is a minimal custom theme: `EdenTheme` and `EdenColors`.
- Evidence: [lib/app/app_theme.dart](../lib/app/app_theme.dart)

### Localization / internationalization

- No explicit l10n or localization setup was identified.

### Error handling

- Basic async error handling exists in providers and UI widgets.
- There is no centralized error strategy.

### Logging

- No explicit app logging infrastructure was found.

### Analytics

- No analytics implementation was found.

### Notification architecture

- Notifications are remote/supabase-backed and surfaced through a provider and screen.
- Evidence: [lib/features/notifications/data/notification_repository.dart](../lib/features/notifications/data/notification_repository.dart), [lib/app/providers/notification_providers.dart](../lib/app/providers/notification_providers.dart), [lib/features/notifications/presentation/notifications_screen.dart](../lib/features/notifications/presentation/notifications_screen.dart)

### Security architecture

- Supabase Auth and RLS are present in SQL migrations.
- Evidence: [supabase/migrations/202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql)

### Testing architecture

- Minimal widget test exists at [test/widget_test.dart](../test/widget_test.dart)
- No dedicated Profile repository or widget tests were found.

### Folder structure

- Feature-first organization under `lib/features` with app-level providers under `lib/app` and local storage under `lib/core`.
- This is structured but not a strict clean-architecture implementation.

### Reusable widgets / components

- Some reusable card-widget patterns are present in feature-specific UI modules.
- Profile uses local widget composition rather than a broader reusable profile component library.

### Models / entities

- `AuthUser`, `AuthenticationState`, `Profile`, `SettingsState`, `UserStudySummary`, `EdenNotification` are the key models.
- Evidence: [lib/features/authentication/domain/auth_user.dart](../lib/features/authentication/domain/auth_user.dart), [lib/features/profile/domain/profile.dart](../lib/features/profile/domain/profile.dart), [lib/features/settings/domain/settings_state.dart](../lib/features/settings/domain/settings_state.dart)

### Screens / pages

- Home, Bible reader, search, deep research, Scripture explorer, Eden AI, notifications, settings, profile, auth.
- Evidence: [lib/app/router.dart](../lib/app/router.dart)

### Navigation shell / bottom navigation

- Bottom navigation is implemented in the shell with Home, Bible, Eden AI, Settings, and Profile.
- Evidence: [lib/app/navigation/eden_shell.dart](../lib/app/navigation/eden_shell.dart)

### Assets

- Bible database asset is included in the `flutter.assets` config.
- Evidence: [pubspec.yaml](../pubspec.yaml), [lib/core/database/eden_database_service.dart](../lib/core/database/eden_database_service.dart)

### Fonts

- No custom font pack found.

### Icons

- Material icons are used throughout the app.

### Config / environment files

- Runtime config is handled by build-time dart defines.
- No `.env` or Firebase configuration files were found.

### Database files

- Bible database: `EDEN_BIBLE_FINAL_RESEARCH_1.0.db`
- User DB: created at runtime in application documents directory
- Evidence: [lib/core/database/eden_database_service.dart](../lib/core/database/eden_database_service.dart), [lib/core/database/user_database_service.dart](../lib/core/database/user_database_service.dart)

### Existing documentation

- There are architecture and feature docs in the project root and `docs` folder.
- Evidence: [README.md](../README.md), [PROFILE_SCREEN_AUDIT.md](../PROFILE_SCREEN_AUDIT.md), [SETTINGS_ARCHITECTURE_AUDIT.md](../SETTINGS_ARCHITECTURE_AUDIT.md), [docs](../docs)

### TODO / FIXME markers

- No TODO or FIXME markers were found in the inspected `lib/**` files.

### Dead / duplicate code

- Some settings/profile UI is placeholder-like and not a complete profile module.
- The app architecture is not strictly clean but is cohesive enough to extend.

## 3. Architectural map

UI
↓
Screens
↓
Widgets
↓
Riverpod providers / AsyncNotifiers
↓
Repositories
↓
Supabase or SQLite local services
↓
Backend or SQLite storage

### Architectural classification

This is a hybrid architecture:

- feature-first screens
- repository/service separation
- Riverpod state management
- local SQLite storage
- Supabase for online auth/profile data

It is not a pure clean architecture, MVVM, or Riverpod-only architecture, but it is workable and readable.

### Major strengths

- Clear provider boundaries
- Distinct auth state
- Local study DB exists
- Settings are backed by SQLite
- Supabase auth and RLS are present

### Weaknesses

- Profile model is too minimal for a serious app
- Profile has no local persistent profile cache
- Settings and profile are not cleanly separated
- No full account security or avatar management flow

## 4. Authentication audit

### Auth flow

- Registration and sign-in are implemented via Supabase auth.
- Evidence: [lib/features/authentication/data/supabase_authentication_repository.dart](../lib/features/authentication/data/supabase_authentication_repository.dart), [lib/features/authentication/presentation/authentication_screen.dart](../lib/features/authentication/presentation/authentication_screen.dart)

### Session persistence

- Session persistence is handled by Supabase auth client.
- Evidence: [lib/main.dart](../lib/main.dart), [lib/features/authentication/data/supabase_authentication_repository.dart](../lib/features/authentication/data/supabase_authentication_repository.dart)

### Auth state source of truth

- The canonical authenticated user comes from `Supabase.instance.client.auth.currentUser` and is mapped into `AuthUser`.
- Evidence: [lib/features/authentication/data/supabase_authentication_repository.dart](../lib/features/authentication/data/supabase_authentication_repository.dart)

### User profile creation / retrieval / update

- The app retrieves a remote profile via `ProfileRepository.load()`.
- The app updates display name via `ProfileRepository.updateDisplayName()`.
- Evidence: [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart)

### Authentication guards / route guards

- No explicit route guard system was found.
- The Profile screen checks auth state in the UI layer: if not authenticated, it renders a signed-out prompt.
- Evidence: [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart)

### Canonical source of truth by field

- UID: Supabase auth `currentUser.id`
- Display name: `profiles.display_name` / app mapping to `full_name`
- Email: `auth.currentUser.email`
- Photo/avatar: `profiles.avatar_url`
- Username: not found in app code
- Account creation date: not surfaced in current app model
- Preferences: local SQLite `user_preferences`
- Settings: local SQLite `user_preferences`
- Subscription/plan: not found
- Roles/permissions: `profiles.role` and SQL `public.is_admin()`

## 5. Profile screen deep audit

### Where the Profile screen is located

- [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart)

### How the user navigates to it

- Bottom navigation item in [lib/app/navigation/eden_shell.dart](../lib/app/navigation/eden_shell.dart)
- Route `/profile` in [lib/app/router.dart](../lib/app/router.dart)

### Route / path

- `/profile`

### Root widget

- `ProfileScreen`

### Features it contains

- signed-out state
- loading state
- error state
- missing profile state
- signed-in profile header
- display name and email
- account status chip
- role chip
- edit display name button
- account section
- “Your Eden” section
- preferences section
- about section
- sign out button

### State object / provider controlling it

- `profileProvider`
- `AuthenticationStateController`
- Evidence: [lib/app/providers/profile_providers.dart](../lib/app/providers/profile_providers.dart), [lib/app/providers/authentication_providers.dart](../lib/app/providers/authentication_providers.dart)

### Model representing the user

- `Profile` model in [lib/features/profile/domain/profile.dart](../lib/features/profile/domain/profile.dart)

### Repository retrieving the user

- `ProfileRepository.load()` in [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart)

### Repository updating the user

- `ProfileRepository.updateDisplayName()` in [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart)

### Where the profile is stored

- Remote: Supabase `public.profiles`
- Local: no canonical local profile cache was found
- Evidence: [supabase/migrations/202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql)

### Profile fetched from Firebase?

- No. It is fetched from Supabase, not Firebase.

### Cached locally?

- Not as a full, canonical user/profile cache.

### Works offline?

- Not fully. The profile is not persisted locally for offline reads.

### Loading states

- Implemented for profile fetch using `AsyncValue` and a loading widget.
- Evidence: [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart)

### Error handling

- Implemented: retry state, missing-profile state, and error message widgets.
- Evidence: [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart)

### Empty / missing profile handling

- Implemented: `_MissingProfile` when profile fetch is null.

### Avatar / photo handling

- `_ProfileAvatar` only accepts `https` URLs and falls back to initials if invalid or absent.
- There is no upload or delete flow.
- Evidence: [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart)

### Image upload / deletion

- Not found.

### Profile editing exists?

- Display name only.
- No full profile editor or settings pages were found.

### Name editing exists?

- Yes, via `_EditDisplayNameDialog`.

### Email editing exists?

- No.

### Password/security settings exist?

- No.

### Account deletion exists?

- No.

### Logout exists?

- Yes, sign-out flow exists.

### Settings mixed into Profile?

- Yes, a Settings tile is present on the Profile screen and also a separate Settings screen exists.

### Notifications mixed into Profile?

- Yes, a notifications tile and unread badge are shown on the Profile screen.

### Bible preferences mixed into Profile?

- Not directly; actual Bible preference settings live in separate Settings screen.

### AI/Eden settings mixed into Profile?

- The Profile screen includes an Eden AI link, but that is not a profile preference domain.

### Study statistics exist?

- App-level local study summary exists elsewhere, but not as a dedicated Profile section.

### Bookmarks / notes / highlights / reading history

- Present in the app's local user study repository, but not surfaced on the Profile screen.
- Evidence: [lib/features/study/data/user_study_repository.dart](../lib/features/study/data/user_study_repository.dart)

### Subscription / premium info

- Not found.

### UI visible features but no functional implementation

- Many tiles appear as navigation shortcuts rather than actual profile data.
- UI PRESENT — FUNCTIONAL IMPLEMENTATION NOT VERIFIED

## 6. Profile UI/UX audit

### Visual assessment

- Good spacing and Material 3 styling
- Good sign-in and sign-out flows
- Clear loading and error states
- Clean avatar fallback behavior

### Shortcomings

- Too much app navigation mixed into the Profile screen
- Not enough real personal profile content
- Limited hierarchy and unclear domain separation
- Not adaptable enough for a future desktop/web profile layout

### Elements that should not be on Profile directly

- Bible study
- Eden AI
- Settings
- About Eden
- Notifications

These are app features and navigational surfaces rather than personal profile content.

## 7. Profile data model audit

### Current `Profile` model

- File: [lib/features/profile/domain/profile.dart](../lib/features/profile/domain/profile.dart)
- Fields:
  - id: String
  - displayName: String?
  - avatarUrl: String?
  - role: String
  - accountStatus: String
- Methods:
  - `isAdministrator`
  - `roleLabel`
  - `accountStatusLabel`
  - `normalizeDisplayName`

### Problems in the model

- It does not include email, username, preferences, avatar upload state, or privacy settings.
- It is not the same object model as the SQL schema field names.
- `displayName` is mapped from `full_name`, while the schema defines `display_name`.

## 8. State management audit

- Profile state is managed with Riverpod `AsyncNotifierProvider`.
- Evidence: [lib/app/providers/profile_providers.dart](../lib/app/providers/profile_providers.dart)

### Data flow

ProfileScreen → profileProvider → ProfileController → ProfileRepository → Supabase profiles

### Risks

- The profile and auth state are not fully synchronized with a richer local cache.
- There is no explicit DTO for account editing beyond display name.
- No load-update consistency model beyond optimistic state update.

## 9. Firebase / backend audit

- No Firebase was found.
- Backend is Supabase.
- Evidence: [supabase/migrations/202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql)

### Profile table

The migration contains `public.profiles` with columns:

- id
- display_name
- avatar_url
- role
- account_status
- created_at
- updated_at
- last_seen_at

But the app reads `full_name` and `is_active` instead of the schema’s `display_name` and `account_status`.

This is the clearest backend/client mismatch.

## 10. Local database / storage audit

### Local user DB

- [lib/core/database/user_database_service.dart](../lib/core/database/user_database_service.dart)
- Tables include:
  - user_preferences
  - reading_progress
  - reading_history
  - bookmarks
  - highlights
  - notes
  - research_sessions
  - ai_conversations
  - ai_messages
  - sync_queue

### Profile persistence

- The app stores preferences locally but does not store a canonical profile row locally.
- This means the app is online-profile dependent for account identity/metadata.

## 11. Profile routing audit

### Routes

- `/profile` is defined in [lib/app/router.dart](../lib/app/router.dart)
- `/settings` also exists
- `/notifications` exists outside the shell.

### Navigation path

- Shell nav item in [lib/app/navigation/eden_shell.dart](../lib/app/navigation/eden_shell.dart)
- Router entry in [lib/app/router.dart](../lib/app/router.dart)

### Dead / duplicate routes

- No obvious dead or duplicate routes were found for Profile at the app layer.

## 12. Design system audit

### Current visual system

- `EdenTheme` defines a blue-based theme with Material 3 and custom color tokens.
- Evidence: [lib/app/app_theme.dart](../lib/app/app_theme.dart)

### Palette

- `EdenColors.blue`, `deepBlue`, `softBlue`, `canvas`, `ink`, `muted`

### Style notes

- Rounded cards
- Blue-accented theme
- Clean mobile-first styling
- Material 3 components

### Reusability for future profile work

- The current theme is a good starting point for future UI work.
- Existing card and list patterns are usable, but the profile should be reorganized around real profile sections rather than app navigation tiles.

## 13. Responsiveness audit

### Current posture

- Mobile-first layout.
- `ConstrainedBox` for a max width of 680 helps on larger screens.
- No explicit tablet/desktop profile layout exists.

### Concerns

- Profile screen uses a single-column list layout without responsive section splitting.
- Future desktop/web support will likely need a multi-column layout and richer hierarchy.

## 14. Code quality audit

### Observations

- The code is readable and relatively compact.
- Profile screen is a single large file but still manageable.
- Some files are intentionally simple and compact.
- Style is consistent with the app's current architecture.

### Risks

- Hardcoded strings appear throughout the UI.
- Business logic is partly in the UI widget layer.
- Some profile content is navigation-only and not actual account data.
- There is no dedicated profile validation layer beyond a simple name validation.

## 15. Security and privacy audit

### Findings

- Supabase Auth and RLS are present.
- The app does not expose a full account deletion flow.
- No direct email/password update flow is in the app.
- The app does not show broad personal data exposure in current UI.
- No full privacy settings domain is implemented.

### Notable issue

- The app’s remote schema and client code use different field names (`full_name` vs `display_name`), which increases risk of inconsistent data sharing and future permission issues.

## 16. Testing audit

### Existing tests

- Minimal widget test exists: [test/widget_test.dart](../test/widget_test.dart)

### Missing critical coverage

- Profile provider tests
- Profile repository tests
- Auth-to-profile synchronization tests
- Error state tests
- Missing profile behavior tests
- Avatar upload tests
- Desktop and responsive profile tests

## 17. Profile feature maturity score

### Separate scores

- Architecture: 45
- Data model: 30
- State management: 55
- Backend integration: 40
- Authentication integration: 60
- UI: 65
- UX: 60
- Error handling: 55
- Loading states: 60
- Offline behavior: 20
- Security: 50
- Testing: 20
- Responsiveness: 35
- Maintainability: 40

### Overall score

- 36/100

### Why this score

The app has a working base profile flow and coherent architecture, but the feature is still narrow and not yet structurally prepared for a full Bible-study profile system.

## 18. Findings table

| ID | Severity | Area | Finding | Evidence | Impact | Recommended Direction |
| --- | --- | --- | --- | --- | --- | --- |
| F-01 | CRITICAL | Profile data model | `full_name` vs `display_name` mismatch | [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart), [supabase/migrations/202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql) | Contract mismatch and future confusion | Align field names and create a single canonical mapping layer |
| F-02 | CRITICAL | Offline/profile architecture | No local canonical profile cache | [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart), [lib/core/database/user_database_service.dart](../lib/core/database/user_database_service.dart) | Profile fails offline or depends too much on session state | Add local cache and sync strategy |
| F-03 | HIGH | Auth integration | Profile flow is too thin for a full account model | [lib/features/authentication/data/supabase_authentication_repository.dart](../lib/features/authentication/data/supabase_authentication_repository.dart), [lib/features/profile/domain/profile.dart](../lib/features/profile/domain/profile.dart) | Missing rich account support | Expand profile domain and lifecycle |
| F-04 | HIGH | UI scope mismatch | Profile mixes app navigation with personal account content | [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart) | Confusing product architecture | Split profile into account + app + study sections |
| F-05 | HIGH | Account management | No avatar, email, password, or deletion flows | [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart), [lib/features/authentication/presentation/authentication_screen.dart](../lib/features/authentication/presentation/authentication_screen.dart) | Feature remains immature | Add account-management flows |
| F-06 | MEDIUM | Settings separation | Settings are mixed into the Profile screen despite separate settings infrastructure | [lib/features/settings/presentation/settings_screen.dart](../lib/features/settings/presentation/settings_screen.dart), [lib/features/settings/data/settings_repository.dart](../lib/features/settings/data/settings_repository.dart) | Unclear ownership of user preferences | Clear separation of settings and profile |
| F-07 | MEDIUM | Data model | Missing profile fields such as username, privacy, notifications, language, and study settings | [lib/features/profile/domain/profile.dart](../lib/features/profile/domain/profile.dart) | Incomplete profile model | Expand domain model |
| F-08 | MEDIUM | Study integration | Local study data exists but is not surfaced in Profile | [lib/features/study/data/user_study_repository.dart](../lib/features/study/data/user_study_repository.dart), [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart) | Missed product value | Add study overview section |
| F-09 | MEDIUM | Avatar flow | Avatar URL exists but no upload/deletion path | [lib/features/profile/domain/profile.dart](../lib/features/profile/domain/profile.dart), [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart) | User cannot manage profile image | Add storage-managed avatar lifecycle |
| F-10 | LOW | Configuration risk | App depends on runtime Supabase config values | [lib/core/constants/app_config.dart](../lib/core/constants/app_config.dart), [lib/main.dart](../lib/main.dart) | Silent degraded mode | Harden config checks |
| F-11 | LOW | Testing | No profile-focused tests | [test/widget_test.dart](../test/widget_test.dart) | Higher regression risk | Add repository/widget coverage |

## 19. What already exists

### DO NOT REBUILD

- Existing auth state provider and auth repository
- Existing profile repository and model
- Existing Supabase profile table and RLS schema
- Existing notification repository and screen
- Existing local SQLite data layer for study and settings
- Existing settings model and repository
- Existing theme system
- Existing navigation shell
- Existing profile screen shell / basic account UI
- Existing Avatar fallback behavior
- Existing `Profile` model and display-name update flow

## 20. What is missing or incomplete

### ACCOUNT

- Full account settings page
- Email update
- Password change
- Security settings
- Role/permissions management beyond basic display

### PROFILE INFORMATION

- Username / handle
- Bio / description
- Full personal profile fields
- Account creation metadata
- Last active info

### AVATAR

- Upload flow
- Delete flow
- Crop/edit step
- Storage lifecycle management

### BIBLE PREFERENCES

- Preferred Bible version
- Reading layout preferences
- Study mode preference

### READING

- Reading history summary
- Progress statistics
- Reading streaks

### STUDY

- Study overview cards
- Current dashboard summary tied to profile

### NOTES

- Notes summary and profile integration

### HIGHLIGHTS

- Highlight summary and management

### BOOKMARKS

- Bookmark summary and management

### AI / EDEN

- AI usage summary
- AI preferences settings
- Conversation history overview

### NOTIFICATIONS

- Notification preferences
- Notification policy settings

### SECURITY

- Password change
- MFA support if planned
- Account protection flows

### PRIVACY

- Visibility settings
- Data-sharing preferences
- Privacy review

### DATA

- Local profile cache
- Sync strategy
- Offline profile snapshot

### SUPPORT

- Help center
- Contact support
- About and legal information

### DANGER ZONE

- Delete account
- Deactivate account
- Clear all study data

## 21. Recommended architecture

Use the current app architecture and extend it rather than discarding it.

### 1. Profile domain structure

- `Profile`
- `ProfilePreferences`
- `ProfileSecurity`
- `ProfileActivitySummary`
- `ProfileAvatar`

### 2. User / profile entity

- canonical profile model should include id, email, displayName, username, avatarUrl, role, status, createdAt, updatedAt, preferences, privacy settings

### 3. Profile repository

- responsible for fetch/update/validation and remote mapping
- should not handle UI logic

### 4. Profile data source

- Supabase as remote source
- SQLite as local cache/preference store
- local cache strategy for offline profile snapshot

### 5. State management

- Keep Riverpod but formalize profile-specific providers and controllers
- maintain clear auth-to-profile sync rules

### 6. Profile UI composition

- Header
- Account
- Study overview
- Bible preferences
- AI preferences
- Security
- Support
- Danger zone

### 7. Edit Profile flow

- dedicated editor or dialog flow
- validation and save workflow
- consistent loading/error handling

### 8. Avatar flow

- local temp selection
- upload via secure storage path
- update remote URL
- fallback to initials

### 9. Settings separation

- app settings should be clearly separate from personal account settings

### 10. Security flow

- auth checks and policy validation on every write
- account deletion and password change clearly isolated

### 11. Offline/cache strategy

- load local snapshot first, then remote refresh
- stale data warning and retry states

### 12. Error handling

- map to structured failure kinds and UI message states

### 13. Loading states

- profile, update, avatar upload, sign-out, settings save

### 14. Responsiveness

- phone-first but scale to tablet/desktop with multi-column layouts

### 15. Testing strategy

- widget tests for loading/error/empty states
- repository tests for profile fetching and updates
- auth/profile synchronization tests

## 22. Future implementation roadmap

### Phase 0 — Preparation

- confirm canonical profile field contract and source of truth
- map Supabase schema to app domain
- files likely affected: [lib/features/profile/domain/profile.dart](../lib/features/profile/domain/profile.dart), [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart), [supabase/migrations/202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql)

### Phase 1 — Data architecture

- fix `full_name` vs `display_name` mismatch
- add richer profile fields
- add local cache strategy

### Phase 2 — State management

- formalize profile provider structure
- introduce profile editor state
- centralize auth sync policy

### Phase 3 — Profile UI

- split section responsibilities
- remove app-navigation overload from the profile screen
- reuse theme and card styles

### Phase 4 — Edit Profile

- display name and username
- validation and save states
- update flows

### Phase 5 — Avatar

- upload/delete and fallback handling

### Phase 6 — Preferences

- Bible preferences and app preferences separation

### Phase 7 — Study statistics

- integrate summary cards for bookmarks, highlights, notes, reading progress

### Phase 8 — Security

- account security and privacy flows

### Phase 9 — Offline/sync

- local snapshot and refresh logic

### Phase 10 — Testing

- provider and widget coverage

### Phase 11 — Production hardening

- validation, security review, docs, and resilience checks

## 23. Final summary

### A. Current project architecture summary

This is a hybrid Flutter app using Riverpod, Supabase, GoRouter, and SQLite. It is not a pure clean architecture, but it has coherent providers, repositories, and feature isolation.

### B. Current Profile architecture summary

The Profile feature is a working but minimal authenticated profile screen which reads a profile from Supabase and allows editing the display name. It is not yet a comprehensive profile system.

### C. Profile maturity score

36/100

### D. What is already working

- auth state and sign-in flow
- profile fetch from Supabase
- profile display and edit name
- sign-out
- loading/error states
- profile route and navigation

### E. What is partially working

- notifications integration
- settings integration
- app-level study data is available elsewhere

### F. What is broken

- client/backend field mismatch
- profile offline support gap
- profile is too shallow for the intended app scope

### G. What is missing

- reliable profile data model
- avatar management
- password/email change flows
- settings/profile separation
- full study stats integration
- strong testing

### H. What should not be rebuilt

- the existing Riverpod auth flow
- the existing profile screen shell
- the existing settings repository and local database layer
- the existing Supabase + SQLite split

### I. Critical architectural risks

- field mismatch between `full_name` and `display_name`
- no local profile snapshot
- profile UI is overloaded with app navigation
- incomplete account-management features

### J. Recommended Profile architecture

Use a canonical profile domain, separate profile settings from app settings, keep Riverpod as state layer, and continue using Supabase and SQLite but formalize the offline sync strategy.

### K. Recommended implementation order

1. canonical schema + profile model alignment
2. state management and cache strategy
3. profile UI restructuring
4. edit flows
5. avatar management
6. settings separation
7. study statistics
8. security and privacy
9. testing and hardening

### L. Questions / uncertainties requiring human decision

- Do you want a more personal account profile, or a broader Bible-study profile with reading/study statistics?
- Should Profile include app settings, or should settings remain a separate top-level area?
- Is the team targeting mobile only or desktop/web in the next architecture iteration?
- Should avatar upload use Supabase Storage or another provider?
- Is a username field required as part of the profile model?

## 24. Verification note

This audit did not modify application source code, database schema, dependencies, Firebase config, or runtime behavior. The only new artifacts created are the audit files under the [profile_audit](.) directory.
