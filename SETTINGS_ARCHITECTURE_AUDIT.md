# Settings Architecture Audit

Audit date: 2026-09-07

Scope: read-only codebase audit of the Settings navigation entry point and every currently reachable or reusable Settings-related surface in the Eden Bible Flutter project. No existing source, schema, configuration, package, or test file was modified for this audit.

Status vocabulary used in this report:

- **Complete**: the user action is wired through the required state, storage/backend, and UI feedback layers.
- **Partial**: executable pieces exist, but at least one important connection or lifecycle is missing.
- **UI only**: the control changes presentation-local state but has no durable or application-wide effect.
- **Placeholder**: the UI communicates a future capability or static/demo data rather than an implemented workflow.
- **Backend ready**: schema or service support exists, but the Settings UI does not use it.
- **Missing**: no meaningful implementation was found.
- **Broken/risky**: the control exists but produces misleading behavior or an incorrect source of truth.

## 1. Executive Summary

Settings is a navigable presentation shell, not yet a functional settings architecture. The Settings button is part of the main `EdenShell` bottom navigation and routes to `/settings`. `SettingsScreen` renders four local state values:

- Theme mode: System, Light, Dark
- Show verse numbers
- Remember last position
- Daily Scripture reminders

All four values are held in `_SettingsScreenState` and changed with `setState`. None is persisted, injected into application state, restored at startup, sent to Supabase, or consumed by the relevant feature. The theme selector does not affect `MaterialApp.router`, which remains hard-coded to `ThemeMode.system`.

The screen also shows static Synchronization and About sections. There are no Settings subpages, dialogs, forms, save/reset actions, authentication checks, profile controls, privacy controls, security controls, language controls, notification scheduling controls, or account-management actions reachable from Settings.

The project already contains useful infrastructure that can be reused:

- `UserDatabaseService` with a generic `user_preferences` SQLite table.
- `EdenAiPreferencesRepository` as a key/value repository pattern.
- Supabase `profiles`, `user_settings`, and `notifications` tables with RLS policies.
- `AuthenticationStateController` and Supabase authentication repository.
- `EdenTheme.light` and `EdenTheme.dark`.
- Riverpod providers and GoRouter route registration.
- A `sync_queue` table for future synchronization work.

The highest-value next step is a single Settings state model plus Riverpod controller/repository backed by `user_preferences`, with an app-level theme provider connected to `EdenApp`. Cloud synchronization, profile editing, notification persistence, and privacy/security actions should follow as separate vertical slices.

## 2. Project Architecture Relevant to Settings

The relevant application flow is:

```text
main.dart
  -> ProviderScope
  -> EdenApp
      -> MaterialApp.router
          -> edenRouter
              -> ShellRoute
                  -> EdenShell
                      -> bottom navigation destination
                          -> /settings
                              -> SettingsScreen
                                  -> local StatefulWidget fields and setState only
```

Relevant architecture:

| Layer | Existing component | Settings relevance | Current connection |
|---|---|---|---|
| App bootstrap | `lib/main.dart`, `main()` | Initializes Supabase when configured and starts Riverpod | Settings does not consume the resulting auth/client state |
| App root | `lib/app/app.dart`, `EdenApp` | Owns `MaterialApp.router`, theme and router | `themeMode` is fixed to `ThemeMode.system` |
| Theme | `lib/app/app_theme.dart`, `EdenTheme` | Provides light/dark `ThemeData` | Settings selection is not connected |
| Routing | `lib/app/router.dart`, `edenRouter` | Registers `/settings` | Connected |
| Navigation shell | `lib/app/navigation/eden_shell.dart`, `EdenShell` | Displays Settings destination and performs navigation | Connected through `context.go` |
| Settings UI | `lib/features/settings/presentation/settings_screen.dart`, `SettingsScreen` | Renders current controls | Local ephemeral state only |
| State management | Riverpod providers under `lib/app/providers/` | Suitable for a Settings controller/provider | No Settings provider/controller exists |
| Local storage | `lib/core/database/user_database_service.dart` | Provides `user_preferences` and `sync_queue` | Settings does not use either |
| Cloud auth | `lib/features/authentication/data/` and `authentication_providers.dart` | Can identify signed-in user and sign out | Settings does not observe auth |
| Supabase data | `supabase/migrations/202609060001_eden_core.sql` | Provides profiles, user settings, notifications, RLS | No Flutter Settings repository uses these tables |

## 3. Settings Entry Point

### Navigation entry

- **File:** `lib/app/navigation/eden_shell.dart`
- **Class:** `EdenShell`
- **Member:** `static const destinations`
- **Destination record:** `(label: 'Settings', icon: Icons.tune_rounded, path: '/settings')`
- **Widget:** `_DestinationButton`
- **Action:** `onTap: () => context.go(destinations[3].path)`
- **Navigation mechanism:** GoRouter, using `go_router` and `context.go`
- **Arguments:** none
- **Role dependence:** none
- **Authentication gate at entry:** none

The Settings button is the fourth destination in the shell. It is rendered as a normal `InkWell` with an icon, label, selected color, and tap callback. The shell does not check authentication before navigating.

### Destination

- **File:** `lib/app/router.dart`
- **Route:** `/settings`
- **Registration:** `GoRoute(path: '/settings, builder: (_, __) => const SettingsScreen())`
- **Destination widget:** `SettingsScreen`
- **Arguments:** none
- **Nested routes:** none
- **Redirects/guards:** none

The shell itself remains visible around the Settings child because `/settings` is registered under the `ShellRoute`.

## 4. Settings Navigation Flow

```text
User taps the bottom-navigation Settings item
  -> EdenShell._DestinationButton.onTap
  -> context.go('/settings')
  -> GoRouter matches ShellRoute child /settings
  -> SettingsScreen() is built
  -> _SettingsScreenState initializes four fields
  -> controls call setState on interaction
  -> screen rebuilds
```

No action continues from Settings to another route. There is no `Navigator`, nested `GoRoute`, dialog, bottom sheet, API call, repository call, or provider notification in the Settings screen.

Other adjacent navigation surfaces, not children of Settings:

```text
EdenShell notification IconButton
  -> context.push('/notifications')
  -> NotificationsScreen

EdenShell Profile destination
  -> context.go('/profile')
  -> ProfileScreen

Authentication screens
  -> /auth/login or /auth/register
```

