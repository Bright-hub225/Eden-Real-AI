# EDEN SETTINGS — PRODUCTION IMPLEMENTATION PLAN

Date: 2026-09-07

This document began as a planning document. Phase 1 local Settings foundation is now implemented in the repository without changing the database schema, packages, or routes.

Phase 1 scope note: the SQLite database remains device-wide for study and AI data, but Settings rows now use a device namespace when signed out and an `account:<Supabase user UUID>:` namespace when authenticated. Email addresses are never used as ownership identifiers. Cloud synchronization remains deferred until the broader local-data account lifecycle is defined.

Current implementation note: the Bible reader now consumes `showVerseNumbers` and `rememberLastPosition`; Settings rows are account-namespaced by authenticated Supabase UUID; authenticated profile loading, display-name editing, and sign-out use the existing Supabase/Auth architecture; and the notification inbox and unread badge use authenticated Supabase rows with RLS. Reminder scheduling/permissions, cloud Settings synchronization, broader account-scoped local data, export/import, account deletion, localization, and app lock remain unavailable until their required platform, ownership, or backend contracts exist.

## 1. Executive Summary

Eden Settings currently has a working navigation entry but is not a persistent Settings system. `EdenShell` sends the user to `/settings`, and `SettingsScreen` renders four controls backed only by private `setState` fields:

- Theme mode: System, Light, Dark.
- Show verse numbers.
- Remember last position.
- Daily Scripture reminders.

The screen also contains static Synchronization and About tiles. None of the controls is persisted, restored, app-wide, consumed by a feature, synchronized, or tested as Settings behavior. Theme selection is especially misleading because `EdenApp` always passes `ThemeMode.system` to `MaterialApp.router`.

The repository already supplies the right foundation for a minimal production implementation:

- Riverpod for application state.
- `UserDatabaseService` and a versioned SQLite `user_preferences` table.
- `EdenAiPreferencesRepository` as an existing key/value persistence pattern.
- `EdenTheme.light` and `EdenTheme.dark`.
- Supabase `user_settings` JSONB with owner RLS.
- Supabase `profiles` and `notifications` tables with ownership policies.
- `AuthenticationStateController` and Supabase authentication.
- A local `sync_queue`, although no sync service currently consumes it.

The safest implementation order is:

1. Create a typed Settings model, stable keys, defaults, local repository, and Riverpod controller.
2. Persist the four existing settings and connect the theme to `EdenApp`.
3. Add focused unit/widget tests and account-session isolation before adding more UI.
4. Make Bible reading preferences real.
5. Implement notifications, profile/account, privacy/data, and optional cloud synchronization as separate vertical slices.

Do not add a new local Settings table or a Settings server endpoint for the first phase. Do not expose UI for features until their consumers and persistence behavior exist.

## 2. Current Architecture Audit

### Application and navigation

```text
lib/main.dart
  -> ProviderScope
  -> EdenApp
      -> MaterialApp.router
          -> edenRouter
              -> ShellRoute
                  -> EdenShell
                      -> Settings destination
                          -> context.go('/settings')
                              -> SettingsScreen
```

Verified files:

| Area | File | Current responsibility |
|---|---|---|
| Bootstrap | `lib/main.dart` | Initializes Supabase when configured; starts `ProviderScope` and `EdenApp`. |
| Root app | `lib/app/app.dart` | Builds `MaterialApp.router`; supplies themes and fixed `ThemeMode.system`. |
| Theme | `lib/app/app_theme.dart` | Defines `EdenTheme.light` and `EdenTheme.dark`. |
| Router | `lib/app/router.dart` | Registers `/settings` inside the `ShellRoute`. |
| Shell | `lib/app/navigation/eden_shell.dart` | Renders Settings bottom-navigation item and calls `context.go`. |
| Settings | `lib/features/settings/presentation/settings_screen.dart` | Owns all current Settings state locally. |
| Global state | `lib/app/providers/` | Contains auth, database, study, Bible, and Eden AI providers; no Settings provider. |

### Settings entry point

- **Button:** `_DestinationButton` in `lib/app/navigation/eden_shell.dart`.
- **Destination record:** `(label: 'Settings', icon: Icons.tune_rounded, path: '/settings)`.
- **Action:** `context.go(destinations[3].path)`.
- **Route:** `GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen())` in `lib/app/router.dart`.
- **Arguments:** none.
- **Guard:** none; the route is available whether authenticated or signed out.
- **Navigation technology:** GoRouter `ShellRoute`, not Navigator named routes, auto_route, or a custom route registry.

### Current Settings implementation

`SettingsScreen` is a `StatefulWidget`; `_SettingsScreenState` owns:

```text
ThemeMode _themeMode = ThemeMode.system
bool _showVerseNumbers = true
bool _rememberPosition = true
bool _dailyVerseNotifications = false
```

Radio buttons and switches call `setState`. There is no repository, provider, controller, persistence call, error state, loading state, reset action, or route transition from Settings.

### Current authentication architecture

- `lib/app/providers/authentication_providers.dart` provides `authenticationRepositoryProvider` and `authenticationStateProvider`.
- `AuthenticationStateController` manages sign-in, registration, and sign-out.
- `SupabaseAuthenticationRepository` manages Supabase sign-in, registration, password reset, and sign-out.
- `AuthUser` currently maps email and display name only.
- `lib/features/profile/presentation/profile_screen.dart` is static and does not load the authenticated user or `profiles` row.

Settings does not observe authentication and has no account controls.

### Current database architecture

`UserDatabaseService` opens `eden_user_data.db` with schema version 3. It creates:

- `user_preferences(key, value, updated_at)`.
- `reading_progress`.
- `reading_history`.
- `bookmarks`.
- `highlights`.
- `notes`.
- Research tables.
- `sync_queue`.
- Eden AI conversation/message tables.

`user_preferences` is sufficient for the first typed Settings repository. The existing database is not currently scoped by authenticated user, which is a critical account-switching consideration addressed in the target design.

### Current Supabase architecture

`supabase/migrations/202609060001_eden_core.sql` defines:

- `profiles` with owner/admin RLS and role-protection trigger.
- `user_settings(user_id primary key, settings jsonb, created_at, updated_at)` with `settings_owner` RLS.
- `notifications` with owner RLS.
- Study, research, AI, and usage tables.

No Flutter repository reads or writes `user_settings`, `profiles`, or `notifications`. The current server exposes only `/health` and `/api/eden-ai/stream`; it is not a general Settings API.

### Current theme architecture

`EdenApp` supplies:

```dart
theme: EdenTheme.light,
darkTheme: EdenTheme.dark,
themeMode: ThemeMode.system,
```

The Settings screen's private `_themeMode` cannot affect the app. There is no theme provider.

### Current notification architecture

`NotificationsScreen` owns two private in-memory notifications and changes read state with `setState`. `EdenShell` displays a hard-coded unread badge of `3`. There is no notification provider, repository, scheduler, push integration, permission lifecycle, or persistent read state.

### Current localization and security architecture

No `intl`, `flutter_localizations`, ARB files, generated localization, locale provider, secure storage, biometric package, app lock, or PIN implementation was found. Bible translation preference exists only for Eden AI and is stored separately by `EdenAiPreferencesRepository`.

## 3. Current Settings Audit

