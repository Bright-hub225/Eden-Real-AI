# Eden Bible Storage Forensic Audit

**Audit date:** 2026-12-06
**Scope:** Read-only examination of the current worktree, Flutter/Android build outputs, APK contents, database assets, and available device connectivity. No application, database, build configuration, dependencies, or existing APKs were changed. This report is the only requested deliverable created for the audit.

## 1. Executive summary

### Main findings

- **CONFIRMED — The APK currently in the project is a debug APK, not a production release.** `build/app/outputs/flutter-apk/app-debug.apk` is 288,800,559 bytes (**288.80 MB / 275.42 MiB**), reports `debuggable=true`, and is the same file as `build/app/outputs/apk/debug/app-debug.apk` (identical SHA-256). There is no release APK or AAB in the output directory.
- **CONFIRMED — The compact Bible database is the only Bible DB packaged in the audited APK.** It is 56,283,136 bytes (**53.68 MiB**) uncompressed and about **21.15 MiB** compressed in the APK. The old 398 MiB and 777 MiB research databases are not present as project/build binaries.
- **CONFIRMED — First-run database extraction creates a second, runtime copy.** The app copies the packaged database into its private app-documents area under a content-addressed filename and opens that file read-only. This is expected for the current SQLite access approach; the data copy is approximately 53.68 MiB. It is separate from the protected user database `eden_user_data.db`.
- **CONFIRMED — About 165.46 MiB (60.1%) of the APK file is occupied by large unindexed gaps between ZIP entries, rather than ordinary ZIP entry payloads.** The exact build step or tool responsible was not established. This is the largest measured explanation for why the APK file is 288.80 MB even though its listed compressed entries total about 109.79 MiB. Treat this as a high-priority build-pipeline investigation, not a proven removable optimization.
- **CONFIRMED — Debug-only Flutter payload is also substantial.** The APK contains a 73.76 MiB raw `kernel_blob.bin`, an 11.11 MiB isolate snapshot, DEX files, native libraries and a 14.53 MiB Khronos Vulkan validation library. The release intermediates show AOT output and a tree-shaken icon font, but no release APK was produced, so its final size and savings are unknown.
- **NOT VERIFIED — The reported 456 MB installed size.** No Android device was connected. The APK and the expected extracted Bible database account for about **345.08 decimal MB / 329.10 MiB** before other private data, Android optimized/runtime artifacts, cache, or any stale database copies. The remainder cannot be attributed without measurements on the device.

### Short answer to “what is actually making it large?”

The measured 289 MB APK is not explained by the Bible database alone. Its largest confirmed contributors are (1) roughly 165.46 MiB of non-entry ZIP padding/gaps in this specific APK, (2) debug Flutter assets, and (3) native libraries. The compact database contributes 21.15 MiB to the APK’s compressed entries and approximately 53.68 MiB to app-private storage after extraction. The source project itself is much larger than the app: its `build/`, `.git/`, `.dart_tool/`, server dependency, and Python environment contents are not automatically packaged into Android.

## 2. Evidence, measurement conventions, and limitations

Finding labels used throughout:

- **CONFIRMED:** directly measured in the current worktree/APK or established by source/configuration inspection.
- **LIKELY:** supported by the observed build/source behavior but not independently measured on a device or production APK.
- **POSSIBLE:** a plausible explanation or optimization that requires a targeted test.
- **NOT VERIFIED:** evidence was unavailable or the necessary measurement was not performed.

Sizes use both decimal MB (1,000,000 bytes) and binary MiB (1,048,576 bytes) where useful. APK and project-file measurements are exact byte counts converted for readability. Project directory totals exclude Windows filesystem allocation/cluster overhead. The ranked top-100 list is by logical file length and includes hidden metadata such as `.git` and `.dart_tool`.

The audit did not build, install, clean, or modify any APK; did not run database migrations or write to either database; and did not stage, commit, reset, or discard Git changes. The worktree was already dirty. Its pre-existing state was preserved.

### Tool limitation

**CONFIRMED:** ADB reported no connected devices. Therefore the device’s Android Settings storage screen, installed APK paths/sizes, private app data, cache, `eden_user_data.db`, WAL/SHM files, and any historical before/after first-launch comparison could not be inspected. This report does not claim those values were measured.

## 3. Build and APK baseline

| Item | Finding |
|---|---|
| Flutter / Dart | **CONFIRMED:** Flutter 3.47.9; Dart 3.13.7 |
| Java | **CONFIRMED:** Java 17.0.21 |
| Android Gradle Plugin | **CONFIRMED:** 8.11.1, from Android plugin configuration |
| Gradle | **CONFIRMED:** wrapper 8.14 |
| Kotlin | **CONFIRMED:** 2.2.20 |
| Android NDK | **CONFIRMED:** 28.2.13676358 |
| Compile / target SDK | **CONFIRMED:** 36 / 36 |
| Minimum SDK | **CONFIRMED:** 24 |
| Application ID / version | **CONFIRMED:** `com.example.eden_bible`, version `0.1.0+1` |
| Examined APK | **CONFIRMED:** `build/app/outputs/flutter-apk/app-debug.apk`, 288,800,559 bytes = 288.80 MB = 275.42 MiB |
| Duplicate output | **CONFIRMED:** `build/app/outputs/apk/debug/app-debug.apk` has the same byte count and SHA-256 `2BD79C602AFC2F97583BFEDBE7CB14B9C0347061EF215B054FB2C0CDB01A0575` |
| Variant | **CONFIRMED:** debug; merged manifest has `android:debuggable="true"` |
| APK output shape | **CONFIRMED:** one debug APK output with no output filters; not an ABI-split set |
| Release APK / AAB | **CONFIRMED:** none exists in `build/app/outputs/` |
| Release signing | **CONFIRMED:** current release build configuration selects the debug signing configuration. This is not a suitable production signing setup. |
| Native-library extraction | **CONFIRMED:** merged manifest has `android:extractNativeLibs="false"` |
| Signing/ZIP checks | **CONFIRMED:** APK signature verification and `zipalign -c 4` passed; signature scheme v2 was verified |

