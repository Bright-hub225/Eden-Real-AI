# Eden Bible Storage Forensic Audit — Phase 3

**Scope:** Read-only Android device storage and release-delivery audit  
**Package:** `com.example.eden_bible`  
**Conclusion on historical 456 MB claim:** **PARTIALLY VERIFIED**

## 1. Executive summary

An authorized Android 13 device was connected. The installed package is a single,
debuggable base APK; no split APKs are installed. A read-only copy of that APK
was pulled to the isolated Phase 3 evidence directory. Its SHA-256 exactly
matches the historical Phase 1 original APK hash. This confirms that the
original binary remains installed on the device; it does not restore or replace
the earlier project-workspace copy that Phase 2 reported as overwritten.

Android `dumpsys diskstats` reports **288,821,248 bytes of app code**,
**145,809,408 bytes of app data**, and **290,816 bytes of cache**, totaling
**434,921,472 bytes (434.92 MB / 414.77 MiB)** for the currently installed
package. The private app directory contains the expected 56,283,136-byte
Bible database, whose SHA-256 matches the packaged database manifest, and a
separate 229,376-byte user database. No older Bible database copy, rollback
copy, partial staging file, WAL, or SHM file was found.

The historical “456 MB” figure is **PARTIALLY VERIFIED**, not reproduced
exactly: current Android package statistics are about 21.08 MB below 456 MB
if that figure uses decimal MB. The historic measurement's date, unit
convention, and Settings breakdown are unavailable. Android Settings itself
was not opened, and the system cache statistic does not reconcile with the
empty private `cache` directory.

No current experimental AAB or bundletool installation was found. Consequently,
this audit does not claim a measured Google Play device-specific download or
installation size. Existing Phase 2 artifact measurements are quoted only as
historical report results. Release signing is not production-ready: the
checked-in release build configuration explicitly signs with the Android debug
configuration.

No application source, Android configuration, database content, user data,
dependency, signing material, or existing APK/AAB was modified. Generated
evidence is isolated under `build/storage_audit_phase3/`; this report is the
requested documentation deliverable.

## 2. Evidence labels and measurement units

- **CONFIRMED** — directly measured or directly established from inspected
  source/configuration.
- **LIKELY** — supported by standard build/runtime defaults, but not verified
  against a current produced artifact.
- **NOT VERIFIED** — unavailable or not directly measured.
- **BLOCKED** — could not be measured in this audit because the required
  artifact/tool/access was unavailable.

Sizes are reported in bytes and, where useful, decimal MB (`1 MB =
1,000,000 bytes`) and binary MiB (`1 MiB = 1,048,576 bytes`). Android system
statistics and filesystem `du` results are separate measurement sources and
must not be added together.

## 3. Preservation and environment

### Git and audit output

The pre-measurement Git status and ignored-file snapshots are preserved at:

- `build/storage_audit_phase3/git-status-before.txt`
- `build/storage_audit_phase3/git-ignored-before.txt`

The recorded pre-audit state contained 219 changed or untracked paths:

| State | Paths |
|---|---:|
| Staged | 201 |
| Unstaged | 40 |
| Untracked | 11 |
| Distinct changed/untracked paths | 219 |
| Ignored status entries | 29 |

Staged and unstaged counts overlap. These pre-existing changes were not
reverted, staged, or otherwise altered. The 3 isolated evidence files listed
below were created for this audit. `build/` is ignored by Git.

### Preserved reports and database assets

| Item | Size | SHA-256 | Status |
|---|---:|---|---|
| Phase 1 report, `docs/EDEN_BIBLE_STORAGE_FORENSIC_AUDIT.md` | 45,073 bytes | `C38E375DD3EAC63B01B97251F9947F62AAF998A16A139467338FB6E071C5881E` | **CONFIRMED**, preserved |
| Phase 2 report, `docs/EDEN_BIBLE_STORAGE_FORENSIC_PHASE_2.md` | 29,791 bytes | `B667FAA92C3CE78A7D1885CD8C82B84D9B2263C67EACC8C1FF65429D88B7A8B3` | **CONFIRMED**, preserved |
| Packaged database, `assets/database/eden_bible_complete.db` | 56,283,136 bytes | `DC787162D44783C6F234868407B28D9D65952551D960BF1F9359CE0678BE6ED1` | **CONFIRMED** |
| Packaged database, `tools/database_audit/eden_bible_complete.db` | 56,283,136 bytes | `DC787162D44783C6F234868407B28D9D65952551D960BF1F9359CE0678BE6ED1` | **CONFIRMED**, identical source copy |
| Device-pulled APK, `build/storage_audit_phase3/installed_base.apk` | 288,800,559 bytes | `2BD79C602AFC2F97583BFEDBE7CB14B9C0347061EF215B054FB2C0CDB01A0575` | **CONFIRMED**, matches Phase 1 original hash |

