# Build and Test Log — SeismoPulse

Chronological engineering log of all static analysis checks, unit/widget test runs, compiler outputs, and fixes applied.

---

## Session 1 — 2026-11-28

### Step 1.1 — Toolchain & Project Scaffold Verification
- **Command:** `flutter create --org com.ilabs.applab --project-name seismopulse --platforms=android,ios seismopulse`
- **Outcome:** Exited 0. Created 74 scaffold files.

### Step 2.1 — Dependencies & Platform Configuration
- **Command:** `flutter pub add sensors_plus camera fftea sqflite path_provider share_plus permission_handler wakelock_plus flutter_riverpod intl shared_preferences path` + `flutter pub add --dev sqflite_common_ffi`
- **Outcome:** Resolved 107 packages cleanly with zero version conflicts.
- **Platform Hardening:**
  - Android `minSdk` bumped to `24`, `AndroidManifest.xml` configured with `CAMERA`, `FLASHLIGHT`, `HIGH_SAMPLING_RATE_SENSORS`, `WAKE_LOCK`, `VIBRATE`.
  - iOS `IPHONEOS_DEPLOYMENT_TARGET` bumped to `14.0`, `Info.plist` configured with `NSCameraUsageDescription` and `NSMotionUsageDescription`.
  - Brand & adaptive icons generated deterministically via `scripts/generate_brand_assets.py`.

---

## Session 2 — 2026-12-17

### Step 3.1 — Phase 3 Baseline Static Analysis & Full Test Suite
- **Static Analysis:** `flutter analyze` -> `No issues found! (ran in 49.0s)`
- **Test Suite:** `flutter test` -> `19/19 tests passed`
  - `test/dsp_pipeline_test.dart`: 13 tests (ButterworthBandpass, NaN/Inf resilience, FftAnalyzer, PeakDetector outlier rejection, HrvCalculator RMSSD/SDNN/pNN50/Poincaré SD1/SD2, ScgProcessor 50/64/86/118 BPM + jitter/OS gap + tilt/motion, PpgProcessor 72 BPM + no-finger rejection + YUV420/BGRA8888 ROI + flatline/non-monotonic timestamp guards).
  - `test/vault_and_readiness_test.dart`: 4 tests (SQLite FFI CRUD, ReadinessEngine states & 14-day windowing, CSV escaping & Markdown/Poincaré export).
  - `test/widget_test.dart`: 2 tests (Onboarding flow, 4-tab navigation, Calibration Sim toggle, Vault filtering, Poincaré bottom sheet, Coherence Lock).

### Step 4.1 — Polish Iteration 1 (Live Telemetry Views, Repaint Optimization, Permission Recovery, Single-Session CSV)
- **Changes Applied:**
  - Added `lib/shared/widgets/ibi_tachogram.dart` (`IbiTachogramView` RSA beat-to-beat tachogram).
  - Added live `Wave` / `Poincaré` / `IBI` view switcher in `PulseLabScreen`, fixed `CameraPreview` aspect-ratio clipping inside circular badge, and added `Open Settings` recovery when camera permission is permanently denied.
  - Optimized `shouldRepaint` across `OscilloscopeView`, `TrendSparkline`, and `BioPlasmaOrb` using `listEquals` and state equality guards.
  - Added `Poincaré` / `IBI Rhythm` switcher and single-session `CSV` export in `VaultScreen` detail sheet.
- **Static Analysis:** `flutter analyze --no-pub` -> `No issues found! (ran in 39.9s)`
- **Test Suite:** `flutter test --no-pub` -> `19/19 tests passed`
