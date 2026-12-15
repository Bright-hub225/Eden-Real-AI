# Eden Reading Plans Phase 1.1 Remediation Report

## Assessment

**CONDITIONAL PASS.** The runtime foreign-key, arrangement-validation, and
progress-ownership defects have been corrected and tested. The end-date
semantics still require product approval. Migration tests now exercise a
representative, populated database, but the complete historical v8 schema
cannot be independently certified from the available repository evidence.

No Phase 2 behavior was added.

## Repository preservation

Before editing, the repository was on `main` with 263 status rows: 201 staged,
68 unstaged, and 48 untracked. At completion it had 264 rows: 201 staged,
69 unstaged, and 49 untracked. The one additional unstaged entry is the
necessary update to a pre-existing staged database-service test; the one
additional untracked entry is this report. The worktree already contained
extensive user changes. No reset, clean, stash, or revert was performed.
Changes were confined to the database connection, Reading Plans validation and
ownership methods, related tests, the database schema documentation, and this
report. The pre-existing staged database-service test was changed only to
update its stale schema-version expectation from 7 to 9.

All migration and foreign-key tests use disposable databases under the system
temporary directory. The packaged Bible database and application user database
were not modified.

## 1. SQLite foreign-key enforcement

**Root cause:** `UserDatabaseService.open()` did not configure SQLite foreign
keys, so declared relationships were not enforced by the runtime connection.

**Correction:** Added `onConfigure` to the `sqflite` `openDatabase` call and
execute `PRAGMA foreign_keys = ON` there. This runs for each newly opened
connection before schema creation, upgrades, or application queries; no schema
version change was needed.

**Tests:** The disposable-database test verifies `PRAGMA foreign_keys = 1`,
rejects an orphan preference row, inserts valid journey-linked history,
reopens the database and rechecks enforcement and existing user data, then
deletes a journey and verifies the intended cascades.

Files: [user_database_service.dart](lib/core/database/user_database_service.dart),
[reading_plan_repository_test.dart](test/unit/reading_plan_repository_test.dart),
[database_schema.md](docs/database_schema.md).

## 2. Arrangement validation

**Root cause:** Old/New validation only checked that each Testament's chapters
were internally ordered; Balanced validation only checked per-book chapter
order. Those checks accepted schedules that did not follow the selected
arrangement.

**Correction:** Old/New validation now checks each next chapter against the
existing proportional Testament-interleaving rule and each Testament's
canonical progression. Balanced validation checks per-book progression and
tracks category completion proportions across the entire chapter sequence. Its
allowance derives from the generator's existing four-chapter batch size and
smallest category size; it does not compare daily dates or workload grouping
against a regenerated schedule. The generator and validator use the same
existing `_genreCategory` definitions.

**Tests:** Added negative cases for reordered, missing, and duplicate chapters;
sequential OT-then-NT blocks; canonical order labeled Balanced; altered book
and chapter identifiers; and incorrect or missing dates. Existing generated
schedule tests still validate all 15 supported combinations. Chronological
generation remains unavailable and does not fall back to canonical order.

File: [reading_schedule_engine.dart](lib/features/reading_plans/domain/reading_schedule_engine.dart),
[reading_schedule_engine_test.dart](test/unit/reading_schedule_engine_test.dart).

## 3. Progress-history ownership

**Root cause:** Opening and completion history reads filtered only by journey
ID and did not verify that the journey belonged to the repository's user.

**Correction:** Both read methods first check the journey row using the
repository's existing user predicate. An unknown or other user's journey
returns an empty result; valid owned journeys continue to return their history.
No records are deleted or reassigned.

**Tests:** Two users receive separate active journeys and history. Tests verify
each user can read their own openings and completions, one user receives no
history for the other's or an unknown journey, and both users' underlying
records remain present.

Files: [reading_plan_repository.dart](lib/features/reading_plans/data/reading_plan_repository.dart),
[reading_plan_repository_test.dart](test/unit/reading_plan_repository_test.dart).

## 4. Version 8 to 9 migration evidence

