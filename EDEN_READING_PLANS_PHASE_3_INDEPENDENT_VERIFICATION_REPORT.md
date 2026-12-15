# Eden Reading Plans - Phase 3 Independent Verification Report

## A. Executive verdict

**FAIL**

Phase 3 is not production-ready. Core lifecycle and repository work is
substantially present, and targeted data/reader tests pass, but the advertised
adaptive scheduler has no acceptance/persistence workflow, and the reminder
system has confirmed correctness gaps around completion cancellation, timezone
handling, and notification-tap initialization.

The defects are not merely unverified assumptions:

- Adaptive proposals cannot be accepted or persisted.
- Completing a journey does not cancel pending Reading Plans reminders.
- Reminder bodies do not exclude chapters already completed.
- Reminder timezone setup uses a Dart/Windows time-zone name as an IANA location
  and falls back to UTC, so user reminder time is not reliably honored.
- Notification initialization has no response callback or launch-response
  handling, so tapping a reminder is not verified to open Reading Plans.

## B. Repository integrity

Initial state:

- Branch: `main`
- Recent commits: `d1cf4c9 WOR`, `6a7e3fd ...`, `c474387 ...`,
  `03e3827 ...`, `a697bff ...`
- The worktree contained extensive staged, unstaged, and untracked changes
  across Eden AI, Bible, Reading Plans, Android, tests, and documentation.
- Initial unstaged diff summary: 72 files, 6310 insertions, 1426 deletions.
- Initial staged diff summary: 201 files, 48111 insertions, 2158 deletions.
- Initial status included the pre-existing Phase 3 implementation report and
  Reading Plans source/tests as staged or untracked entries.

Final state:

- The audit created only
  `EDEN_READING_PLANS_PHASE_3_INDEPENDENT_VERIFICATION_REPORT.md`.
- No tracked source, test, manifest, dependency, database, or implementation
  report was modified by the audit.
- The existing staged/unstaged/untracked work remained present.
- The test runner created normal build/test cache output but no tracked source
  change was attributable to the audit.

No reset, clean, stash, revert, restore, checkout, deletion, or source
modification was performed.

## C. Implementation verification matrix

| Feature | Claimed implementation | Actual implementation found | Verification performed | Result | Evidence |
|---|---|---|---|---|---|
| Adaptive missed-reading proposals | Detect missed work and propose adjustment | The domain calculator detects missed days and computes workload averages | Code trace and unit tests | PARTIAL | `adaptive_reading_schedule.dart:24-68`; test passed |
| Adaptive acceptance | Review and accept/persist adjustment | Only Keep Original and Review; review dialog has Close only | UI/code trace | FAIL | `active_reading_journey_screen.dart:892-931` |
| Rejected adjustment | Preserve original schedule | No mutation occurs; snackbar confirms unchanged | Code trace | PASS | `active_reading_journey_screen.dart:916-919` |
| Reading ahead | Exclude completed chapters | Progress and adaptive snapshots exclude completed chapter keys | Unit and code trace | PASS | `reading_journey_progress.dart:103-135`, `adaptive_reading_schedule.dart:42-60` |
| Journey lifecycle | Active/paused/completed/cancelled transitions | Repository supports active, paused, completed, cancelled; UI pause/resume/archive | Code trace and tests | CONDITIONAL PASS | `reading_plan_repository.dart:99-181`, history screen |
| Journey history | Show historical journeys | History provider/repository and history screen are present | Code trace and widget suite | PASS | `reading_journey_history_screen.dart:9-198` |
| Reminder preferences | Enabled, time, adaptive, reading ahead | Preferences persist offline through repository | Code trace and repository tests | PASS | `reading_plan_repository.dart:44-96` |
| Android local reminders | Local notification package/channel/scheduling | Package, channel, scheduling, cancel/reschedule exist | Code trace; no device | PARTIAL | `reading_plan_reminder_service.dart:21-136` |
| Notification tap | Open active Reading Plans screen | Payload is set, but no response callback or launch handling exists | Code search | FAIL | No `onDidReceiveNotificationResponse` in reminder implementation |
| Schema version 10 | Add lifecycle columns safely | Version increment and additive ALTER migration exist | Migration tests and reopen tests | CONDITIONAL PASS | `user_database_service.dart:5-17,82-143,207-244` |
| Automatic completion | Completion at 1,189 chapters | Transaction counts assigned completions and sets completed status | Code trace and repository test coverage | PASS | `reading_plan_repository.dart:342-388` |
| One-active rule | Prevent multiple active journeys | Repository transaction and unique partial index enforce it | Code and tests | PASS | repository activation and schema index |

