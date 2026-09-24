# Future Profile Implementation Roadmap

## Phase 0 — Preparation

- Files likely affected: [lib/app/providers/profile_providers.dart](../lib/app/providers/profile_providers.dart), [lib/features/profile/domain/profile.dart](../lib/features/profile/domain/profile.dart), [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart)
- Components involved: profile provider, domain model, authentication state
- Dependencies: auth state, app config, Supabase client
- Prerequisites: confirm canonical profile field contract and source of truth
- Risks: mismatch between schema and app model; duplicate profile concepts
- Acceptance criteria: single documented user profile model and source-of-truth decision

## Phase 1 — Data Architecture

- Files likely affected: [supabase/migrations/202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql), [lib/features/profile/domain/profile.dart](../lib/features/profile/domain/profile.dart), [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart)
- Components involved: Supabase schema, data mapping, repository contract
- Dependencies: auth user ID, profile creation policy, user_settings schema
- Prerequisites: agreement on field names and support data
- Risks: schema drift, conflicting field names, hidden remote/client mismatch
- Acceptance criteria: canonical fields documented and mapped without ambiguity

## Phase 2 — State Management

- Files likely affected: [lib/app/providers/profile_providers.dart](../lib/app/providers/profile_providers.dart), [lib/app/providers/authentication_providers.dart](../lib/app/providers/authentication_providers.dart)
- Components involved: `ProfileController`, `AuthenticationStateController`
- Dependencies: auth and repository contracts
- Prerequisites: domain model completed
- Risks: stale state, inconsistent profile/auth updates, duplicate providers
- Acceptance criteria: one clear profile provider and one explicit auth-to-profile sync rule

## Phase 3 — Profile UI

- Files likely affected: [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart)
- Components involved: root screen, section widgets, header, actions, cards
- Dependencies: profile provider, design system, section layout
- Prerequisites: domain model and state boundary established
- Risks: UI too generic or too mixed with app navigation
- Acceptance criteria: sections match the intended profile architecture with clear separation

## Phase 4 — Edit Profile

- Files likely affected: [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart)
- Components involved: edit dialog or editor screen, validation, repository update
- Dependencies: profile repository
- Prerequisites: production field contract
- Risks: partial update bugs, validation drift
- Acceptance criteria: edit flow supports essential profile fields and shows errors/loading state

## Phase 5 — Avatar

- Files likely affected: [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart), storage rules or Supabase storage integration if added later
- Components involved: avatar widget, upload flow, remote storage, local cache update
- Dependencies: remote storage and user profile repository
- Prerequisites: secure storage policy and image validation
- Risks: broken uploads, unauthorized access, poor resize handling
- Acceptance criteria: avatar upload and fallback work reliably with proper failure states

## Phase 6 — Preferences

- Files likely affected: [lib/features/settings/domain/settings_state.dart](../lib/features/settings/domain/settings_state.dart), [lib/features/settings/data/settings_repository.dart](../lib/features/settings/data/settings_repository.dart), [lib/features/settings/presentation/settings_screen.dart](../lib/features/settings/presentation/settings_screen.dart)
- Components involved: settings repository, settings screen, theme and reading preferences
- Dependencies: SQLite user prefs database, app preferences model
- Prerequisites: separation of app settings and profile settings
- Risks: mixing profile data with app configuration
- Acceptance criteria: preference scopes are clear and consistent

## Phase 7 — Study Statistics

- Files likely affected: [lib/features/study/data/user_study_repository.dart](../lib/features/study/data/user_study_repository.dart), [lib/features/home/data/home_activity_service.dart](../lib/features/home/data/home_activity_service.dart)
- Components involved: study summary and profile stats widgets
- Dependencies: local user study database
- Prerequisites: profile UI section structure
- Risks: noisy or irrelevant stats; overloading profile with study data
- Acceptance criteria: profile shows meaningful, curated study insights

## Phase 8 — Security

- Files likely affected: [lib/features/authentication/data/supabase_authentication_repository.dart](../lib/features/authentication/data/supabase_authentication_repository.dart), [supabase/migrations/202609060001_eden_core.sql](../supabase/migrations/202609060001_eden_core.sql)
- Components involved: auth provider, security rules, profile update rules
- Dependencies: Supabase auth and row-level security
- Prerequisites: clear security policy and personal-data handling
- Risks: unauthorized edits, account deletion exposure, insecure change flows
- Acceptance criteria: data-access rules match the intended user model and UI actions

## Phase 9 — Offline / Sync

- Files likely affected: [lib/core/database/user_database_service.dart](../lib/core/database/user_database_service.dart), [lib/features/profile/data/profile_repository.dart](../lib/features/profile/data/profile_repository.dart)
- Components involved: local cache, sync queue, stale-data policy
- Dependencies: local DB and remote profile data
- Prerequisites: profile cache model decided
- Risks: conflict resolution ambiguity and stale profile state
- Acceptance criteria: offline profile snapshot and refresh rules are explicit and tested

## Phase 10 — Testing

- Files likely affected: [test](../test)
- Components involved: widget tests, provider tests, repository tests
- Dependencies: Flutter testing infrastructure
- Prerequisites: architecture decisions stabilized
- Risks: untested profile changes break auth or settings flows
- Acceptance criteria: profile state, fetch, error, and update paths are tested

## Phase 11 — Production Hardening

- Files likely affected: app config, auth, profile, settings, docs
- Components involved: runtime checkers, validation, telemetry, error monitors
- Dependencies: production environment and platform configuration
- Prerequisites: feature scope complete
- Risks: incomplete config handling, app crashes, privacy leaks
- Acceptance criteria: profile feature is robust, testable, and safe in production
