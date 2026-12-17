# Build and Test Log — SeismoPulse

Chronological engineering log of all static analysis checks, unit/widget test runs, compiler outputs, and fixes applied.

---

## Session 1 — 2026-11-28

### Step 1.1 — Toolchain & Project Scaffold Verification
- **Command:** `flutter create --org com.ilabs.applab --project-name seismopulse --platforms=android,ios seismopulse`
- **Outcome:** Exited 0. Created 74 scaffold files.

### Step 2.1 — Dependencies & Platform Configuration
- **Command:** `flutter pub add sensors_plus camera fftea sqflite path_provider share_plus permission_handler wakelock_plus flutter_riverpod intl shared_preferences path` + `flutter pub add --dev sqflite_common_ffi`
- **Outcome:** Resolved packages cleanly with zero version conflicts (`permission_handler` pinned at `12.0.1` for Android Gradle compatibility).
- **Platform Hardening:**
  - Android `minSdk` bumped to `24`, `AndroidManifest.xml` configured with `CAMERA`, `FLASHLIGHT`, `HIGH_SAMPLING_RATE_SENSORS`, `WAKE_LOCK`, `VIBRATE`.
  - iOS `IPHONEOS_DEPLOYMENT_TARGET` bumped to `14.0`, `Info.plist` configured with `NSCameraUsageDescription` and `NSMotionUsageDescription`, `Podfile` configured with `PERMISSION_CAMERA=1`.
  - Brand & adaptive icons generated deterministically via `scripts/generate_brand_assets.py`.

---

## Session 2 — 2026-12-09 (Audit, Bug Fixes & Polish Iterations)

### Step 3.1 — Initial Test Audit & Bug Discovery
- **Command:** `flutter analyze; flutter test`
- **Static Analysis:** `No issues found! (ran in 9.6s)`
- **Test Failures Caught (2):**
  1. `test/vault_and_readiness_test.dart`: `SessionExporter.toMarkdownReport` checked `s.ibiMs.length >= 4` before emitting `Poincaré SD1 / SD2`, conflicting with `PoincarePlot` (`>= 3`) and the 3-IBI test fixture.
  2. `test/widget_test.dart`: Searched for `'POINCARÉ HRV CLOUD'` instead of `'POINCARÉ HRV GEOMETRY'`.
- **Fixes Applied:**
  - Updated `lib/core/export/session_exporter.dart` and `lib/features/vault/vault_screen.dart` to consistently require `>= 3` IBIs for Poincaré SD1/SD2 calculation and rendering.
  - Updated `test/widget_test.dart` assertion and added end-to-end tests for Camera PPG mode switching, simulated scan start/stop, and Coherence Orb SCG Lock flows.

### Step 3.2 — Edge-Case DSP Hardening & UX Polish Iterations
- **Edge-Case Failure Caught:** New flatline test (`PpgProcessor` fed constant non-pulsatile RGB values `210/112/26` with duplicate timestamps) hallucinated `38.67 BPM` because `FftAnalyzer.dominantFrequency` returned the lower band edge (`~0.65 Hz`) on floating-point rounding dust and `HrvCalculator.compute` accepted `spectralBpmOverride` without checking `peakPower`.
- **Fixes & Polish Iterations Applied:**
  - **DSP Spectral Floor (`lib/core/dsp/ppg_processor.dart`, `lib/core/dsp/scg_processor.dart`):** Gated `spectralBpmOverride` and `snrScore` on `snr > 1.5 && peakPower > 1e-9` so flatline / non-pulsatile signals reliably report `0.0 BPM`.
  - **Pulse Lab Polish (`lib/features/pulse_lab/pulse_lab_screen.dart`):** Enabled respiratory modulation trace (`_ppgSnap.respWaveform`) on the PPG oscilloscope and added a 3.5s hardware IMU watchdog banner guiding emulator/desk users to the Calibration Signal Lab when 0 accelerometer events arrive.
  - **Coherence Orb Polish (`lib/features/coherence/coherence_screen.dart`):** Added live SCG placement status (`tilted`, `motionArtifact`, `acquiring`), smooth transitional coherence feedback before the 12-beat FFT buffer fills, synchronous `_running = false` UI state transition on stop, and `< 15s` discard SnackBar feedback.
  - **Vault Export Polish (`lib/features/vault/vault_screen.dart`, `lib/core/export/session_exporter.dart`):** Added `toAllMarkdownSummary` / `shareAllMarkdown` and upgraded the Vault AppBar share button to export either **CSV** or **Markdown**.