`aapt` reports native-code tags for `arm64-v8a`, `armeabi-v7a`, and `x86_64`. However, the audited APK output is one APK with no ABI filters, and the complete Flutter engine was observed only for arm64 in the relevant merged native-library output. These facts do **not** establish working Flutter support for every ABI named in the APK. Confirm ABI behavior with actual installs/build outputs before selecting production filters.

The project has no configured ABI split, R8/minification, resource shrinking, or ProGuard rules in the inspected Android app build configuration. Flutter/Android tooling supports AAB output, but there is no AAB to measure. A release intermediate contains a small, tree-shaken Material Icons font compared with the full debug font; this demonstrates a release-intermediate difference, not a measured release APK size.

## 4. Project footprint

### Directory totals

**CONFIRMED:** Excluding `.git`, `.dart_tool`, `.idea`, and `.vscode`, the worktree contains **8,573 files totaling 3,050.2 MiB**. The all-in hidden-metadata figure is **5,074.94 MiB**. These workstation totals are not equivalent to Android package contents.

| Directory / item | Measured size | Files | Interpretation |
|---|---:|---:|---|
| `build/` | 2,653.36 MiB | 3,106 | Flutter/Gradle outputs, intermediate native libraries, debug/profile/release assets, test caches and duplicate database copies |
| `.git/` | 1,422.14 MiB | — | Repository object data; `git count-objects -vH` also reports about 1.03 GiB of garbage/temp objects. Preserve the pre-existing worktree; nothing was cleaned. |
| `.dart_tool/` | 602.55 MiB | — | Dart/Flutter build and hook caches, including large `.dill` intermediates |
| `server/` | 231.98 MiB | 3,629 | Mostly `node_modules`, including PDF/OCR-related packages; not part of this Android APK |
| `assets/` | 55.28 MiB | 5 | Includes the duplicate compact Bible DB and two image assets |
| `tools/` | 53.68 MiB | 1 | The packaged compact Bible database source |
| `.venv/` | 36.45 MiB | 1,498 | Python development environment; not part of this Android APK |
| `android/` | 16.11 MiB | 69 | Android project and Gradle state |
| `lib/` | 0.98 MiB | 87 | Dart application source |
| `test/` | 0.38 MiB | 52 | Test source |
| `docs/` | 0.35 MiB | 36 | Documentation before this report |

**CONFIRMED:** No audio, video, or bundled machine-learning model assets were found under `assets/`. Large Tesseract/PDF.js/canvas files are in the server’s `node_modules`, not in the APK. APK packaging is controlled by Flutter assets, Android resources, DEX and native-library inputs—not by the entire project folder.

### Ranked 100 largest files

This is the measured top 100 across the complete worktree, including hidden files. Repeated build outputs and Git temp objects are shown because this is an inventory, not a deletion recommendation. Paths are relative to the project root.