## D. Adaptive scheduling findings

### P3-001 - Adaptive acceptance is not implemented

- Severity: **HIGH**
- Affected feature: Adaptive scheduling
- File:
  [active_reading_journey_screen.dart](/C:/Users/Personal/Desktop/Eden/lib/features/reading_plans/presentation/active_reading_journey_screen.dart:892)
- Evidence:
  - The card offers only `Keep original schedule` and `Review adjustment`.
  - `Review adjustment` opens an informational dialog with only `Close`.
  - No accept action calls `replaceSchedulePreservingProgress`.
  - No adjusted `ReadingPlanSchedule` is generated or persisted.
  - `AdaptiveReadingProposal` contains calculated averages but no
    reassigned chapter list or future assignments.
- Expected: user can reject or accept a deterministic adjusted schedule,
  with accepted assignments persisted transactionally.
- Actual: user cannot apply an adjustment.
- Impact: missed readings cannot be recovered through the advertised adaptive
  product workflow.
- Remediation: implement a validated schedule proposal plus review/accept/reject
  persistence in a later phase.

### P3-002 - Missed-day calculation omits impossible-work explanation

- Severity: **MEDIUM**
- Affected feature: Impossible workloads
- File:
  [adaptive_reading_schedule.dart](/C:/Users/Personal/Desktop/Eden/lib/features/reading_plans/domain/adaptive_reading_schedule.dart:24)
- Evidence:
  - If no remaining reading days exist, `propose()` returns null.
  - The UI has no explanation that the plan cannot fit within the original
    remaining period.
- Expected: explain impossible workloads and offer safe alternatives.
- Actual: no proposal or explanation is shown.
- Impact: missed all remaining days produces silent behavior with no recovery
  guidance.
- Remediation: add explicit impossible-schedule state and user alternatives.

### P3-003 - Adaptive tests do not cover acceptance or arrangements

- Severity: **MEDIUM**
- Affected feature: Adaptive scheduling tests
- Files:
  [adaptive_reading_schedule_test.dart](/C:/Users/Personal/Desktop/Eden/test/unit/adaptive_reading_schedule_test.dart)
- Evidence:
  - Tests cover basic missed-day proposal and all-complete.
  - No Canonical/Old-New/Balanced arrangement result is tested.
  - No read-ahead mixed test is included in this test file.
  - No acceptance, rejection, rollback, or restart test exists.
- Impact: automated evidence does not establish a complete adaptive scheduler.
- Remediation: add proposal acceptance/persistence and arrangement/rollback
  tests before declaring adaptive scheduling complete.

## E. Reading-ahead and completion findings

### P3-004 - Completion logic is idempotent and reading ahead is preserved

- Severity: **CONFIRMED PASS**
- Evidence:
  - Completion uses an assigned-chapter uniqueness primary key.
  - `_ensureAssignedChapter()` prevents unassigned completions.
  - Progress derives unique chapter keys and does not count openings.
  - Completion timestamps are preserved in dedicated completion rows.
- Files:
  [reading_plan_repository.dart](/C:/Users/Personal/Desktop/Eden/lib/features/reading_plans/data/reading_plan_repository.dart:342),
  [reading_journey_progress.dart](/C:/Users/Personal/Desktop/Eden/lib/features/reading_plans/domain/reading_journey_progress.dart:103)

### P3-005 - Journey completion is not tied to reminder cancellation

