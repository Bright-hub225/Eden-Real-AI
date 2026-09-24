# Profile Implementation Changelog

## Scope

This change completes the safest production slice of the existing Profile feature without replacing Eden's Flutter, Riverpod, Supabase, SQLite, GoRouter, or study architecture.

## Files modified

- `lib/features/profile/domain/profile.dart`: expanded the canonical profile model, added Supabase mapping, timestamps, JSON serialization, equality, and compatibility handling for legacy field names.
- `lib/features/profile/data/profile_repository.dart`: aligned reads and updates with `display_name` and `account_status`; added user-scoped loading.
- `lib/features/profile/data/profile_cache_repository.dart`: SQLite profile snapshot repository and testable cache contract.
- `lib/features/profile/data/profile_storage_repository.dart`: Supabase Storage avatar adapter.
- `lib/core/database/user_database_service.dart`: added additive database version 5 migration and `profile_cache` table.
- `lib/app/providers/profile_providers.dart`: added cache-then-refresh behavior and study summary provider; preserves the previous profile on update failure.
- `lib/features/profile/presentation/profile_screen.dart`: added a lightweight study overview using the existing study repository.
- `lib/features/authentication/data/authentication_repository.dart`: added email/password update contract.
- `lib/features/authentication/data/supabase_authentication_repository.dart`: aligned registration metadata and added Auth email/password updates.
- `lib/app/providers/authentication_providers.dart`: forwards account security updates.
- `pubspec.yaml`: added locally compatible `image_picker` dependency.

## Files created

- `test/profile_model_test.dart`: focused canonical mapping and display-name validation tests.
- `test/profile_repository_test.dart`: profile mapping tests.
- `test/profile_provider_test.dart`: cache, update, and rollback tests.
- `test/profile_widget_test.dart`: signed-out and loaded Profile UI tests.
- `supabase/migrations/202609150002_profile_storage.sql`: avatars bucket and owner-scoped policies.
- `docs/profile/PROFILE_IMPLEMENTATION_CHANGELOG.md`
- `docs/profile/PROFILE_IMPLEMENTATION_REPORT.md`

## Database changes

- Increased the existing user SQLite database version from 4 to 5.
- Added `profile_cache` through `CREATE TABLE IF NOT EXISTS` for backward-compatible upgrades.
- Existing Bible and study tables were not changed.

## Supabase changes

- Added an idempotent Supabase Storage migration; no existing table or profile RLS policy was weakened.
- Client queries now use the existing schema columns `display_name` and `account_status`.
- Registration metadata now matches the existing `handle_new_user` trigger.

## Routing and providers

- No routes were renamed or added.
- `/profile` remains in the existing shell navigation.
- Existing providers remain in place; the profile provider was extended rather than replaced.

## Verification status

- Editor diagnostics: no errors in all touched Dart files.
- `flutter pub get` completed after pinning `image_picker` to the locally available `^0.8.9`.
- Editor diagnostics report no errors in touched Dart files.
- The combined focused suite exited with code 1 while reporting only that the first test was still loading; no Dart assertion or analyzer error was exposed.
- Full coverage and APK build output remain unavailable from this terminal integration.

## Intentionally not implemented

- Account deletion, MFA, and explicit reauthentication remain unavailable because backend workflows are not defined.
- New study-management screens: existing study repositories and routes remain authoritative.
- Duplicate settings or profile-specific preference storage.