| Setting | Current UI | Current state | Persisted? | App-wide? | Backend? | Consumer | Status | Problems |
|---|---|---|---|---|---|---|---|---|
| Theme mode | `RadioGroup<ThemeMode>` with System/Light/Dark | `_themeMode` in `_SettingsScreenState` | No | No | No | None; `EdenApp` remains System | Broken/Risky, UI Only | User selection has no effect and disappears on rebuild/restart. |
| Show verse numbers | `SwitchListTile` | `_showVerseNumbers` | No | No | No | No Bible reader consumer found | UI Only | Control has no observable product behavior. |
| Remember last position | `SwitchListTile` | `_rememberPosition` | No | No | No | `UserStudyRepository` stores progress independently | UI Only / Backend Ready Adjacent | Existing progress is not gated by this setting. |
| Daily Scripture reminders | `SwitchListTile` | `_dailyVerseNotifications` | No | No | No scheduler | None | UI Only | Does not request permission, schedule, cancel, or persist reminders. |
| Synchronization | Static `ListTile` | None | No | Static Supabase wording | `sync_queue` and `user_settings` exist | None | Placeholder / Backend Ready Adjacent | Does not report configuration, auth, queue, last sync, or errors. |
| About/version | Static `ListTile` | None | No | N/A | No | None | Partial | Hard-coded version `0.1.0`; no build metadata, legal links, or support action. |
| Account/profile | No Settings control | Auth state exists elsewhere | No Settings persistence | No | `profiles` exists | Profile screen is separate and static | Backend Ready / UI Missing | No profile repository, edit form, sign-out, or account lifecycle in Settings. |
| Password reset/change | No Settings control | `resetPassword` exists on concrete auth repository | Supabase Auth | No | Supabase Auth | Authentication screen only | Backend Ready / UI Missing | Auth abstraction does not expose reset; no change-password flow. |
| Notification inbox | Separate route | Private in-memory list | No | No | `notifications` table unused | Notifications screen only | Partial / Placeholder | Read state and content are not durable; badge is unrelated. |
| App language | No UI | None | No | No | No | None | Missing | No localization architecture. |
| Privacy/data controls | No UI | None | No | No | No endpoint | None | Missing | Local study and AI data have no user-facing retention/export/delete controls. |
| App lock/biometrics | No UI | None | No | Device-specific | No | None | Missing / P3 | No threat model or secure storage implementation. |

## 4. Problems and Risks

1. The Settings screen owns state that should be application state.
2. There are multiple potential preference concepts without a shared Settings contract: screen-local fields, AI translation preferences, reading progress, and future cloud JSON.
3. The local database is device-wide rather than explicitly account-scoped. Without a logout/account-switch policy, one user's local Settings could appear for another user on the same device.
4. Theme selection is visibly functional but behaviorally inert.
5. Reading switches do not control the Bible reader or progress repository.
6. Daily reminder state does not represent OS permission or scheduling success.
7. Sync UI is static while `sync_queue` has no consumer.
8. Notification data and unread count are disconnected and in memory.
9. `user_settings` is protected by RLS, but no client adapter or conflict policy exists.
10. Profile schema exists but client profile identity is incomplete.
11. No Settings loading, retry, validation, corruption recovery, or rollback behavior exists.
12. No Settings tests verify persistence, restart, authentication transitions, or app-wide effects.
13. Hard-coded strings and version data will make localization and release metadata drift harder.
14. Adding a cloud endpoint prematurely would duplicate Supabase owner-scoped access and increase attack surface.
15. Adding a notification package before deciding local reminders versus push notifications would create platform and permission complexity without a product contract.

## 5. Target Architecture

### Architectural rule

> Every setting has exactly one authoritative runtime state source: the app-wide `SettingsState` exposed by Riverpod. Repositories persist and synchronize that state; UI and feature consumers never read raw SQLite keys or Supabase JSON directly.

Persistence is backing storage, not a competing runtime source. During startup, the controller loads local state into `SettingsState`. During authenticated sync, cloud data is merged according to an explicit policy and then applied to the same state. UI writes go through the controller only.

### Recommended flow

```text
SettingsScreen / EdenApp / feature consumers
                    |
                    v
          settingsProvider (Riverpod)
                    |
                    v
          SettingsController / Notifier
                    |
                    v
          SettingsRepository abstraction
             |                    |
             v                    v
 UserDatabaseService       Optional Supabase adapter
 user_preferences           user_settings JSONB
             |
             v
      optional sync_queue for offline cloud writes
```

### Recommended state primitive

Use a Riverpod `Notifier` or `AsyncNotifier` consistent with the current Riverpod 2.x project. Recommendation:

- `AsyncNotifier<SettingsState>` for initial asynchronous SQLite loading and explicit `AsyncValue` loading/error handling.
- Keep the domain `SettingsState` immutable and separate from `AsyncValue`.
- Avoid adding `StateNotifier` solely because existing auth uses it; use the newer Riverpod primitive for new code unless repository conventions require otherwise.
- If compile compatibility or existing generated-provider conventions make `AsyncNotifier` impractical, use a manually declared `StateNotifierProvider` with an explicit `SettingsLoadStatus`; do not introduce code generation solely for Settings.

### Initialization

1. Start with safe defaults synchronously where possible: System theme, verse numbers on, remember position on, reminders off.
2. Load the persisted local record asynchronously.
3. Validate every stored value before applying it.
4. Expose `loading` until values are known, or render the app with defaults and replace them once loaded; choose one behavior and test it. Prefer a short splash/loading gate at app root to avoid theme flicker.
5. Never block the app on Supabase availability.
6. For authenticated users, schedule a later cloud load/merge after local state is available.

## 6. Settings State Model

Create a typed immutable `SettingsState` in the settings domain. The initial production slice should include only values with a real consumer.

### P0 state properties

| Property | Dart type | Default | Validation | Local key | Scope | Consumer | Mutable | Sensitive |
|---|---|---|---|---|---|---|---|---|
| `themeMode` | `ThemeMode` | `ThemeMode.system` | Only `system`, `light`, `dark`; invalid value falls back to System | `settings.theme_mode` | Account preference, locally cached | `EdenApp` | Yes | No |
| `showVerseNumbers` | `bool` | `true` | Strict boolean decoding; invalid falls back to true | `settings.show_verse_numbers` | Account preference, locally cached | Bible reader verse rendering | Yes | No |
| `rememberLastPosition` | `bool` | `true` | Strict boolean decoding; invalid falls back to true | `settings.remember_last_position` | Account preference, locally cached | Bible reader/progress behavior | Yes | No |
| `dailyScriptureReminders` | `bool` | `false` | Strict boolean decoding; invalid falls back to false | `settings.daily_scripture_reminders` | Device/account preference until scheduler exists | Reminder scheduler, later | Yes | No |

### P1 state properties, only when consumers exist

| Property | Dart type | Default | Validation | Scope | Consumer |
|---|---|---|---|---|---|
| `defaultBibleTranslation` | `String?` | `null` meaning database default | Must be one of discovered local translations | Account preference | Bible reader/search and Eden AI request defaults |
| `readingFontScale` | `double` | `1.0` | Bounded, for example `0.85..1.35`; only add after reader supports it | Device/account decision required | Bible reader |
| `reminderTime` | `TimeOfDay?` or serializable minutes-from-midnight | `null` until reminder product is defined | `0..1439` | Device-specific schedule | Local scheduler |
| `notificationsEnabled` | `bool` | `true` or platform-derived unknown state | Must distinguish preference from OS permission | Account preference | Notification provider/scheduler |
| `cloudSyncEnabled` | `bool` | `true` for authenticated users only if sync is actually supported | Cannot enable when unavailable without clear status | Account preference | Sync coordinator |
| `locale` | `String?` | system locale | Must be in supported locales | Account/device decision | `MaterialApp.locale` |