These are separate shell destinations or top-level routes and should not be counted as Settings subpages.

## 5. Complete Settings Navigation Tree

Only code-discovered items are included:

```text
Settings (/settings)
├── Appearance
│   ├── System theme (RadioListTile)
│   ├── Light theme (RadioListTile)
│   └── Dark theme (RadioListTile)
├── Bible reading
│   ├── Show verse numbers (SwitchListTile)
│   └── Remember last position (SwitchListTile)
├── Notifications
│   └── Daily Scripture reminders (SwitchListTile)
├── Synchronization
│   └── Cloud sync unavailable (static ListTile)
└── About
    └── Eden Bible, Version 0.1.0 (static ListTile)
```

There are no discovered Settings branches for Account, Profile, Password, Privacy, Security, Language, Storage, Help, Support, Terms, Licenses, Data Export, Delete Account, or Developer Options.

## 6. Existing Settings Features

### Appearance

- **UI:** `RadioGroup<ThemeMode>` with three `RadioListTile<ThemeMode>` controls.
- **File:** `lib/features/settings/presentation/settings_screen.dart`
- **Class:** `_SettingsScreenState`
- **Action:** `onChanged` calls `setState(() => _themeMode = value!)`.
- **Destination:** none.
- **Backend:** none.
- **Database/local storage:** none.
- **Authentication dependency:** none.
- **Status:** UI only and misleading.
- **Important defect:** `lib/app/app.dart` always passes `themeMode: ThemeMode.system`, so changing the Settings value cannot change the application theme.

### Show verse numbers

- **UI:** `SwitchListTile`.
- **File:** `lib/features/settings/presentation/settings_screen.dart`
- **State:** `_showVerseNumbers`, default `true`.
- **Action:** local `setState` only.
- **Consumer:** no Bible reader/widget reads this setting.
- **Persistence:** none.
- **Status:** UI only.

### Remember last position

- **UI:** `SwitchListTile`.
- **File:** `lib/features/settings/presentation/settings_screen.dart`
- **State:** `_rememberPosition`, default `true`.
- **Action:** local `setState` only.
- **Related infrastructure:** `UserStudyRepository` and `reading_progress` exist, but no code was found connecting this switch to progress saving/loading behavior.
- **Persistence:** none for the setting itself.
- **Status:** UI only; related backend/local capability is present but disconnected.

### Daily Scripture reminders

- **UI:** `SwitchListTile`.
- **File:** `lib/features/settings/presentation/settings_screen.dart`
- **State:** `_dailyVerseNotifications`, default `false`.
- **Action:** local `setState` only.
- **Notification scheduler:** none found.
- **Notification repository:** none found.
- **Local notification package:** none found in `pubspec.yaml`.
- **Supabase notifications:** table exists, but Settings does not use it.
- **Status:** UI only.

### Synchronization

- **UI:** static `ListTile` with `Cloud sync unavailable`.
- **File:** `lib/features/settings/presentation/settings_screen.dart`
- **Action:** none.
- **Backend:** Supabase can be configured in `main.dart`, and `sync_queue` exists locally, but there is no Settings sync controller or sync service.
- **Status:** placeholder/static disclosure.

### About

- **UI:** static `ListTile` showing `Eden Bible` and `Version 0.1.0`.
- **File:** `lib/features/settings/presentation/settings_screen.dart`
- **Action:** none.
- **Version source:** hard-coded; no package-info or build metadata lookup was found.
- **Status:** partial informational UI.

## 7. Settings Feature Implementation Status

| Feature | UI | State | Persistence | Backend | Status | Evidence |
|---|---|---|---|---|---|---|
| Open Settings | Yes | Router/shell | N/A | N/A | Complete | `eden_shell.dart`, `router.dart` |
| System/light/dark theme | Yes | `setState` only | No | No | UI only / risky | `settings_screen.dart`, `app.dart` |
| Show verse numbers | Yes | `setState` only | No | No | UI only | `settings_screen.dart` |
| Remember last position | Yes | `setState` only | No | No | UI only / backend ready adjacent | `settings_screen.dart`, `user_study_repository.dart` |
| Daily Scripture reminders | Yes | `setState` only | No | No scheduler | UI only | `settings_screen.dart` |
| Cloud sync status | Static | None | `sync_queue` exists | Supabase configured conditionally | Placeholder/backend ready adjacent | `settings_screen.dart`, `user_database_service.dart` |
| About/version | Static | None | No | No | Partial | `settings_screen.dart` |
| Account/profile editing | No | Auth state exists | No Settings path | Profile table exists | Backend ready / UI missing | `profiles` migration, `profile_screen.dart` |
| Password reset/change | No Settings UI | Repository reset method exists | Supabase Auth | Supabase Auth | Backend ready / UI missing | `supabase_authentication_repository.dart` |
| Logout | No Settings UI | Controller method exists | Supabase Auth when configured | Supabase Auth | Backend ready / UI missing | `authentication_providers.dart` |
| Notification inbox | Separate route | In-memory list | No | Notifications table unused | Partial/placeholder | `notifications_screen.dart`, migration |
| Notification badge | Yes | Hard-coded `3` | No | No | Broken/risky | `eden_shell.dart` |
| Application language | No | None | No | No | Missing | No localization setup found |
| Privacy controls | No | None | No | No | Missing | No Settings surface found |
| App lock/biometric | No | None | No | No | Missing | No secure-storage/biometric package found |
| Data export/delete | No | None | No | No | Missing | No implementation found |
| Role-specific Settings | No | None | Profile role exists in SQL | Profile role protected in SQL | Backend ready / UI missing | migration only |

## 8. Settings-Related Files

### Direct Settings and navigation

- `lib/features/settings/presentation/settings_screen.dart` — sole Settings implementation.
- `lib/app/navigation/eden_shell.dart` — bottom navigation, Settings item, notification action, hard-coded badge.
- `lib/app/router.dart` — GoRouter route registration.
- `lib/app/app.dart` — app-level theme mode and router host.
- `lib/app/app_theme.dart` — light/dark theme definitions.

### Authentication/profile