- Severity: **HIGH**
- Affected feature: Completed journey reminders
- Files:
  [reading_plan_repository.dart](/C:/Users/Personal/Desktop/Eden/lib/features/reading_plans/data/reading_plan_repository.dart:342),
  [active_reading_journey_screen.dart](/C:/Users/Personal/Desktop/Eden/lib/features/reading_plans/presentation/active_reading_journey_screen.dart:180)
- Evidence:
  - The repository automatically sets status to `completed`.
  - `_completeChapter()` invalidates providers but does not call
    `cancelJourney()`.
  - No lifecycle observer cancels reminders on status completion.
  - Pending notifications remain scheduled for up to the next 60 future days.
- Expected: completion cancels all active Reading Plans reminders.
- Actual: completed journey can continue generating delivered reminders.
- Impact: misleading notifications after the user finishes the entire Bible.
- Remediation: cancel reminders transactionally after completion UI or add
  lifecycle-level reminder cancellation whenever status becomes completed.

### P3-006 - Individual completed chapters are still named as outstanding

- Severity: **MEDIUM**
- Affected feature: Reminder body accuracy
- File:
  [reading_plan_reminder_service.dart](/C:/Users/Personal/Desktop/Eden/lib/features/reading_plans/data/reading_plan_reminder_service.dart:95)
- Evidence:
  - Scheduling uses `day.chapters.length`, not journey completion/opening
    history.
  - It does not receive or load completed chapter records.
  - A later chapter completed ahead can still be mentioned in a pending reminder.
- Expected: reminders mention only outstanding reading.
- Actual: scheduled reminder text is based only on assigned count.
- Impact: misleading reminders.

## F. Journey lifecycle and history findings

State transition matrix:

| Transition | Implemented | Persisted | UI | Reminders | Result |
|---|---|---|---|---|---|
| Active -> Paused | Yes | Yes | Pause control | Cancels pending reminders | PASS |
| Paused -> Active | Yes | Yes | Resume button | Reschedules active journey | PASS |
| Active -> Completed | Yes | Yes, with date | Automatic after 1189 | No cancellation call | HIGH defect |
| Active -> Archived/cancelled | Yes | Yes | Confirmation | Cancels pending reminders | PASS |
| Paused -> Archived/cancelled | Yes | Yes | Confirmation in history | Cancels pending reminders | PASS |
| Completed -> Archived/cancelled | Repository does not allow | No UI archive action | Not offered | Not applicable | NOT IMPLEMENTED |
| Archived -> Reopen | Not implemented | No | No reopen | No | NOT IMPLEMENTED |
| Active -> second active | Blocked by transaction and unique index | Yes | Existing journey conflict | No new active reminder | PASS |

History is owner-scoped and read through `_userWhere`. Essential facts and
completion timestamps remain in the journey/completion tables.

### P3-007 - Completed journeys cannot be explicitly archived

- Severity: **LOW/MEDIUM**
- Affected feature: Journey lifecycle
- File:
  [reading_journey_history_screen.dart](/C:/Users/Personal/Desktop/Eden/lib/features/reading_plans/presentation/reading_journey_history_screen.dart:120)
- Evidence:
  - Completed journeys show a `Start a new journey` action only.
  - `_setJourneyStatus()` disallows completed -> cancelled.
- Expected: archive support only if product chooses to support it.
- Actual: completed histories persist and remain separate, but explicit
  completed-journey archive is unavailable.
- Impact: limited lifecycle management but no data-loss risk.

### P3-008 - Account sign-out/in does not invalidate reminder sync

- Severity: **MEDIUM**
- Affected feature: Account isolation/reminders
- File:
  [eden_launch_app provider](/C:/Users/Personal/Desktop/Eden/lib/app/app.dart:16)
- Evidence:
  - `readingPlanReminderSyncProvider` watches active journey provider.
  - The repository user identity follows authentication, but reminder sync
    provider is not explicitly tied to account-switch completion.
  - No test covers account switch and reminder cancellation.
- Expected: no previous account's reminder can survive account switch.
- Actual: since local reminders are keyed by journey ID and active provider
  is account-scoped, likely resync occurs, but it is not independently verified.
