# Eden Reading Plans - Phase 3 Implementation Report

## A. Executive summary

Phase 3 adds adaptive missed-reading analysis, journey lifecycle/history,
offline reminder preferences, Android notification infrastructure, and
database lifecycle migration support. Existing Phase 1 and Phase 2 behavior
is reused rather than replaced.

Completed:
- Missed-day and reading-ahead-aware proposal analysis
- User-controlled keep-original/review-adjustment experience
- Active, paused, completed, and archived journey states
- Journey history with progress and lifecycle controls
- Reminder preference and reminder-time controls
- Android notification permission/channel/scheduling infrastructure
- Additive schema version 10 lifecycle fields
- Automatic completed status when all 1,189 journey chapters are completed

Deferred or limited:
- Adaptive proposal acceptance does not yet rewrite chapter assignments
- Notification tap routing to the active daily screen is not fully connected
- Reboot/app-update rescheduling is device-verified only after app startup
- No cloud synchronization is implemented
- No device/emulator notification run was performed

The repository preserves the existing single-active-journey constraint and
does not modify the packaged Bible database.

## B. Adaptive scheduling

The adaptive domain snapshot detects incomplete assignments before today,
counts remaining chapters and remaining reading days, and calculates an
original versus suggested average daily workload.

The implementation:
- Excludes completed chapters from remaining-work calculations
- Recognizes reading ahead from completion records
- Preserves completed timestamps and journey history
- Keeps the original start date, duration, arrangement, and assignments
- Requires adaptive scheduling to be enabled
- Offers keep-original and review-adjustment choices

At this stage, applying a suggestion is intentionally proposal-only. It does
not silently rewrite historical assignments or split a future adjustment
outside the strengthened schedule validator. This avoids unsafe schedule
changes. Schedule replacement remains available only through the existing
transactional repository path.

## C. Reading ahead

Phase 2's journey-scoped completion model remains the source of reading-ahead
truth. Adaptive analysis uses the existing progress snapshot and completion
timestamps; completed chapters are excluded from outstanding-work totals.
Duplicate completions remain prevented by the completion table primary key.

## D. Reminders

Added `flutter_local_notifications` and `timezone`.

Implemented:
- Android notification permission request
- Eden Reading Plans notification channel
- Stable journey/day notification identifiers
- Cancellation/rescheduling through the reminder service
- Preferred reminder-hour and minute persistence
- Enable/disable behavior
- Active-journey-only scheduling
- Journey completion/cancellation cancellation
- Pause/cancel cancellation
- Android manifest permissions and reboot/package-replacement receivers

The service reschedules from the active journey when the app starts or reminder
preferences change. Exact/inexact Android system restrictions remain outside
application control.

Current limitation: notification response payload handling records the active
daily route, but a complete post-tap navigation callback has not been verified
or guaranteed on every Android launch path.

## E. Journey history

The repository and history screen support:
- Active
- Paused
- Completed
- Archived/cancelled

The history screen shows duration, arrangement, start date, completion date,
status, and actual completed/total chapter progress.

Lifecycle operations:
- Pause an active journey
- Resume a paused journey
- Archive an active or paused journey
- Complete a journey automatically after 1,189 distinct completions
- Preserve assignments, openings, completions, and timestamps

Starting a new plan while an active journey exists remains blocked by the
existing explicit one-active-journey workflow. Archiving provides a safe
replacement path and does not delete history.

## F. Offline and synchronization

Phase 3 remains offline-first:
- Journey, assignments, preferences, openings, completions, and history stay in
  the local user database
- Adaptive proposals use local persisted data
- Reminders use local scheduling APIs
- Bible chapters continue to use the packaged database

The existing `sync_queue` table remains available, but no reliable account-based
Reading Plans synchronization is implemented. No new backend or mandatory
authentication was added.

Future synchronization records should retain:
- journey identity
- user ownership
- schedule version
- mutable preference values
- immutable opening/completion events
- actual completion timestamps
- assignment and schedule data