| Rank | MiB | File |
|---:|---:|---|
| 1 | 377.53 | `build\app\intermediates\merged_native_libs\debug\mergeDebugNativeLibs\out\lib\arm64-v8a\libflutter.so` |
| 2 | 275.42 | `build\app\outputs\apk\debug\app-debug.apk` |
| 3 | 275.42 | `build\app\outputs\flutter-apk\app-debug.apk` |
| 4 | 237.13 | `build\app\intermediates\merged_native_libs\debug\mergeDebugNativeLibs\out\lib\arm64-v8a\libVkLayer_khronos_validation.so` |
| 5 | 200.22 | `.git\objects\ca\16a63231a538ca459c36bd68883e0bbf12ce4b` |
| 6 | 200.22 | `.git\objects\ca\tmp_obj_QsJQse` |
| 7 | 180.18 | `.git\objects\ca\tmp_obj_GlIa0b` |
| 8 | 172.38 | `build\app\intermediates\incremental\debug-mergeJavaRes\zip-cache\m2hPPc3tXPqPTw54YsQ5X_1xyP4=` |
| 9 | 165.98 | `build\app\intermediates\merged_native_libs\profile\mergeProfileNativeLibs\out\lib\arm64-v8a\libflutter.so` |
| 10 | 150.09 | `.git\objects\ca\tmp_obj_YleKzb` |
| 11 | 137.64 | `.git\objects\ca\tmp_obj_yJ4YcT` |
| 12 | 124.66 | `.git\objects\ca\tmp_obj_yE8pvE` |
| 13 | 118.40 | `.git\objects\de\6f1f9f45a329f5ef0476e0ea8c2f23ef4cc615` |
| 14 | 117.55 | `.git\objects\ca\tmp_obj_8WIC5z` |
| 15 | 116.11 | `.git\objects\ca\tmp_obj_KyrEur` |
| 16 | 79.69 | `build\test_cache\build\29bdb13757a3d7752d44c560b6e28384.cache.dill.track.dill` |
| 17 | 73.79 | `.dart_tool\flutter_build\a1de4a7511c89315b7e320430dd20124\app.dill` |
| 18 | 73.76 | `build\app\intermediates\flutter\debug\flutter_assets\kernel_blob.bin` |
| 19 | 73.76 | `build\app\intermediates\assets\debug\mergeDebugAssets\flutter_assets\kernel_blob.bin` |
| 20 | 73.76 | `build\0b463d0d03461e4be091c6a0dd99efb2.cache.dill.track.dill` |
| 21 | 73.76 | `.dart_tool\flutter_build\d6e0df421196d56ab3e95dad535d7509\app.dill` |
| 22 | 73.20 | `.dart_tool\flutter_build\d54bb0f80ec642824c992cad94b2f58e\app.dill` |
| 23 | 56.99 | `.dart_tool\flutter_build\17d400c46ee84c823e66fbcccaf6609c\app.dill` |
| 24 | 56.99 | `build\12b52419f7baa12c06d834c6b6d962ca.cache.dill.track.dill` |
| 25 | 53.68 | `build\app\intermediates\flutter\debug\flutter_assets\tools\database_audit\eden_bible_complete.db` |
| 26 | 53.68 | `build\app\intermediates\assets\debug\mergeDebugAssets\flutter_assets\tools\database_audit\eden_bible_complete.db` |
| 27 | 53.68 | `build\unit_test_assets\tools\database_audit\eden_bible_complete.db` |
| 28 | 53.68 | `assets\database\eden_bible_complete.db` |
| 29 | 53.68 | `tools\database_audit\eden_bible_complete.db` |
| 30 | 53.68 | `build\app\intermediates\flutter\release\flutter_assets\tools\database_audit\eden_bible_complete.db` |
| 31 | 53.65 | `build\test_cache\build\e16ac8b54f137c36ef5418007d3d10dc.cache.dill.track.dill` |
| 32 | 50.60 | `build\test_cache\build\89a6598c8854ed031dfc25d83c80860e.cache.dill.track.dill` |
| 33 | 43.29 | `build\app\intermediates\incremental\profile-mergeJavaRes\zip-cache\PSNyrccmRHWbfBxvxeOQTTCBW2I=` |
| 34 | 42.35 | `.dart_tool\flutter_build\d3cf63ecf26dc64aa94134a2b9a9ed15\app.dill` |
| 35 | 40.91 | `.dart_tool\flutter_build\b62ffe005cc2dbffe8f8d27e6fdc1a7c\app.dill` |
| 36 | 37.05 | `build\app\intermediates\stripped_native_libs\debug\stripDebugDebugSymbols\out\lib\arm64-v8a\libflutter.so` |
| 37 | 33.69 | `.git\objects\ca\tmp_obj_VVizRx` |
| 38 | 26.03 | `server\node_modules\pdfjs-dist\node_modules\@napi-rs\canvas-win32-x64-msvc\skia.win32-x64-msvc.node` |
| 39 | 25.06 | `server\node_modules\@napi-rs\canvas-win32-x64-msvc\skia.win32-x64-msvc.node` |
| 40 | 24.04 | `build\app\intermediates\compressed_assets\debug\compressDebugAssets\out\assets\flutter_assets\kernel_blob.bin.jar` |
| 41 | 21.15 | `build\app\intermediates\compressed_assets\debug\compressDebugAssets\out\assets\flutter_assets\tools\database_audit\eden_bible_complete.db.jar` |
| 42 | 21.15 | `.git\objects\15\0177ca8675d97c5c477b4eac329a0e992dc864` |
| 43 | 14.97 | `build\app\generated\jniLibs\copyJniLibsflutterBuildProfile\arm64-v8a\libapp.so` |
| 44 | 14.97 | `build\app\intermediates\flutter\profile\arm64-v8a\app.so` |
| 45 | 14.97 | `build\app\intermediates\merged_jni_libs\profile\mergeProfileJniLibFolders\out\arm64-v8a\libapp.so` |
| 46 | 14.97 | `.dart_tool\flutter_build\b62ffe005cc2dbffe8f8d27e6fdc1a7c\arm64-v8a\app.so` |
| 47 | 14.97 | `build\app\intermediates\merged_native_libs\profile\mergeProfileNativeLibs\out\lib\arm64-v8a\libapp.so` |
| 48 | 14.53 | `build\app\intermediates\stripped_native_libs\debug\stripDebugDebugSymbols\out\lib\arm64-v8a\libVkLayer_khronos_validation.so` |
| 49 | 14.49 | `android\.gradle\8.14\executionHistory\executionHistory.bin` |
| 50 | 12.00 | `build\app\intermediates\stripped_native_libs\profile\stripProfileDebugSymbols\out\lib\arm64-v8a\libflutter.so` |
| 51 | 11.91 | `build\app\intermediates\flutter\release\armeabi-v7a\app.so` |
| 52 | 11.91 | `build\app\intermediates\merged_jni_libs\release\mergeReleaseJniLibFolders\out\armeabi-v7a\libapp.so` |
| 53 | 11.91 | `.dart_tool\flutter_build\d3cf63ecf26dc64aa94134a2b9a9ed15\armeabi-v7a\app.so` |
| 54 | 11.91 | `build\app\generated\jniLibs\copyJniLibsflutterBuildRelease\armeabi-v7a\libapp.so` |
| 55 | 11.87 | `build\app\intermediates\merged_jni_libs\release\mergeReleaseJniLibFolders\out\x86_64\libapp.so` |
| 56 | 11.87 | `.dart_tool\flutter_build\d3cf63ecf26dc64aa94134a2b9a9ed15\x86_64\app.so` |
| 57 | 11.87 | `build\app\generated\jniLibs\copyJniLibsflutterBuildRelease\x86_64\libapp.so` |
| 58 | 11.87 | `build\app\intermediates\flutter\release\x86_64\app.so` |
| 59 | 11.80 | `.dart_tool\hooks_runner\sqlite3\a02a71e6fd\hook.dill` |
| 60 | 11.80 | `.dart_tool\hooks_runner\sqlite3\d9d455300a\hook.dill` |
| 61 | 11.80 | `.dart_tool\hooks_runner\sqlite3\9c9e995edc\hook.dill` |
| 62 | 11.80 | `.dart_tool\hooks_runner\sqlite3\8e04c28b44\hook.dill` |
| 63 | 11.77 | `.dart_tool\hooks_runner\sqlite3\51f3013105\hook.dill` |
| 64 | 11.77 | `.dart_tool\hooks_runner\sqlite3\337ce265dc\hook.dill` |
| 65 | 11.71 | `server\node_modules\@esbuild\win32-x64\esbuild.exe` |
| 66 | 11.62 | `.dart_tool\flutter_build\d3cf63ecf26dc64aa94134a2b9a9ed15\arm64-v8a\app.so` |
| 67 | 11.62 | `build\app\generated\jniLibs\copyJniLibsflutterBuildRelease\arm64-v8a\libapp.so` |
| 68 | 11.62 | `build\app\intermediates\flutter\release\arm64-v8a\app.so` |
| 69 | 11.62 | `build\app\intermediates\merged_jni_libs\release\mergeReleaseJniLibFolders\out\arm64-v8a\libapp.so` |
| 70 | 11.26 | `.dart_tool\hooks_runner\sqlite3\68c609493f\hook.dill` |
| 71 | 11.11 | `build\app\intermediates\assets\debug\mergeDebugAssets\flutter_assets\isolate_snapshot_data` |
| 72 | 11.11 | `build\app\intermediates\flutter\debug\flutter_assets\isolate_snapshot_data` |
| 73 | 10.89 | `build\app\intermediates\dex\debug\mergeExtDexDebug\classes.dex` |
| 74 | 10.89 | `build\app\intermediates\dex\profile\mergeExtDexProfile\classes.dex` |
| 75 | 10.67 | `.dart_tool\hooks_runner\objective_c\99fcc1e1db\hook.dill` |
| 76 | 10.67 | `.dart_tool\hooks_runner\objective_c\d9d455300a\hook.dill` |
| 77 | 10.67 | `.dart_tool\hooks_runner\objective_c\b96888dac0\hook.dill` |
| 78 | 10.67 | `.dart_tool\hooks_runner\objective_c\a02a71e6fd\hook.dill` |
| 79 | 10.67 | `.dart_tool\hooks_runner\objective_c\8e04c28b44\hook.dill` |
| 80 | 10.67 | `.dart_tool\hooks_runner\objective_c\9c9e995edc\hook.dill` |
| 81 | 10.67 | `.dart_tool\hooks_runner\objective_c\51f3013105\hook.dill` |
| 82 | 10.65 | `.dart_tool\hooks_runner\objective_c\337ce265dc\hook.dill` |
| 83 | 10.16 | `.dart_tool\hooks_runner\objective_c\68c609493f\hook.dill` |
| 84 | 10.01 | `server\node_modules\vite\node_modules\@esbuild\win32-x64\esbuild.exe` |
| 85 | 9.98 | `server\node_modules\@napi-rs\canvas-win32-x64-msvc\icudtl.dat` |
| 86 | 9.98 | `server\node_modules\pdfjs-dist\node_modules\@napi-rs\canvas-win32-x64-msvc\icudtl.dat` |
| 87 | 9.88 | `build\app\intermediates\stripped_native_libs\profile\stripProfileDebugSymbols\out\lib\arm64-v8a\libapp.so` |
| 88 | 8.69 | `server\node_modules\typescript\lib\typescript.js` |
| 89 | 5.93 | `server\node_modules\typescript\lib\_tsc.js` |
| 90 | 5.16 | `server\node_modules\pdfjs-dist\legacy\build\pdf.worker.mjs.map` |
| 91 | 4.95 | `server\node_modules\pdfjs-dist\build\pdf.worker.mjs.map` |
| 92 | 4.71 | `.git\objects\ca\tmp_obj_JliD7i` |
| 93 | 4.48 | `server\node_modules\tesseract.js-core\tesseract-core-relaxedsimd.wasm.js` |
| 94 | 4.47 | `server\node_modules\tesseract.js-core\tesseract-core-simd.wasm.js` |
| 95 | 4.47 | `server\node_modules\tesseract.js-core\tesseract-core.wasm.js` |
| 96 | 4.20 | `build\app\intermediates\compressed_assets\debug\compressDebugAssets\out\assets\flutter_assets\isolate_snapshot_data.jar` |
| 97 | 3.72 | `server\node_modules\tesseract.js-core\tesseract-core-relaxedsimd-lstm.wasm.js` |
| 98 | 3.72 | `server\node_modules\tesseract.js-core\tesseract-core-simd-lstm.wasm.js` |
| 99 | 3.72 | `server\node_modules\tesseract.js-core\tesseract-core-lstm.wasm.js` |
| 100 | 3.30 | `server\node_modules\tesseract.js-core\tesseract-core-relaxedsimd.wasm` |