- Result: NOT VERIFIED.

## G. Notifications findings

### P3-009 - Time-zone setup is not reliable on Android

- Severity: **HIGH**
- Affected feature: Reminder time/time zones
- File:
  [reading_plan_reminder_service.dart](/C:/Users/Personal/Desktop/Eden/lib/features/reading_plans/data/reading_plan_reminder_service.dart:21)
- Evidence:
  - `DateTime.now().timeZoneName` can be an abbreviation or Windows identifier,
    not necessarily an IANA location such as `Europe/Paris`.
  - The code passes that string to `tz.getLocation()`.
  - Failure falls back to `tz.UTC`.
- Expected: schedule in the device's IANA local timezone and safely update DST.
- Actual: many devices fall back to UTC.
- Impact: reminder may fire at the wrong local hour.

### P3-010 - Notification tap handling is absent

- Severity: **HIGH**
- Affected feature: Notification navigation
- File:
  [reading_plan_reminder_service.dart](/C:/Users/Personal/Desktop/Eden/lib/features/reading_plans/data/reading_plan_reminder_service.dart:29)
- Evidence:
  - `_plugin.initialize()` is called with settings only.
  - No `onDidReceiveNotificationResponse` callback is registered.
  - No `getNotificationAppLaunchDetails()` handling exists.
  - A payload `/reading-plans/active` is scheduled but never consumed here.
- Expected: tapping a reminder opens `/reading-plans/active`.
- Actual: tap response is not handled.
- Impact: reminder may open Eden only or leave no deterministic Reading Plans
  navigation.

### P3-011 - Reboot/app-update delivery is not independently verified

- Severity: **MEDIUM**
- Affected feature: Android reboot and process lifecycle
- Files:
  [AndroidManifest.xml](/C:/Users/Personal/Desktop/Eden/android/app/src/main/AndroidManifest.xml:1),
  [reading_plan_reminder_service.dart](/C:/Users/Personal/Desktop/Eden/lib/features/reading_plans/data/reading_plan_reminder_service.dart)
- Evidence:
  - Required receivers are declared.
  - The package has scheduled-notification reboot receivers.
  - No app startup reschedule callback verifies restored notifications.
  - The app restarts reminder sync but exact inexact scheduling limits remain.
- Result: NOT VERIFIED/real-device risk.
- Note: `adb` was unavailable in this audit environment.

### P3-012 - Reminder limits and cancellation are incomplete

- Severity: **MEDIUM**
- Affected feature: Scheduling/cancellation
- File:
  [reading_plan_reminder_service.dart](/C:/Users/Personal/Desktop/Eden/lib/features/reading_plans/data/reading_plan_reminder_service.dart:78)
- Evidence:
  - Only 60 upcoming notifications are scheduled.
  - `cancelJourney()` ignores journey ID and cancels all Eden-range pending
    notifications.
  - Cancellation range could overlap unrelated plugin notification IDs.
  - It reschedules from scratch on settings changes.
- Impact: long journeys depend on app process/resync; cancellation is
  conservative rather than journey-specific.

### P3-013 - No notification service tests

- Severity: **MEDIUM**
- Affected feature: Reminder reliability
- Evidence:
  - No test file references `flutter_local_notifications`, timezone setup,
    scheduling, cancellation, or reminder service.
- Impact: permission, duplicate, timezone, reboot, and cancellation behavior
  has no automated evidence.

### P3-014 - Permission denial behavior is limited

- Severity: **MEDIUM**
- Affected feature: Android 13+ permission UX
- File:
  [active_reading_journey_screen.dart](/C:/Users/Personal/Desktop/Eden/lib/features/reading_plans/presentation/active_reading_journey_screen.dart:1010)
- Evidence:
  - The UI requests permission every time the user enables reminders.
  - The preference is rolled back to false if denied.
  - There is no persisted permanent-denial or settings-deep-link state.
- Expected: denial should be honest and repeated prompts avoided.
- Actual: app does not permanently remember denial, but Android may suppress
  the system prompt while still returning denied.