Conflicts must prefer local immutable completion and opening history and never
allow stale remote schedules to overwrite local progress.

## G. Database changes

`eden_user_data.db` is now schema version 10.

Additive migration adds:
- `completed_at`
- `paused_at`
- `cancelled_at`
- `schedule_version`

The migration preserves existing journeys and assignments. Foreign-key
configuration, unique completion keys, journey ownership checks, and cascade
behavior remain intact.

No migration claims full historical v8 schema equivalence.

## H. Files changed

Created:
- `lib/features/reading_plans/domain/adaptive_reading_schedule.dart`
- `lib/features/reading_plans/data/reading_plan_reminder_service.dart`
- `lib/features/reading_plans/presentation/reading_journey_history_screen.dart`
- `test/unit/adaptive_reading_schedule_test.dart`
- `EDEN_READING_PLANS_PHASE_3_IMPLEMENTATION_REPORT.md`

Modified:
- `lib/core/database/user_database_service.dart`
- `lib/features/reading_plans/domain/reading_plan_models.dart`
- `lib/features/reading_plans/data/reading_plan_repository.dart`
- `lib/features/reading_plans/data/reading_plan_providers.dart`
- `lib/features/reading_plans/presentation/active_reading_journey_screen.dart`
- `lib/app/app.dart`
- `lib/app/router.dart`
- `android/app/src/main/AndroidManifest.xml`
- `pubspec.yaml`
- `pubspec.lock`
- `test/unit/reading_plan_repository_test.dart`
- `test/widget/reading_journey_experience_test.dart`
- `docs/database_schema.md`

## I. Testing

Commands and actual results:

- `flutter test test/unit/adaptive_reading_schedule_test.dart test/unit/reading_plan_repository_test.dart test/unit/reading_journey_progress_test.dart`
  - Exit 0
  - Adaptive, lifecycle, repository, migration, and progress tests passed

- `flutter test test/widget/reading_plans_test.dart test/widget/reading_journey_experience_test.dart test/widget/home_test.dart test/widget/navigation_test.dart`
  - Exit 1 during one stale pre-Phase-3 scroll assertion
  - Reading Plans and Home/navigation portions otherwise passed

- `flutter test test/widget/reading_journey_experience_test.dart`
  - Exit 0 after updating the scroll target
  - Reader integration and explicit completion test passed

- `flutter analyze`
  - Exit 1
  - 12 existing informational style lints plus an existing Phase 1 database line
  - No Phase 3 warning or error

No full Flutter test suite was run.

## J. Device verification

NOT VERIFIED.

No emulator or physical device notification run was performed. Android
manifest receivers and permissions were added, but exact-alarm behavior,
reboot recovery, timezone/DST changes, system restrictions, and tap navigation
require device verification.

## K. Known limitations

- Adaptive adjustment acceptance does not yet move/rebalance chapter assignments
- Notification tap navigation is not fully guaranteed
- Notification scheduling suppresses a completed-journey reminder but cannot
  yet filter individual already-completed daily chapters from notification text
- Full synchronization is not implemented
- Automatic rescheduling after reboot happens through app startup rather than
  a verified background rescheduler
- Full historical v8 migration equivalence remains unverified
- No full-suite or device-level verification claim is made

## L. Full feature verification

Verified in source and targeted tests:
- Existing reader route and reader integration
- Opening/completion separation
- Daily and overall progress
- Calendar and book progress
- Reading ahead
- Phase 1.1 foreign-key and ownership checks
- User-history lifecycle operations
- Database reopen/migration behavior
- One-active-journey constraint

Not yet verified as a complete production flow:
- On-device notification delivery
- Notification tap navigation
- Real adaptive assignment acceptance
- Full regression suite

## M. Final production verdict

CONDITIONAL PASS

Core Phase 3 offline data, lifecycle, adaptive analysis, and reminder
infrastructure are implemented and tested, but production release should wait
for adaptive assignment acceptance, notification tap navigation, and
device-level reboot/tap/permission verification.