## 5. APK content forensic analysis

### Measured APK contents

The archive was examined independently of Windows Explorer’s rounded display. The central directory contains **552 entries** with about **115,124,749 bytes / 109.79 MiB of compressed entry data** and **217,550,373 bytes / 207.47 MiB of uncompressed entry contents**. These totals do not include the large gaps described below.

| APK component | Compressed contribution | Approx. share of whole APK | Evidence / notes |
|---|---:|---:|---|
| ZIP gaps / unindexed padding | 165.46 MiB | 60.1% | **CONFIRMED:** 173,495,248 bytes between ZIP structures are not represented as central-directory entries; see uncertainty below |
| Native libraries | 53.49 MiB | 19.4% | **CONFIRMED:** includes `libflutter.so` (~37.05 MiB), `libVkLayer_khronos_validation.so` (~14.53 MiB), `libsqlite3.so` (~1.65 MiB), and smaller libraries |
| Flutter assets | 51.01 MiB | 18.5% | **CONFIRMED:** includes the compact DB (~21.15 MiB), debug kernel blob (~24.04 MiB), isolate snapshot (~4.20 MiB), fonts and other assets |
| DEX files | 4.65 MiB | 1.7% | **CONFIRMED:** DEX entry data is about 10.89 MiB raw for the largest `classes.dex`; the APK has multiple DEX files |
| Android resources | 0.30 MiB | 0.1% | **CONFIRMED:** includes `resources.arsc` and packaged `res/` entries |
| Other entries / metadata | about 0.34 MiB | about 0.1% | **CONFIRMED:** includes manifest, Kotlin metadata, and small files; ZIP structure outside entry data accounts for about another 0.12 MiB |