### Step 3.3 — Final Verification Run
- **Command:** `flutter analyze; flutter test -r expanded`
- **Static Analysis:** `No issues found! (ran in 6.8s)`
- **Tests:** **19 / 19 passed** (`00:29 +19: All tests passed!`):
  - `test/dsp_pipeline_test.dart`: 13 tests passed (Butterworth filter attenuation & NaN safety, FFT parabolic refinement, PeakDetector outlier rejection, HRV & Poincaré SD1/SD2 math, SCG 50/64/86/118 BPM + respiratory recovery + jitter/pause resilience + tilt/motion flags, PPG 72 BPM + ROI YUV420/BGRA8888 extractors + flatline/non-monotonic timestamp resilience).
  - `test/vault_and_readiness_test.dart`: 4 tests passed (SQLite CRUD, ReadinessEngine Z-score & 14-day windowing, CSV & Markdown single/multi-session export).
  - `test/widget_test.dart`: 2 tests passed (3-slide onboarding flow, 4-tab navigation, Vault filtering & Poincaré bottom sheet, Calibration Sim toggle, PPG sim scan, Coherence Lock flow).

---

## Session 3 — 2026-12-17 (Production Compilation & Platform Verification)

### Step 4.1 — Android Release Compilation & Troubleshooting
- **Issues Encountered & Resolved:**
  1. Transient Windows `build/` file locks (`impellerc` shader write, `CMakeTmp`, `linked-resources-binary-format-release.ap_`) from interrupted daemon / orphaned `aapt2.exe` processes.
  2. Resolved by stopping orphaned `aapt2` and Gradle processes, tuning `android/gradle.properties` (`-Xmx1536m`, `org.gradle.daemon=false`, `org.gradle.workers.max=1`, `org.gradle.vfs.watch=false`), and running clean release builds.
- **Commands & Outcomes:**
  - `flutter build apk --release --no-pub`: **Exited 0** (`180.5s`). Built `build/app/outputs/flutter-apk/app-release.apk` (`58,736,750` bytes / `56.0 MB`).
  - `flutter build appbundle --release --no-pub`: Gradle `bundleRelease` **succeeded** (`84.8s`), producing `build/app/outputs/bundle/release/app-release.aab` (`48,736,256` bytes / `46.5 MB`) and `build/app/outputs/native-debug-symbols/release/native-debug-symbols.zip` (`18,571,414` bytes). Flutter's post-build `apkanalyzer` verification exited 1 solely because `Android/Sdk/cmdline-tools` is not installed on this Windows host.
- **Artifact Integrity Check (Python `zipfile`):**
  - `app-release.apk`: `testzip() == None` (0 CRC errors); verified `lib/{arm64-v8a,armeabi-v7a,x86_64}/libapp.so`, `shaders/bio_plasma.frag`, and `assets/branding/*.png`.
  - `app-release.aab`: `testzip() == None` (0 CRC errors); verified `BUNDLE-METADATA/com.android.tools.build.debugsymbols/{arm64-v8a,armeabi-v7a,x86_64}/libflutter.so.sym`, `shaders/bio_plasma.frag`, and `libapp.so`.

### Step 4.2 — iOS Target Verification (Static Configuration Audit on Windows)
- Verified `ios/Podfile` (`platform :ios, '14.0'`, `PERMISSION_CAMERA=1` preprocessor macro).
- Verified `ios/Runner.xcodeproj/project.pbxproj` (`IPHONEOS_DEPLOYMENT_TARGET = 14.0`, `PRODUCT_BUNDLE_IDENTIFIER = com.ilabs.applab.seismopulse`).
- Verified `ios/Runner/Info.plist` (`NSCameraUsageDescription`, `NSMotionUsageDescription`, `CADisableMinimumFrameDurationOnPhone = true`).
- Verified all 15 icon sizes in `ios/Runner/Assets.xcassets/AppIcon.appiconset/` alongside `Contents.json`.
- *Note:* Native Xcode `.ipa` archive compilation requires macOS/Xcode; target is configured and ready for `flutter build ipa --release`.
