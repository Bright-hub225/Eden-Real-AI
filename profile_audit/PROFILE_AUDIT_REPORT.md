# Profile and Application Architecture Audit

## Scope

This audit is read-only and intentionally does not modify the source, configuration, database, or runtime behavior. It documents the current state of the app architecture and the Profile feature as implemented in the existing codebase.

## Executive summary

The application is a Flutter + Dart project using Riverpod for state management, GoRouter for navigation, Supabase for online authentication and profile persistence, and SQLite for local study and settings data. The app is not a Firebase project; Firebase references are absent from the source.

The Profile feature is present and partially functional, but it is narrow in scope. The main implementation is a single screen that loads a Supabase-backed profile row and supports display-name editing. It does not have a broader profile domain, no avatar upload flow, no email/password change, no account deletion, no full settings/profile split, and no robust offline profile cache.

The current Profile feature is best described as a lightweight authenticated-account card that includes some navigation links and a sign-out action. It is not yet a full, scalable user-profile architecture.

## Project discovery

### Framework and language

- Flutter app implemented in Dart.
- Evidence: [pubspec.yaml](../pubspec.yaml), [lib/main.dart](../lib/main.dart), [lib/app/app.dart](../lib/app/app.dart).

### Flutter/Dart version

- SDK constrained to Dart >=3.5.0 <4.0.0 and Flutter >=3.24.0.
- Evidence: [pubspec.yaml](../pubspec.yaml).

### Project name

- App name is `Eden Bible`.
- Evidence: [pubspec.yaml](../pubspec.yaml), [lib/app/app.dart](../lib/app/app.dart).

### Package/application IDs

- Android package is `com.example.eden_bible`.
- Evidence: [android/app/build.gradle.kts](../android/app/build.gradle.kts).

### Android configuration

- Android app is configured as a standard Flutter Android app with Java/Kotlin and Flutter Gradle plugin.
- Evidence: [android/app/build.gradle.kts](../android/app/build.gradle.kts).

### iOS configuration

- No explicit iOS Flutter app configuration was found in the workspace structure reviewed here.
- The project appears Android-first in the checked source.
- Not determined from available source if iOS is intentionally excluded or simply not scaffolded in this branch.

### Web configuration

- No web platform folder or Flutter web config was found in the inspected source.
- Not determined from available source whether web is planned but not yet scaffolded.

### Desktop configuration

- No desktop Flutter platform scaffolding was found in the reviewed source.
- The app is currently structured as a mobile-first application.

### Build flavors/environments

- Build-time environment is managed through Dart defines, especially `SUPABASE_URL` and `SUPABASE_ANON_KEY`.
- Evidence: [lib/core/constants/app_config.dart](../lib/core/constants/app_config.dart), [README.md](../README.md), [lib/main.dart](../lib/main.dart).

### State management architecture

- Primary state management is Riverpod (`Provider`, `StateNotifierProvider`, `AsyncNotifierProvider`).
- Evidence: [lib/app/providers/authentication_providers.dart](../lib/app/providers/authentication_providers.dart), [lib/app/providers/profile_providers.dart](../lib/app/providers/profile_providers.dart), [lib/app/providers/settings_providers.dart](../lib/app/providers/), [lib/app/providers/user_data_providers.dart](../lib/app/providers/user_data_providers.dart).

### Navigation/routing architecture

- Navigation uses GoRouter with a ShellRoute and multiple named routes.
- Evidence: [lib/app/router.dart](../lib/app/router.dart), [lib/app/navigation/eden_shell.dart](../lib/app/navigation/eden_shell.dart).

### Dependency injection approach

- Dependency injection is implemented with Riverpod providers.
- No explicit service locator or constructor injection framework beyond provider factories was found.

### Repository/service architecture

