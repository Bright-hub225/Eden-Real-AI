# Profile Architecture Map

## High-level flow

UI
↓
Screens
↓
Widgets
↓
Providers / AsyncNotifiers
↓
Repositories
↓
Supabase or SQLite services
↓
Backend / local storage

## Application architecture map

### 1. UI layer

- Screen entry points are declared in [lib/app/router.dart](../lib/app/router.dart).
- The root shell is [lib/app/navigation/eden_shell.dart](../lib/app/navigation/eden_shell.dart).
- Main user-facing screens include:
  - [lib/features/home/presentation/home_screen.dart](../lib/features/home/presentation/home_screen.dart)
  - [lib/features/bible/presentation/bible_reader_screen.dart](../lib/features/bible/presentation/bible_reader_screen.dart)
  - [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart)
  - [lib/features/settings/presentation/settings_screen.dart](../lib/features/settings/presentation/settings_screen.dart)
  - [lib/features/authentication/presentation/authentication_screen.dart](../lib/features/authentication/presentation/authentication_screen.dart)

### 2. State layer

- Primary provider infrastructure is under [lib/app/providers](../lib/app/providers).
- Relevant providers:
  - [lib/app/providers/authentication_providers.dart](../lib/app/providers/authentication_providers.dart)
  - [lib/app/providers/profile_providers.dart](../lib/app/providers/profile_providers.dart)
  - [lib/app/providers/notification_providers.dart](../lib/app/providers/notification_providers.dart)
  - [lib/app/providers/settings_providers.dart](../lib/app/providers/settings_providers.dart)
  - [lib/app/providers/user_data_providers.dart](../lib/app/providers/user_data_providers.dart)

### 3. Domain layer

- Domain models exist for auth, profile, settings, study objects, and notifications.
- Examples:
  - [lib/features/authentication/domain/auth_user.dart](../lib/features/authentication/domain/auth_user.dart)
  - [lib/features/authentication/domain/authentication_state.dart](../lib/features/authentication/domain/authentication_state.dart)
  - [lib/features/profile/domain/profile.dart](../lib/features/profile/domain/profile.dart)
  - [lib/features/profile/domain/profile_error.dart](../lib/features/profile/domain/profile_error.dart)
  - [lib/features/settings/domain/settings_state.dart](../lib/features/settings/domain/settings_state.dart)
  - [lib/features/notifications/domain/notification.dart](../lib/features/notifications/domain/notification.dart)

### 4. Repository / service layer

- Auth repository: [lib/features/authentication/data/authentication_repository.dart](../lib/features/authentication/data/authentication_repository.dart)
- Supabase auth implementation: [lib/features/authentication/data/supabase_authentication_repository.dart](../lib/features/authentication/data/supabase_authentication_repository.dart)
- Profile repository: [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart)
- Notification repository: [lib/features/notifications/data/notification_repository.dart](../lib/features/notifications/data/notification_repository.dart)
- Settings repository: [lib/features/settings/data/settings_repository.dart](../lib/features/settings/data/settings_repository.dart)
- Local study repository: [lib/features/study/data/user_study_repository.dart](../lib/features/study/data/user_study_repository.dart)

### 5. Local storage layer

- Bible database and user data DB are served by:
  - [lib/core/database/eden_database_service.dart](../lib/core/database/eden_database_service.dart)
  - [lib/core/database/user_database_service.dart](../lib/core/database/user_database_service.dart)
- Local SQLite schema includes user preferences, notes, bookmarks, highlights, AI conversation tables, and reading progress.

### 6. Remote backend layer

- Supabase is configured at startup in [lib/main.dart](../lib/main.dart).
- Supabase schema for profiles and notifications is in [supabase/migrations/202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql).

## Profile-specific data flow

ProfileScreen
→ ref.watch(authenticationStateProvider)
→ ref.watch(profileProvider)
→ ProfileController.build()
→ ProfileRepository.load()
→ Supabase client .from('profiles').select(...)
→ Profile model
→ SignedInProfile widget

Update flow:

ProfileScreen
→ _EditDisplayNameDialog
→ ref.read(profileProvider.notifier).updateDisplayName(name)
→ ProfileController.updateDisplayName()
→ ProfileRepository.updateDisplayName()
→ Supabase client .from('profiles').update({...})
→ Provider state updated to AsyncData(updatedProfile)

## Architectural classification

The app is best classified as a hybrid architecture:

- Feature-first screen layout
- Riverpod-based state management
- Repository/service separation for online and local data
- SQLite + Supabase backend boundaries
- Not a strict clean-architecture layering, but structured enough to extend

## Architectural strengths

- Clear separation between app-level providers and feature repositories
- Auth state is centralized and readable
- Local study flows are decoupled from remote auth
- Settings and reading data are backed by a local DB

## Architectural weaknesses

- Profile domain is too narrow compared to the app’s intended scope
- Profile is not mirrored into a local cache or canonical user entity model
- Profile and settings are not cleanly separated
- There is no full user profile DTO covering preferences, avatar upload, notifications, study stats, or account management

## Scalability concerns

- A single `ProfileRepository` returns a minimal profile; expanding to a richer user model would likely require a dedicated domain model and cache strategy
- Current UI mixes account info, app settings, and navigation tiles in one screen
- Local and remote user data are not synchronized in a disciplined offline/online model

## Alternative paths present

- The app supports both remote Supabase data and local SQLite data.
- Some features are online-only (auth, profile), while others are offline local (study data).
- The architecture is therefore not purely service-oriented or purely local-first; it is a hybrid pattern with partial offline-first coverage.