### State metadata

The state should also expose operational metadata separately from user settings:

- `isLoaded` or `AsyncValue` status.
- `isSaving` for the active write.
- `lastSavedAt` local timestamp.
- `syncStatus`: unavailable, localOnly, pending, syncing, synced, failed.
- `lastSyncedAt`.
- `errorMessage` as a safe user-facing category, not raw database/network details.
- `activeAccountId` or an equivalent session identity used internally to prevent cross-account leakage; do not display raw identifiers unnecessarily.

Operational metadata is not itself user preference data and should not be serialized into the settings JSON document unless required for sync diagnostics.

### Serialization

Use stable strings for enum values and JSON booleans for cloud storage:

```json
{
  "schema_version": 1,
  "theme_mode": "system",
  "show_verse_numbers": true,
  "remember_last_position": true,
  "daily_scripture_reminders": false
}
```

SQLite key/value rows may store one JSON scalar per key or one namespaced JSON document. Prefer one row per stable key initially because it matches the existing repository pattern and permits independent updates. The cloud document should be one validated JSON object.

## 7. Settings Catalog

### P0: implement now

| Area | Setting | Why Eden needs it | Source of truth | Persistence | Consumer | Priority |
|---|---|---|---|---|---|---|
| Appearance | Theme mode | Existing UI promises a behavior users expect | `SettingsState.themeMode` | Local SQLite; cloud later | `EdenApp` | P0 |
| Bible & Reading | Show verse numbers | Existing control must affect Bible reading | `SettingsState.showVerseNumbers` | Local SQLite; cloud later | Reader verse widgets | P0 |
| Bible & Reading | Remember last position | Existing control must gate progress restoration/writes | `SettingsState.rememberLastPosition` | Local SQLite; cloud later | Reader and `UserStudyRepository` integration | P0 |
| Notifications | Daily Scripture reminders | Existing control must not remain fake | `SettingsState.dailyScriptureReminders` only after scheduler exists; otherwise hide/disable | Local SQLite; device scheduler later | Reminder coordinator | P0 foundation, P1 behavior |
| About | App/version | Trust and support | Build metadata, read-only | None | About UI | P0 minimal |

### P1: implement next

| Area | Feature | Source/persistence | Consumer | Why |
|---|---|---|---|---|
| Account | Authenticated email/display name | Auth/profile repository state | Account/profile UI | Users need to know which account owns cloud data. |
| Account | Display name editing | Profile state; Supabase `profiles` | Profile UI | Existing profile schema supports it. |
| Account | Sign out | Authentication controller | Account actions | Existing method exists and must be discoverable. |
| Account | Password reset/change entry | Supabase Auth | Account UI | Existing reset capability exists, but is not a Settings flow. |
| Privacy/Data | Clear local data by category | Local database service/repositories | Data & Privacy UI | Personal study and AI data need user control. |
| Sync | Cloud settings sync | SettingsState plus `user_settings` | Sync status UI | Existing schema is ready. |
| Notifications | Persistent inbox/read state | Notification provider/repository plus `notifications` | Notifications screen and badge | Removes fake in-memory behavior. |
| Reading | Default Bible translation | Existing translation discovery/preferences pattern | Bible reader/search/Eden AI | Keep Bible translation distinct from UI language. |

### P2: future enhancement

- Local daily reminder scheduling after package/platform decision.
- Push notification subscriptions and device tokens.
- Data export/import with a documented format.
- About/legal/help routes and dynamic build metadata.
- Application localization after string extraction and supported-locale commitment.
- Notification schedule, quiet hours, and categories after the delivery model exists.
- Profile avatar upload if storage policy and UX justify it.
- Sync diagnostics and retry UI after sync queue has a real coordinator.

### P3: do not implement yet

- Biometric app lock or PIN without a defined threat model, secure storage, lock lifecycle, and recovery policy.
- Admin Settings inside personal Settings.
- Arbitrary font, density, accent, auto-scroll, and reading behavior switches without implemented consumers.
- A generic Settings API server when direct RLS-protected Supabase access is sufficient.
- Full backup/restore before a stable export schema and conflict policy exist.
- AI provider/model/API-key controls in the client. Provider secrets must remain server-side.

## 8. Data Ownership Matrix

| Setting/data | SQLite | Supabase | Device-specific | Account-specific | Sensitive | Authoritative runtime source | Notes |
|---|---|---|---|---|---|---|---|
| Theme mode | Cached | Optional sync | Usually yes | Usually yes | No | `SettingsState` | Decide product policy; device-specific is safer if users expect different devices to differ. |
| Show verse numbers | Cached | Optional sync | Could be device-specific | Could be account-specific | No | `SettingsState` | Start local-only or account preference; do not silently mix scopes. |
| Remember last position | Reading/progress local data | Existing study sync future | Device/account | Account if cloud study sync | Personal study metadata | `SettingsState` plus progress repository | The preference and progress records have separate ownership. |
| Daily reminder enabled | Cached | Optional preference | Yes for OS scheduling | Optional account preference | No | `SettingsState` plus scheduler status | OS permission is separate derived state. |
| Reminder time/timezone | Cached | Optional | Yes | Optional | No | `SettingsState` plus scheduler | Store timezone/zone identifier if scheduling is implemented. |
| Bible translation | Cached | Optional | No | Account preference | No | `SettingsState` | Must be validated against actual database translations. |
| App locale | Cached | Optional | Policy decision | Policy decision | No | `SettingsState` | App language is not Bible translation. |
| Notification read state | Optional cache | Yes, `notifications` | No | Yes | Potentially personal | Notification provider | Must be user-owned by RLS. |
| Profile display name | Cache only if needed | Yes, `profiles` | No | Yes | Personal | Profile provider | Auth email remains Auth data. |
| Cloud sync enabled | Cached | Optional | No | Yes | No | `SettingsState` | Cannot promise sync until coordinator exists. |
| App lock enabled | Secure storage/Keychain if implemented | No by default | Yes | No | Security-sensitive | Security controller | Never store lock secrets in ordinary SQLite or cloud JSON. |
| Biometric preference | Secure/device API | No by default | Yes | No | Security-sensitive | Security controller | Biometric availability is derived, not a preference. |
| AI context consent | Cached | Optional | Account-specific if sync desired | Yes | Privacy-sensitive | `SettingsState` and Eden AI policy | Existing Eden AI per-request consent remains feature-level; do not remove it. |
| AI conversation content | SQLite/cloud AI tables | Yes when persisted | No | Yes | Sensitive | Eden AI repositories | Main Settings may offer delete/retention actions, not provider credentials. |

### Scope rule

Until account-scoped local storage is implemented, cloud synchronization must not be enabled as if the local database were safely multi-account. The first local Settings slice must either:

- clear account-scoped settings on logout and reload defaults on login; or
- namespace local preference keys by stable authenticated user ID while retaining a device-default namespace for signed-out use.

The second option preserves offline behavior but requires careful key construction and migration. Never use email as an ownership key.

## 9. SQLite Architecture

### Existing table

`user_preferences(key TEXT PRIMARY KEY, value TEXT NOT NULL, updated_at INTEGER NOT NULL)` is sufficient for the first implementation. Do not create a new `settings` table now.

### Stable key convention

Use a single namespace:

```text
settings.theme_mode
settings.show_verse_numbers
settings.remember_last_position
settings.daily_scripture_reminders
settings.default_bible_translation
settings.locale
settings.cloud_sync_enabled
```