- The app uses repositories for auth, profile, notifications, settings, and study data.
- Local app data is served by SQLite database services and repositories.
- Evidence: [lib/features/authentication/data](../lib/features/authentication/data), [lib/features/profile/data](../lib/features/profile/data), [lib/features/settings/data](../lib/features/settings/data), [lib/features/study/data](../lib/features/study/data), [lib/core/database](../lib/core/database).

### Local database/storage architecture

- Local storage uses SQLite via `sqflite`.
- `UserDatabaseService` builds a user data database for user preferences, notes, bookmarks, highlights, AI conversations, and reading progress.
- The Bible text database is copied from the bundled asset and used read-only.
- Evidence: [lib/core/database/user_database_service.dart](../lib/core/database/user_database_service.dart), [lib/core/database/eden_database_service.dart](../lib/core/database/eden_database_service.dart), [pubspec.yaml](../pubspec.yaml).

### Firebase/backend architecture

- No Firebase SDK or Firebase configuration was found in the reviewed app source.
- The online backend is Supabase, which is used for auth and profile access.
- Evidence: [lib/main.dart](../lib/main.dart), [lib/features/authentication/data/supabase_authentication_repository.dart](../lib/features/authentication/data/supabase_authentication_repository.dart), [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart), [supabase/migrations/202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql).

### Authentication architecture

- Auth is handled through a `AuthenticationRepository` abstraction and a Supabase implementation.
- Auth state is tracked in `AuthenticationStateController`.
- Evidence: [lib/features/authentication/data/authentication_repository.dart](../lib/features/authentication/data/authentication_repository.dart), [lib/features/authentication/data/supabase_authentication_repository.dart](../lib/features/authentication/data/supabase_authentication_repository.dart), [lib/app/providers/authentication_providers.dart](../lib/app/providers/authentication_providers.dart).

### API/network architecture

- Network access is via Supabase client calls for auth, profile, and notifications.
- There is no custom REST layer or service abstraction beyond repository wrappers.

### Offline-first architecture

- The app is partly offline-first: Bible content is bundled locally, and settings/study state are stored in SQLite.
- However, profile data is not cached locally beyond the active in-memory provider state, and no local profile record is maintained for offline use.
- Evidence: [lib/core/database/eden_database_service.dart](../lib/core/database/eden_database_service.dart), [lib/core/database/user_database_service.dart](../lib/core/database/user_database_service.dart), [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart).

### Theme/design system

- A small custom theme exists via `EdenTheme` and `EdenColors`.
- Evidence: [lib/app/app_theme.dart](../lib/app/app_theme.dart).

### Localization/internationalization

- No explicit localization package or l10n configuration was found.
- Not determined from available source whether localization is intentionally not implemented.

### Error handling

- Basic async error handling exists in providers and widgets.
- Some state transitions set `AsyncError` and render retry states.
- There is no centralized error policy or structured exception handling layer.

### Logging

- No explicit app logging infrastructure was found in the reviewed source.
- This is effectively a minimal logging setup.

### Analytics

- No analytics service or instrumentation package was found.

### Notification architecture

- Notifications are modeled as a Supabase-backed domain with a provider and a screen.
- Evidence: [lib/features/notifications/data/notification_repository.dart](../lib/features/notifications/data/notification_repository.dart), [lib/app/providers/notification_providers.dart](../lib/app/providers/notification_providers.dart), [lib/features/notifications/presentation/notifications_screen.dart](../lib/features/notifications/presentation/notifications_screen.dart).

### Security architecture

- Uses Supabase Auth and Row Level Security in the migration SQL.
- Evidence: [supabase/migrations/202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql).

### Testing architecture

- There is a basic widget test in [test/widget_test.dart](../test/widget_test.dart).
- No comprehensive Profile tests, repository tests, or integration tests were found.

### Folder/module structure

- The project is organized in feature folders under `lib/features`, app-level providers under `lib/app/providers`, and core storage under `lib/core`.
- The structure is feature-oriented and relatively clear, but not strictly clean-architecture layered.

### Reusable widgets/components