- `lib/app/providers/authentication_providers.dart` — Riverpod auth repository/state controller and sign-out.
- `lib/features/authentication/data/authentication_repository.dart` — auth abstraction and unconfigured implementation.
- `lib/features/authentication/data/supabase_authentication_repository.dart` — Supabase sign-in, registration, password reset, and sign-out.
- `lib/features/authentication/domain/auth_user.dart` — mapped user value object.
- `lib/features/authentication/domain/authentication_state.dart` — authentication state model.
- `lib/features/authentication/presentation/authentication_screen.dart` — login/register/reset-password UI.
- `lib/features/profile/presentation/profile_screen.dart` — separate static profile placeholder.

### Notifications

- `lib/features/notifications/presentation/notifications_screen.dart` — in-memory notification list and read-state interactions.
- `lib/app/navigation/eden_shell.dart` — notification button and hard-coded unread badge.
- `supabase/migrations/202609060001_eden_core.sql` — cloud notifications table and owner policy.

### Local storage and preferences

- `lib/core/database/user_database_service.dart` — versioned SQLite user DB, `user_preferences`, study tables, `sync_queue`, AI tables.
- `lib/features/eden_ai/data/eden_ai_preferences_repository.dart` — reusable key/value preference repository for translation only.
- `lib/app/providers/user_data_providers.dart` — user database and study providers.
- `lib/features/study/data/user_study_repository.dart` — reading progress, bookmarks, highlights, notes, and study context.
- `lib/core/database/eden_database_service.dart` — read-only packaged Bible DB, not Settings storage.

### Cloud schema and configuration

- `supabase/migrations/202609060001_eden_core.sql` — profiles, user settings, notifications, study/AI tables, RLS, profile trigger.
- `lib/core/constants/app_config.dart` — Supabase and gateway build configuration.
- `lib/main.dart` — conditional Supabase initialization.
- `server/src/auth.ts` — gateway JWT authentication, relevant to authenticated cloud actions but not Settings APIs.
- `server/src/persistence.ts` — AI persistence only; no Settings/profile API.
- `server/src/index.ts` — AI gateway and health routes only.

### Tests and documentation

- `test/widget/navigation_test.dart` — verifies shell destinations are visible, but not Settings behavior.
- `test/widget_test.dart` — general app rendering.
- `test/unit/authentication_state_test.dart` — auth state behavior.
- `test/unit/authentication_test.dart` — unconfigured auth behavior.
- `docs/EDEN_FEATURE_STATUS.md` — records Settings as in-memory controls with persistence pending.
- `docs/production_readiness.md` — broader production-readiness context.
- `README.md` — project-level usage and setup context.

## 9. Authentication Integration

Authentication is Supabase-backed when configured and otherwise uses an unconfigured repository.

### Chain

```text
main.dart
  -> AppConfig.hasSupabaseConfig
  -> Supabase.initialize(...)
  -> authenticationRepositoryProvider
  -> SupabaseAuthenticationRepository
  -> AuthenticationStateController
  -> authenticationStateProvider
```

`AuthenticationStateController` exposes `signIn`, `register`, and `signOut`. `SupabaseAuthenticationRepository` also provides `resetPassword`, but the abstraction does not expose that method. The mapped `AuthUser` contains only `email` and optional `displayName`.

Settings does not watch `authenticationStateProvider`, does not conditionally render account/security actions, and does not invoke sign-out. The Settings route remains available regardless of authentication state.

Classification:

- **Auth infrastructure:** complete for the existing login/register/sign-out flows.
- **Settings auth integration:** missing.
- **Account settings:** backend/auth ready but no Settings UI.
- **Password reset:** available from authentication UI, not Settings.
- **Change password:** not implemented as a Settings workflow.

## 10. User/Profile Integration

`lib/features/profile/presentation/profile_screen.dart` is a static profile screen. It displays a generic avatar and generic copy, routes to login, and does not load `AuthUser` or the Supabase `profiles` table.

The Supabase schema defines:

- `profiles.id uuid primary key references auth.users(id)`
- `display_name text`
- `avatar_url text`
- `role text` with `user/admin` check
- `account_status text` defaulting to `active`
- `created_at`, `updated_at`, `last_seen_at` timestamps

The `handle_new_user()` trigger creates a profile row from registration metadata. Profile RLS allows owner access and admin access, with a role-change trigger that prevents unauthorized role changes.

The chain breaks at the client: there is no profile repository/provider/model beyond the small auth user mapping, and no Settings/Profile form that reads or updates profile data.

Classification:

- Profile schema and trigger: **backend ready**.
- Profile display/editing: **partial/placeholder**.
- Settings account integration: **missing**.
- Role visibility: **missing from UI**.

## 11. Database Integration

### Local SQLite database

`lib/core/database/user_database_service.dart` opens `eden_user_data.db` using `sqflite`, currently schema version 3.

Relevant tables:

| Table | Columns | Keys/relations | Potential Settings use | Current connection |
|---|---|---|---|---|
| `user_preferences` | `key TEXT PRIMARY KEY`, `value TEXT NOT NULL`, `updated_at INTEGER NOT NULL` | Key/value primary key | Theme, verse-number, position, reminder, language preferences | Not connected to Settings |
| `reading_progress` | id, book, chapter, verse, last_opened_at | Unique book/chapter | Remember last position | Study repository uses progress, Settings switch does not control it |
| `reading_history` | id, book, chapter, verse, opened_at | No Settings FK | History retention/clear data | Not exposed in Settings |
| `sync_queue` | id, entity_type, entity_id, operation, payload, created_at, retry_count | No remote FK | Offline sync status and retry controls | No sync service/UI connection |
| `bookmarks` | id, book, chapter, verse, created_at | Unique verse | Data export/clear data | Study repository only |
| `highlights` | id, book, chapter, verse, color, timestamps | Unique verse | Data export/clear data | Study repository only |
| `notes` | id, book, chapter, verse, body, timestamps | No explicit unique constraint | Data export/clear data | Study repository only |
| `ai_conversations` | id, title, mode, timestamps, incognito, context summary, sync status | Local AI message FK | AI history controls | Eden AI, not Settings |
| `ai_messages` | id, conversation_id, role, content, status, created_at | FK to local conversation | AI data management | Eden AI, not Settings |