If account namespacing is chosen, keep the logical key stable and add the account namespace in repository query construction, not in UI code. For example, the repository may use an internal key prefix such as `account:<uuid>:settings.theme_mode`; define and test this convention centrally.

### Repository responsibilities

The local adapter must:

- read all known keys in one bounded operation;
- decode and validate values;
- return defaults for missing or malformed values;
- write one setting using replace/upsert semantics;
- write a batch in a SQLite transaction;
- reset one setting to default by deleting its row or writing the default consistently;
- reset all Settings keys without deleting notes, bookmarks, highlights, AI data, or reading progress unless explicitly requested by a separate destructive action;
- expose safe categorized errors;
- avoid logging values that may be privacy-sensitive.

### Migration strategy

Current schema version 3 already creates `user_preferences`; no schema migration is needed for the first four keys. Add a migration only if account namespacing requires a data transformation or if the schema gains explicit metadata. Do not bump the SQLite version merely to add logical key constants.

If a future migration is needed:

1. Increase `UserDatabaseService.version`.
2. Add an idempotent `onUpgrade` step.
3. Preserve existing rows.
4. Add a repository migration from legacy unscoped keys to the selected namespace.
5. Test upgrade from every supported prior version.

### Corruption recovery

For invalid enum, boolean, timestamp, or JSON values:

- log a redacted diagnostic with key and failure category;
- use the documented default;
- do not crash app startup;
- optionally rewrite the default after successful load;
- expose a non-blocking Settings warning only if user action is needed.

## 10. Supabase Architecture

### Existing table sufficiency

`user_settings` is sufficient for cloud-synchronized preferences:

```text
user_id uuid primary key references auth.users(id) on delete cascade
settings jsonb not null default '{}'
created_at timestamptz not null default now()
updated_at timestamptz not null default now()
```

The existing `settings_owner` policy enforces `user_id = auth.uid()` for reads/writes. The Flutter client can use the authenticated Supabase client directly; the Eden AI server does not need a Settings endpoint for ordinary user-owned settings.

### Cloud document contract

Use a validated versioned document:

```json
{
  "schema_version": 1,
  "updated_at": "2026-09-07T00:00:00Z",
  "values": {
    "theme_mode": "system",
    "show_verse_numbers": true,
    "remember_last_position": true,
    "daily_scripture_reminders": false
  }
}
```

Do not trust arbitrary keys from the cloud. The adapter must allow-list known settings, validate types/ranges, ignore unknown future keys safely, and bound document size.

### Upsert and ownership

- Read with the current authenticated client; never use the service-role key in Flutter.
- Upsert only the current user's `user_id` and validated settings document.
- Preserve RLS and do not add a policy that allows arbitrary user IDs.
- Do not expose service-role credentials or provider secrets in build-time Flutter defines.
- Treat missing row as defaults, then create it on first successful sync.

### Conflict policy

For P1, use per-document last-write-wins only if the document includes a server/client update timestamp and the product accepts it. Prefer per-key timestamps if multiple devices are expected to edit settings independently. The minimum safe plan is:

1. Keep local changes immediately.
2. Record a local mutation timestamp and sync status.
3. On reconnect, fetch cloud values.
4. Merge known keys by per-key last-modified timestamp if available; otherwise use a documented whole-document last-write rule.
5. Upload the merged validated document.
6. Never replace local settings with a failed or malformed cloud response.

A schema migration is not required for the existing table unless per-key timestamps or device revision metadata are added to the JSON contract.

## 11. Offline-First Strategy

### Startup

- Load local Settings before attempting cloud work.
- Use safe defaults if SQLite is unavailable.
- Do not make Settings unusable because Supabase is unconfigured or offline.
- Render cloud status separately from preference values.

### Local changes

- Update `SettingsState` optimistically.
- Persist locally immediately.
- If local write fails, roll back to the last confirmed state and show a retryable error.
- Do not call Supabase for each keystroke or rapidly repeated control event; debounce only where controls generate frequent changes.

### Cloud changes

- Cloud sync is optional and only active for authenticated users with configured Supabase.
- Queue a bounded settings sync mutation if offline.
- Reuse `sync_queue` only after defining an entity type, stable payload, retry count, and ownership/session policy. Do not insert settings rows into the queue without a coordinator that can process them.
- Retry with bounded exponential backoff and a maximum retry policy.
- Show `Local only`, `Pending`, `Synced`, or `Sync failed`; never claim sync from mere Supabase configuration.

### Logout/login/account switching

- On logout, cancel pending cloud operations, clear the active account identity from the Settings controller, and prevent late writes from applying to the next session.
- On login, load the new user's settings namespace or cloud row; never reuse the prior user's in-memory state without an account identity match.
- Signed-out defaults may be stored in a device namespace, but they must not be treated as the authenticated user's cloud settings.
- If the current local database remains device-wide, explicitly clear or namespace account-specific local rows before enabling multi-account sync.

## 12. Theme Architecture

Required flow:

```text
SettingsScreen
    -> settingsProvider
        -> SettingsState.themeMode
            -> EdenApp watches provider
                -> MaterialApp.router(themeMode: state.themeMode)
```

### Startup behavior

- Default to `ThemeMode.system`.
- Load the persisted value before or during app-root initialization.
- If the stored value is invalid, use System and optionally repair the stored value.
- Do not show a misleading selected radio option before the provider has loaded; either show a short loading state or mark the initial state as the documented default.

### Runtime behavior

- Updating the controller immediately changes `MaterialApp.router`.
- `ThemeMode.system` continues to respond to Android system brightness changes through Flutter.
- Light and Dark remain independent of system brightness.
- Settings controls should use `select`/fine-grained provider watching where practical so unrelated changes do not rebuild the entire screen.

### Authentication behavior

Theme may be device-local or account preference. Choose one product policy before implementation. Recommended first release: device-local, because theme is personal to a device and does not need cloud sync. If account sync is later required, document that a login can change it and test that transition.

## 13. Bible Reading Integration

### Show verse numbers

The Settings controller should be the only source of this preference. The Bible reader and any verse renderer should watch the setting and omit or display verse-number labels accordingly. Do not duplicate a reader-local boolean.

Before implementation, inspect the exact verse rendering widget and add the smallest consumer at that boundary. If verse numbers are structurally required for citation/navigation, hide only the visual label, not the underlying verse identity.

### Remember last position

`UserStudyRepository` already stores `reading_progress`; the preference should control behavior:

- Enabled: save and restore the most recent permitted location.
- Disabled: do not restore a prior position automatically; decide whether saving should also stop, and document the choice. Recommended: do not write new automatic progress while disabled, but retain existing progress until the user explicitly clears it.
- Existing explicit bookmarks/highlights/notes are independent and must not be deleted by this setting.

Add tests at the reader/progress boundary rather than testing only the switch.

### Bible translation

Keep `defaultBibleTranslation` separate from application locale. Discover values from the actual Bible database using the existing translation discovery. Store `null` for database default and validate selected values against currently available translations. Eden AI's `eden_ai_translation` preference should either be deliberately mapped into this shared concept or remain feature-specific with clear UI labeling; do not silently create two competing translation defaults.

## 14. Notification Architecture

The current reminder switch cannot become production-ready until a delivery model is selected.

### Local reminders

Would require:

- A minimal platform notification dependency.
- Runtime permission handling on Android versions that require it.
- Notification channel configuration.
- Stable notification IDs.
- Scheduling and cancellation APIs.
- Timezone-aware rescheduling.
- Permission-denied and scheduling-failure state.
- Logout/account-switch cleanup if reminders are account-specific.