The previous Phase 2 APK/AAB build artifacts were not present in the local
build tree during this audit. They were not rebuilt or replaced. The only APK
in the Phase 3 evidence directory is the read-only device pull above. The
earlier overwrite incident remains accurately recorded in Phase 2; no copy was
restored to the original workspace artifact path.

### Toolchain observed

| Component | Version |
|---|---|
| Flutter | 3.47.9 |
| Dart | 3.13.7 |
| Java | 17.0.21 |
| Gradle | 8.14 |
| Android Gradle Plugin | 8.11.1 |
| Kotlin Gradle plugin | 2.2.20 |
| ADB | 37.0.1 |

The Android SDK used for device inspection was
`C:\Users\Personal\AppData\Local\Android\Sdk`.

## 4. Device and installed package

### Device configuration

| Property | Measured value | Status |
|---|---|---|
| Manufacturer | DONGGUAN IPRODA | **CONFIRMED** |
| Model | T1085P4LE | **CONFIRMED** |
| Android | 13 | **CONFIRMED** |
| API level | 33 | **CONFIRMED** |
| Primary ABI | `arm64-v8a` | **CONFIRMED** |
| Supported ABI list | `arm64-v8a, armeabi-v7a, armeabi` | **CONFIRMED** |
| Display | 1200 × 1920, density 240 dpi | **CONFIRMED** |
| `/data` capacity | approximately 106 GiB total, 63 GiB used, 43 GiB available | **CONFIRMED** by `df -h /data` |

The connected device was authorized already. No debugging/security setting was
changed.

### Installed package and APK components

| Property | Measured value | Status |
|---|---|---|
| Package | `com.example.eden_bible` | **CONFIRMED** |
| Version | 0.1.0 (version code 1) | **CONFIRMED** |
| Minimum / target SDK | 24 / 36 | **CONFIRMED** |
| Installed package path | `/data/app/~~0ReJVRYmavriVYXpHF-7cw==/com.example.eden_bible-6nAdNXegsE-cIMX9j1SJuQ==/base.apk` | **CONFIRMED** |
| `pm path` result | One `base.apk`; no split paths | **CONFIRMED** |
| Package debuggable flag | `DEBUGGABLE` | **CONFIRMED** |
| Installed base APK file | 288,800,559 bytes (275.42 MiB) | **CONFIRMED** |
| Android app-code statistic | 288,821,248 bytes (275.44 MiB) | **CONFIRMED** |

The Android app-code statistic is 20,689 bytes larger than the pulled APK file.
Those are different accounting sources; the small difference is not treated as
another APK component.

The APK signature verifies with APK Signature Scheme v2. Its signer is
`C=US, O=Android, CN=Android Debug`, certificate SHA-256
`bd4b6430af105daacfe8fa2a6ccf4ad589240544439c58af282266af4f34d902`.
This is a debug certificate, not a production certificate.

The APK contains native-code entries for `arm64-v8a`, `armeabi-v7a`, and
`x86_64`; however, `libflutter.so` is present only under `lib/arm64-v8a/`.
The installed artifact is a single unsplit base APK on an arm64 device. It is
not evidence of an ABI-targeted Google Play split or a fully universal
multi-ABI Flutter delivery.

## 5. Private application storage

`run-as com.example.eden_bible` was permitted. Read-only `find`, `ls`, and `du`
commands were used. No database was opened through SQLite, migrated, copied
over, or changed.

Android `dumpsys diskstats` reports **145,809,408 bytes (139.05 MiB) of app
data**. The private-directory scan reports **142,164 KiB (145,575,936 bytes;
138.83 MiB) allocated**. The file listing's logical sizes sum to 145,509,426
bytes. These measurements differ by 233,472 bytes (system data statistic
versus `du` allocation) and 299,982 bytes (system data statistic versus
logical file sizes); no unlisted file was identified to explain the
measurement-method difference.