No local `settings` table is needed immediately because `user_preferences` already provides a reusable bounded key/value store. A typed repository/model should sit over it rather than allowing arbitrary string keys throughout the UI.

### Supabase tables

| Table | Important columns | Keys/relations | RLS/security | Settings relevance | UI connected? |
|---|---|---|---|---|---|
| `profiles` | id, display_name, avatar_url, role, account_status, timestamps | id references `auth.users` | Owner/admin policies; role-protection trigger | Profile/account/status/role display | No |
| `user_settings` | user_id, settings JSONB, created_at, updated_at | user_id PK references `auth.users` | `settings_owner`, `user_id = auth.uid()` | Cloud settings sync | No |
| `notifications` | id, user_id, title, message, type, action, is_read, read_at, created_at | user_id references `auth.users` | `notifications_owner` | Notification inbox/read state | No; screen uses in-memory data |
| `sync_queue` local only | See above | Local SQLite | App-local | Offline synchronization | No |

The migration also defines AI/research tables, but they are not Settings storage.

## 12. Local Storage Integration

The project uses SQLite through `sqflite` and `path_provider`; no `SharedPreferences`, Hive, or `FlutterSecureStorage` usage was found.

The best existing local pattern is `EdenAiPreferencesRepository`:

- reads one key from `user_preferences`;
- writes with `ConflictAlgorithm.replace`;
- timestamps the update.

Settings can reuse this pattern through a new typed repository, but this audit does not create it. The repository should define stable keys such as `theme_mode`, `show_verse_numbers`, `remember_position`, `daily_scripture_reminders`, and possibly `locale`.

Current persistence status:

- Settings values: not persisted.
- AI translation preference: persisted locally, outside Settings.
- Reading progress: persisted by study code, independent of the Settings toggle.
- Sync queue: schema exists, no Settings-facing sync lifecycle.
- Secure credentials: not stored by the app; Supabase manages auth session behavior.

## 13. Backend/API Integration

The backend exposes only:

- `GET /health`
- `POST /api/eden-ai/stream`

`server/src/index.ts`, `server/src/auth.ts`, and `server/src/persistence.ts` support authenticated Eden AI requests and AI persistence. No endpoint exists for:

- reading or writing `user_settings`;
- profile read/update;
- notification list/read/read-all;
- notification preference scheduling;
- account deletion;
- privacy export/deletion;
- session management;
- language or theme preferences.

Because Supabase is already initialized in the Flutter client, the simplest first cloud settings implementation would use the Supabase client directly with the existing `user_settings` RLS policy, rather than adding an application server endpoint. A server endpoint is appropriate later if settings updates need privileged workflows, audit logging, or cross-service effects.

## 14. Notification Integration

`lib/features/notifications/presentation/notifications_screen.dart` creates two private in-memory `_EdenNotification` objects. It supports:

- calculating unread count;
- marking an individual item read on tap;
- marking all items read through `Read all`.

No notification repository, provider, Supabase query, local notification scheduling, permission request, or persistence is connected. `EdenShell` displays a hard-coded `Badge(label: Text('3'))`, which is independent of the actual notification list and can be incorrect.

The Settings daily reminder switch therefore has no effect. A production implementation would need to decide whether reminders are:

1. local scheduled notifications, requiring a notification package and permission lifecycle; or
2. server-generated `notifications` rows plus push delivery, requiring a push service and device-token model.

The existing Supabase `notifications` table is suitable for an inbox, not by itself for device scheduling.

## 15. Theme & Appearance Integration

`lib/app/app.dart` sets:

```dart
theme: EdenTheme.light,
darkTheme: EdenTheme.dark,
themeMode: ThemeMode.system,
```

`EdenTheme.light` and `EdenTheme.dark` are valid reusable theme definitions in `lib/app/app_theme.dart`. The Settings screen independently stores a `_themeMode` field but never exposes it to `EdenApp`.

There are no discovered settings for:

- font scale;
- compact/comfortable density;
- high contrast;
- reduced motion;
- color accent;
- accessibility preferences.

Theme mode is the clearest first vertical slice because the UI already exists and the app root already supports all three modes. The missing piece is a persisted, app-level provider consumed by `EdenApp`.

## 16. Language & Localization Integration

No localization architecture was found:

- no `intl` dependency;
- no `supportedLocales` configuration;
- no generated `l10n` files;
- no locale provider;
- no language preference key;
- no language selector in Settings.

The Eden AI translation preference stored by `EdenAiPreferencesRepository` is a Bible translation choice, not UI localization. It should not be described as application language support.

## 17. Privacy & Security Integration

Existing security infrastructure is not exposed as user-facing Settings:

- Supabase RLS policies protect profile, settings, notifications, and study/AI tables.
- `profiles.role` is protected by a database trigger.
- Supabase provider credentials are not placed in Flutter code.
- Eden AI uses authenticated bearer tokens and server-side provider credentials.
- Local user data is stored in the app database.

Missing user controls include:

- privacy policy and terms links;
- AI context/data-use controls at the account level;
- analytics/telemetry opt-out;
- local data clear/export;
- account deletion;
- sign out and sign out all devices;
- session/device management;
- biometric/app lock;
- notification permission management.

A potential privacy boundary issue is that local data tables contain notes, bookmarks, highlights, reading history, AI conversations, and research data, but no Settings workflow explains or manages retention/export/deletion.

## 18. Role-Based Settings

The only discovered roles are the database-constrained `user` and `admin` values in `profiles.role`.

Role behavior currently:

- `profiles.role` defaults to `user`.
- `is_admin()` exists in SQL.
- A trigger blocks unauthorized role changes.
- Some RLS policies grant admins additional read access to conversations, research sessions, and usage.
- No Flutter user model maps the role.
- No Settings or Profile UI changes by role.
- No admin route or admin Settings section was found.

Recommended role behavior:

- Regular users should see personal account, privacy, appearance, notifications, storage, and sync controls.
- Admin-only diagnostics or user-support tools should be separate from personal Settings and guarded by server/RLS authorization, not merely hidden UI.
- Do not expose role editing in client Settings.

Classification: backend authorization ready; role-specific Settings UI missing.

## 19. Existing Reusable Services

