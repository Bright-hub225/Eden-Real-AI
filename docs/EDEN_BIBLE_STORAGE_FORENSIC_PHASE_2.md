# Eden Bible Storage Forensic Audit — Phase 2

**Audit date:** 2026-12-06  
**Scope:** Investigate the prior debug APK ZIP gaps; build and measure release APK, AAB, and per-ABI APKs in an isolated copy; inspect database packaging, signing, native libraries, and device-measurement availability. No app was installed, no database was opened or modified, and no production signing credential was used.

## 1. Executive summary

- **CONFIRMED — A genuine release APK was built.** The universal release APK is **87,347,780 bytes (87.35 MB / 83.30 MiB)**. It is signed with the Android debug certificate and is for audit only, not production distribution.
- **CONFIRMED — A release AAB was built.** It is **84,268,197 bytes (84.27 MB / 80.36 MiB)** and includes arm64-v8a, armeabi-v7a, and x86_64 payloads. Its file size is not a Play download-size measurement.
- **CONFIRMED — Three ABI-specific release APKs were built.** Their sizes range from **39.53 MiB to 42.96 MiB**, about **48.4%–52.5% smaller** than the universal release APK. Each contains one ABI and the same Bible database.
- **CONFIRMED — Clean packaging does not reproduce the huge ZIP gaps.** A first debug build in the copied workspace is **196,209,509 bytes (187.07 MiB)** with no padding-marker records and only a 4,096-byte APK Signing Block. The clean universal release APK and all ABI splits likewise have no large padding-marker records.
- **LIKELY — The old 165.46 MiB gap was retained or introduced by incremental APK ZIP packaging against the pre-existing build output.** A rebuilt debug APK in the original build tree had 92,556,053 bytes of non-signing gaps and 1,410 repeated local-only padding records; the clean debug build from the copied workspace had none. The exact internal Gradle/Zipflinger operation that emits or retains the records remains unproven. The gaps are not the APK Signing Block and are far larger than alignment padding.
- **CONFIRMED — The debug-only Khronos Vulkan validation layer is absent from all measured release APKs.** It came from Flutter’s arm64 debug engine artifact, not an Eden Dart dependency.
- **CONFIRMED — The compact Bible DB is packaged once per APK/AAB.** It is 56,283,136 bytes raw and 19,272,422 bytes compressed in the APK. The app’s existing first-launch logic copies it to private documents storage, creating an expected second runtime copy of about 53.68 MiB. No device was available to measure the actual copy, WAL/SHM, cache, or any old hash-named copies.
- **NOT VERIFIED — The reported 456 MB installed footprint.** ADB reports no connected devices. App storage categories and real Play-delivered APK sets were not measured; bundletool was unavailable.
- **PRESERVATION INCIDENT — The original debug APK was overwritten during the first isolation attempt.** This violated the requirement to leave it untouched. The overwrite and failed recovery search were disclosed to the user, who authorized continuing in a copied workspace. The original bytes could not be recovered; this report does not represent the replacement APK as the original.

## 2. Scope, environment, and preservation

The Phase 1 baseline is documented in [EDEN_BIBLE_STORAGE_FORENSIC_AUDIT.md](./EDEN_BIBLE_STORAGE_FORENSIC_AUDIT.md). Its reported original debug APK was 288,800,559 bytes with SHA-256 `2BD79C602AFC2F97583BFEDBE7CB14B9C0347061EF215B054FB2C0CDB01A0575`.

The attempted `flutter config --build-dir=...` did not isolate Android Gradle outputs: the project’s `android/build.gradle.kts` maps Android outputs back to the standard project `build` directory. That first build replaced both standard debug APK copies. A search found no recoverable byte-identical backup. The Flutter global build-directory setting was restored. The user was informed and chose to continue using a workspace copy.

All subsequent APK/AAB builds were run in:

`build/storage_audit_phase2/workspace/`

Audit artifacts and logs are under:

`build/storage_audit_phase2/`

The copied workspace excludes `.git` and the original `build/` directory. No source, Android configuration, dependency manifest, database content/schema, user data, signing configuration, or production credential was changed for the audit. No app was installed or uninstalled; no app data was cleared. No files were staged or committed.