| Private item | Size | Evidence and assessment |
|---|---:|---|
| Runtime Bible DB, `app_flutter/eden_bible_complete_dc787162d44783c6f234868407b28d9d65952551d960bf1f9359ce0678be6ed1.db` | 56,283,136 bytes (53.68 MiB) | **CONFIRMED**; read-only SHA-256 equals packaged asset hash |
| `eden_user_data.db` | 229,376 bytes | **CONFIRMED** by filename and metadata only; contents not opened or hashed |
| `eden_user_data.db-journal` | 0 bytes | **CONFIRMED**; zero-byte journal file present |
| User DB WAL / SHM | Not present in private file listing | **CONFIRMED** for accessible private directory |
| Flutter `kernel_blob.bin` | 77,346,832 bytes | **CONFIRMED**; installed debug Flutter asset |
| Flutter `isolate_snapshot_data` | 11,647,016 bytes | **CONFIRMED**; installed debug Flutter asset |
| Flutter `vm_snapshot_data` | 0 bytes | **CONFIRMED** |
| Other Flutter timestamp marker | 24 bytes | **CONFIRMED** |
| Shared-preferences file | 3,042 bytes | **CONFIRMED** by size only; contents not inspected |
| `cache/` | No files; 4 KiB directory allocation | **CONFIRMED** for internal private cache directory |
| `code_cache/` | No files; 24 KiB directory allocation | **CONFIRMED** for accessible code-cache tree |
| `files/` | No files; 8 KiB directory allocation | **CONFIRMED** |
| External app directory `/storage/emulated/0/Android/data/com.example.eden_bible` | Not present | **CONFIRMED** by read-only directory check |

The Flutter kernel and isolate assets total 88,993,848 bytes (84.87 MiB). These
are present in the installed debug app's private data, not separate Bible or
user databases. No downloads, exported PDFs, images, logs, or other large
private files were found in the accessible app-private file listing.

No old content-addressed Bible DB, `.replaced-*` rollback DB, `.partial`
staging DB, or `.copying` file was present. The scan reflects this device at
the time of inspection; it does not establish that no such files ever existed.

## 6. User database and SQLite auxiliary files

The user database is named `eden_user_data.db` and is a distinct file from the
content-addressed, read-only Bible DB. Source code identifies its schema
version as 7 and opens it as a separate writable database service. Device
inspection read only its file listing, size, and zero-byte journal metadata.
No SQL, integrity check, migration, hash, vacuum, checkpoint, overwrite, or
copy operation was performed on the user DB.

No `eden_user_data.db-wal` or `eden_user_data.db-shm` file was found. The
zero-byte `eden_user_data.db-journal` is reported as observed; its presence
alone is not evidence of corruption or a pending transaction. No other SQLite
auxiliary or temporary database file was found in the accessible private
directory.

## 7. Android storage reconciliation

The Settings per-app storage screen was **not** opened. The package-level
figures below are from Android `dumpsys diskstats`; the private-directory
listing is a separate cross-check.

| Storage component | Measured size | Source | Status / overlap |
|---|---:|---|---|
| Installed base APK file | 288,800,559 bytes (275.42 MiB) | Read-only APK pulled from `pm path`; SHA-256 recorded above | **CONFIRMED**; do not add to Android app-size statistic |
| Android app size / code | 288,821,248 bytes (275.44 MiB) | Package-indexed `App Sizes` array in `dumpsys diskstats` | **CONFIRMED**; distinct system accounting value |
| ABI split APKs | 0 bytes; no split paths | `adb shell pm path` | **CONFIRMED** |
| Other APK splits | 0 bytes; no split paths | `adb shell pm path` | **CONFIRMED** |
| App data | 145,809,408 bytes (139.05 MiB) | Package-indexed `App Data Sizes` array | **CONFIRMED**; includes the private files below |
| Runtime Bible DB | 56,283,136 bytes (53.68 MiB) | `run-as` file listing and SHA-256 | **CONFIRMED**; included in app data, do not add again |
| Old Bible DB copies | 0 found | Private `find` listing | **CONFIRMED** for accessible private directory |
| Rollback DB copies | 0 found | Private `find` listing | **CONFIRMED** for accessible private directory |
| User DB | 229,376 bytes | Private `ls -ln` | **CONFIRMED**; included in app data, contents untouched |
| WAL / SHM | No files found | Private `find` listing | **CONFIRMED** for accessible private directory |
| SQLite rollback journal | 0-byte file | Private `ls -ln` | **CONFIRMED**; included in app data |
| Other application files | 88,996,914 logical bytes, including Flutter snapshots and small markers/preferences | Private file listing | **CONFIRMED**; included in app data |
| Android per-package cache | 290,816 bytes (0.28 MiB) | Package-indexed `Cache Sizes` array | **CONFIRMED** as system-reported; cache directory scan does not reconcile |
| Internal `cache/` directory | No files; 4 KiB allocated | `run-as du -ak` and `find` | **CONFIRMED**; not equivalent to the Android cache statistic without further reconciliation |
| Android runtime / optimized-code storage | No separate package value isolated | `dumpsys diskstats` package arrays and private listing | **NOT VERIFIED** as a separate non-overlapping category |
| Current package total (app size + data + cache) | **434,921,472 bytes (434.92 MB / 414.77 MiB)** | Sum of the three distinct package-indexed `dumpsys diskstats` fields | **CONFIRMED** current system-stat total |
| Historical total reported as “456 MB” | Approximately 456 MB; original measurement/details unavailable | Historical user-reported figure | **NOT VERIFIED** exactly |
| Difference from nominal 456 MB | 21,078,528 bytes (21.08 MB / 20.10 MiB), if 456 means decimal MB | Subtraction from current system-stat total | **NOT VERIFIED** as a cause; historical units/time are unknown |