| Existing component | File | Purpose | Settings reuse |
|---|---|---|---|
| `UserDatabaseService` | `lib/core/database/user_database_service.dart` | Opens/version-controls local SQLite | Use for local Settings and clear/export operations |
| `EdenAiPreferencesRepository` | `lib/features/eden_ai/data/eden_ai_preferences_repository.dart` | Typed example over `user_preferences` | Extract or imitate its key/value persistence pattern |
| `SupabaseAuthenticationRepository` | `lib/features/authentication/data/supabase_authentication_repository.dart` | Sign-in, register, reset password, sign-out | Reuse for account/security actions |
| `AuthenticationStateController` | `lib/app/providers/authentication_providers.dart` | Riverpod auth state and sign-out | Reuse as the Settings auth source |
| `UserStudyRepository` | `lib/features/study/data/user_study_repository.dart` | Reading progress and personal study data | Use for remember-position semantics and storage summaries |
| `EdenTheme` | `lib/app/app_theme.dart` | Light/dark Material themes | Consume through app-level theme provider |
| `AppConfig` | `lib/core/constants/app_config.dart` | Build-time Supabase/gateway configuration | Show meaningful sync/config status, without exposing secrets |
| `GoRouter` setup | `lib/app/router.dart` | Route registration/navigation | Add Settings subroutes only when a feature warrants a page |

## 20. Existing Reusable Models

- `AuthUser` in `lib/features/authentication/domain/auth_user.dart`: email and display name; extend only if profile data is intentionally loaded.
- `AuthenticationState` in `lib/features/authentication/domain/authentication_state.dart`: authenticated/unauthenticated/error state.
- `BibleLocation`, `ReadingProgress`, and study domain models under `lib/features/study/domain/`: relevant to reading preferences and progress.
- `_EdenNotification` in `lib/features/notifications/presentation/notifications_screen.dart`: private UI-only model; should not be reused as a durable domain model without moving responsibility to a notification data layer.
- Supabase row shapes defined in `202609060001_eden_core.sql`: profiles, user settings, notifications.
- No Settings domain model currently exists.

## 21. Existing Reusable Repositories

| Repository | File | Relevant behavior | Current Settings connection |
|---|---|---|---|
| `AuthenticationRepository` | `lib/features/authentication/data/authentication_repository.dart` | Auth abstraction, sign-in/register/sign-out | No Settings consumer |
| `SupabaseAuthenticationRepository` | `lib/features/authentication/data/supabase_authentication_repository.dart` | Supabase auth and password reset | No Settings consumer |
| `UserStudyRepository` | `lib/features/study/data/user_study_repository.dart` | Progress, bookmarks, highlights, notes | No Settings consumer |
| `EdenAiPreferencesRepository` | `lib/features/eden_ai/data/eden_ai_preferences_repository.dart` | Reads/writes one local preference | Best template for a typed Settings repository |
| No profile repository | N/A | Supabase profile table exists | Must be added for account/profile UI |
| No notification repository | N/A | Supabase notification table exists | Must be added for real inbox/read state |
| No Settings repository | N/A | No abstraction for Settings | Must be added, preferably over existing local table |

## 22. Existing Reusable Providers/Controllers

Existing Riverpod infrastructure:

- `authenticationRepositoryProvider` and `authenticationStateProvider` in `lib/app/providers/authentication_providers.dart`.
- `userDatabaseServiceProvider`, `userStudyRepositoryProvider`, and study providers in `lib/app/providers/user_data_providers.dart`.
- Database providers in `lib/app/providers/database_providers.dart`.
- Eden AI providers in `lib/app/providers/eden_ai_providers.dart`, including an AI-specific translation preference provider.

No Settings provider, controller, async notifier, theme controller, locale provider, notification provider, profile provider, or sync controller was found.

The recommended pattern is a single `SettingsState` plus Riverpod controller that:

1. loads local defaults and persisted values;
2. exposes update methods with typed fields;
3. writes local changes immediately;
4. optionally synchronizes to Supabase for authenticated users;
5. exposes loading/error/sync status to the Settings screen and app root.

## 23. Existing Settings Problems

1. **Theme control is disconnected.** The Settings screen changes a private field while `EdenApp` remains in `ThemeMode.system`.
2. **All Settings changes are lost.** No values survive leaving the screen, rebuilds, or process restarts.
3. **No source of truth exists.** There is no Settings model, provider, repository, or controller.
4. **Bible reading toggles are not consumed.** The reader does not visibly use either switch.
5. **Reminder toggle has no effect.** It does not schedule, persist, request permission, or create notification behavior.
6. **Synchronization text is static.** It does not reflect authentication, Supabase configuration, queue size, errors, or sync status.
7. **The notification badge is fabricated.** `EdenShell` always displays `3` regardless of actual notifications.
8. **Notifications are in memory.** Read state disappears and the cloud table is unused.
9. **Profile and Settings are disconnected.** Profile schema and auth metadata exist, but neither Profile nor Settings loads profile data.
10. **Password reset is not surfaced from Settings.** The repository method exists, but the auth abstraction and Settings UI do not expose it.
11. **No account lifecycle controls exist.** Sign out, delete account, export data, and session management are absent from Settings.
12. **No language/localization architecture exists.** A Bible translation preference is separate from UI language.
13. **No privacy controls exist.** Local study/AI data retention and export are not user-manageable.
14. **No role-aware UI exists.** Database role enforcement does not translate into user-facing account information or guarded admin surfaces.
15. **No Settings-specific tests exist.** Current tests verify destination visibility, not route behavior or persistence.
16. **Hard-coded version text can drift.** About displays `0.1.0` directly rather than reading build metadata.
17. **No loading/error state exists for Settings.** This will matter when local/cloud persistence is introduced.

## 24. Missing Settings Features

### Account and profile

- Authenticated profile display.
- Edit display name.
- Avatar upload/change if product scope supports it.
- Email display/change.
- Password reset/change entry point.
- Account status display.
- Sign out.
- Delete account with confirmation and backend lifecycle.

### Security and privacy

- Privacy policy and terms links.
- AI data/context controls and retention explanation.
- Clear local data.
- Export study data.
- Session/device management.
- Sign out all devices.
- App lock/biometric protection if justified.
- Security notification preferences.

### Appearance/accessibility

- Persisted theme mode.
- Text size/accessibility controls.
- Reduced motion/high-contrast options only if a real product need is established.

