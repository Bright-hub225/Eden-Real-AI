# Eden Home intelligence

## Activity signals
Home currently reads only real local signals that exist: latest reading progress, bookmark count, highlight count, note count, and the date-stable weighted-random Daily Scripture. Verse selection favors Pauline epistles (70%), with the Old Testament and other New Testament books each receiving 15%. Authentication and connectivity are not yet backed by live providers; Home therefore reports the current local-first mode without claiming cloud state.

## Recommendation rules
`HomeRecommendationService` is deterministic:

1. Recent reading progress produces Continue Reading.
2. Any saved bookmark, highlight, or note produces Continue Personal Study.
3. No local activity produces Start Exploring Scripture.

No theology, identity, or sensitive personal characteristics are inferred from activity.

## Provider architecture
`homeDashboardProvider` loads `HomeActivityService`, which aggregates a bounded Bible repository Daily Scripture query and a local user-study summary. Widgets render the resulting `HomeDashboardData`; recommendation logic is outside the widget tree.

## Refresh behavior
The provider loads when Home is entered. Future work should invalidate it after progress/bookmark/note changes and use focused providers for independent cards.

## Offline behavior
Home uses the canonical local Bible database and separate local user database. It remains useful offline. Cloud and AI availability are not represented as successful when unconfigured.

## Empty and error states
No progress produces Start Exploring Scripture. No saved study produces an explanatory empty state. Aggregation errors render a bounded Home error state instead of crashing the app.

## Testing strategy
Test the recommendation rules with empty, progress, and saved-study fixtures. Test Home widget states with a provider override using local in-memory/test repositories. Add persistence restart tests for the user database.
