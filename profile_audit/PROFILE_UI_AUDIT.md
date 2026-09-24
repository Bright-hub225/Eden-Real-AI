# Profile UI Audit

## Overall assessment

The Profile screen is built as a polished but narrow personal-account screen. It presents itself well in the current codebase, but the actual feature scope is much smaller than the app’s intended premium Bible-study identity suggests.

## Current Profile hierarchy

- `ProfileScreen` is the root screen.
- It renders a signed-out variant or a signed-in variant depending on auth state.
- Signed-in content is composed from:
  - avatar
  - display name
  - email
  - status chips
  - featured action button
  - account info section
  - Eden action section
  - preferences section
  - about section
  - sign-out button

Evidence: [lib/features/profile/presentation/profile_screen.dart](../lib/features/profile/presentation/profile_screen.dart)

## UI sections observed

### Account

- Display name
- Email address
- Account status

Status: IMPLEMENTED for read-only display; update only exists for display name.

### Your Eden

- Bible study
- Eden AI
- Notifications

Status: IMPLEMENTED as navigation tiles. UI is present and linked; these are not deeper personal study/profile data modules.

### Preferences

- Settings

Status: IMPLEMENTED as a navigation link. This is a settings shortcut rather than a profile preference domain.

### About Eden

- App version
- Privacy and security summary

Status: IMPLEMENTED as static informational text.

## Visual quality assessment

### Strengths

- Good spacing and card layout
- Material 3 styling aligned with custom theme
- Clean avatar fallback behavior
- Error and loading states are included
- Clear action buttons and sign-out flow

### Weaknesses

- Profile is too broad in concept but too shallow in substance
- Mixed concerns: account info + settings + notifications + app shortcuts are all packed into one screen
- Some tiles are not personal-profile data; they are generic app navigation
- No study statistics, notes, bookmarks, or highlights are surfaced here despite the app's local study data infrastructure

## Accessibility and responsiveness

- Buttons and touch targets are readable and standard-size
- A `ConstrainedBox` caps width at 680, which helps on tablets and large screens.
- The design is mobile-first and not explicitly desktop-adapted.
- There is no explicit support for a larger multi-column profile layout or web behavior.

## UI elements and classification

### Signed-out profile

- `SignedOutProfile` with sign-in CTA
- Status: IMPLEMENTED

### Loading state

- `_ProfileLoading`
- Status: IMPLEMENTED

### Error state

- `_ProfileError`
- Status: IMPLEMENTED

### Missing profile state

- `_MissingProfile`
- Status: IMPLEMENTED

### Edit display name dialog

- `_EditDisplayNameDialog`
- Status: IMPLEMENTED

### Avatar

- `_ProfileAvatar` with URL validation and fallback initial
- Status: IMPLEMENTED for display-only; no upload or delete flow

### Sign out button

- `Sign out` and confirmation dialog
- Status: IMPLEMENTED

### Email display

- Visible on the screen
- Status: IMPLEMENTED

### Password or security change

- Not present
- Status: MISSING

### Account deletion

- Not present
- Status: MISSING

### Account status and role chips

- Status: IMPLEMENTED

### Notifications tile

- Linked and unread count shown
- Status: IMPLEMENTED

### Settings tile

- Links to `/settings`
- Status: IMPLEMENTED

### Bible preferences or reading preferences

- Not implemented within Profile itself; these live in Settings
- Status: PARTIALLY IMPLEMENTED / SEPARATED

### Study statistics

- App has local study data, but it is not surfaced in the profile UI
- Status: MISSING or not integrated

### Notes / highlights / bookmarks / reading history

- Local study model exists in SQLite and is used in app study flows, but profile screen does not surface these as user profile sections
- Status: PARTIALLY IMPLEMENTED in the app, MISSING in Profile UI

## UI elements that should not sit directly on Profile

The following are app shortcuts rather than personal profile content and should likely be separated in a future design:

- Bible study link
- Eden AI link
- Notifications tile
- Settings tile
- About Eden tile

These are useful app navigation features, but they are not authentic personal profile data.

## Recommendation for the future

A professional Profile screen should separate:

- Account / personal info
- Security and privacy
- Preferences and study settings
- Reading and study activity
- Support and app metadata

This would improve visual hierarchy and align more closely with a Bible-study product rather than a generic account card.