**Correction and coverage:** Kept the original isolated v8 migration test and
added a populated representative fixture. It contains user, study, research,
AI, legacy reading-plan, journey, assignment, opening, and completion data.
The fixture exercises the normal versioned database-open lifecycle, checks row
counts and journey association, checks post-migration foreign keys and
`foreign_key_check`, reads data through the study and Reading Plans
repositories, closes and reopens the database, and verifies that records are
not duplicated or lost on a subsequent open.

**Evidence limitation:** A complete historical v8 schema source or disposable
v8 database copy is not present in the repository history. The tracked baseline
is version 5, the pre-existing staged database-service version is 7, and the
only v8 table-definition evidence available was the prior minimal migration
fixture for the two progress tables. Accordingly, the representative test
starts from the current production schema and reconstructs those two known v8
chapter-scoped foreign keys before setting `user_version` to 8. This verifies
the migration against a populated database and the known changed tables, but
does **not** prove equivalence to every table definition in an actual historical
v8 database. No complete migration-verification claim is made.

Files: [reading_plan_repository_test.dart](test/unit/reading_plan_repository_test.dart),
[user_database_service.dart](lib/core/database/user_database_service.dart).

## 5. Completion-date semantics

The current engine calculates the completion date as the calendar-month
anniversary and assigns a reading to every date from the start date through
that anniversary, inclusive (`calendarDayDistance + 1`). For example,
2025-01-01 through 2026-01-01 is 366 reading dates; a leap-year interval may
contain 367.

This is Option A's current behavior. No existing product decision establishing
that the anniversary must be a reading day (rather than the exclusive boundary
in Option B) was found. The generator was **not changed**. Product approval is
required before changing or treating this as the final intended duration
semantics.

## Files changed

- [user_database_service.dart](lib/core/database/user_database_service.dart)
- [reading_schedule_engine.dart](lib/features/reading_plans/domain/reading_schedule_engine.dart)
- [reading_plan_repository.dart](lib/features/reading_plans/data/reading_plan_repository.dart)
- [reading_schedule_engine_test.dart](test/unit/reading_schedule_engine_test.dart)
- [reading_plan_repository_test.dart](test/unit/reading_plan_repository_test.dart)
- [eden_database_service_test.dart](test/unit/eden_database_service_test.dart)
- [database_schema.md](docs/database_schema.md)
- [EDEN_READING_PLANS_PHASE_1_1_REMEDIATION_REPORT.md](EDEN_READING_PLANS_PHASE_1_1_REMEDIATION_REPORT.md)

## Verification results

Commands and outcomes:

- `dart format lib/core/database/user_database_service.dart lib/features/reading_plans/domain/reading_schedule_engine.dart lib/features/reading_plans/data/reading_plan_repository.dart test/unit/reading_schedule_engine_test.dart test/unit/reading_plan_repository_test.dart` — exit 0.
- `flutter test test/unit/reading_schedule_engine_test.dart test/unit/reading_plan_schedule_service_test.dart test/unit/reading_plan_repository_test.dart test/widget/reading_plans_test.dart --reporter expanded --timeout 5m` — exit 0; 26 tests passed.
- `flutter test test/widget/home_test.dart test/widget/navigation_test.dart test/unit/user_study_repository_profile_test.dart test/unit/settings_test.dart --reporter expanded --timeout 5m` — exit 0; 19 tests passed.
- `flutter test test/unit/eden_database_service_test.dart --reporter expanded --timeout 5m` — exit 0; 9 tests passed.
- `flutter test --reporter expanded --timeout 5m` — first run exited 1 on the existing assertion that expected schema version 7; updated that directly related assertion to version 9. Final rerun exited 0; all 407 tests across 58 test files passed.
- `flutter analyze` — exit 1 because the project reports 12 `info`-severity `curly_braces_in_flow_control_structures` lints; it reported no warnings or errors. The reported lines are in existing code, including the pre-existing conditional in `user_database_service.dart`; no new analyzer diagnostic was reported in the changed validation or repository methods.

## Remaining limitations

1. Product approval is outstanding for whether the anniversary is a reading
   day or an exclusive completion boundary.
2. Complete historical v8 schema equivalence remains unverified because no
   authoritative v8 schema source or database copy was available.
3. Full `flutter analyze` exits nonzero on existing informational lints; these
   unrelated style findings were not changed.