Percentages are rounded and use the full 288,800,559-byte APK as denominator. The 109.79 MiB compressed-entry subtotal plus 165.46 MiB gaps and ordinary ZIP structures accounts for the APK size; percentages may not sum to exactly 100 due to rounding and category grouping.

### Large packaged entries

| Entry | Raw size | Compressed size | Interpretation |
|---|---:|---:|---|
| Debug `assets/flutter_assets/kernel_blob.bin` | 73.76 MiB | 24.04 MiB | Debug Flutter kernel; absent in the same form in AOT release output |
| `tools/database_audit/eden_bible_complete.db` | 53.68 MiB | 21.15 MiB | Compact offline Bible database |
| `lib/arm64-v8a/libflutter.so` | 37.05 MiB | about 37.05 MiB | Flutter engine library |
| `lib/arm64-v8a/libVkLayer_khronos_validation.so` | 14.53 MiB | about 14.53 MiB | Khronos Vulkan validation layer; present in the debug APK |
| Debug isolate snapshot | 11.11 MiB | 4.20 MiB | Flutter debug/runtime snapshot |
| Largest DEX file | 10.89 MiB | 4.25 MiB | Android bytecode |
| Debug Material Icons font | 1.57 MiB | about 0.57 MiB | Release intermediate is substantially smaller after icon tree shaking |

The DEX package summary reports `androidx` at 3,446,676 bytes in its method/code-size metric. That is not the compressed ZIP size and must not be added directly to the APK category table.

### ZIP padding finding

**CONFIRMED:** A byte-level ZIP-layout inspection found 173,495,248 bytes (**165.46 MiB**) of large gaps between normal ZIP structures. The gaps are mostly zero-filled, with repeated local-header-like markers; they are not normal named APK files and are not the database. The remaining difference between file size and accounted entry/gap totals is ordinary ZIP local-header/metadata overhead.

**NOT VERIFIED:** The producing step, whether this is an intentional alignment artifact or an accidental intermediate/package construction issue, and whether it can be safely removed. `zipalign -c 4` passes, so passing alignment validation alone does not explain the gaps. Do not truncate or rewrite the APK based only on this report. Reproduce in a separate build output and trace the packaging/signing steps before considering a fix.

### ABI, shrinking, and release status

- **CONFIRMED:** The APK is a single debug output, not a set of ABI-specific APK outputs. Android reports native-code tags for three ABIs, but the inspected Flutter engine output is complete only for arm64; support for the others remains uncertain.
- **CONFIRMED:** No R8/minification, resource shrinking, ABI filters, or ProGuard rules are configured in the inspected app Gradle file.
- **CONFIRMED:** Release AOT `.so` intermediates exist for arm64, armeabi-v7a, and x86_64, around 11.62–11.91 MiB each. These are build intermediates, not a release APK measurement.
- **NOT VERIFIED:** Release APK/AAB size, actual Play-delivered split size, or exact savings from ABI splitting, R8, resource shrinking, or release mode.

## 6. Bible database investigation

### Source copies and packaging

| Location | Size | SHA-256 | Packaged? |
|---|---:|---|---|
| `tools/database_audit/eden_bible_complete.db` | 56,283,136 bytes (53.68 MiB) | `DC787162D44783C6F234868407B28D9D65952551D960BF1F9359CE0678BE6ED1` | **Yes**; declared Flutter asset and included once in the audited APK |
| `assets/database/eden_bible_complete.db` | 56,283,136 bytes (53.68 MiB) | Same | **No**; an identical duplicate source copy, not the declared asset path |

**CONFIRMED:** Both worktree copies have identical hashes. Build/test intermediates contain additional copies generated from the declared asset, but the audited APK contains exactly one packaged compact DB entry with the matching hash. These intermediate copies do not mean the APK contains multiple databases.

**CONFIRMED:** A search of current project/build files found no binary copy of `eden_bible_research_3.0.db` or `EDEN_BIBLE_FINAL_RESEARCH_1.0_compressed.db`. Historical documentation references, where present, are not packaged databases.

### Runtime lifecycle

Source inspection of `EdenDatabaseService`, `AppConfig`, and the Android database copy bridge establishes the following:

1. The declared Flutter asset is `tools/database_audit/eden_bible_complete.db`.
2. On first use, the service copies it into app-private documents storage as `eden_bible_complete_<sha>.db`.
3. The copy is hash-validated and then opened read-only for the Bible reader/study features.
4. A temporary staging copy is used during installation and is cleaned after a successful install.
5. Different content hashes produce different content-addressed runtime filenames. The cleanup logic prunes `.replaced-` siblings but does not generally remove all older hash-named database files. **POSSIBLE:** old database versions can therefore remain after an upgrade; no device was available to establish whether that has happened on this installation.
6. `eden_user_data.db` is a distinct, writable user-data database (schema version 7). It is not the packaged Bible database and is not included in the audited APK. This audit did not access, reset, migrate, replace, back up, or delete user data.

The SQLite file header indicates 4,096-byte pages, 13,741 pages, zero freelist pages, and legacy rollback-journal format bytes. These are header-level observations only. **NOT VERIFIED:** a full SQLite `integrity_check`, live database/WAL/SHM state, or actual table-by-table usage on a device.

No active explicit application-level Bible DB backup/restore flow or WAL/SHM cleanup was identified in the inspected code. Android’s backup/restore behavior and any device-restored files were not verified; the manifest does not declare explicit backup rules in the inspected app manifest.

### Is the Bible database duplicated?