The preference is not equivalent to permission. Model both:

```text
remindersEnabled: user preference
permissionStatus: derived platform state
scheduleStatus: derived scheduler state
```

Enabling reminders should request permission, schedule only after permission is granted, and revert or clearly report failure if scheduling fails. Disabling must cancel the schedule.

### Push/inbox notifications

The existing `notifications` table is suitable for an authenticated inbox and read state, not local device scheduling. A push implementation would additionally need device-token/subscription storage, lifecycle handling, logout cleanup, and a server delivery mechanism. Do not claim push support from the table alone.

### Unread count

Replace the hard-coded `Badge(label: Text('3'))` only after a notification provider exists. The shell should watch a bounded unread-count provider. Signed-out, offline, loading, and error states need explicit behavior; a stale count must be labeled or omitted rather than fabricated.

### Package recommendation

Do not add a notification package in the foundation phase. Select the smallest maintained package only after deciding local scheduling versus push. Review Android permission/channel behavior and test on supported Android versions.

## 15. Account/Profile Architecture

Keep three domains separate:

1. **Authentication data:** Supabase Auth identity, email, session, password operations.
2. **Profile data:** `profiles` row, display name, avatar URL, role, account status.
3. **Application preferences:** typed SettingsState and user settings.

Recommended future flow:

```text
Settings account UI
  -> profile/auth providers
  -> Supabase Auth or profiles repository
  -> owner-scoped RLS
```

### Account features

- Display authenticated email read-only from Auth.
- Load display name and account status from `profiles` through a profile repository.
- Update only allowed profile fields; never expose role editing.
- Use the existing auth controller for sign-out.
- Expose password reset/change through an explicit auth abstraction method; never handle raw passwords in Settings state or logs.
- Treat delete account as a separate confirmed workflow. The current client and server have no complete account deletion contract; do not implement a client-only delete that leaves cloud rows or Auth identity behind.

### Session expiration

If a Supabase request returns an expired-session error, invalidate cloud/profile state, retain safe local preferences, and route/authenticate according to existing auth behavior. Do not clear another user's local state or apply late async responses after account changes.

## 16. Eden AI Integration

Eden AI should consume shared Settings only for settings that are genuinely cross-feature:

- Bible translation preference, if product policy makes it global.
- App language/locale, once localization exists.
- AI privacy/context consent, if an account-level policy is introduced.

Keep Eden AI-specific controls feature-local when they only affect AI:

- Mode selection.
- Per-request notes/bookmarks/highlights consent.
- Incognito per conversation.
- Conversation history actions.
- AI gateway configuration and provider/model secrets, which remain server-side.

Do not move Eden AI's per-request consent boundary into a broad Settings toggle without preserving explicit user control. A global preference may define a default, but a request-level opt-in/out must remain visible for personal context.

The existing `EdenAiPreferencesRepository` is a persistence pattern, not automatically the global Settings repository. Decide whether translation should be migrated to the shared Settings key with a backward-compatible read of `eden_ai_translation`.

## 17. Privacy & Security

### Existing protections to preserve

- Supabase RLS on `profiles`, `user_settings`, and `notifications`.
- Profile role-change trigger and admin function.
- No provider/service-role secrets in Flutter.
- Supabase bearer-token authentication for Eden AI.
- Local-first storage boundaries.

### Settings privacy design

- Do not log settings JSON, notes, AI context, tokens, email addresses, or passwords.
- Treat AI context permissions and retention as privacy-sensitive, even if the boolean itself is not secret.
- Do not synchronize device security settings such as app lock or biometric preference by default.
- Do not put secrets, refresh tokens, PINs, or biometric material in `user_preferences` or `user_settings`.
- Use the authenticated Supabase client for user-owned rows; never use service-role credentials in Flutter.

### App lock/biometrics decision

Defer to P3 until a threat model is approved. If implemented later:

- Add a platform security package only after defining supported Android versions and failure behavior.
- Store only a non-secret preference in ordinary Settings; store lock material/keys in Android Keystore-backed secure storage.
- Decide behavior after reinstall, logout, failed biometric attempts, device lockout, and account switching.
- Keep app lock device-specific and never sync the secret or unlock token.
- Test background/resume, cold start, task switcher, and notification deep links.

A toggle alone does not provide security.

## 18. Data & Storage

### Clear cache

Define cache separately from user content. It may include derived search caches or temporary files, but must not delete notes, bookmarks, highlights, progress, or AI conversations unless explicitly selected.

### Reset preferences

Reset only known Settings keys to defaults. Require confirmation, show the affected categories, preserve data content, and make the action recoverable where possible.

### Clear local data

Require a destructive confirmation and explain exact scope:

- local preferences;
- reading history/progress;
- bookmarks/highlights/notes;
- local AI conversations/messages;
- sync queue;
- cached files.

Do not combine this with cloud deletion unless the user explicitly chooses both.

### Export/import

Defer until a stable versioned export schema exists. Export should be user-initiated, bounded, and redacted of secrets. Import must validate schema/version, use a transaction or staged replacement, reject malformed data, and provide rollback.

### Account deletion

Requires coordinated Auth deletion, profile/settings/notifications deletion through database cascade or a trusted server workflow, local cleanup, session termination, and failure recovery. The current project is not ready to claim this feature.

## 19. Localization

No localization architecture currently exists. Future implementation should use Flutter localization tooling with:

- `flutter_localizations` and generated ARB resources, if selected after package review.
- A locale provider consumed by `MaterialApp.locale`.
- Supported-locale allow-list and system-locale fallback.
- Persisted locale preference using the Settings repository.
- Translated Settings labels and error messages.
- Tests for fallback and text expansion.

Keep these concepts distinct:

- **App language:** UI labels and messages.
- **Bible translation:** Scripture text source such as a database translation.
- **Bible language:** language metadata of a Bible edition, if the database supports it.

Do not route Bible content through UI localization.

## 20. Navigation Architecture

### First phase

Keep a single `/settings` route while only the current controls and a small number of real account/data actions exist. Use dialogs for confirmation and small selection changes.

### Later subpages

Add nested GoRouter routes only when a section has enough content or lifecycle complexity to justify a page:

```text
/settings
/settings/account
/settings/appearance
/settings/bible
/settings/notifications
/settings/ai
/settings/sync
/settings/data
/settings/privacy
/settings/language
/settings/help
/settings/about
```

Recommended initial routes: `/settings` and, later, `/settings/account`, `/settings/notifications`, `/settings/data`, and `/settings/about`. Do not register empty routes.

### Back navigation

Use GoRouter child routes or `context.push` from `/settings`; Android back should pop to Settings and then return to the prior shell location. Avoid replacing the shell route for subpages. Destructive dialogs should use `showDialog` and return a result; do not mutate state before confirmation.

## 21. UI/UX Architecture

### Foundation screen

- Keep the current section-based structure and visual identity.
- Replace local fields with provider-selected state.
- Show a loading state only while initial settings are unknown.
- Show an inline retryable error if persistence fails.
- Provide a reset-preferences action only after reset behavior exists.
- Do not display synchronization claims that the implementation cannot verify.

### Controls

- Radio group for theme mode.
- Switches for true binary preferences.
- Dropdown/menu for finite translation or locale options.
- Time picker only when scheduling exists.
- Dialogs for destructive actions.
- List tiles with trailing state/subtitle for derived statuses.

### Accessibility

