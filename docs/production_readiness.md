# Eden Bible production readiness

## Release checks

- Run `flutter analyze` and `flutter test` from a clean terminal.
- Build with the intended Android signing configuration; do not use debug signing for production.
- Supply client configuration through the ignored `config\eden.local.json`; use `dart tool/build_release.dart` so required values are validated before the release build.
- Configure a dedicated release keystore outside source control using `android/key.properties` or the `EDEN_RELEASE_*` environment variables described below. Release builds fail rather than falling back to debug signing.
- Never place service-role keys, AI provider secrets, or test credentials in Flutter source.
- Keep `tools/database_audit/eden_bible_complete.db` read-only and verify its checksum against `AppConfig.databaseAssetSha256` before release.
- Confirm the diagnostic screen is not exposed through a normal production route.
- Verify offline Bible reading does not require Supabase.
- Verify AI requests use a secure server-side gateway.
- Review privacy policy, terms, licenses, and database provenance before publishing.

## Release command

```text
dart tool/build_release.dart
```

The script runs `flutter build apk --release --dart-define-from-file=config\eden.local.json`. It keeps Flutter release optimizations enabled and fails before building when required definitions are missing or placeholders remain. Keep the local file out of source control; never include service-role or AI-provider secrets.

## Android release signing

Use an existing, organization-approved production keystore; do not replace or regenerate it when configuring a build. Keep the keystore outside the repository and retain a protected backup. The Android Gradle build reads the following keys from the ignored `android/key.properties` file, or from same-named environment variables (environment variables take precedence):

| `android/key.properties` key | Environment variable |
|---|---|
| `storeFile` | `EDEN_RELEASE_STORE_FILE` |
| `storePassword` | `EDEN_RELEASE_STORE_PASSWORD` |
| `keyAlias` | `EDEN_RELEASE_KEY_ALIAS` |
| `keyPassword` | `EDEN_RELEASE_KEY_PASSWORD` |

Use a plain `key=value` line for each property. A relative `storeFile` is resolved from the `android` directory; an absolute path is also accepted. Do not put passwords in source control, build logs, or command-line arguments. Android ignores `key.properties` and common keystore file formats.

Run `dart tool/build_release.dart --validate-only` to check the client configuration, HTTPS gateway URL, signing values, and keystore path without building. Then run `dart tool/build_release.dart` to build the APK. Both the script and Gradle reject missing signing configuration; a release build never uses the debug key. Confirm the delivered APK's signing certificate matches the organization's established release certificate before distribution.