- **CONFIRMED in the APK:** one compact Bible DB payload, about 21.15 MiB compressed.
- **CONFIRMED in the checked-in/worktree source layout:** two identical 53.68 MiB source files exist; only the `tools/` path is declared for app packaging.
- **CONFIRMED by implementation:** first use creates one app-private runtime copy, about 53.68 MiB, in addition to the database inside the installed APK.
- **POSSIBLE after upgrades:** older content-addressed runtime copies may remain. Device listing is needed.
- **NOT VERIFIED on the user’s device:** actual number/size of DB, WAL, SHM, backup, temporary, and `eden_user_data.db` files.
- **CONFIRMED absent in current project/build APK binaries:** the former large research database.

The packaged-to-runtime copy is an expected part of the current offline SQLite design. Removing or replacing it could affect offline reading, Study Mode, interlinear/HGIB, Strong’s lookup, and user data; it is not recommended as a size-only change without a tested alternative.

## 7. Installed application storage

The reported **456 MB** is a user-provided estimate, not an independently measured device result.

| Component | Current evidence |
|---|---|
| APK package file | **CONFIRMED:** 288.80 decimal MB / 275.42 MiB |
| Extracted compact Bible database | **CONFIRMED by source behavior, size estimated from source:** 56.28 decimal MB / 53.68 MiB after first use |
| APK + expected Bible DB copy | **Calculated:** about 345.08 decimal MB / 329.10 MiB |
| `eden_user_data.db` | **NOT VERIFIED:** not present in the project; device data must be preserved |
| APK splits / separately extracted native libraries | **NOT VERIFIED on device:** manifest has `extractNativeLibs=false`; Android’s installed representation still needs device measurement |
| ART optimized code, app cache, code cache, restored data, stale DB copies | **NOT VERIFIED** |
| Android Settings’ 456 MB figure | **NOT VERIFIED:** display units and included categories are unknown |

If 456 MB is decimal and directly comparable, approximately 110.9 MB remains beyond the APK and expected Bible copy. If the displayed figure is 456 MiB, the corresponding remainder is approximately 126.9 MiB. These are arithmetic residuals, not an explanation. System/runtime files, app cache, database versions, and unit/category presentation are possible contributors; none is confirmed.

### Safe read-only device measurements for follow-up

Run on the device with USB debugging enabled and the app installed. These commands do not clear app data or modify databases:

```powershell
adb devices -l
adb shell pm path com.example.eden_bible
adb shell dumpsys package com.example.eden_bible
adb shell df -h /data
adb shell run-as com.example.eden_bible sh -c 'du -ak . 2>/dev/null'
adb shell run-as com.example.eden_bible sh -c 'find . -type f -print'
```

In the `run-as` output, identify the Bible DB and any `eden_user_data.db`, `-wal`, `-shm`, staging, or backup files. Record each byte size and path. Compare the package/data/cache totals with Android Settings, noting whether Settings shows MB or MiB and which categories it includes. `run-as` requires the current debug build; a production-signed, non-debuggable build will not permit it.

**User-data safety:** do not uninstall the user’s current app, clear its storage, or run a clean-install experiment against the only copy of user data. If a first-install/after-use comparison is required, use a separate test device or a verified, app-supported backup/restore procedure and confirm the protected user database before any destructive test.

## 8. Flutter and Android dependency audit

**CONFIRMED:** The APK’s largest app-side payloads are the Flutter engine/native libraries, Flutter debug assets, the Bible DB, and DEX. There is no evidence that the full server or Python dependency trees are packaged into the APK.

- SQLite native support contributes `libsqlite3.so` (about 1.65 MiB compressed in the APK); the installed copy is part of the SQLite native-asset dependency path.
- `file_picker` supports AI document upload/export; `image_picker` supports profile images; `pdf` and `archive` support document/export functionality. These are directly related to current features and should not be removed without feature-level verification.
- SQLite, Supabase, Riverpod, routing, sharing, and URL-launching packages are used by application flows. No large direct dependency was proven both unused and safe to remove.
- `cupertino_icons` appears unused by Dart source search and its included icon font is small (about 0.12 MiB compressed). It is at most a low-value cleanup candidate after confirming generated/runtime references; it is not a cause of a 289 MB APK.
- Server `pdfjs-dist`, `tesseract.js`, canvas/Skia, TypeScript, Vite, and esbuild files account for many large project files, but are under `server/node_modules` and were not found in the Android APK. Their presence explains workstation footprint, not this APK size.
- Debug Material Icons is about 1.57 MiB raw; the release intermediate is approximately 0.01 MiB after tree shaking. This is a safe release-build optimization already evidenced in intermediates, but its effect on final APK size was not measured.
- The Khronos validation library’s exact dependency/source in this build was not established. Its debug APK presence is confirmed; do not assume it will disappear from every release without checking a separately generated release package.

## 9. Root causes and optimization options

### A. Low-risk optimizations

1. **Build and measure a genuine release artifact in an isolated output/worktree.** The APK being discussed is debug. Do not overwrite or replace the audited APK during this audit. Ensure the production build uses a securely managed production signing key, not the debug key.
2. **Investigate the 165.46 MiB ZIP gaps first.** Trace the exact packaging/alignment/signing inputs on a separate reproducible build. The structure is confirmed; the cause and safe savings are not. Do not byte-edit the current APK.
3. **Use Flutter release tree shaking and verify the resulting icon/font payload.** Release intermediates already show a much smaller font, but final size must be measured.
4. **Keep workstation and app size distinct.** `build/`, `.dart_tool`, server `node_modules`, Python environment, and Git objects account for project disk use, not Android APK contents. No cleanup was performed or is required to reduce a delivered APK.

### B. Medium-risk optimizations

1. **Generate an Android App Bundle or ABI-specific release APKs** and measure actual device delivery. This can avoid shipping unused ABI libraries to each device. First confirm supported ABI coverage; the current debug evidence is ambiguous.
2. **Evaluate R8/code and resource shrinking** with release smoke tests, mapping/keep rules, and the complete feature test suite. No current shrink configuration was found, and savings are not measured.
3. **Review dependency and asset inclusion using a release APK analyzer.** Test any candidate removal (including `cupertino_icons`) against all UI/navigation flows. Expected savings from the icon package are tiny.