- Every control needs a semantic label, current value/state, and actionable hint where needed.
- Preserve logical focus order: section heading, control label, value, action.
- Use Material controls with minimum touch targets.
- Support text scaling without clipped labels.
- Announce save errors and sync failures through visible semantics, not token-like repeated announcements.
- Ensure disabled controls explain why they are unavailable.
- Test dark theme, keyboard navigation where applicable, and screen-reader semantics.

### Responsive behavior

The current `ListView` is adequate for phones. For tablets/large screens, constrain content width with a centered max-width rather than changing behavior. Do not add decorative panels that obscure settings hierarchy.

## 22. Error Handling

| Failure | User-facing behavior | Recovery | Logging |
|---|---|---|---|
| SQLite open/read failure | Use safe defaults and show retryable Settings warning | Retry load; keep app usable | Redacted category and operation |
| SQLite write failure | Roll back optimistic value; show `Could not save setting` | Retry update | Key name/category only |
| Invalid stored value | Use default; optionally repair | No blocking error unless repeated | Key and validation category |
| Supabase unavailable | Keep local value; show Local only/Pending | Retry when online or manual sync | Status, latency, no content |
| Expired auth session | Keep local preferences; invalidate cloud state | Existing auth reauthentication flow | Auth error category only |
| Malformed cloud JSON | Ignore cloud document; retain local state | Report sync failure and retry | Schema/version category |
| Sync conflict | Apply documented merge rule and show last-sync state | Manual retry if unresolved | Revision metadata only |
| Notification permission denied | Keep preference distinct from permission; explain OS setting | Link/open permission settings where supported | Permission result |
| Notification scheduling failure | Report schedule unavailable; do not claim enabled | Retry after permission/timezone changes | Scheduler category |
| Profile update failure | Keep old profile state; show retry | Retry or reauthenticate | Field category, not values |
| Destructive action failure | Do not claim deletion; preserve remaining state | Retry or support path | Operation status |

Never display stack traces, provider secrets, service-role keys, raw SQL, raw Supabase responses, or passwords.

## 23. Performance

- Load known Settings keys in one bounded database operation.
- Avoid repeated table metadata discovery for Settings; the key schema is known.
- Keep cloud sync off the critical app startup path.
- Use provider selectors so changing one setting does not rebuild every feature.
- Debounce only high-frequency controls; simple switches can persist once per change.
- Do not schedule notifications on every widget build; react to controller transitions.
- Keep sync payloads small and allow-listed.
- Bound retry queues and prevent duplicate settings mutations.
- Cache available Bible translations through the existing Bible repository where appropriate; do not mix discovery with Settings initialization unnecessarily.
- Avoid adding a general-purpose cache before measuring.

## 24. Testing Strategy

### Unit tests

Create focused tests for:

- Default `SettingsState` values.
- Theme enum serialization/deserialization.
- Strict boolean and bounded numeric validation.
- Missing-key defaults.
- Malformed-value recovery.
- Local repository read/write/upsert/reset.
- Batch writes using a transaction.
- Account namespace isolation if implemented.
- Cloud JSON allow-list and schema version handling.
- Unknown cloud key tolerance.
- Local-first behavior when cloud fails.
- Optimistic update rollback.
- Reset-one and reset-all semantics.
- Logout/login state clearing and stale-response rejection.
- Migration from legacy `eden_ai_translation` if it is mapped into global translation.

### Widget tests

Cover:

- `/settings` opens from the shell.
- Loading state and loaded defaults.
- Theme radio selection invokes controller and changes app theme.
- Each existing switch invokes the correct setting update.
- Persistence errors show safe retry UI.
- Invalid stored values display valid defaults.
- Reset confirmation and cancellation.
- Disabled/unavailable sync states have accessible explanations.
- Text scaling and dark theme layout.
- Screen-reader labels for all controls.

### Integration tests

Cover:

- Settings to SQLite and restoration after provider/app restart.
- Settings to `EdenApp.themeMode`.
- Settings to Bible reader verse-number rendering.
- Settings to reading-progress restore/write behavior.
- Authenticated Supabase `user_settings` read/upsert under RLS.
- Offline update followed by reconnect/sync.
- Sync conflict policy.
- Logout then another-user login with no settings leakage.
- Notification preference to scheduler once a package is selected.
- Notification repository to unread badge.
- Profile read/update and sign-out.

### Regression tests

Run existing tests for authentication, navigation, Bible reading/search/explorer, bookmarks, highlights, notes, Eden AI, database models, and notifications after each major phase.

## 25. File-by-File Implementation Plan

This is the proposed change list for a future coding agent. It is not an instruction to edit these files during this audit.

| Path | Action | Responsibility |
|---|---|---|
| `lib/features/settings/domain/settings_state.dart` | Create | Immutable typed values, defaults, copy/update, serialization-safe domain types. |
| `lib/features/settings/domain/settings_keys.dart` | Create | Stable local/cloud key constants and schema version. |
| `lib/features/settings/data/settings_repository.dart` | Create | Repository abstraction and local-first persistence contract. |
| `lib/features/settings/data/local_settings_repository.dart` | Create | SQLite `user_preferences` adapter, validation, batch transaction, reset, account namespace policy. |
| `lib/features/settings/data/cloud_settings_repository.dart` | Create later | Supabase `user_settings` adapter using current authenticated client, allow-list, RLS-safe upsert. |
| `lib/features/settings/application/settings_controller.dart` | Create | `AsyncNotifier`/`Notifier` orchestration, optimistic updates, rollback, sync status, account transitions. |
| `lib/app/providers/settings_providers.dart` | Create | App-wide settings provider and repository wiring; keep provider composition near existing app providers. |
| `lib/features/settings/presentation/settings_screen.dart` | Modify | Consume provider state; remove private setting fields; preserve current layout and controls; add loading/error semantics. |
| `lib/app/app.dart` | Modify | Watch the settings provider and pass `state.themeMode` to `MaterialApp.router`; define startup fallback. |
| `lib/features/bible/presentation/bible_reader_screen.dart` | Modify later | Consume `showVerseNumbers` and `rememberLastPosition` at the actual rendering/progress boundaries. |
| Exact Bible verse rendering widget discovered during implementation | Modify later | Hide visual verse labels without removing verse identity/navigation. |
| `lib/features/study/data/user_study_repository.dart` | Modify later | Add explicit preference-aware progress behavior only after contract is tested. |
| `lib/core/database/user_database_service.dart` | Leave unchanged initially | Existing schema already contains `user_preferences`; modify only for a tested namespace/migration requirement. |
| `lib/features/eden_ai/data/eden_ai_preferences_repository.dart` | Modify later or leave | Migrate translation key only after deciding whether translation is global; preserve backward-compatible reads. |
| `lib/app/navigation/eden_shell.dart` | Modify later | Replace hard-coded notification badge only when notification provider exists. |
| `lib/features/notifications/domain/notification.dart` | Create later | Public durable notification model; replace private screen model. |
| `lib/features/notifications/data/notification_repository.dart` | Create later | Supabase/local notification reads, mark-read, mark-all, safe ownership behavior. |
| `lib/features/notifications/application/notification_provider.dart` | Create later | Notification list/unread state and refresh lifecycle. |
| `lib/features/notifications/presentation/notifications_screen.dart` | Modify later | Consume provider, add loading/error/empty states, persist reads. |
| `lib/features/profile/domain/profile.dart` | Create later | Typed profile model excluding unsafe role mutation. |
| `lib/features/profile/data/profile_repository.dart` | Create later | Owner-scoped profile read/update through Supabase client. |
| `lib/features/profile/application/profile_provider.dart` | Create later | Auth-bound profile state and stale-session protection. |
| `lib/features/profile/presentation/profile_screen.dart` | Modify later | Replace static placeholder with authenticated profile state or explicit auth gate. |
| `lib/features/authentication/data/authentication_repository.dart` | Modify later | Add an explicit password-change/reset capability only if Settings exposes it; preserve unconfigured implementation. |
| `lib/app/providers/authentication_providers.dart` | Modify later | Coordinate account transitions with settings/profile providers. |
| `lib/core/data/local_data_manager.dart` | Create later | Scoped cache clear/export/delete coordination; use existing services rather than direct UI SQL. |
| `lib/features/settings/presentation/settings_data_screen.dart` | Create later | Destructive data actions, status, confirmation, and progress. |
| `lib/features/settings/presentation/settings_account_screen.dart` | Create later | Account/profile actions once profile repository exists. |
| `lib/features/settings/presentation/settings_about_screen.dart` | Create later | Dynamic version, legal, help, and credits only when content is available. |
| `lib/app/router.dart` | Modify later | Add only justified Settings child routes; preserve `/settings`. |
| `supabase/migrations/<timestamp>_settings_hardening.sql` | Create only if required | Only add constraints/indexes/metadata after validating current JSONB contract; existing table/RLS is sufficient initially. |
| `server/src/index.ts`, `server/src/persistence.ts` | Leave unchanged initially | No Settings endpoint required for owner-scoped Supabase settings. |
| `pubspec.yaml` | Leave unchanged initially | No dependency required for local Settings foundation. |
| `test/unit/settings_*_test.dart` | Create | Domain, repository, serialization, migration, and controller tests. |
| `test/widget/settings_test.dart` | Create | Settings route, controls, errors, accessibility-critical behavior. |
| `test/integration/settings_*_test.dart` | Create later | Supabase, offline/online, account transition, and feature-consumer integration. |

