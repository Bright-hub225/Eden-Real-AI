# Profile Data Flow

## Authentication → User → Profile → UI

### 1. Authentication bootstrap

- [lib/main.dart](../lib/main.dart) initializes Supabase when build-time environment values are present.
- [lib/app/providers/authentication_providers.dart](../lib/app/providers/authentication_providers.dart) creates the `authenticationStateProvider` and `AuthenticationStateController`.

### 2. Auth repository

- [lib/features/authentication/data/supabase_authentication_repository.dart](../lib/features/authentication/data/supabase_authentication_repository.dart) maps a Supabase `User` to an `AuthUser`.
- Mapping includes:
  - `id`
  - `email`
  - `displayName` taken from `full_name` or `display_name` metadata

### 3. Auth state source of truth

The canonical authenticated identity is provided by the active Supabase session within `Supabase.instance.client.auth.currentUser`.

- `AuthenticationState.user` uses `AuthUser` from the repository.
- Evidence: [lib/features/authentication/domain/authentication_state.dart](../lib/features/authentication/domain/authentication_state.dart), [lib/features/authentication/data/supabase_authentication_repository.dart](../lib/features/authentication/data/supabase_authentication_repository.dart).

### 4. Profile repository source of truth

The profile data is loaded from Supabase `public.profiles`.

- Query: `select('id, full_name, avatar_url, role, is_active')` in [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart)
- The SQL table is defined in [supabase/migrations/202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql)

### 5. Profile model fields

The local `Profile` model contains:

- `id`
- `displayName`
- `avatarUrl`
- `role`
- `accountStatus`

Evidence: [lib/features/profile/domain/profile.dart](../lib/features/profile/domain/profile.dart).

### 6. Profile fetch path

- The provider watch path is: [lib/app/providers/profile_providers.dart](../lib/app/providers/profile_providers.dart)
- `ProfileController.build()` calls `_repository?.load()` after verifying authentication state.
- `ProfileRepository.load()` does a `profiles` select keyed on the current `auth.currentUser.id`.

### 7. Profile update path

- `ProfileController.updateDisplayName()` updates state optimistically and then persists via `ProfileRepository.updateDisplayName()`.
- That method writes to `profiles.full_name` and `updated_at`.
- Evidence: [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart), [lib/app/providers/profile_providers.dart](../lib/app/providers/profile_providers.dart).

### 8. UI consumption

- [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart) reads `authState` and `profileProvider`.
- If `authState.status != authenticated`, the screen shows a signed-out state.
- If profile is null, it shows a missing-profile message.
- Otherwise it renders the signed-in profile with email, avatar, status chips, and actions.

## Canonical sources of truth

### UID

- Supabase auth user ID from `auth.currentUser.id`
- Evidence: [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart), [lib/features/authentication/data/supabase_authentication_repository.dart](../lib/features/authentication/data/supabase_authentication_repository.dart)

### Display name

- Supabase profile table field `display_name` in SQL
- `ProfileRepository` reads `full_name` from the row; the app uses `displayName` in the model and writes to `full_name` in the table
- This is an identifier mismatch. The SQL migration uses `display_name`, while the app reads/writes `full_name`.

### Email

- Supabase auth user email from `auth.currentUser.email`
- The Profile UI reads `authState.user!.email`.
- Evidence: [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart)

### Photo/avatar

- Avatar URL is taken from `avatar_url` in `profiles`
- UI only accepts `https`-prefixed image URLs and uses a fallback if invalid
- Evidence: [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart)

### Username

- Not found in the checked profile model or SQL schema.
- Not determined from available source whether a separate username field exists elsewhere in the app.

### Account creation date

- Not part of the current `Profile` model and not surfaced in the UI.
- The Supabase migration includes `created_at`, but the app does not map it.

### Preferences

- Local user preferences are stored under `user_preferences` in SQLite.
- Evidence: [lib/features/settings/data/settings_repository.dart](../lib/features/settings/data/settings_repository.dart), [lib/core/database/user_database_service.dart](../lib/core/database/user_database_service.dart)

### Settings

- App settings are local and keyed by account-specific storage keys when an account is available.
- There is no remote user settings sync model.

### Subscription/plan

- Not found in the reviewed source.
- Not determined from available source whether premium features are planned but not implemented.

### Roles / permissions

- The SQL migration defines `role` and `is_admin` checks, and the model reads `role`.
- The UI renders `Administrator` vs `Eden user` via the `Profile.roleLabel` getter.
- Evidence: [lib/features/profile/domain/profile.dart](../lib/features/profile/domain/profile.dart), [supabase/migrations/202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql)

## Known inconsistencies

- The SQL migration uses `display_name`, but the repository selects and updates `full_name`.
- The `Profile` model field is `displayName`, while the database row uses `full_name`.
- The app code treats `is_active` as a profile row, but the SQL migration defines `account_status` rather than `is_active`.
- Therefore, the remote schema and the app’s client mapping are not aligned.