- Impact: confusing settings behavior; no clear permanent-denial guidance.

## H. Database findings

### P3-015 - Schema version 10 migration is additive and preserves records

- Severity: **CONFIRMED PASS**
- Evidence:
  - Current `UserDatabaseService.version` is 10.
  - Version 9 to 10 adds four lifecycle/schedule columns with defaults.
  - Migration tests passed for 7, 8, representative v8, reopen, and foreign key
    checks.
  - Foreign-key enforcement remains enabled before migrations.
- Limit: the repository does not include a complete authoritative historical v9
  fixture, though representative tests pass.

### P3-016 - Full-suite stale version assertion

- Severity: **MEDIUM**
- Affected feature: Regression suite
- File:
  [eden_database_service_test.dart](/C:/Users/Personal/Desktop/Eden/test/unit/eden_database_service_test.dart:218)
- Evidence:
  - The full suite failed at:
    `expect(UserDatabaseService.version, 9)`.
  - Actual source version is 10.
- Impact: repository full suite is currently non-green.
- Remediation: update this directly related test assertion to version 10.

### P3-017 - Adaptive schedule history fields are insufficient

- Severity: **MEDIUM**
- Affected feature: Adaptation history
- Evidence:
  - `schedule_version` exists on the journey.
  - No adaptive proposal table, rejected/accepted state, proposal payload,
    accepted timestamp, or old-schedule snapshot table exists.
- Impact: even after a future adaptive implementation, history may not be
  sufficient to audit proposal decisions or reproduce schedule versions.

## I. Offline-first and security findings

Opening the active journey, viewing assignments, history, pausing/resuming,
completing chapters, and saving preferences are local SQLite operations. The
Bible database remains separate and reminder scheduling is local.

No Reading Plans cloud synchronization was found.

Owner boundaries:

- Active journey reads are filtered by `_userWhere`.
- History reads are filtered by `_userWhere`.
- Lifecycle updates include user predicates.
- Opening/completion reads verify journey ownership.
- Preference updates verify journey ownership.

No cross-user Reading Plans read/write defect was found in this audit.

## J. UI and navigation findings

Confirmed:

- Reading Plans discovery and preview routes exist.
- Active journey and history routes exist.
- Reader route is reused for assigned chapters.
- Explicit completion confirmation exists.
- Calendar, book progress, and Home card are present.
- Archive action explicitly preserves assignments and history.

Defect:

- The adaptive card does not expose a true accept action.
- There is no completion celebration or dedicated completed-journey screen.
- Completed journeys remain in history but do not provide explicit archive.
- Notification tap route is not handled.

## K. Testing evidence

| Command | Exit | Result |
|---|---:|---|
| `flutter test test/unit/adaptive_reading_schedule_test.dart test/unit/reading_journey_progress_test.dart test/unit/reading_plan_repository_test.dart` | 0 | 13 tests passed |
| `flutter test test/widget/reading_plans_test.dart test/widget/reading_journey_experience_test.dart test/widget/home_test.dart test/widget/navigation_test.dart` | 0 | 11 tests passed |
| `flutter analyze` | 1 | 12 existing informational lints; no Phase 3 warning/error |
| `flutter test` | 1 | 412 passed, 1 failed; stale version-9 assertion at `eden_database_service_test.dart:218` |
| `adb devices` | 1 | `adb` unavailable; no device verification |

The full suite result was 412 passed and 1 failed.

No notification service test was found.

## L. Phase 1 and Phase 2 regression findings

Verified intact:

- Anniversary-inclusive schedule generation remains unchanged.
- Canonical, Old/New, and Balanced engine/validation architecture remains.
- Chronological remains unavailable.
- Foreign-key configuration remains before migrations/queries.
- Opening and completion remain separate.
- Completion is idempotent and journey-scoped.
- Reading ahead is recognized through unique completion keys.
- Existing `/bible` route is used.
- Calendar and book progress remain source snapshot derived.
- Home card uses persisted progress.

The full suite's only failure is the stale version assertion, not a Reading Plans
schedule or reader regression.

## M. Defect register