### Files explicitly left unchanged in the foundation

- Eden AI gateway/server files.
- Supabase AI migrations.
- Bible database schema and packaged asset.
- Authentication route structure.
- Existing public routes.
- Notification package configuration until delivery is decided.

## 26. Database Migration Plan

### Foundation

No SQLite schema migration is required to persist the four current values because `user_preferences` already exists in schema version 3.

No Supabase migration is required because `user_settings` and its owner policy already exist.

### Logical data migration

If the existing AI translation preference becomes a global Bible translation setting:

1. Read legacy `eden_ai_translation` once.
2. Validate it against available database translations.
3. Copy it to `settings.default_bible_translation` only when the new key is absent.
4. Keep the legacy read path for one compatibility release or delete the legacy key after successful migration.
5. Test absent, valid, invalid, and unavailable translation values.

### Potential SQLite schema migration

Only if account namespacing or metadata cannot be implemented in the repository layer:

- Increase `UserDatabaseService.version` from 3.
- Add a migration that preserves all rows.
- Define account identity storage without using email as a key.
- Migrate legacy unscoped rows to a device-default namespace.
- Test upgrade and downgrade behavior supported by the release policy.

### Potential Supabase migration

Do not alter `user_settings` for the first release. If per-key conflict metadata becomes necessary, add a versioned JSON contract or a carefully reviewed metadata column, preserving `settings_owner` RLS. Do not replace the table with a collection of columns without evidence that JSONB validation/querying is insufficient.

## 27. Implementation Phases

### Phase 0 — Architecture preparation

**Objective:** lock the state contract and account scope before UI work.

**Tasks:** inspect exact Bible reader consumer boundaries; decide device-local versus account-scoped theme; decide local/cloud ownership; define keys and defaults; define logout/login behavior.

**Files:** new domain/key files; no schema changes.

**Tests:** state defaults, serialization, scope policy.

**Acceptance:** every P0 setting has one source, default, key, consumer, persistence scope, and validation rule.

**Rollback risk:** low; no runtime behavior changes.

### Phase 1 — Local Settings foundation

**Objective:** replace screen-local fields with persistent Riverpod state.

**Tasks:** create model/repository/provider/controller; load defaults and SQLite values; validate/corrupt-value recovery; persist updates; reset support; loading/error state.

**Files:** settings domain/data/application/provider and existing Settings screen.

**Database:** use existing `user_preferences`; no migration.

**Tests:** repository/controller/widget tests.

**Acceptance:** all four current values survive screen rebuild and app restart; failures do not crash the app.

**Rollback risk:** medium; preserve old UI defaults if provider load fails.

### Phase 2 — Theme integration

**Objective:** make theme selection change the entire application.

**Tasks:** consume `settingsProvider` in `EdenApp`; pass selected `ThemeMode`; test system/light/dark and invalid fallback.

**Files:** `lib/app/app.dart`, Settings UI/provider/tests.

**Acceptance:** selecting Light or Dark changes app bars, shell, pages, and controls; restart restores selection.

**Rollback risk:** low; fallback remains System.

### Phase 3 — Bible reading preferences

**Objective:** make the two reading switches control real behavior.

**Tasks:** locate verse label rendering; watch `showVerseNumbers`; gate position restore/write; retain explicit bookmarks/highlights/notes independently.

**Files:** reader and study repository boundaries.

**Acceptance:** toggles affect behavior, survive restart, and do not corrupt progress or verse navigation.

**Rollback risk:** medium; keep current defaults and additive behavior.

### Phase 4 — Notifications

**Objective:** decide and implement a real notification model.

**Tasks:** first build persistent inbox/provider/read state from existing table; replace hard-coded badge. Separately decide local scheduling versus push. Add package only after decision; model permission and scheduler status separately.

**Acceptance:** unread count reflects data; reminder toggle never claims success without permission/schedule confirmation.

**Rollback risk:** high due to platform permissions; ship inbox and scheduling as separate increments.

### Phase 5 — Account/profile

**Objective:** connect Settings to the authenticated account without mixing identity and preferences.

**Tasks:** profile model/repository/provider; display email/profile; edit allowed profile fields; sign-out; password reset/change entry point; session-expiry handling.

**Acceptance:** account switching never leaks profile/settings state; RLS rejects cross-user access.

**Rollback risk:** medium; keep profile page separate until repository is tested.

### Phase 6 — Cloud Settings synchronization

**Objective:** synchronize validated preferences without blocking offline use.

**Tasks:** cloud adapter; versioned JSON; local-first merge; queue/retry; conflict policy; sync status; account namespace enforcement.

**Acceptance:** offline changes remain; reconnect syncs; malformed/failed cloud data cannot overwrite valid local state.

**Rollback risk:** high; feature-flag cloud sync and retain local operation.

### Phase 7 — Data/privacy/security

**Objective:** expose safe user control over personal data.

**Tasks:** reset preferences; category-based clear local data; export schema; privacy/legal links; account deletion design. Defer app lock until threat model/package review.

**Acceptance:** destructive actions require confirmation, have exact scope, and never claim completion on partial failure.

**Rollback risk:** high for deletion; implement staged and transactionally where possible.

### Phase 8 — Localization and supportability

**Objective:** add localization only after the product string and locale strategy is approved.

**Tasks:** ARB/generation, locale provider, persistence, translated Settings, dynamic version/build/legal/help.

**Acceptance:** supported locales render without clipping; app locale remains separate from Bible translation.

## 28. Production Acceptance Checklist

### Source of truth and persistence

