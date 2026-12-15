# Eden Bible debug/release Supabase configuration parity audit

**Audit date:** 2026-12-07  
**Scope:** Read-only inspection. No application, Android, launch, environment, Supabase, or database configuration was changed. No build or install was run. This report contains no configuration values.

## Follow-up correction

The original conclusion below that the debug profile's `args` definitions were ineffective was too strong. Inspection of the installed Dart Code 3.148.0 launch schema shows the Flutter command shape as `flutter run (toolArgs) -t lib/main.dart (args)`. A Flutter 3.47.9 parser-only probe with a harmless define after `-t` reached device selection without an option-parsing error. This explains how the profile's `--dart-define` entries in `args` could be parsed by Flutter and why debug received configuration, even though `toolArgs` is the documented and unambiguous place for Flutter CLI options. No app was launched for the probe.

The release command lacked those definitions entirely. The implementation now uses one ignored local JSON source for both launch and release: VS Code passes it through `toolArgs`, and `tool/build_release.dart` validates it before invoking Flutter release mode. The detailed findings below describe the pre-change profile and release configuration.

## Executive finding

The release failure was caused by missing Flutter compile-time definitions: `AppConfig` reads `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `EDEN_GATEWAY_URL` with `String.fromEnvironment`, while `flutter build apk --release` supplied none. Those values therefore defaulted to empty strings. Supabase initialization was skipped, authentication was replaced with an unconfigured repository, and the Eden AI gateway was gated off.

The debug profile's definitions were parsed by Flutter despite being in `args`; the profile's placement was ambiguous, not evidence that debug lacked configuration. The release-size reduction is not evidence that Supabase was stripped: release mode and its Flutter optimizations are independent of whether compile-time configuration was supplied.

## Findings

### 1. VS Code launch configuration

Before standardization, [.vscode/launch.json](../.vscode/launch.json#L5) selected `Flutter App (Supabase)`, targeted `lib/main.dart`, and had no `cwd`, `toolArgs`, `env`, `envFile`, or `preLaunchTask`. The three definitions were inline in `args` at lines 10–12. They were parsed by Flutter as CLI options in the launch command; they are now supplied from the local define file through `toolArgs`.

| Definition | Present in launch file? | Origin in current profile | Effective compile-time status |
|---|---|---|---|
| `SUPABASE_URL` | PRESENT | Pre-change inline `args`; now local define file in `toolArgs` | Pre-change: parsed by Flutter CLI; current launch uses `toolArgs` |
| `SUPABASE_ANON_KEY` | PRESENT | Pre-change inline `args`; now local define file in `toolArgs` | Pre-change: parsed by Flutter CLI; current launch uses `toolArgs` |
| `EDEN_GATEWAY_URL` | PRESENT | Pre-change inline `args`; now local define file in `toolArgs` | Pre-change: parsed by Flutter CLI; current launch uses `toolArgs` |

No `.vscode/settings.json` or root `.env` file is present. The launch profile declares no environment variables or environment file. No other app-specific `String.fromEnvironment` definitions were found; `dart.vm.product` is Flutter's product-mode flag, not an application endpoint or credential.

Dart Code's [launch configuration reference](https://dartcode.org/docs/launch-configuration/) documents `toolArgs` for Flutter tool options and `args` after the target. Because the launch command does not insert an app-argument separator before the profile's options, Flutter's CLI parser recognizes the known `--dart-define` options there. Moving them to `toolArgs` removes this ambiguity.

### 2. Configuration and feature gating

- [lib/core/constants/app_config.dart](../lib/core/constants/app_config.dart#L18) reads the three required client definitions. Supabase is considered configured only when both URL and anon key are non-empty (lines 22–23); Eden gateway configuration depends on a non-empty gateway URL (line 24).
- [lib/main.dart](../lib/main.dart#L11) calls `Supabase.initialize` only when `hasSupabaseConfig` is true. No debug/release branch changes this behavior.
- [lib/app/providers/authentication_providers.dart](../lib/app/providers/authentication_providers.dart#L13) selects `UnconfiguredAuthenticationRepository` when Supabase configuration is absent; otherwise it uses the existing `SupabaseAuthenticationRepository` and the initialized Supabase client.
- [lib/features/authentication/presentation/authentication_screen.dart](../lib/features/authentication/presentation/authentication_screen.dart#L52) disables online sign-in/registration and displays a diagnostic when configuration is absent (lines 60–65, 92, 101). The diagnostic identifies the expected Supabase define names.
- [lib/app/providers/eden_ai_providers.dart](../lib/app/providers/eden_ai_providers.dart#L16) supplies `UnconfiguredEdenAiGateway` unless both Supabase and the gateway URL are configured. The gateway client also checks the gateway URL before making requests in [lib/features/eden_ai/data/eden_ai_gateway_client.dart](../lib/features/eden_ai/data/eden_ai_gateway_client.dart#L32).
- Eden AI requests use the authenticated Supabase session's access token to call the configured backend endpoint; the backend URL is client configuration, not a provider credential. The AI screen shows an unavailable-configuration gate when the endpoint is absent ([lib/features/eden_ai/presentation/eden_ai_screen.dart](../lib/features/eden_ai/presentation/eden_ai_screen.dart#L91)).
- `AppConfig.isRelease` is declared, but no release-only Supabase or Eden AI configuration path was found. Authentication architecture does not change between build modes.

### 3. Android/release build configuration

[android/app/build.gradle.kts](../android/app/build.gradle.kts#L33) has a release build type but no Gradle-generated environment values, `buildConfigField`, or injection of Dart defines. Its release signing configuration currently uses the debug signing config (lines 35–37); this is separate from the missing Supabase configuration and should not be used for a production-distributed APK.

Flutter compile-time values are supplied to Flutter's build invocation, not inferred from Android Gradle configuration. Therefore:

- `flutter build apk --release` selects Flutter release mode but supplies none of the three application definitions.
- The default values returned by `String.fromEnvironment` are empty, so the app takes its explicit offline/unconfigured paths.
- Supplying `--dart-define` values does not switch the build out of release mode or require debug artifacts. It preserves the release build's normal Flutter optimizations.

Existing documentation is incomplete for full parity: [docs/production_readiness.md](production_readiness.md#L18) shows a release command shape with only the two Supabase definitions, while [docs/AI_GATEWAY_SETUP.md](AI_GATEWAY_SETUP.md#L3) requires `EDEN_GATEWAY_URL` at Flutter build time. [docs/SUPABASE_SETUP.md](SUPABASE_SETUP.md#L7) documents the two Supabase definitions.

## Debug versus release parity before the fix

“MISSING” below refers to the effective compile-time value consumed by this app, not whether a similarly named string appears elsewhere in the launch file.

| Configuration | Debug: Flutter App (Supabase) | Release APK from `flutter build apk --release` |
|---|---|---|
| Supabase URL | PRESENT; supplied by launch CLI option | MISSING; no define was supplied |
| Supabase anon/publishable key | PRESENT; supplied by launch CLI option | MISSING; no define was supplied |
| Eden AI backend URL | PRESENT; supplied by launch CLI option | MISSING; no define was supplied |
| Other required definitions | No other app-specific Dart environment definitions found | No other app-specific definitions supplied |
| Authentication initialization | PRESENT when the configured launch is built; runtime auth was not tested in this audit | MISSING (skipped because `hasSupabaseConfig` is false) |
| Eden AI gateway availability | PRESENT when the configured launch is built; runtime gateway was not tested in this audit | MISSING (gated off because Supabase and gateway configuration are absent) |

## Security assessment

- Before standardization, the launch file contained inline Supabase URL, anon/publishable client key, and Eden gateway endpoint values. Their values are intentionally omitted here. The current launch file references the ignored local configuration file instead.
- A Supabase anon/publishable key is expected to be present in a mobile client and can be extracted from its package. Treat it as public; enforce authorization with Supabase Auth and correctly configured row-level security. Do not embed a service-role key.
- AI provider credentials and the Supabase service-role key belong only in the backend's secret/configuration manager. The Flutter app should receive only the backend endpoint and public Supabase client configuration.
- Avoid printing define values in build logs or command transcripts. Keep the local configuration file outside the repository and restrict access to it. Do not assume that a client-side value can be kept secret after compilation.

## Recommended production-safe approach

1. Use one local, untracked configuration source for the three client-side definitions. Keep it outside the repository (for example, in the user's profile directory), and have both VS Code and release builds read that same source. For VS Code, pass it through `toolArgs` using Flutter's `--dart-define-from-file`, not through app `args`.
2. Before release, run a preflight check that verifies the file exists and that `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `EDEN_GATEWAY_URL` are present and non-empty. Fail the build with a diagnostic that names only missing variables; never print their values. Add an equivalent clear startup diagnostic for unexpected missing configuration. The existing sign-in and AI screens already display user-facing unconfigured states, but the build currently can succeed without these values.
3. Keep the same `Supabase.initialize` / authentication-provider architecture. With both Supabase definitions supplied, initialization occurs before the app starts and the existing Supabase repository is selected. With the gateway URL also supplied, the authenticated Eden AI client can call the backend.
4. Keep release mode enabled. A normal `flutter build apk --release` invocation with the defines retains Flutter release optimizations and the APK-size benefit. `--split-per-abi` is an optional distribution choice, not required for configuration parity.
5. Keep privileged credentials server-side. The client file must contain only the public Supabase URL, anon/publishable key, and Eden gateway URL—never service-role, AI provider, or other backend secrets.

### Release build command

The Windows PowerShell release command now runs a preflight validation before invoking Flutter:

```powershell
dart tool/build_release.dart
```

The script invokes `flutter build apk --release --dart-define-from-file=config\eden.local.json`. It keeps release optimizations enabled. The local file is ignored by Git and shared with the VS Code profile.

## Remaining uncertainties

- The parser-only probe established that Flutter accepts the launch's define options after the target, but did not launch the app or verify a live Supabase request.
- This audit did not inspect a release APK. The follow-up release build is validated separately; the original plain command supplied none of the required values.
- The report does not verify the live Supabase project, backend deployment health, database policies, or signing/release-distribution setup.