### C. Architectural optimizations

1. **Preserve offline database behavior.** The current design stores a compressed DB in the APK and copies it to private storage for SQLite. An alternative such as a custom read-only asset/VFS or on-demand optional content would require careful random-access, upgrade, integrity, offline, and migration testing.
2. **Do not move the core KJV DB behind a network dependency.** If optional resources are separated or downloaded in a future design, preserve offline KJV reading, Study Mode, available HGIB/interlinear, Strong’s, original-language study data, Eden AI functionality, saved content, and navigation.
3. **Preserve `eden_user_data.db` and all saved user data.** Any storage optimization must keep user DB migration, backup/restore, and rollback behavior explicit and tested.

### D. Features that must never be sacrificed

Retain offline KJV Bible reading/access, Study Mode, available HGIB/interlinear and Strong’s functionality, original-language studies supported by the database, Eden AI, user data/saved content, reader functionality, and existing navigation/architecture. Do not optimize by deleting study tables, removing the compact Bible database, or making core reading internet-dependent.

## 10. Quantified optimization plan

“Measured” values below are verified current sizes. “Potential” values are not guaranteed savings and should not be treated as a predicted final APK size.

| Component | Current size | Cause | Proposed optimization | Expected reduction | Risk |
|---|---:|---|---|---:|---|
| Audited debug APK | 288.80 MB / 275.42 MiB | Debug variant and measured APK contents | Build/measure proper release artifact separately | **Not quantified:** no release APK exists | Low to medium; signing and release-only behavior require validation |
| ZIP gaps | 165.46 MiB (173,495,248 bytes) | Large unindexed gaps in this APK; producing step unknown | Reproduce and trace package/alignment/signing pipeline before changing it | **Upper measured opportunity only:** up to the gap volume if a safe packaging fix is proven; not guaranteed | Medium/high until root cause is found |
| Flutter debug kernel | 73.76 MiB raw; 24.04 MiB compressed | Debug JIT/kernel payload | Use release AOT build and compare APK entries | Potentially substantial; **no exact release delta measured** | Low/medium; validate release behavior |
| Flutter engine/native libraries | 53.49 MiB compressed total | Engine, validation layer, SQLite and other native code | ABI-specific delivery; verify whether validation artifact is excluded in release | Savings limited to undelivered ABIs/debug-only artifacts; **not quantified** | Medium; architecture/device compatibility |
| Compact Bible DB in APK | 53.68 MiB raw; 21.15 MiB compressed | Required offline Bible content | Keep as core offline data; evaluate packaging/VFS only as a separate architecture project | No safe current reduction established | High if changing DB access or data layout |
| Runtime Bible DB copy | 53.68 MiB | Required file-based read-only SQLite access after asset extraction | Investigate alternative only if it preserves random access/offline behavior and safe upgrades | Up to one copy’s storage is theoretical; **no validated alternative** | High |
| DEX | 4.65 MiB compressed | Android/plugin/dependency bytecode | Evaluate R8 and resource shrinking with tests | **Not quantified**; may be modest relative to the APK | Medium |
| Debug Material Icons font | 1.57 MiB raw; ~0.57 MiB compressed | Full debug icon font | Use/verify release tree shaking | Release intermediate already ~0.01 MiB raw; final APK savings **not quantified** | Low |
| Worktree build outputs | 2,653.36 MiB | Duplicate/intermediate build/test artifacts | Keep separate from APK optimization; only clean with explicit approval and a safe worktree review | No installed-app reduction | Not in scope; preserve current dirty state |
| Server dependencies | 231.98 MiB | OCR/PDF/backend tooling under `node_modules` | No Android size action; separately review server deployment packaging if desired | **Zero measured APK savings** | Feature/deployment risk if removed |

### Three realistic targets (no final size guarantee)

1. **Minimum-risk:** produce a correctly signed release build in an isolated output location; verify all required offline and AI flows; compare the exact APK entry/category report with this debug baseline. Expected size reduction: not quantifiable until that artifact exists.
2. **Balanced production:** release AAB plus device-specific delivery; diagnose ZIP gaps; then enable/test R8 and resource shrinking. Expect smaller downloads for compatible devices, but measure installed size and data separately.
3. **Aggressive without sacrificing functionality:** after the balanced work is proven, investigate safe DB storage alternatives and separate only genuinely optional resources. Keep the offline Bible/study dataset and user data local. Do not promise removal of the runtime DB copy or a target APK size without a working prototype and device measurements.

An AAB/ABI split primarily changes what each device downloads/installs from a store. It does not by itself remove the app-private extracted Bible DB or user data. APK download size, APK file size, installed code size, app data, cache, and Android Settings’ combined storage number are distinct measurements.

## 11. Prioritized implementation roadmap

This is a future-work sequence, not work performed in this audit:

1. **Capture a reproducible release baseline** in a separate output/worktree, using a properly protected production signing setup; retain this audited debug APK untouched.
2. **Explain the APK gaps** by recording byte-level ZIP layout before and after each packaging/signing/alignment step; verify with Android tools and install on representative devices.
3. **Measure delivery variants** using an AAB/Play-style device split or ABI-specific APKs, with device/API/ABI recorded.
4. **Test R8/resource shrinking and release-only assets** against reader, Study Mode, Strong’s, interlinear, Eden AI, uploads/exports, navigation, and saved content.
5. **Measure actual device storage** using the read-only commands below; separate APK/code, app data, DBs, WAL/SHM, cache, and code cache. Preserve user data.
6. **Only then consider architectural DB changes**, requiring offline, upgrade, integrity, rollback, migration, and user-data-preservation acceptance tests.

## 12. Reproduction commands

Run these from the Windows project root. They inspect existing outputs; do not run a build or cleanup command during a read-only audit.