### Reading and study

- Persisted verse number setting.
- Persisted remember-position setting connected to reader behavior.
- Default Bible translation, potentially reusing the existing Eden AI translation preference concept but with a clear scope.
- Reading progress/history clear controls.

### Notifications

- Persisted daily reminder preference.
- Notification permission state.
- Reminder time/frequency.
- Real notification inbox backed by a repository.
- Correct unread badge.

### Data and synchronization

- Local storage summary.
- Sync status and last sync time.
- Queue/retry diagnostics.
- Backup/export/import strategy.
- Clear cache versus delete personal data distinction.

### Help and About

- Version/build metadata.
- Help/feedback entry point.
- Terms, privacy, licenses, credits.

## 25. Recommended New Settings Architecture

Use the existing Riverpod and SQLite conventions:

```text
SettingsScreen
  -> settingsProvider
  -> SettingsController / AsyncNotifier
  -> SettingsRepository
       -> UserDatabaseService.user_preferences
       -> optional Supabase user_settings for authenticated sync
  -> SettingsState
       -> EdenApp.themeMode
       -> Bible reader preferences
       -> notification scheduler/repository
       -> sync/profile/privacy surfaces
```

Recommended boundaries:

1. `SettingsState`: typed values, loading status, save error, sync status, and authenticated/cloud availability.
2. `SettingsRepository`: local read/write over `user_preferences`; no UI-specific strings.
3. `SettingsController`: load defaults, update one setting, persist, and coordinate optional cloud sync.
4. `settingsProvider`: app-wide provider, not screen-local state.
5. `ThemeMode` mapping: convert persisted string values to `ThemeMode` with a safe system fallback.
6. `EdenApp`: watch the theme provider and pass the selected `ThemeMode` into `MaterialApp.router`.
7. Feature-specific consumers: reader and reminder services should watch typed settings rather than reading raw keys.
8. Cloud adapter: map the typed settings object to the existing `user_settings.settings` JSONB row; retain local-first behavior when offline.
9. Error handling: preserve local changes even if cloud sync fails and expose retry/sync state.
10. Tests: unit-test repository/controller persistence and widget-test route/control behavior.

Do not add a separate Settings database table unless the existing key/value approach becomes demonstrably insufficient. Do not add a server endpoint merely to proxy Supabase user-owned settings unless a privileged workflow requires it.

## 26. Recommended Features Ranked by Priority

| Feature | Priority | Why it matters | Reuse | New code | DB changes | Backend changes | UI changes | Complexity | Risks |
|---|---|---|---|---|---|---|---|---|---|
| Typed local Settings repository/controller | P0 | Establishes a real source of truth | `UserDatabaseService`, `EdenAiPreferencesRepository`, Riverpod | Settings state/repository/provider | None | None | Wire existing controls/loading/errors | Medium | Key drift or partial writes |
| Connect persisted theme to app root | P0 | Current theme control is misleading | `EdenTheme`, `EdenApp` | App-level provider wiring | Local keys only | None | Existing radio controls become functional | Low | Theme initialization flicker |
| Persist reading preferences and consume them | P1 | Makes visible controls meaningful | `UserStudyRepository`, user DB | Typed reader preference reads | None | None | Existing switches plus reader integration | Medium | Inconsistent defaults across screens |
| Real notification preference and inbox | P1 | Current switch and badge are nonfunctional | Notifications screen, Supabase table, auth | Notification repository/provider/scheduler | Possibly device-token/reminder metadata | Possibly push service | Settings controls and live badge | High | Permissions/platform behavior |
| Account/profile Settings | P1 | Users need to manage identity and sign-out | Auth controller, profiles table/RLS | Profile repository/model/controller | None initially | Supabase direct or endpoint | Profile page/settings section | Medium | RLS and partial profile updates |
| Privacy and local data controls | P1 | Personal notes and AI conversations need user control | `UserDatabaseService`, study repository | Export/clear coordinator and confirmations | Possibly deletion audit metadata | Account deletion/export policy | Privacy/data section | High | Irreversible deletion and sensitive exports |
| Cloud settings synchronization | P1 | Uses existing `user_settings` schema | Supabase client, AppConfig, sync queue | Cloud adapter/conflict policy | Existing table sufficient | None initially | Sync status/retry UI | Medium | Offline conflict resolution |
| Correct notification badge/read persistence | P1 | Removes a visible false signal | Notifications table/repository | Provider and shell integration | Existing schema sufficient | None | Badge and inbox updates | Medium | Auth/offline empty states |
| About/help/legal surface | P2 | Improves trust and supportability | `AppConfig`, app metadata | Metadata/legal link model | None | Optional support endpoint | About subpage/dialogs | Low | Stale legal/version links |
| Language/localization | P2 | Required for multilingual product growth | Riverpod/local DB patterns | `locale` state and ARB/l10n setup | Local preference key | Optional account sync | Language selector | High | Translation coverage and migration |

## 27. Database Changes That May Be Required

### No immediate schema change

The first P0/P1 slice can use the existing local `user_preferences` table and existing Supabase `user_settings` table. Neither should be replaced.

### Possible future local changes

- Add a schema-versioned settings namespace convention rather than columns.
- Add indexes only if data/export queries demonstrate a need.
- Add deletion/export bookkeeping only if product policy requires an audit trail.
- Add notification scheduling metadata only if local scheduling is selected.

### Possible future Supabase changes

- Add a dedicated typed table only if JSONB settings becomes too unstructured for validation/querying; this is not currently necessary.
- Add notification device-token/subscription tables if push notifications are implemented.
- Add profile update audit fields only if required by policy.
- Add deletion/export job state if account lifecycle operations become asynchronous.

Existing security to preserve:

- `profiles` owner/admin RLS and role-protection trigger.
- `settings_owner` policy on `user_settings`.
- `notifications_owner` policy on `notifications`.
- Explicit parent ownership checks on related AI/research rows.

## 28. Backend Changes That May Be Required

Not required for local-first theme and reading preferences.

Potentially required later:

- A profile API only if the client should not access Supabase directly.
- Notification delivery/subscription endpoints for push notifications.
- Account deletion/export orchestration.
- Device/session management endpoints.
- Server-side validation and auditing for settings that affect provider behavior or privacy.
- Sync conflict resolution if multiple clients write the same `user_settings` JSONB document.