The per-package Android cache value (290,816 bytes) does not match the empty
internal private `cache/` directory. The inspected package-specific external
storage directory did not exist. The available evidence does not identify the
source of this discrepancy; no cause is assumed. The current Android app/data/
cache measurements are not a reconstruction of an earlier Settings
measurement. If “456 MB” meant 456 MiB rather than decimal MB, the difference
would be larger; the historical unit convention is unknown.

To collect the missing Settings view safely, open **Settings → Apps → Eden →
Storage** on the device and record App size, User data, Cache, and Total.
Do not tap **Clear storage**, **Clear data**, or **Clear cache** during
measurement. Reconcile the screen values with the Android package statistics
above; do not add private-file detail to the app-data category a second time.

## 8. Bible database lifecycle findings

### Existing behavior

Inspection covered `lib/core/database/eden_database_service.dart`, the
`EdenDatabaseService` providers and call sites, and the separate
`UserDatabaseService`.

1. **Multiple service objects are possible — CONFIRMED.** The class is
   publicly constructible and has instance-local database/open state. The
   production Riverpod provider returns one non-auto-disposed instance per
   provider container, but other containers or direct construction can create
   more. Tests also construct multiple services.
2. **Multiple open handles are possible — CONFIRMED.** Each service tracks its
   own handle and `_openInFlight`; the database is opened read-only with
   `singleInstance: false`. The static `_installInFlight` map serializes
   installs by path, not open handles or active readers.
3. **Old content-addressed files can accumulate — CONFIRMED from code.** The
   runtime filename embeds the current asset SHA-256. An update to a different
   hash uses a different filename; the inspected installer does not sweep
   prior hash-named main DB files.
4. **Replacement rollback exists but is limited — CONFIRMED.** A replaced
   file is renamed to `<current-path>.replaced-<timestamp>`. On a rename
   failure, the prior file is restored if the destination is absent. After a
   successful replacement, pruning keeps the newest same-target `.replaced-*`
   file and deletes older ones. A retained file is not independently verified
   as a known-good rollback before retention.
5. **Partial staging files can survive abnormal termination — CONFIRMED as a
   possibility.** The installer uses `.partial` and `.partial.copying` files
   and cleans them in `finally`; process termination can bypass `finally`.
   Stale stage files are removed before a new copy attempt. If the current
   runtime DB already has the expected hash and validates, the installer
   returns without a stage-file sweep.
6. **Cleanup is not coordinated with active handles — CONFIRMED from code.**
   Install serialization does not wait for all service instances/readers to
   close. `close()` closes only that service object's handle. The production
   provider declarations do not register a provider-disposal callback to
   close the services.
7. **Current cleanup does not target the user DB — CONFIRMED.** Installer,
   stage, replacement, and prune paths are derived from the exact Bible DB
   runtime filename. The separate `eden_user_data.db` is opened through a
   different service and is not named by these cleanup operations.

### Safe design for any future cleanup

No cleanup was implemented. A future implementation should:

- Resolve the active Bible DB path from the current asset hash and verify its
  SHA-256 before treating it as active.
- Coordinate all service instances and readers with a shared lock/reference
  count; stop new opens and close all Bible DB handles before replacement or
  deletion.
- Validate a known-good rollback copy by its expected SHA-256 and database
  checks before deleting any prior copy.
- Match only explicitly recognized Bible DB filenames and stage/rollback
  suffixes in the application-private directory; never use a broad
  `*.db`/directory sweep.
- Exclude `eden_user_data.db` and all of its auxiliary files explicitly.
- Remove stale stage files only when no installation is in flight, then
  preserve a verified offline Bible DB fallback until the new DB is confirmed
  usable.

## 9. AAB and Google Play delivery

`where.exe bundletool` found no executable, and no local `bundletool*.jar` was
found. No current experimental AAB was present in the local build tree. No
software was downloaded or installed, and no AAB/APK was generated or signed.
Device-specific bundle delivery measurement is therefore **BLOCKED**.

Phase 2's preserved report records historical measurements:

| Historical artifact | Phase 2 measurement |
|---|---:|
| Universal release APK | 83.30 MiB |
| Release AAB | 80.36 MiB |
| `armeabi-v7a` release APK | 39.53 MiB |
| `arm64-v8a` release APK | 41.47 MiB |
| `x86_64` release APK | 42.96 MiB |

These are historical report results, not current local files and not measured
Google Play download sizes. An AAB's file size is not a user download size;
a universal APK is not a device-specific split set. No Play delivery savings
are claimed.

When bundletool and the original experimental AAB are available, use a fresh,
empty output directory and the authorized connected device. Example sequence:

```powershell
where.exe bundletool
java -jar <bundletool.jar> validate --bundle=<existing-experimental.aab>
java -jar <bundletool.jar> get-device-spec --output=<fresh-audit-dir>\device-spec.json
java -jar <bundletool.jar> build-apks --bundle=<existing-experimental.aab> --output=<fresh-audit-dir>\device.apks --device-spec=<fresh-audit-dir>\device-spec.json
java -jar <bundletool.jar> extract-apks --apks=<fresh-audit-dir>\device.apks --device-spec=<fresh-audit-dir>\device-spec.json --output-dir=<fresh-audit-dir>\extracted
```

Inspect and hash the resulting APK set and compare its components with the
universal APK. Use only a local test/debug signing identity for generated
inspection APKs; never pass production credentials on a command line or
modify the source AAB.

## 10. Signing and release readiness

| Check | Finding | Status |
|---|---|---|
| Current installed app debuggable | Yes | **CONFIRMED** |
| Release build signing | `signingConfigs.getByName("debug")` is explicitly selected in `android/app/build.gradle.kts` | **CONFIRMED**, not production-ready |
| Production signing configuration | None referenced in the inspected app Gradle file | **CONFIRMED** |
| R8/minification | No release minification setting configured | **CONFIRMED** as not enabled by project configuration |
| Resource shrinking | No release resource-shrinking setting configured | **CONFIRMED** as not enabled by project configuration |
| ABI split configuration | No ABI split configuration found in the inspected Android app build file | **CONFIRMED** |
| Release debuggability | No explicit release `debuggable` override found; no current release artifact available | **LIKELY** non-debuggable by standard release defaults; current artifact not verified |
| Tracked keystore/key material | No tracked `.jks`, `.keystore`, `.p12`, `.pfx`, `.pem`, or `key.properties` file found | **CONFIRMED** for tracked names |
| Local signing key filenames | Only a system CA bundle under `.venv` was found; it is not an app signing key | **CONFIRMED** by filename search |
| Current release AAB signature | AAB unavailable | **NOT VERIFIED** |

Before Google Play publishing, configure a production upload/signing workflow
that keeps credentials outside Git, confirm the intended certificate and
release debuggability, produce a fresh signed AAB without overwriting prior
artifacts, verify the signature, and exercise an internal Play test track.
Evaluate R8/resource shrinking and ABI delivery only with feature-preserving
tests and actual device-specific bundle measurements.

## 11. Feature-preservation assessment

No source or configuration change was made. The packaged and device runtime
Bible DBs have the expected SHA-256 and size, preserving the offline KJV and
the packaged HGIB/interlinear/Strong's data. The separate user DB remains
untouched. No feature removal, asset removal, network dependency, or
navigation change was introduced.