```powershell
$apk = 'build\app\outputs\flutter-apk\app-debug.apk'
(Get-Item $apk).Length
Get-FileHash $apk -Algorithm SHA256

$sdk = Join-Path $env:LOCALAPPDATA 'Android\Sdk'
& (Join-Path $sdk 'cmdline-tools\latest\bin\apkanalyzer.bat') apk file-size $apk
& (Join-Path $sdk 'cmdline-tools\latest\bin\apkanalyzer.bat') apk summary $apk
& (Join-Path $sdk 'build-tools\36.0.0\aapt.exe') dump badging $apk
& (Join-Path $sdk 'build-tools\36.0.0\zipalign.exe') -c 4 $apk
& (Join-Path $sdk 'build-tools\36.0.0\apksigner.bat') verify --verbose $apk

Get-ChildItem 'build\app\outputs' -Recurse -File -Include *.apk,*.aab |
  Select-Object FullName,Length

Get-Item 'tools\database_audit\eden_bible_complete.db',
  'assets\database\eden_bible_complete.db' |
  Select-Object FullName,Length
Get-FileHash 'tools\database_audit\eden_bible_complete.db',
  'assets\database\eden_bible_complete.db' -Algorithm SHA256
```

The APK entry/gap totals above were independently reproduced by parsing its ZIP central directory and local-entry offsets (Node.js 24.11.1; read-only). `apkanalyzer` does not report unindexed gaps. This small script handles standard 32-bit ZIP entries and the APK Signing Block present in this APK; do not use it as a general ZIP64 parser:

```powershell
$apk = 'build\app\outputs\flutter-apk\app-debug.apk'
@'
const fs = require("node:fs");
const b = fs.readFileSync(process.argv[2]);
let eocd = -1;
for (let i = b.length - 22; i >= Math.max(0, b.length - 65557); i--) {
  if (b.readUInt32LE(i) === 0x06054b50) { eocd = i; break; }
}
if (eocd < 0) throw new Error("ZIP EOCD not found");
const count = b.readUInt16LE(eocd + 10);
const cdOffset = b.readUInt32LE(eocd + 16);
let p = cdOffset, compressed = 0, raw = 0;
const entries = [];
for (let i = 0; i < count; i++) {
  if (b.readUInt32LE(p) !== 0x02014b50) throw new Error("Invalid central directory");
  const flags = b.readUInt16LE(p + 8);
  const compressedSize = b.readUInt32LE(p + 20);
  const rawSize = b.readUInt32LE(p + 24);
  const nameLength = b.readUInt16LE(p + 28);
  const extraLength = b.readUInt16LE(p + 30);
  const commentLength = b.readUInt16LE(p + 32);
  const localOffset = b.readUInt32LE(p + 42);
  const localNameLength = b.readUInt16LE(localOffset + 26);
  const localExtraLength = b.readUInt16LE(localOffset + 28);
  let end = localOffset + 30 + localNameLength + localExtraLength + compressedSize;
  if (flags & 8) end += b.readUInt32LE(end) === 0x08074b50 ? 16 : 12;
  entries.push({ localOffset, end });
  compressed += compressedSize;
  raw += rawSize;
  p += 46 + nameLength + extraLength + commentLength;
}
const magic = Buffer.from("APK Sig Block 42");
let signingBlockSize = 0, contentEnd = cdOffset;
if (cdOffset >= 24 && b.subarray(cdOffset - 16, cdOffset).equals(magic)) {
  signingBlockSize = Number(b.readBigUInt64LE(cdOffset - 24)) + 8;
  contentEnd = cdOffset - signingBlockSize;
}
entries.sort((a, b) => a.localOffset - b.localOffset);
let cursor = 0, gaps = 0;
for (const entry of entries) {
  gaps += entry.localOffset - cursor;
  cursor = entry.end;
}
gaps += contentEnd - cursor;
console.log({ apkBytes: b.length, entryCount: count, compressedBytes: compressed,
  rawBytes: raw, gapBytes: gaps, signingBlockBytes: signingBlockSize });
'@ | node - $apk
```

For project totals and the top 100, include hidden files and explicitly record whether `.git`, `.dart_tool`, `.idea`, and `.vscode` are included. Do not infer APK payload from project-folder totals.

For device-specific storage, use the read-only ADB commands in §7 and record the Android model/API/ABI, app version, measurement time, whether the app has been launched, and the exact Settings labels/units. Do not uninstall or clear app data from a device containing user content.

## 13. Items still requiring verification

- **NOT VERIFIED:** Android Settings’ reported 456 MB and whether it is decimal MB or MiB, and exactly which categories it combines.
- **NOT VERIFIED:** Actual on-device size of `eden_user_data.db`, Bible DB runtime copy, any old hash-named DBs, backups, temporary files, WAL/SHM, cache, and code cache.
- **NOT VERIFIED:** APK source for the 165.46 MiB gaps and whether a normal build pipeline can eliminate them.
- **NOT VERIFIED:** Final release APK/AAB size, Play-delivered per-device download size, release ABI compatibility, R8/resource-shrinking savings, and release inclusion of the validation layer.
- **NOT VERIFIED:** Full SQLite `integrity_check` and on-device migration/upgrade state. No DB was modified or tested with a write-capable operation for this report.

## 14. Conclusion

**The confirmed explanation for the 289 MB APK is a combination of the debug build and an unusually large amount of non-entry ZIP padding in this specific artifact.** The compact 53.68 MiB offline database is not the old research database and is not included multiple times in the APK; it contributes 21.15 MiB compressed in the package and is copied once to app-private storage by the current database service.

**The 456 MB installed figure remains unexplained rather than disproven.** The known APK plus expected Bible DB copy is about 345.08 decimal MB / 329.10 MiB. The device-specific remainder requires ADB/Settings measurements. The safest next step is a separate, properly signed release build and a read-only device storage inventory—without clearing or replacing the user database.