| ID | Severity | Feature | Evidence summary | Recommended remediation |
|---|---|---|---|---|
| P3-001 | HIGH | Adaptive acceptance | Proposal can be reviewed but not accepted/persisted | Generate, review, validate, accept, and transactionally replace schedule |
| P3-005 | HIGH | Completion reminder cancellation | Completed journey leaves pending notifications scheduled | Cancel reminders on completion status transition |
| P3-009 | HIGH | Reminder timezone | Device name used as IANA location; UTC fallback | Resolve an IANA zone and test DST/timezone changes |
| P3-010 | HIGH | Notification tap | Payload set but no response callback | Add launch/response routing to `/reading-plans/active` |
| P3-002 | MEDIUM | Impossible schedules | No remaining-day explanation | Add impossible-workload state |
| P3-003 | MEDIUM | Adaptive tests | Missing arrangement/accept/rollback coverage | Add focused adaptive persistence tests |
| P3-006 | MEDIUM | Reminder accuracy | Completed/ahead chapters may appear outstanding | Load completion history before notification text |
| P3-007 | LOW/MEDIUM | Journey lifecycle | Completed journey cannot be archived through UI | Decide and implement completed archive transition if required |
| P3-008 | MEDIUM | Account switch | No notification/account-switch test | Add account-change resync/cancel test |
| P3-011 | MEDIUM | Reboot | Receiver presence only | Add real-device reboot/update verification |
| P3-012 | MEDIUM | Reminder scheduling | 60-item limit and broad cancellation | Add journey-specific IDs and bounded rescheduling strategy |
| P3-013 | MEDIUM | Notification tests | No notification service tests | Add mocked permission/schedule/cancel tests |
| P3-014 | MEDIUM | Permission denial | No permanent-denial state or settings guidance | Store denial UX state and provide settings action |
| P3-016 | MEDIUM | Full suite | Stale version-9 assertion | Update test expectation to 10 |
| P3-017 | MEDIUM | Schedule history | No proposal/adaptation history table | Add proposal/version history if adaptive acceptance is implemented |

## N. Production readiness decision

1. Is adaptive scheduling production-ready? **NO** - proposals exist but
   accepted schedules cannot be persisted.
2. Is schedule acceptance fully implemented? **NO** - no accept action or
   replacement workflow.
3. Are journey lifecycle transitions reliable? **YES** - core active,
   paused, resume, archive, and completion transitions are persisted and
   constrained, subject to the reminder-cancellation defect.
4. Is journey history trustworthy? **YES** - history is owner-scoped and
   preserves assignments/completions; historical recalculation was not found.
5. Are local reminders production-ready? **NO** - timezone, tap, completion
   cancellation, and individual completion accuracy are unresolved.
6. Is Android reboot persistence verified? **NOT VERIFIED** - receivers exist,
   but no Android device or reboot test was available.
7. Is schema migration safe? **NOT VERIFIED** - targeted synthetic migration
   tests pass, including reopen and foreign-key checks, but an authoritative
   historical v9 fixture remains unavailable.
8. Is offline operation reliable? **YES** - core Reading Plans database and
   progress paths are local and targeted tests pass.
9. Are account ownership boundaries enforced? **YES** - relevant repository
   reads/writes verify journey ownership; no cross-user defect was found.
10. Is the complete Reading Plans experience ready for release? **NO** - core
    adaptive and notification requirements remain incomplete or unverified.

## O. Recommended next step

Begin a narrowly scoped Phase 3.1 remediation in this order:

1. Implement adaptive proposal acceptance, validation, transactional assignment
   replacement, and rejected/accepted history.
2. Cancel pending reminders immediately on journey completion, pause, archive,
   and preference disable.
3. Fix IANA timezone resolution and notification tap routing.
4. Filter reminder text using persisted completion records and address
   journey-specific cancellation/rescheduling.
5. Add notification service tests and account-switch/reboot coverage.
6. Update the stale version-9 full-suite assertion.
7. Add real-device Android verification for permission, delivery, tap, timezone,
   reboot, app update, and cancellation.

