# Eden Bible production readiness

## Release checks

- Run `flutter analyze` and `flutter test` from a clean terminal.
- Build with the intended Android signing configuration; do not use debug signing for production.
- Supply Supabase values through `--dart-define=SUPABASE_URL=...` and `--dart-define=SUPABASE_ANON_KEY=...`.
- Never place service-role keys, AI provider secrets, or test credentials in Flutter source.
- Keep `EDEN_BIBLE_FINAL_RESEARCH_1.0.db` read-only and verify its checksum before release.
- Confirm the diagnostic screen is not exposed through a normal production route.
- Verify offline Bible reading does not require Supabase.
- Verify AI requests use a secure server-side gateway.
- Review privacy policy, terms, licenses, and database provenance before publishing.

## Release command shape

```text
flutter build apk --release --dart-define=SUPABASE_URL=<configured-url> --dart-define=SUPABASE_ANON_KEY=<configured-anon-key>
```

The placeholders must be supplied outside source control by the release environment.