### Original APK preservation failure

The original artifact is **not** at either standard output path anymore. Those paths now contain a rebuilt debug artifact with SHA-256 `DC832BDD7E1D24BDE59A256E45F5BD0F14493E7E6C55F5141CCD8278AD1B3FAD`. A copy of that replacement is preserved as `build/storage_audit_phase2/debug_rebuilt_from_worktree.apk`; it is not the original APK.

The acceptance criterion “original debug APK remains untouched” therefore **failed**. The original hash and previously measured ZIP statistics below come from the Phase 1 audit evidence captured before overwrite; the original binary itself was unavailable for this phase’s repeated byte-level inspection.

## 3. Build baseline and commands

| Item | Verified value |
|---|---|
| Flutter / Dart | 3.47.9 / 3.13.7 |
| Android Gradle Plugin / Gradle | 8.11.1 / 8.14 |
| Kotlin / Java | 2.2.20 / 17.0.21 |
| Min / target SDK | 24 / 36 |
| Application ID / version | `com.example.eden_bible` / `0.1.0` |
| Release build type | Release, non-debuggable; experimental artifact signed with Android debug certificate |
| Release architectures | arm64-v8a, armeabi-v7a, x86_64 |
| ADB | Available, but `adb devices -l` listed no device |
| bundletool | Unavailable |

Commands used in the copied workspace:

```powershell
flutter build apk --release --no-pub
flutter build appbundle --release --no-pub
flutter build apk --release --no-pub --split-per-abi
flutter build apk --debug --no-pub
```

The universal APK command’s PowerShell wrapper returned exit code 1 after surfacing a Flutter compatibility warning. The Gradle daemon log records `BUILD SUCCESSFUL in 28m 30s`; the APK output metadata exists, and the artifact passed signature and alignment validation. The AAB and ABI-split Flutter commands returned exit code 0.

The successful Gradle release build ran `:app:minifyReleaseWithR8` and produced mapping/usage outputs. This build evidence supersedes the Phase 1 configuration-only assumption that R8 was not active. The app-level `buildTypes.release` block does not declare a minification setting; the effective release task was verified from the build. No `shrinkReleaseResources` task was observed. Flutter release output is AOT and contains a small, tree-shaken Material Icons font; the debug kernel and isolate snapshot are absent from the release APK.

Flutter emitted compatibility warnings that Gradle 8.14, AGP 8.11.1, and Kotlin 2.2.20 will need newer supported versions in a future Flutter upgrade. Versions were not changed during this audit.

## 4. APK ZIP-gap investigation

### Measurements

“Gap” here means bytes between parsed local ZIP records and the central directory that are not accounted for by central-directory entries. The APK Signing Block is measured separately below.

| Artifact | File bytes | Entries | Compressed entry bytes | Raw entry bytes | Non-signing gap bytes | Large padding markers |
|---|---:|---:|---:|---:|---:|---:|
| Original Phase 1 debug APK (binary no longer available) | 288,800,559 | 552 | 115,124,749 | 217,550,373 | 173,495,248 | 2,647 |
| Rebuilt debug in original build tree | 288,800,849 | 556 | 196,020,578 | 305,622,666 | 92,556,053 | 1,410 |
| Clean debug in copied workspace | 196,209,509 | 556 | 196,004,447 | 305,620,570 | 0 | 0 |
| Clean universal release APK | 87,347,780 | 421 | 87,157,993 | 124,948,429 | 0 | 0 |
| Each clean ABI split | 41,446,710–45,043,682 | 413 | 41,347,317–44,932,474 | 79,137,749–82,722,905 | 0 | 0 |

The repeated records are local ZIP headers with an empty filename, zero compressed and uncompressed data sizes, and a 65,445-byte extra field. Each record occupies 65,475 bytes. For the rebuilt in-place APK, the 1,410 such records account for 92,319,750 bytes of the 92,556,053 non-signing gap bytes; other unindexed gap bytes account for the remainder. The original 2,647-record count and 173,495,248-byte gap were recorded before its binary was overwritten.

### ZIP structure offsets

Offsets are byte offsets from the start of each file. EOCD is 22 bytes for these APKs.

