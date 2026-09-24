# Profile File Inventory

## Profile-related files found

### Core app configuration

- [lib/main.dart](../lib/main.dart) — application bootstrap and Supabase initialization
- [lib/core/constants/app_config.dart](../lib/core/constants/app_config.dart) — environment flags and build-time configuration
- [lib/app/router.dart](../lib/app/router.dart) — route declarations, including `/profile`
- [lib/app/navigation/eden_shell.dart](../lib/app/navigation/eden_shell.dart) — shell navigation and bottom tabs

### Authentication

- [lib/features/authentication/data/authentication_repository.dart](../lib/features/authentication/data/authentication_repository.dart) — auth contract
- [lib/features/authentication/data/supabase_authentication_repository.dart](../lib/features/authentication/data/supabase_authentication_repository.dart) — Supabase auth integration
- [lib/features/authentication/domain/auth_user.dart](../lib/features/authentication/domain/auth_user.dart) — authenticated-user model
- [lib/features/authentication/domain/authentication_state.dart](../lib/features/authentication/domain/authentication_state.dart) — auth state model
- [lib/features/authentication/presentation/authentication_screen.dart](../lib/features/authentication/presentation/authentication_screen.dart) — login/register/reset-password UI

### Profile

- [lib/features/profile/domain/profile.dart](../lib/features/profile/domain/profile.dart) — profile model with status/role accessors
- [lib/features/profile/domain/profile_error.dart](../lib/features/profile/domain/profile_error.dart) — profile exceptions and failure kinds
- [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart) — Supabase profile fetch and display-name update
- [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart) — Profile screen and supporting widgets

### Providers

- [lib/app/providers/authentication_providers.dart](../lib/app/providers/authentication_providers.dart) — auth state controller
- [lib/app/providers/profile_providers.dart](../lib/app/providers/profile_providers.dart) — profile fetch + display-name update
- [lib/app/providers/notification_providers.dart](../lib/app/providers/notification_providers.dart) — unread notification count used in profile
- [lib/app/providers/settings_providers.dart](../lib/app/providers/settings_providers.dart) — app settings provider
- [lib/app/providers/user_data_providers.dart](../lib/app/providers/user_data_providers.dart) — local user data providers

### Settings and UI structure

- [lib/features/settings/presentation/settings_screen.dart](../lib/features/settings/presentation/settings_screen.dart) — settings view linked from Profile
- [lib/features/settings/application/settings_controller.dart](../lib/features/settings/application/settings_controller.dart) — local settings state
- [lib/features/settings/data/settings_repository.dart](../lib/features/settings/data/settings_repository.dart) — user preference persistence
- [lib/features/settings/domain/settings_state.dart](../lib/features/settings/domain/settings_state.dart) — settings model

### Notifications

- [lib/features/notifications/data/notification_repository.dart](../lib/features/notifications/data/notification_repository.dart) — unread and read notification actions
- [lib/features/notifications/domain/notification.dart](../lib/features/notifications/domain/notification.dart) — DTO model
- [lib/features/notifications/presentation/notifications_screen.dart](../lib/features/notifications/presentation/notifications_screen.dart) — notifications screen linked from Profile

### Local database

- [lib/core/database/user_database_service.dart](../lib/core/database/user_database_service.dart) — local user DB schema
- [lib/core/database/eden_database_service.dart](../lib/core/database/eden_database_service.dart) — Bible database service

### Remote database schema

- [supabase/migrations/202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql) — profiles, user_settings, ai_conversations, notifications schema and policies

### Existing audits / docs

- [PROFILE_SCREEN_AUDIT.md](../PROFILE_SCREEN_AUDIT.md)
- [EDEN_PROFILE_SPACE_PRODUCTION_AUDIT.md](../EDEN_PROFILE_SPACE_PRODUCTION_AUDIT.md)
- [SETTINGS_ARCHITECTURE_AUDIT.md](../SETTINGS_ARCHITECTURE_AUDIT.md)
- [README.md](../README.md)

## File purpose classification

### Implemented and relevant

- [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart) — root profile UI
- [lib/app/providers/profile_providers.dart](../lib/app/providers/profile_providers.dart) — profile state
- [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart) — profile data source
- [supabase/migrations/202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql) — profile table and RLS

### Partially implemented or placeholder-like

- Settings and notifications are surfaced within the Profile screen but are not full account/profile subsystems.
- The profile screen includes `Settings`, `Notifications`, `Bible study`, and `Eden AI` links but these are mostly navigation entry points, not real profile state objects.

### Not found in the codebase

- Avatar upload service
- Profile image deletion
- Email update
- Password change
- Account deletion
- Full user settings profile object with preferences and privacy tables
- Broad profile stats and reading activity summary