This was a forensic audit, not a functional regression run. End-to-end
behavior of Study Mode, Greek interlinear, Strong's lookup, Eden AI,
authentication, Supabase, saved content, preferences, and navigation was not
retested. Their preservation is established here by the absence of source
changes and the unchanged packaged database, not by a new runtime test.

## 12. Remaining unknowns

- Exact Android Settings App size/User data/Cache/Total at the time of the
  historical 456 MB report.
- Reason the Android cache statistic is 290,816 bytes while the inspected
  internal `cache/` directory is empty.
- Whether Android accounts any runtime-optimized storage outside the
  package-indexed values in a separate category on this device.
- Current experimental AAB signature and contents; the AAB is not present.
- Current device-specific Play APK set/download size; bundletool is
  unavailable.
- A production-signed release artifact and its debuggability/signing state.
- User DB logical contents and integrity; deliberately not inspected.
- Behavior of the database update lifecycle under concurrent readers or
  process termination; analyzed statically, not fault-injected.

## 13. Prioritized recommendations

1. Record the current Android Settings per-app storage breakdown without
   clearing data/cache; compare it to the package-indexed system statistics.
2. Keep `eden_user_data.db` out of any storage cleanup experiment. Make a
   separately authorized backup plan before any future data-maintenance task.
3. Before implementing DB cleanup, add shared handle coordination, verified
   rollback retention, and exact-name-only Bible DB cleanup as described in
   Section 8.
4. Do not publish a release built with the debug signing configuration.
   Establish and verify the production upload/signing process.
5. Obtain bundletool through an authorized channel and rerun delivery
   measurement against the preserved experimental AAB and the connected
   device, in a new isolated output directory.
6. Only consider R8, resource shrinking, or ABI packaging changes after
   feature-preserving tests and measured delivery results.

## 14. Reproduction commands

Use the already-authorized device; do not enable debugging or authorize a new
device for this audit.

```powershell
$adb = "C:\Users\Personal\AppData\Local\Android\Sdk\platform-tools\adb.exe"
& $adb devices -l
& $adb shell getprop ro.product.manufacturer
& $adb shell getprop ro.product.model
& $adb shell getprop ro.build.version.release
& $adb shell getprop ro.build.version.sdk
& $adb shell getprop ro.product.cpu.abilist
& $adb shell wm size
& $adb shell wm density
& $adb shell df -h /data
& $adb shell pm path com.example.eden_bible
& $adb shell dumpsys package com.example.eden_bible
& $adb shell dumpsys diskstats
& $adb shell run-as com.example.eden_bible find .
& $adb shell run-as com.example.eden_bible du -ak .
& $adb shell run-as com.example.eden_bible ls -ln app_flutter/eden_user_data.db app_flutter/eden_user_data.db-journal
& $adb shell run-as com.example.eden_bible sha256sum app_flutter/eden_bible_complete_dc787162d44783c6f234868407b28d9d65952551d960bf1f9359ce0678be6ed1.db
```

The `sha256sum` command above is for the Bible DB only. Do not open or hash the
user DB as part of this read-only reproduction.

## 15. Acceptance status

| Acceptance item | Result |
|---|---|
| Previous reports inspected and preserved | **PASS**; hashes recorded |
| Git state recorded before device measurements | **PASS**; snapshots preserved |
| Device availability established | **PASS**; authorized Android 13 device connected |
| Installed package architecture and splits identified | **PASS**; one base APK, no splits |
| APK size, hash, and signature inspected | **PASS** |
| Private app storage measured | **PASS**; `run-as` allowed |
| Bible DB copies and runtime hash checked | **PASS**; runtime hash matches packaged asset |
| User DB separation and preservation checked without opening it | **PASS**; metadata only |
| WAL/SHM/journal and staging/rollback files inspected | **PASS**; no WAL/SHM/stage/rollback found; zero-byte journal present |
| Android Settings storage screen reconciled | **PARTIAL**; package statistics available, Settings screen not measured |
| AAB device delivery measured | **BLOCKED**; no local AAB or bundletool |
| Production signing readiness assessed | **FAIL for publishing**; release config uses debug signing |
| Historical 456 MB claim classified | **PARTIALLY VERIFIED**; current total is 434.92 MB, historic baseline unavailable |
| Phase 3 report created | **PASS** |
| Application functionality, user data, configuration, and existing artifacts modified | **NO**; only isolated evidence and this requested report were created |