| Artifact | APK Signing Block | Central directory | EOCD |
|---|---|---|---|
| Original debug (Phase 1 measurements) | 288,743,451–288,747,547 (4,096 bytes) | starts 288,747,547; 52,990 bytes | starts 288,800,537; 22 bytes |
| Rebuilt debug in original build tree | 288,743,451–288,747,547 (4,096 bytes) | starts 288,747,547; 53,280 bytes | starts 288,800,827; 22 bytes |
| Clean copied-workspace debug | 196,152,111–196,156,207 (4,096 bytes) | starts 196,156,207; 53,280 bytes | starts 196,209,487; 22 bytes |
| Clean universal release | 87,312,028–87,320,220 (8,192 bytes) | starts 87,320,220; 27,538 bytes | starts 87,347,758; 22 bytes |
| Clean armeabi-v7a split | 41,411,556–41,419,748 (8,192 bytes) | starts 41,419,748; 26,940 bytes | starts 41,446,688; 22 bytes |
| Clean arm64-v8a split | 43,451,540–43,459,732 (8,192 bytes) | starts 43,459,732; 26,932 bytes | starts 43,486,664; 22 bytes |
| Clean x86_64 split | 45,008,548–45,016,740 (8,192 bytes) | starts 45,016,740; 26,920 bytes | starts 45,043,660; 22 bytes |

Largest measured non-signing gap ranges in the rebuilt debug APK (start–end, bytes):

| Start | End | Gap bytes |
|---:|---:|---:|
| 177,863,840 | 203,029,711 | 25,165,871 |
| 267,006,209 | 288,021,460 | 21,015,251 |
| 65,943,319 | 86,543,661 | 20,600,342 |
| 119,831,140 | 137,746,073 | 17,914,933 |
| 254,593,848 | 262,007,259 | 7,413,411 |

The original APK’s individual gap offsets cannot be re-read because its binary was overwritten; only its Phase 1 aggregate measurements remain.

Each ABI split also has an 8,192-byte APK Signing Block; no padding-marker records were found. The splits and release APKs passed `zipalign -c 4` and `zipalign -c -P 16 4`.

### Finding and confidence

- **CONFIRMED:** The old/rebuilt debug gaps are actual ZIP bytes, not Windows file-size rounding.
- **CONFIRMED:** The Signing Block is only 4 KiB in the debug APKs and 8 KiB in the measured release APKs/splits. It does not explain 88–165 MiB.
- **CONFIRMED:** Clean debug/release packaging has no large marker records. Standard and 16 KiB alignment checks pass. Alignment and signing therefore do not explain the anomalous gap.
- **LIKELY:** The padding is tied to pre-existing incremental debug APK output/ZIP assembly. The in-place rebuilt debug contains nearly the same indexed payload as the clean debug copy but is 92,591,340 bytes larger; the difference is accounted for almost entirely by its non-signing gaps. The original APK’s measured final size and central-directory start were also nearly identical despite substantially different indexed payload totals, consistent with retained padding/reserved space.
- **NOT VERIFIED:** The exact internal task or implementation that generated/retained the marker records. No instrumented pre-signing intermediate from the original build exists, and the original APK could not be recovered. The evidence narrows the cause to the prior incremental packaging state, but does not prove whether Gradle/Zipflinger itself or a later packaging step wrote each marker.

Do not manually truncate, strip, or rewrite the old APK to remove these records. The supported reproduction is a clean build in a separate build directory/copy; the release and clean debug APKs demonstrate that normal clean outputs do not need the large gaps.

## 5. Release APK contents

The experimental universal release APK is:

| Artifact | Bytes | Decimal MB | MiB | SHA-256 |
|---|---:|---:|---:|---|
| `release-experimental.apk` | 87,347,780 | 87.35 | 83.30 | `0B83F10C68BB38E1D68D8451AFA117F52FE64C4AD2C54058BAB6873C73014023` |

The ZIP entry totals and largest components are:

| Component | Compressed bytes | Raw bytes | Approx. share of APK | Notes |
|---|---:|---:|---:|---|
| Native libraries (`lib/`) | 65,909,812 | 65,909,812 | 75.5% | 12 libraries: four per ABI |
| Flutter assets (`assets/`) | 20,268,854 | 57,318,471 | 23.2% | Includes the Bible DB and branding/assets |
| Bible DB | 19,272,422 | 56,283,136 | 22.1% | Subset of Flutter assets; one copy at `assets/flutter_assets/tools/database_audit/eden_bible_complete.db` |
| `classes.dex` | 540,634 | 1,173,232 | 0.6% | R8 ran for this release variant |
| Android `res/` | 222,220 | 276,964 | 0.3% | 318 entries |
| `resources.arsc` | 196,560 | 196,560 | 0.2% | — |

The universal APK includes all three ABIs and all 12 release `.so` files. It contains no `kernel_blob.bin`, `isolate_snapshot_data`, or `libVkLayer_khronos_validation.so`. It reports min SDK 24, target SDK 36, and `debuggable=false`.

**Signing and validation:** `apksigner verify` passed using APK Signature Scheme v2; the certificate is `C=US, O=Android, CN=Android Debug`. `zipalign` checks passed at 4-byte and 16 KiB native-library alignment. The release signing block is 8,192 bytes. This APK is **not production-signed and must not be distributed as a production build**.

Compared with the clean debug APK built from the same copied source tree, the release APK is **108,861,729 bytes (103.82 MiB / 55.5%) smaller**. That is a controlled debug-versus-release comparison. The much larger original Phase 1 APK is not a controlled baseline because its bytes were overwritten and its build-tree state differed.

## 6. AAB and ABI-specific delivery evidence

### Debug, universal release, and AAB comparison

The original-debug column uses measurements captured during Phase 1; its APK bytes are no longer available. Release/AAB values below are measured from the preserved experimental artifacts.

| Measurement | Original Phase 1 debug APK | Experimental universal release APK | Experimental AAB |
|---|---|---|---|
| APK/AAB file size | 288,800,559 bytes (275.42 MiB) | 87,347,780 bytes (83.30 MiB) | 84,268,197 bytes (80.36 MiB); not a delivery APK |
| Native libraries | About 53.49 MiB compressed; debug engine/Vulkan layer included | 65,909,812 bytes across 3 ABIs, stored uncompressed in APK | 65,909,812 raw / 28,967,497 compressed bytes across 3 ABIs |
| Flutter assets | About 51.01 MiB compressed | 20,268,854 compressed / 57,318,471 raw bytes | 20,153,427 compressed / 57,318,202 raw bytes |
| Bible database | 21.15 MiB compressed / 53.68 MiB raw | 19,272,422 compressed / 56,283,136 raw bytes | 19,272,422 compressed / 56,283,136 raw bytes |
| DEX | About 4.65 MiB compressed across multiple DEX entries | 540,634 compressed / 1,173,232 raw bytes | 540,634 compressed / 1,173,232 raw bytes |
| ZIP gaps | 173,495,248 bytes (165.46 MiB), excluding the 4 KiB signing block | No large gaps; 8 KiB Signing Block | AAB is a signed JAR/ZIP, not an APK; no APK Signing Block comparison |
| Architecture coverage | Phase 1 manifest named 3 ABIs; full-engine support was not verified at that time | arm64-v8a, armeabi-v7a, x86_64 | arm64-v8a, armeabi-v7a, x86_64 |

This table is not a controlled comparison against the missing original debug APK. For the controlled same-copy comparison, the clean debug APK is 196,209,509 bytes (187.07 MiB), versus 87,347,780 bytes for release.

### AAB

| Artifact | Bytes | Decimal MB | MiB | SHA-256 |
|---|---:|---:|---:|---|
| `release-experimental.aab` | 84,268,197 | 84.27 | 80.36 | `FA27B96DAE8777DDD23D0C1BAB095BA4E7D2EFECE6A5AB9BCF614BDD111AFDE7` |

The AAB contains all three ABIs. Its compressed/raw entry breakdown includes:

| AAB component | Compressed bytes | Raw bytes |
|---|---:|---:|
| Base native libraries | 28,967,497 | 65,909,812 |
| Base assets | 20,153,427 | 57,318,202 |
| Bible DB within base assets | 19,272,422 | 56,283,136 |
| Base DEX | 540,634 | 1,173,232 |
| Base resources (`res/` and `resources.pb`) | 311,853 | 668,539 |
| Native debug-symbol metadata | 33,351,036 | 86,364,268 |
| Obfuscation mapping metadata | 791,368 | 9,089,568 |