- Shared UI and cards are present in specific feature widgets, such as home widgets.
- Profile uses local widget composition (`_ProfileSection`, `_ActionTile`, `_InfoTile`, `_ProfileAvatar`) rather than a shared reusable profile component library.

### Models/entities

- Important domain models include `AuthUser`, `AuthenticationState`, `Profile`, `SettingsState`, `UserStudySummary`, and `EdenNotification`.
- Evidence: [lib/features/authentication/domain/auth_user.dart](../lib/features/authentication/domain/auth_user.dart), [lib/features/profile/domain/profile.dart](../lib/features/profile/domain/profile.dart), [lib/features/settings/domain/settings_state.dart](../lib/features/settings/domain/settings_state.dart), [lib/features/notifications/domain/notification.dart](../lib/features/notifications/domain/notification.dart).

### Screens/pages

- Major screens include home, Bible reader, Bible search, deep research, Scripture explorer, Eden AI, settings, profile, notifications, and auth.
- Evidence: [lib/app/router.dart](../lib/app/router.dart).

### Navigation shell / bottom navigation / drawer

- Bottom navigation is implemented in the shell and contains Home, Bible, Eden AI, Settings, and Profile.
- Evidence: [lib/app/navigation/eden_shell.dart](../lib/app/navigation/eden_shell.dart).

### Assets

- The Bible database is bundled as an asset in `assets/database` and loaded by the app.
- Evidence: [pubspec.yaml](../pubspec.yaml), [lib/core/database/eden_database_service.dart](../lib/core/database/eden_database_service.dart).

### Fonts and icons

- Material icons are used; no custom font pack was found.
- No custom brand font or icon set was identified.

### Configuration/environment files

- Runtime configuration is provided by `dart-define` values.
- No `.env` or Firebase config file is present.

### Database files

- `EDEN_BIBLE_FINAL_RESEARCH_1.0.db` is present and used as the research Bible database asset.
- User state DB is created dynamically at runtime in application documents storage.
- Evidence: [lib/core/database/eden_database_service.dart](../lib/core/database/eden_database_service.dart), [lib/core/database/user_database_service.dart](../lib/core/database/user_database_service.dart).

### Existing documentation

- The repo contains product and architecture docs in the root and `docs` folder, including profile and settings audits.
- Evidence: [README.md](../README.md), [PROFILE_SCREEN_AUDIT.md](../PROFILE_SCREEN_AUDIT.md), [SETTINGS_ARCHITECTURE_AUDIT.md](../SETTINGS_ARCHITECTURE_AUDIT.md), [docs](../docs).

### TODO/FIXME markers

- No TODO or FIXME markers were found in the inspected `lib/**` files.

### Obvious dead or duplicate code

- Some functionality appears intentionally stubbed or placeholder-like in Settings and Profile.
- The app is not yet fully integrated around a single user-profile architecture.

## Findings by layer

### UI layer

- [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart) is the profile entry screen.
- It renders a signed-out state, loading state, error state, and signed-in profile card.

### State layer

- [lib/app/providers/profile_providers.dart](../lib/app/providers/profile_providers.dart) controls profile fetch and display-name update.
- [lib/app/providers/authentication_providers.dart](../lib/app/providers/authentication_providers.dart) drives auth state.

### Repository layer

- [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart) loads a profile row from Supabase `profiles` and updates `full_name`.

### Local storage layer

- [lib/core/database/user_database_service.dart](../lib/core/database/user_database_service.dart) stores app-level settings, notes, highlights, bookmarks, and AI state for the user.
- Profile itself is not persisted locally as a canonical user record.

### Backend layer

- Supabase tables are defined in [supabase/migrations/202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql).

## Overall assessment

The current architecture is a hybrid of feature-first screens and repository/service abstractions, with Riverpod as the state management glue. It is not a pure clean-architecture or MVVM implementation, but it is coherent enough to extend. The Profile feature, however, is still a narrow implementation and not yet a full domain model for a mature user/profile system.