- [ ] Each setting has exactly one typed runtime source in `SettingsState`.
- [ ] No Settings widget owns a duplicate authoritative value.
- [ ] Every mutable setting has a stable key, default, validation rule, consumer, and scope.
- [ ] Settings survive app restart.
- [ ] Missing values use documented defaults.
- [ ] Invalid values fall back safely and do not crash startup.
- [ ] Reset preferences affects only documented keys.
- [ ] Batch writes are transactional where multiple values change.
- [ ] Local write failures roll back or expose an unambiguous retry state.

### Authentication and ownership

- [ ] Signed-out users can use documented local/device defaults without cloud claims.
- [ ] Signed-in users load the correct account's settings.
- [ ] Logout cancels pending account-bound operations.
- [ ] Login as another user cannot display or upload the prior user's account settings.
- [ ] Local namespace policy is implemented and tested.
- [ ] Cloud rows are accessed only through the authenticated client/RLS.
- [ ] No email is used as a local ownership key.
- [ ] Expired sessions do not destroy valid local settings.

### Theme

- [ ] System, Light, and Dark change `MaterialApp.router` behavior.
- [ ] System mode follows OS brightness changes.
- [ ] Theme selection is restored after restart.
- [ ] Invalid theme values fall back to System.
- [ ] All shell and feature screens use the selected theme.
- [ ] Theme controls are accessible and work under text scaling.

### Bible reading

- [ ] Verse-number visibility changes the visual reader output.
- [ ] Verse identity remains available for navigation/citations when labels are hidden.
- [ ] Remember-position behavior is defined and tested for both enabled and disabled states.
- [ ] Existing progress/bookmarks/highlights/notes remain intact.
- [ ] Translation preference is validated against actual database translations.
- [ ] Bible translation is not confused with app locale.

### Notifications

- [ ] Inbox data is not hard-coded or only in memory.
- [ ] Unread badge is derived from provider data, not a constant.
- [ ] Read/read-all state persists according to the selected architecture.
- [ ] Reminder preference is distinct from OS permission.
- [ ] Scheduling failure is visible and recoverable.
- [ ] Disabling reminders cancels active schedules.
- [ ] Timezone changes are handled.
- [ ] Logout/account switch handles account-specific notifications safely.

### Cloud synchronization

- [ ] Supabase settings JSON is versioned and allow-listed.
- [ ] Unknown keys are ignored safely.
- [ ] RLS prevents cross-user reads/writes.
- [ ] Offline changes remain usable.
- [ ] Failed sync cannot overwrite local state.
- [ ] Conflict resolution is documented and tested.
- [ ] Queue retries are bounded and deduplicated.
- [ ] UI reports Local, Pending, Synced, and Failed accurately.

### Account, privacy, and security

- [ ] Auth data, profile data, and preferences use separate models/repositories.
- [ ] Passwords and tokens never enter Settings state or logs.
- [ ] Role editing is not exposed to clients.
- [ ] Delete account has a complete server/database lifecycle before UI exposure.
- [ ] Clear local data states exact scope and excludes cloud data unless explicitly selected.
- [ ] Export is versioned, bounded, and redacts secrets.
- [ ] App lock/biometrics are not presented as implemented until secure storage and lifecycle tests exist.
- [ ] Privacy/AI context behavior is documented and user-controlled.

### Accessibility and UX

- [ ] Controls have semantic labels and current state.
- [ ] Focus order is logical.
- [ ] Touch targets meet platform guidance.
- [ ] Large text does not clip or overlap.
- [ ] Loading, saving, sync, and error states are accessible.
- [ ] Dark theme has usable contrast.
- [ ] Destructive actions require confirmation.
- [ ] Android back navigation works from future Settings child pages.

### Quality and release

- [ ] Unit tests pass.
- [ ] Widget tests pass.
- [ ] Integration tests pass for enabled cloud/platform features.
- [ ] Existing auth, Bible, study, AI, notification, navigation, and database tests pass.
- [ ] `flutter analyze` passes.
- [ ] No unnecessary package was added.
- [ ] No service-role key, provider key, JWT secret, or raw token is present in Flutter.
- [ ] Documentation matches actual shipped feature status.

## 29. Risks and Mitigations

| Risk | Mitigation |
|---|---|
| Cross-account local leakage | Namespace or clear account-bound local settings; cancel stale async work on auth change; test account switching. |
| Theme flicker at startup | Load Settings at app root with a documented default/loading gate. |
| Duplicate Settings sources | Make `SettingsState` the only runtime authority; repositories are persistence adapters. |
| JSONB drift | Version and allow-list cloud keys; validate before merge. |
| Whole-document sync conflict | Use per-key metadata or document a last-write policy before enabling multi-device sync. |
| Fake notification success | Model preference, OS permission, and scheduler status separately. |
| Platform notification complexity | Ship inbox/read state separately; choose local or push delivery before adding package. |
| Accidental destructive deletion | Separate clear cache, reset preferences, clear local data, export, and account deletion with confirmation. |
| Leaking sensitive values in logs | Redacted categories and operation IDs only. |
| Overbuilt navigation | Keep `/settings` single-page until subpage content/lifecycle justifies routes. |
| AI privacy regression | Preserve Eden AI request-level consent and incognito behavior; do not add provider secrets to Settings. |
| Unnecessary backend scope | Use existing Supabase owner RLS for user settings; add server endpoints only for privileged operations. |

## 30. Final Recommended Implementation Order

1. Decide local scope: device-local versus account-namespaced settings; document logout/login behavior.
2. Create `SettingsState`, stable key constants, defaults, and validation.
3. Create a local repository over existing `user_preferences` with corruption recovery and reset semantics.
4. Create a Riverpod Settings provider/controller with loading, optimistic save, rollback, and auth-bound lifecycle.
5. Replace `_SettingsScreenState` fields with provider state while preserving the current UI.
6. Add repository/controller/widget tests before adding new sections.
7. Connect `EdenApp.themeMode` to the provider and test full-app theme changes.
8. Connect verse-number and remember-position settings at the actual Bible reader/progress boundaries.
9. Only then implement a real notification inbox/badge and decide reminder delivery.
10. Add profile/account actions using separate auth/profile repositories.
11. Add cloud `user_settings` synchronization with a tested conflict policy.
12. Add privacy/data controls and account deletion only when their deletion/export lifecycle is complete.
13. Add localization, legal/help, and optional security features after their underlying infrastructure is approved.

## 31. What To Implement First

Implement the smallest safe foundation first:

1. `SettingsState` with exactly four current values:
   - `ThemeMode themeMode = ThemeMode.system`.
   - `bool showVerseNumbers = true`.
   - `bool rememberLastPosition = true`.
   - `bool dailyScriptureReminders = false`.
2. Stable namespaced keys under `settings.*`.
3. A typed local repository over the existing `user_preferences` table.
4. A Riverpod provider/controller that loads defaults, validates stored values, persists updates, and exposes safe loading/error state.
5. Replacement of the four private Settings screen fields with provider-backed values.
6. Persistence and widget tests for all four controls, including restart/reload behavior and invalid stored values.
7. `EdenApp` integration so `SettingsState.themeMode` becomes the actual `MaterialApp.router.themeMode`.
8. Account-scope protection: either explicitly device-local settings or namespaced account settings, with logout/login tests before cloud sync is enabled.

Immediately afterward, implement the Bible reader consumers for verse numbers and remembered position. Do not add a notification package, cloud sync endpoint, profile editor, app lock, localization system, or additional Settings UI until this foundation passes analysis, focused tests, complete Flutter tests, and a manual offline/account-switch verification.

The first implementation is complete only when the user can change all four existing values, leave and reopen Settings, restart the app, observe the theme change across the application, and confirm that no user's settings can leak into another authenticated session.