The AAB is JAR-signed with the Android debug certificate; no production key was used. Debug-symbol and obfuscation metadata inflate the AAB upload file but are not ordinary installed app payload. The AAB’s **80.36 MiB is not the device download size**.

bundletool was unavailable, so no bundletool-generated device APK set or exact Play delivery estimate could be produced. ADB had no device. Actual AAB-to-device delivery remains **NOT VERIFIED**.

### ABI split APKs

| ABI | File | Bytes | MiB | SHA-256 | Reduction vs universal |
|---|---|---:|---:|---|---:|
| armeabi-v7a | `release-armeabi-v7a.apk` | 41,446,710 | 39.53 | `F78AB935E6B08E82316A4794C1528BBE0BAE72FB1B75530DB00C2F8BAF2457E7` | 52.5% |
| arm64-v8a | `release-arm64-v8a.apk` | 43,486,686 | 41.47 | `C86ABC3EFFE7C9EC2D739ADD96B5F1AEA29B6797A64B6A6493511678A951A7A4` | 50.2% |
| x86_64 | `release-x86_64.apk` | 45,043,682 | 42.96 | `436D660E3EA01F875F5997F5A11ADB644BD1567091F99BCD0468B3EABFBF94ED` | 48.4% |

Each split contains four native libraries for only its named ABI and the same compressed Bible DB. All three builds completed, which confirms build-time support for these architectures; runtime behavior on physical devices was not tested. Do not remove an ABI solely from these measurements.

## 7. Vulkan validation library

`libVkLayer_khronos_validation.so` was present in the debug APK’s arm64 native library set (15,240,080 bytes). The Phase 1 investigation traced it to Flutter’s debug engine Maven artifact:

`io.flutter:arm64_v8a_debug:1.0.0-89c39edfdfae2949f6806e4a315c0c08522238b7`

It is supplied by the Flutter debug engine, not by an Eden Dart dependency. It is absent from the clean release APK and all release ABI splits. No exclusion or graphics change was made. Its debug-only absence in release is verified; no separate rendering compatibility test was run.

## 8. Installed storage and device measurements

`adb devices -l` returned an empty device list. The reported **456 MB** installed footprint, installed APK paths/sizes, private app data, `eden_user_data.db`, runtime Bible DB, WAL/SHM, cache, code cache, and stale DB copies are therefore **NOT VERIFIED**.

The measurable storage contribution is:

- Original Phase 1 debug APK: 275.42 MiB on disk.
- Expected first-run Bible DB copy: 53.68 MiB.
- Their combined baseline is about 329.10 MiB before other app data, caches, Android runtime files, or additional copies. This does not account for the reported roughly 456 MB; the remainder is still unknown.
- Clean universal release APK plus the expected DB copy is about 136.98 MiB before other data. This is a package-plus-copy estimate, not an Android Settings measurement.

### Read-only commands for a connected device

Run these from PowerShell after connecting and authorizing the device. They do not clear app data or uninstall the app:

```powershell
adb devices -l
adb shell pm path com.example.eden_bible
adb shell dumpsys package com.example.eden_bible | Select-String 'codePath|dataDir|versionName|flags'
```

For each APK path returned by `pm path`, inspect its file size (the path is device-specific):

```powershell
adb shell stat -c '%n %s bytes' /data/app/<path-returned-by-pm>/base.apk
```

If the installed app is debuggable and `run-as` is permitted, inspect private app files read-only:

```powershell
adb shell run-as com.example.eden_bible sh -c 'du -ak . | sort -n | tail -50'
adb shell run-as com.example.eden_bible sh -c 'find . -type f -name "*.db" -exec ls -ln {} \;'
adb shell run-as com.example.eden_bible sh -c 'find . -type f \( -name "*-wal" -o -name "*-shm" -o -name "*.partial" -o -name "*.copying" \) -exec ls -ln {} \;'
```

`run-as` may be denied for a non-debuggable production install. In that case, use Android Settings’ per-app storage screen or a debuggable test install only after separately confirming it cannot overwrite or migrate the user’s existing data. Do not use `pm clear`, uninstall, or database write commands for this measurement.

