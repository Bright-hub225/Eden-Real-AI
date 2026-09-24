# Profile Gaps and Findings

## Priority findings

| ID | Severity | Area | Finding | Evidence | Impact | Recommended Direction |
| --- | --- | --- | --- | --- | --- | --- |
| F-01 | CRITICAL | Profile data model | The app reads and writes a profile field named `full_name`, while the SQL schema defines `display_name`. This is a contract mismatch between app code and database schema. | [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart), [supabase/migrations/202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql) | Confusing identity semantics, possible runtime mismatch if the schema is used differently elsewhere. | Align app model and database field naming to a single canonical field and explicitly map it. |
| F-02 | CRITICAL | Offline/profile architecture | Profile data is not persisted locally as a canonical user/profile cache. Auth state works online, but the app does not provide a local profile source for offline use. | [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart), [lib/core/database/user_database_service.dart](../lib/core/database/user_database_service.dart) | Profile is unavailable offline or only partially available; missing persistence for account state. | Add a local profile cache or a profile snapshot model with sync strategy. |
| F-03 | HIGH | Auth integration | The app exposes `displayName` from `full_name` or `display_name` metadata, but there is no explicit profile creation/update flow beyond the `profiles` table trigger and the display-name update method. | [lib/features/authentication/data/supabase_authentication_repository.dart](../lib/features/authentication/data/supabase_authentication_repository.dart), [supabase/migrations/202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql) | User profile evolution is not deeply modeled beyond a single name field. | Introduce a unified user profile domain with lifecycle methods and explicit creation/update logic. |
| F-04 | HIGH | UI scope mismatch | The Profile screen mixes generic app shortcuts, account metadata, and settings navigation, making the UI too broad and the profile too shallow. | [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart) | Hard to reason about the profile domain; future redesign will need to separate concerns. | Split account, study, settings, support, and privacy into explicit sections. |
| F-05 | HIGH | Missing account management | No update flow exists for email, password, avatar upload, photo deletion, or account deletion. | [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart), [lib/features/authentication/presentation/authentication_screen.dart](../lib/features/authentication/presentation/authentication_screen.dart) | Profile cannot support core account management features. | Add explicit user account management flows and server-side enforcement. |
| F-06 | MEDIUM | Settings separation | Settings are effectively treated as a Profile feature via a tile in the screen, while actual settings are stored in a separate SQLite-backed repository. | [lib/features/settings/presentation/settings_screen.dart](../lib/features/settings/presentation/settings_screen.dart), [lib/features/settings/data/settings_repository.dart](../lib/features/settings/data/settings_repository.dart) | Mixed responsibilities and unclear canonical source for user preferences. | Keep app settings outside the Profile domain or clearly separate them as a settings subsection. |
| F-07 | MEDIUM | Incomplete profile data model | The `Profile` model does not include email, phone, username, preferred Bible version, reading preferences, privacy flags, or account history. | [lib/features/profile/domain/profile.dart](../lib/features/profile/domain/profile.dart) | The data model cannot support richer profile features. | Expand the profile domain to include all required account and study metadata. |
| F-08 | MEDIUM | Missing study stats in profile | Local study repositories exist for bookmarks, highlights, notes, and reading progress, but none are surfaced in the profile UI. | [lib/features/study/data/user_study_repository.dart](../lib/features/study/data/user_study_repository.dart), [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart) | Missed opportunity to contextualize the profile with reading/study activity. | Add a study overview section with summary cards. |
| F-09 | MEDIUM | Unverified backend integration for avatar | The profile model has an `avatarUrl`, but there is no upload, storage, cropping, or deletion backend path in the reviewed app. | [lib/features/profile/domain/profile.dart](../lib/features/profile/domain/profile.dart), [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart) | Avatar cannot be managed meaningfully by the user. | Introduce avatar storage lifecycle with secure upload and deletion flow. |
| F-10 | LOW | App configuration risks | The app depends on build-time Supabase defines and intentionally runs offline when they are absent. This creates a brittle runtime configuration model. | [lib/core/constants/app_config.dart](../lib/core/constants/app_config.dart), [lib/main.dart](../lib/main.dart) | The app can silently degrade to an unconfigured mode. | Define config contracts and startup checks more explicitly. |
| F-11 | LOW | No profile-specific tests | No profile unit/widget tests were found. | [test/widget_test.dart](../test/widget_test.dart) | High risk of regression when redesigning the profile UI or data model. | Add repository and widget coverage for auth-state, loading, empty, and update flows. |

## Summary of status by feature

### Implemented

- Basic signed-in profile screen
- Display name read from profile data
- Display name edit dialog and update path
- Sign-out workflow
- Loading, error, and missing-profile states
- Navigation links to Settings, Notifications, Bible study, and Eden AI

### Partially implemented

- Authenticated profile row loading from Supabase
- Notification unread indicator on profile
- Local app settings and reading-study features exist elsewhere but are not fully integrated into Profile

### Missing or not yet integrated

- Email change
- Password reset/change
- Avatar upload/delete
- Account deletion
- Full profile editing pages
- Study-overview widgets in Profile
- Preferences section that matches the actual app domain
- Local profile cache/offline support
- Security/privacy settings section

## Evidence checklist

Every important claim in this audit is backed by source evidence from:

- [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart)
- [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart)
- [lib/features/profile/domain/profile.dart](../lib/features/profile/domain/profile.dart)
- [lib/app/providers/profile_providers.dart](../lib/app/providers/profile_providers.dart)
- [lib/app/providers/authentication_providers.dart](../lib/app/providers/authentication_providers.dart)
- [lib/features/authentication/data/supabase_authentication_repository.dart](../lib/features/authentication/data/supabase_authentication_repository.dart)
- [supabase/migrations/202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql)
- [lib/features/settings/data/settings_repository.dart](../lib/features/settings/data/settings_repository.dart)
- [lib/core/database/user_database_service.dart](../lib/core/database/user_database_service.dart)