The current `server/src/index.ts` is an Eden AI gateway, not a general application API. Extending it for every Settings read/write would increase scope; use Supabase owner-scoped access first where appropriate.

## 29. Packages/Dependencies That May Be Required

No package is required for the first local Settings implementation.

Possible future dependencies, only after product decisions:

- A platform notification package for scheduled local reminders/push permission handling.
- A localization package/tooling if Flutter ARB localization is introduced; Flutter's built-in `gen_l10n` should be evaluated first.
- A secure-storage package only if app lock/session secrets are intentionally stored locally.
- A package-information utility if runtime version/build metadata cannot be supplied through existing build configuration.
- A file/share package for user-controlled data export, subject to platform policy.

Do not add these packages merely because the UI has a placeholder control.

## 30. Implementation Roadmap

### Phase 1: establish truth and persistence

1. Define typed `SettingsState` and stable default values.
2. Add a Settings repository over `user_preferences`.
3. Add a Riverpod provider/controller and load state before rendering controls.
4. Connect `EdenApp.themeMode` to the provider.
5. Persist and test the existing four values.
6. Add loading/error/retry semantics.

### Phase 2: make existing reading/notification controls real

1. Make the reader consume show-verse-numbers.
2. Gate remember-position writes/reads with the setting.
3. Decide local reminder versus server notification product behavior.
4. Add a notification repository/provider and replace in-memory notification data.
5. Replace the hard-coded shell badge with provider-derived unread count.

### Phase 3: account, privacy, and sync

1. Add a profile repository and authenticated profile state.
2. Add profile display/edit and sign-out.
3. Add password reset/change entry points.
4. Add privacy policy, data export, clear-local-data, and account deletion workflows with confirmations.
5. Add optional cloud settings sync over `user_settings` with last-write/conflict policy.

### Phase 4: supportability and expansion

1. Add About/legal/help pages with runtime version/build data.
2. Add localization only with a translation coverage plan.
3. Add accessibility preferences only where platform behavior is implemented.
4. Add admin diagnostics separately and behind server authorization.

## 31. Recommended Settings UI Structure

```text
Settings
├── Appearance
│   ├── Theme: System / Light / Dark
│   ├── Text size (when implemented)
│   └── Accessibility (when implemented)
├── Bible reading
│   ├── Show verse numbers
│   ├── Remember last position
│   └── Default Bible translation
├── Notifications
│   ├── Daily Scripture reminders
│   ├── Reminder schedule
│   └── Notification permission/status
├── Account
│   ├── Profile
│   ├── Email/password
│   ├── Sign out
│   └── Delete account
├── Privacy & security
│   ├── AI and personal study context controls
│   ├── Export data
│   ├── Clear local data
│   └── Sessions/app lock when supported
├── Synchronization
│   ├── Cloud availability
│   ├── Last sync/status
│   └── Retry pending sync
├── Help & support
│   ├── Help
│   ├── Feedback
│   └── Report a problem
└── About
    ├── Version/build
    ├── Terms
    ├── Privacy policy
    └── Licenses/credits
```

Only the first four current controls should be wired initially. New sections should appear only when their underlying workflow exists.

## 32. Risks and Considerations

- **Offline-first behavior:** local values should remain usable when Supabase is unavailable; cloud sync must not block local changes.
- **Conflict resolution:** a JSONB `user_settings` document needs a clear last-write or per-key merge policy.
- **Privacy:** notes, highlights, bookmarks, reading history, and AI data are personal study records; export and deletion need explicit scope.
- **Irreversible actions:** deletion and clear-data actions need confirmation, status, and failure recovery.
- **Authentication lifecycle:** Settings must react to sign-out, expired sessions, and unconfigured builds.
- **Notification permissions:** a preference switch is not equivalent to OS permission or successful scheduling.
- **Theme startup:** async loading can cause a system-theme frame before the persisted theme is loaded; choose a default/loading strategy deliberately.
- **Role security:** admin-only behavior must be server/RLS-enforced, not only hidden in Flutter.
- **Version drift:** hard-coded About version can diverge from `pubspec.yaml` and release metadata.
- **Accessibility:** controls should have labels, state semantics, focus order, and text-scaling validation once they become dynamic.
- **Testing:** every persisted setting needs repository, controller, restart/restore, and widget interaction tests.

## 33. Final Recommendations

1. Treat `SettingsScreen` as a consumer of an app-wide Settings state, not the owner of settings values.
2. Start with the existing SQLite `user_preferences` table; do not add a new local settings table yet.
3. Connect the existing theme radio group to `EdenApp` before adding more appearance controls.
4. Make reading switches affect the Bible reader and progress repository before adding new reading preferences.
5. Replace the in-memory notification screen and hard-coded shell badge with a provider-backed notification repository.
6. Reuse Supabase `user_settings` for optional authenticated cloud sync after local persistence is reliable.
7. Build profile/account controls using the existing Supabase profile trigger/RLS and authentication controller.
8. Add privacy/data controls before expanding AI or synchronization features; personal study data needs visible user control.
9. Keep application language separate from Bible translation preferences.
10. Add Settings-specific unit and widget tests before broadening the Settings tree.

## 34. Files Inspected

The audit directly inspected or searched the following important files and surfaces:

### Direct and app wiring

- `lib/features/settings/presentation/settings_screen.dart`
- `lib/app/navigation/eden_shell.dart`
- `lib/app/router.dart`
- `lib/app/app.dart`
- `lib/app/app_theme.dart`
- `lib/main.dart`
- `lib/core/constants/app_config.dart`

### Auth/profile

- `lib/app/providers/authentication_providers.dart`
- `lib/features/authentication/data/authentication_repository.dart`
- `lib/features/authentication/data/supabase_authentication_repository.dart`
- `lib/features/authentication/domain/auth_user.dart`
- `lib/features/authentication/domain/authentication_state.dart`
- `lib/features/authentication/presentation/authentication_screen.dart`
- `lib/features/profile/presentation/profile_screen.dart`

### Storage/study/preferences