## 9. Database lifecycle and data-safety assessment

Source inspection of `lib/core/database/eden_database_service.dart` confirms:

1. The APK/AAB packages one compact database asset at `tools/database_audit/eden_bible_complete.db`.
2. The runtime filename is content-addressed using the packaged SHA-256 and is placed in the application documents directory.
3. Before opening, the service checks the runtime hash. On mismatch/missing file it copies to staging, checks the staged hash and database content, then replaces the runtime file.
4. The service opens the runtime DB read-only. Staging `.partial` and `.copying` files are deleted in a `finally` block when the copy path exits normally.
5. After replacement, `_prunePreservedRuntimeCopies` retains the newest `.replaced-` rollback file and deletes older `.replaced-` files.
6. This cleanup does **not** remove old content-addressed database filenames left from earlier packaged hashes. Whether those exist on a user’s device is **NOT VERIFIED**.

**Cleanup recommendation: do not implement broad deletion yet.** The current code does not establish that no other `EdenDatabaseService` instance or open read-only handle is using an old hash-named DB. Any future cleanup should identify the exact active path, close/coordinate all handles, validate the active DB’s expected hash and integrity first, keep a known-good rollback copy through upgrade verification, and delete only a strict allowlist of obsolete Bible DB filenames. It must never match, delete, replace, reset, or migrate `eden_user_data.db`. No DB was changed in this audit.

## 10. Dependency, optimization, and compatibility findings

- **CONFIRMED:** A release build already runs R8 (`:app:minifyReleaseWithR8`) and emits mapping/usage files. The app-level release block does not explicitly set minification. No resource-shrinking task was observed.
- **CONFIRMED:** The debug build contains the Flutter kernel and isolate snapshot; the release build instead includes per-ABI AOT `libapp.so` and no kernel blob.
- **CONFIRMED:** The debug validation layer disappears from release without a manual exclusion.
- **CONFIRMED:** Universal builds bundle three ABIs. A per-ABI APK retains only one ABI and is 48.4%–52.5% smaller than the universal release APK. AAB/Play delivery can select the device ABI without sacrificing offline functions, but exact Play download sizes require bundletool or Play/device measurements.
- **NOT VERIFIED:** Runtime support on physical arm64, ARMv7, or x86_64 devices; no device was available. All architectures were produced by Flutter/Gradle and present in the package.
- No dependencies or assets were removed. The audit provides no evidence that the packaged Bible DB or user-data functionality should be removed.

### Optimization categories

**A. Low risk**

- Build a clean release output rather than distributing a debug APK. Measured clean release: 83.30 MiB universal, 41.47 MiB arm64 split.
- Use AAB/ABI targeting for distribution after production signing is configured. This avoids delivering every ABI to a single-ABI phone; exact Play savings remain unmeasured.
- Keep debug APKs and experimental artifacts out of user distribution.

**B. Medium risk**

- Reproduce and correct the incremental debug ZIP padding at the Gradle packaging/output layer. A clean debug build in the copied workspace was 88.30 MiB smaller than the rebuilt APK from the pre-existing output tree, with otherwise nearly equal central-directory payload totals. Do not hand-edit APK bytes.
- Test install, offline reading, Study Mode, HGIB/interlinear, Strong’s, Eden AI, and saved user data on representative physical devices before changing production distribution settings.
- Review release resource shrinking only after confirming current generated resources and runtime reflection/resource access; no resource-shrinking savings are established here.

**C. Architectural**

- Prefer AAB delivery with ABI targeting; keep offline KJV and study DB available in the base app.
- Consider future obsolete-hash DB cleanup only with coordinated database-handle ownership, hash/integrity validation, and rollback as described above.
- Do not move the offline Bible behind a required download. Optional non-core study resources may be evaluated separately, but this audit measured no necessary database removal.

**D. Features not to sacrifice**

Retain offline KJV reading, offline Bible access, Study Mode, HGIB/interlinear, Strong’s and original-language studies, Eden AI, saved/user data, reader features, and navigation. None is recommended for removal.

## 11. Quantified optimization plan

Savings below distinguish direct measurements from unverified delivery estimates.

