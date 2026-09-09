# Eden Home screen audit

## Existing Home Features
Previously Home showed a welcome message, a real database-backed Daily Scripture card, and links to the Bible reader and Deep Research.

## New Features Added
- Time-aware greeting.
- READ -> STUDY -> RESEARCH -> ASK positioning copy.
- Daily Scripture card with date, reference, copy, reader, research, and Eden AI actions.
- Start Reading card that opens the real Bible reader without inventing reading history.
- Compact Quick Actions for Bible, Research, Eden AI, and Notifications.
- Eden AI entry card that preserves the authentication gate.
- Reading habit, My Study, and Scripture Explorer empty states.
- Provider-driven next-step recommendation based on real local progress and saved-study counts.
- Dynamic My Study summary when local bookmarks, highlights, or notes exist.

## Features Reused
The Home screen reuses `BibleRepository.loadDailyVerse`, the existing GoRouter routes, the database-backed reader, Deep Research, Eden AI gate, and notification screen.

## Features Deferred
Reading plans, recent research, prayer, audio, connectivity, and cloud persistence remain deferred. Local progress, bookmarks, notes, and highlights now feed Home activity.

## Database Queries Added
No new schema assumptions were added. Home continues to call the repository's deterministic daily-verse query against the discovered real verse table.

## Providers Added
`homeDashboardProvider` and `homeActivityServiceProvider` aggregate the real Daily Scripture and local study summary for Home.

## Repositories Added
`UserStudyRepository` supplies progress and saved-study counts. `BibleRepository` remains the Daily Scripture source.

## Routes Added
None. Every Home action targets an existing route: `/bible`, `/bible/research`, `/eden-ai`, or `/notifications`.

## Supabase Changes
None. Home remains usable without authentication or Supabase.

## Offline Behavior
Daily Scripture and Bible navigation remain local. Empty states explain unavailable personal/cloud features rather than blocking reading.

## Performance Considerations
Daily Scripture remains one bounded repository query. Home does not scan the database or load full chapters. The widget tree is split into focused Home widgets.

## Accessibility
Actions use text plus icons, copy and navigation controls have tooltips where appropriate, text remains scalable, and empty states explain their purpose without relying on color alone.

## Testing Results
VS Code diagnostics are the available validation signal in the current environment. Flutter command execution has previously been blocked by a stale terminal batch prompt; fresh analyze/test results must be collected from a clean terminal.

## Remaining Improvements
Add persisted local progress/user-data storage, real search, plans, notes, bookmarks, highlights, connectivity status, and Riverpod async providers for Home cards once those feature layers exist.
