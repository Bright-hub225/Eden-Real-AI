# EDEN BIBLE DIAGNOSTICS ARCHITECTURE FIX

## Root cause

The user-facing Bible reader and research screens were invoking expensive database introspection during render. In practice, the screens were calling `inspectDatabase()` from the repository while building the widget tree, which triggered SQLite schema inventory and table classification for the entire database before the relevant content was even rendered.

That caused two problems:

- screen initialization blocked on expensive schema work in ordinary navigation paths
- developer-only diagnostic logic leaked into read flows and made widget tests time out

This was especially visible in:

- `BibleReaderScreen` `_StudyToolsPanel`
- `DeepResearchScreen`
- `ScriptureExplorerScreen`

## Architectural correction

The fix separates ordinary Bible reading and research from developer diagnostics:

- user-facing screens now expose real, actionable Bible features instead of schema/inventory views
- diagnostics remain available as an explicit repository method, but they are no longer part of default UI render paths
- the Bible reader continues to load chapter content independently of diagnostics
- normal navigation is no longer dependent on database inventory or integrity checks

## Modified files

- `lib/features/bible/presentation/bible_reader_screen.dart`
  - replaced the diagnostics-driven study panel with actual study actions: Search Scripture and Research Scripture
  - removed the render-time `inspectDatabase()` call
- `lib/features/bible/presentation/deep_research_screen.dart`
  - converted the screen from a schema inventory display into a usable deep-research search screen backed by `BibleSearchRepository`
  - removed the render-time `inspectDatabase()` call
- `lib/features/bible/presentation/scripture_explorer_screen.dart`
  - removed the developer diagnostic block from the verse explorer flow
  - preserved chapter/verse context display without database inventory work

## Exact changes

1. Study tools are now functional affordances rather than a database metadata report.
2. Deep research now accepts queries and displays actual search results from the local Bible database.
3. Scripture Explorer keeps the verse context and AI preparation flow without invoking database diagnostics.
4. Database diagnostics remain explicit and developer-oriented rather than embedded in normal user screens.

## Validation

Executed:

- `flutter test test/unit/bible_repository_test.dart`
- `flutter test test/widget/bible_reader_search_test.dart`

Results:

- Unit tests: passed
- Widget tests: passed
- No timeouts after removing the render-time diagnostic dependency

## Remaining risks

- The project still contains a larger set of global database-introspection features elsewhere; they should remain developer-only and opt-in.
- Any future user-facing screen that calls `inspectDatabase()` during build will recreate the same architectural issue.
- The diagnostics API itself remains available for developer tooling and should not be used by application screens unless explicitly intended.
