# Recommended Future Profile Architecture

## Design principles

This recommendation is based only on the existing codebase and is intentionally not a redesign or implementation. It proposes a structure that integrates with the app’s current Riverpod + Supabase + SQLite architecture without replacing it wholesale.

## 1. Profile domain structure

The future model should be organized around a dedicated profile domain with clear responsibility boundaries:

- `Profile` entity: personal identity + account status
- `ProfilePreferences` entity: Bible reading and app preferences
- `ProfileActivitySummary` entity: reading progress, notes, bookmarks, highlights
- `ProfileSecuritySettings` entity: privacy/security configuration
- `ProfileAvatar` entity or value object: URL + upload state + fallback state

This should live under a profile-focused feature package, with the screen, state, domain, and repository clearly separated.

## 2. User / profile entity

The canonical user profile should ideally include:

- `id`
- `email`
- `displayName`
- `username` or handle
- `avatarUrl`
- `role`
- `accountStatus`
- `createdAt`
- `updatedAt`
- `preferences`
- `privacySettings`

This should be one canonical application model, even if it is assembled from both Supabase and local SQLite data.

## 3. Profile repository

Use a profile repository that is responsible for:

- fetching current logged-in user profile
- updating profile fields
- validating profile state
- mapping remote profile rows to domain models
- exposing offline fallback data when the network is unavailable

It should not directly contain UI logic.

## 4. Profile data source

The app should continue to use:

- Supabase for remote user account/profile data
- SQLite for local preference and study data
- A profile cache layer for offline reads and stale-safe policy

Recommended split:

- Remote data source: Supabase `profiles` table and corresponding auth metadata
- Local data source: `user_preferences`, `reading_progress`, `notes`, `bookmarks`, `highlights`
- Cache strategy: load local profile snapshot first, then refresh from remote when available

## 5. Profile state management

Use Riverpod in the current app style, but keep the profile state explicit:

- `profileProvider` for current profile read
- `profileEditController` or `profileEditorController` for mutation flows
- `avatarUploadController` for avatar management
- `profileSettingsProvider` for settings tied to the profile

This avoids embedding network calls directly in widgets and keeps reactivity stable.

## 6. Profile UI composition

The profile screen should be composed from sections, not a single mixed stack of actions:

- Profile header
- Account details
- Study overview
- Bible preferences
- Privacy/security
- Notifications
- Support
- Danger zone

This matches the ergonomics of a bigger product and separates domain concerns from app shortcuts.

## 7. Edit profile flow

The edit flow should be built around a dedicated edit screen or dialog stack:

- display name
- username/handle
- avatar
- preferred Bible version
- preferred reading mode
- language / accessibility settings

This should validate before submission and manage loading and success states explicitly.

## 8. Avatar flow

Recommended architecture:

- local temporary selection or upload
- validation of image type/size
- remote storage upload via signed URL or appropriate Supabase storage pattern
- update `profiles.avatar_url`
- local cache update
- clear failure and retry states

This should be isolated from the main UI layer.

## 9. Settings separation

Settings should be clearly separated into:

- account settings
- privacy settings
- app preferences
- study preferences
- notifications preferences

The current `SettingsScreen` is already a good base for app preferences, but the Profile screen should not duplicate that responsibility without clear sectioning.

## 10. Security flow

The future architecture should keep security boundaries explicit:

- sign-in / sign-out
- password reset and password change
- account deletion flows
- audit of personal data exposure
- secure storage of sensitive token information if any

It should also clearly document which surfaces are server-authoritative and which are local-only.

## 11. Offline / cache strategy

Recommended:

- local SQLite snapshot for user profile metadata when remote data is unavailable
- remote refresh when connectivity returns
- stale data warnings and explicit reload states
- no silent loss of user preference state

## 12. Error handling

Profile errors should be structured and mapped by failure type:

- unauthenticated
- session expired
- not found
- validation
- network
- malformed data
- conflict

This is already partly modeled in the current profile error domain and should be expanded rather than replaced.

## 13. Loading states

Each major profile action should have a distinct state:

- loading profile
- updating profile
- uploading avatar
- saving settings
- sign-out in progress
- network failure
- empty profile state

This should be consistent with the current `AsyncNotifier` and `AsyncValue` patterns.

## 14. Responsive design

The future solution should use a profile layout that scales across:

- phone
- tablet
- desktop
- web

A single-column stack is acceptable for phones, while tablets and desktops can use a multi-column layout with a persistent sidebar or split panels.

## 15. Testing strategy

- unit tests for repository mapping and validation
- widget tests for profile loading / empty / error states
- provider tests for auth-to-profile synchronization
- integration tests for avatar and settings flows
- regression tests around naming mismatch and local-vs-remote caches

## Recommended overall direction

The infrastructure is already partly there: Riverpod, Supabase, SQLite, and a profile screen exist. The best path is not to replace the architecture, but to expand and discipline it with:

- a canonical profile domain model
- clearer field mapping
- local cache strategy
- cleaner settings separation
- better account management features
- richer UI composition and profile sections