- `lib/core/database/user_database_service.dart`
- `lib/core/database/eden_database_service.dart`
- `lib/app/providers/user_data_providers.dart`
- `lib/app/providers/database_providers.dart`
- `lib/features/study/data/user_study_repository.dart`
- `lib/features/eden_ai/data/eden_ai_preferences_repository.dart`

### Notifications and adjacent features

- `lib/features/notifications/presentation/notifications_screen.dart`
- `lib/features/home/presentation/home_screen.dart`
- `lib/features/home/presentation/widgets/home_widgets.dart`

### Cloud/backend/schema

- `supabase/migrations/202609060001_eden_core.sql`
- `supabase/migrations/202609070002_eden_ai_phase1.sql`
- `server/src/index.ts`
- `server/src/auth.ts`
- `server/src/config.ts`
- `server/src/persistence.ts`
- `server/package.json`
- `pubspec.yaml`

### Tests/docs/search surfaces

- `test/widget/navigation_test.dart`
- `test/widget_test.dart`
- `test/unit/authentication_state_test.dart`
- `test/unit/authentication_test.dart`
- `docs/EDEN_FEATURE_STATUS.md`
- `docs/production_readiness.md`
- `README.md`
- `.env.example`

Approximate audit surface: 35 important files, plus recursive search results across `lib/`, `test/`, `server/`, and `supabase/`. The direct Settings implementation is one Dart file; the rest are adjacent reusable infrastructure or disconnected support.

## What I Recommend We Build Next

### 1. Persisted Settings state and repository

- **Why valuable:** removes the current source-of-truth and data-loss problem.
- **Reuse:** `UserDatabaseService`, `user_preferences`, `EdenAiPreferencesRepository`, Riverpod.
- **New code:** typed Settings model, repository, provider/controller, defaults and error state.
- **Database changes:** none.
- **Backend changes:** none initially.
- **UI changes:** make existing controls watch/update provider state.
- **Complexity:** Medium.
- **Priority:** P0.

### 2. App-wide theme selection

- **Why valuable:** fixes the most misleading current control.
- **Reuse:** `EdenTheme.light`, `EdenTheme.dark`, `EdenApp`.
- **New code:** provider consumption in app root and persisted theme mapping.
- **Database changes:** use existing `user_preferences` key.
- **Backend changes:** none initially.
- **UI changes:** existing radio group becomes functional and shows load/error state.
- **Complexity:** Low.
- **Priority:** P0.

### 3. Functional Bible reading preferences

- **Why valuable:** visible reading controls should affect reading behavior.
- **Reuse:** `UserStudyRepository`, `reading_progress`, Bible reader widgets.
- **New code:** reader preference consumers and controller tests.
- **Database changes:** none.
- **Backend changes:** none.
- **UI changes:** existing switches plus reader behavior.
- **Complexity:** Medium.
- **Priority:** P1.

### 4. Real notification repository and unread state

- **Why valuable:** replaces in-memory notification data and the hard-coded badge.
- **Reuse:** Supabase `notifications` table/RLS, shell notification entry point.
- **New code:** notification model, repository, provider, read/read-all actions.
- **Database changes:** existing table is sufficient for inbox state.
- **Backend changes:** optional push/delivery service later.
- **UI changes:** live badge, loading/error/empty states, Settings preference integration.
- **Complexity:** High.
- **Priority:** P1.

### 5. Daily Scripture reminder workflow

- **Why valuable:** makes the existing reminder switch meaningful.
- **Reuse:** Settings provider and daily verse/home services.
- **New code:** scheduler, permission handling, reminder time/state.
- **Database changes:** possibly local schedule metadata or `user_settings` JSONB.
- **Backend changes:** required only for server push delivery.
- **UI changes:** schedule/permission status and recovery states.
- **Complexity:** High.
- **Priority:** P1.

### 6. Authenticated profile/account Settings

- **Why valuable:** gives signed-in users control over identity and account lifecycle.
- **Reuse:** `AuthenticationStateController`, `SupabaseAuthenticationRepository`, `profiles` table/RLS.
- **New code:** profile repository/model/provider and edit form.
- **Database changes:** existing profile schema is sufficient initially.
- **Backend changes:** direct Supabase access is sufficient; add endpoint only if policy requires it.
- **UI changes:** profile section, display name, email, account status, sign-out.
- **Complexity:** Medium.
- **Priority:** P1.

### 7. Privacy, export, and local-data controls

- **Why valuable:** makes personal notes, study records, and AI history manageable and trustworthy.
- **Reuse:** `UserDatabaseService`, study repository, AI conversation repository, Supabase auth/profile lifecycle.
- **New code:** scoped export/clear coordinator, confirmations, progress/errors.
- **Database changes:** none initially.
- **Backend changes:** account deletion/export orchestration may require backend support.
- **UI changes:** Privacy & Security and Data & Storage sections.
- **Complexity:** High.
- **Priority:** P1.

### 8. Cloud settings synchronization

- **Why valuable:** uses the existing `user_settings` schema and supports multi-device preferences.
- **Reuse:** AppConfig, Supabase client, local `sync_queue` pattern.
- **New code:** cloud adapter, sync status, conflict policy, retry.
- **Database changes:** existing table/RLS sufficient initially.
- **Backend changes:** none initially.
- **UI changes:** meaningful sync status and last-sync/retry actions.
- **Complexity:** Medium.
- **Priority:** P1.

### 9. About, legal, help, and build metadata

- **Why valuable:** improves release transparency and supportability.
- **Reuse:** existing About section, `pubspec.yaml`, AppConfig.
- **New code:** metadata/legal/help model or routes.
- **Database changes:** none.
- **Backend changes:** optional support/feedback endpoint.
- **UI changes:** About and Help subpages/dialogs.
- **Complexity:** Low.
- **Priority:** P2.

### 10. Application localization

- **Why valuable:** enables future language support without confusing UI language with Bible translation.
- **Reuse:** Riverpod and local preference patterns.
- **New code:** ARB/localization setup, locale provider, translated strings.
- **Database changes:** one local preference key; optionally cloud sync.
- **Backend changes:** none initially.
- **UI changes:** language selector and localized Settings labels.
- **Complexity:** High.
- **Priority:** P2.

**Top recommended next feature:** persisted Settings state and repository, immediately followed by connecting the existing theme selector to `EdenApp`.