| Component | Measured current size | Cause | Proposed optimization | Expected reduction | Risk |
|---|---:|---|---|---:|---|
| Original Phase 1 debug APK | 288.80 MB / 275.42 MiB | Debug package plus 165.46 MiB unindexed gaps | Clean release build; fix incremental debug packaging rather than editing APK bytes | Confirmed same-copy clean debug vs rebuilt in-place debug: 88.30 MiB smaller. Original exact clean-rebuild delta is not controlled. | Low for clean release; medium for build-pipeline fix |
| Clean universal release APK | 87.35 MB / 83.30 MiB | All 3 ABIs, offline DB, release native/Dart code | AAB or ABI-specific delivery | Measured split APK savings: 40.34–43.77 MiB per ABI versus universal; actual Play delivery unverified | Low/medium; verify install/update |
| Bible DB in APK | 19.27 MB compressed; 53.68 MiB raw | Required offline Bible/study asset | Keep packaged for offline use; preserve current verified extraction; consider cleanup of obsolete hash copies only after safety design | No safe APK reduction measured without changing packaging/data access. Runtime expected one 53.68 MiB copy. | High for changing DB lifecycle |
| Native libraries | 65.91 MB in universal APK | Three ABIs; Flutter/app libraries | Let AAB deliver the device ABI; do not strip an ABI before compatibility testing | Per-ABI split measurements above; no exact Play amount | Medium |
| AAB debug symbols + map | 34.14 MB compressed metadata in AAB | Three ABI symbol sets and obfuscation mapping | Keep symbols for crash analysis; verify Play handling and generated device APK size | Not installed payload; no device-download reduction claimed | Low |
| User database, cache, WAL/SHM | Not measured | Requires device inspection | Read-only device measurement first; preserve user data | Unknown; no savings claimed | High |

### Three targets

1. **Minimum-risk:** Replace debug distribution with a properly production-signed clean release. Keep all features and packaged offline DB. A release APK was measured at 83.30 MiB universal.
2. **Balanced production:** Publish a properly signed AAB and validate arm64 plus ARMv7 on physical devices. The measured ABI splits are 39.53–42.96 MiB; these are comparison artifacts, not exact Play download promises.
3. **Aggressive without sacrificing core functionality:** Use ABI-targeted delivery, resolve the stale incremental ZIP padding at its packaging source, and later consider rigorously validated obsolete Bible DB cleanup. Do not remove offline DB functionality, user data, or study features. No guaranteed final APK or installed size is claimed.

Reducing APK/AAB download size does not necessarily reduce installed app data by the same amount. The app keeps the packaged database in its installed package and copies an uncompressed database to private storage; Android’s installed-size categories, app data, cache, and runtime files require an on-device measurement.

## 12. Reproduction and remaining work

The four build commands in Section 3 reproduce the experimental artifacts from the isolated workspace, assuming the same Flutter/Android toolchain and dependencies. For ZIP measurement, compare:

- `debug_rebuilt_from_worktree.apk` — debug output from the pre-existing original build tree, with 1,410 padding markers.
- `debug-clean-experimental.apk` — clean debug output from the copied workspace, with zero padding markers.
- `release-experimental.apk` and the three `release-*.apk` files — release outputs, with no large padding markers.

The following work is still required before production changes:

1. Reconnect a test Android device and capture APK paths, private data/cache sizes, DB/WAL/SHM files, and Android Settings storage categories without clearing or uninstalling the app.
2. Use bundletool or Play internal testing to measure actual ABI/configuration APK sets and device download/install sizes.
3. Test offline reading, study/interlinear/Strong’s functionality, Eden AI, and user-data preservation on physical supported devices.
4. Configure production signing separately; these experimental release artifacts use the debug key.
5. Investigate Gradle’s incremental APK ZIP output with an instrumented build if identifying the exact marker-writing subtask is still required.

**Acceptance status:** Release APK, AAB, ABI splits, ZIP analysis, signing/alignment checks, Vulkan provenance, and database source review completed. Device measurements and bundletool-generated delivery sets were unavailable. The original-debug-preservation criterion was not met because of the disclosed overwrite; do not treat the replacement APK as a recovered baseline.
