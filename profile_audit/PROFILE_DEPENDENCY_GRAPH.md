# Profile Dependency Graph

## Profile screen dependency flow

```mermaid
flowchart TD
  A[ProfileScreen] --> B[profileProvider]
  A --> C[authenticationStateProvider]
  A --> D[unreadNotificationCountProvider]
  B --> E[ProfileController]
  E --> F[ProfileRepository]
  C --> G[AuthenticationStateController]
  G --> H[AuthenticationRepository]
  H --> I[Supabase Auth]
  F --> J[Supabase public.profiles]
  D --> K[NotificationsController]
  K --> L[NotificationRepository]
  L --> M[Supabase public.notifications]
  A --> N[SettingsScreen]
  N --> O[settingsProvider]
  O --> P[SettingsController]
  P --> Q[SettingsRepository]
  Q --> R[SQLite user_preferences]
  A --> S[Study data]
  S --> T[UserStudyRepository]
  T --> U[SQLite bookmarks / highlights / notes / reading_progress]
```

## Architectural relationships

- `ProfileScreen` depends on the authenticated user state and the profile provider.
- `ProfileController` is the adapter between `AsyncNotifier` state and `ProfileRepository`.
- `ProfileRepository` uses Supabase as the remote profile source.
- `SettingsScreen` is adjacent but not a canonical part of the profile domain.
- Local study and preferences are separate from the profile data source but are part of the broader user profile experience.
- The app currently does not have a single local profile cache or a dedicated profile data-layer dependency graph beyond the provider/repository relationship shown above.

## Dependency classification

### Direct profile dependencies

- [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart)
- [lib/app/providers/profile_providers.dart](../lib/app/providers/profile_providers.dart)
- [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart)
- [lib/features/profile/domain/profile.dart](../lib/features/profile/domain/profile.dart)

### Related but separate dependencies

- [lib/app/providers/authentication_providers.dart](../lib/app/providers/authentication_providers.dart)
- [lib/app/providers/notification_providers.dart](../lib/app/providers/notification_providers.dart)
- [lib/features/settings/application/settings_controller.dart](../lib/features/settings/application/settings_controller.dart)
- [lib/core/database/user_database_service.dart](../lib/core/database/user_database_service.dart)

## Dependency concerns

- Profile data and settings data are structurally coupled at the screen layer but not at the domain layer.
- The profile UI contains app navigational shortcuts that are not true dependencies of the core profile domain.
- Local study data is rich and available, but it is not integrated as a profile-domain dependency model.
