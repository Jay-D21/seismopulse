# Context Log — SeismoPulse

**Project:** SeismoPulse (`com.ilabs.applab.seismopulse`)  
**Repository:** https://github.com/Jay-D21/seismopulse  
**Current Phase:** PHASE_5_STORE_KIT_AND_RELEASE -> Completed & Tagged `v1.0.0`  

---

## 1. Persistent Architectural Decisions

- **Framework:** Flutter `3.38.5` (Dart `3.10.4`) targeting Android (minSdk 24, targetSdk 36) and iOS (deployment target 14.0).
- **Packages Selected:**
  - `sensors_plus ^7.1.1`: 100 Hz triaxial IMU accelerometer (`SensorInterval.fastestInterval`).
  - `camera ^0.12.0+2`: Rear camera frame streaming (`YUV420`/`BGRA8888`) + torch LED for optical PPG.
  - `fftea ^1.5.0+1`: Pure-Dart real FFT for heart/respiratory frequency peaks & LF/HF HRV spectral ratio.
  - `sqflite ^2.4.2+1` (+ `sqflite_common_ffi` dev): Zero-cloud local biometric vault.
  - `flutter_riverpod ^3.3.2`: Riverpod 3 `Notifier` / `NotifierProvider` reactive state architecture.
  - `permission_handler ^12.0.1` (pinned for AGP 8.11.1 compatibility vs 14.x AGP 9 requirement).
  - `wakelock_plus`, `share_plus`, `path_provider`, `shared_preferences`, `intl`, `path`.
- **Custom Shader:** `shaders/bio_plasma.frag` compiled via Flutter Impeller runtime effect, driven by breathing phase, coherence score, and live heartbeat shockwave ripple (with headless Canvas fallback for widget tests).
- **Polish Iteration Upgrades:**
  - **Iteration 1:** Added non-linear **Poincaré HRV Geometry (`SD1`/`SD2`)** scatter plot (`lib/shared/widgets/poincare_plot.dart`), exposed `ScgProcessor.latestIbis`, added live beat-pulse indicator + filter stabilization timer + post-scan completion modal with instant Markdown export.
  - **Iteration 2:** Added `CalibrationSim` coupling inside `CoherenceScreen` (RSA breath-modulated heartbeats pulsing `uPulseRipple`), 4-phase breath countdown & cycle counter, `VaultScreen` capture-mode filter pills, and double-tap `_transitioning` capture guard.
- **Asset & Launch Kit Generation:** `scripts/generate_brand_assets.py` (Python PIL) deterministically generates icons/graphics; `/store_release_kit/` houses store copy, Privacy Policy, Terms of Service, Data Safety / App Privacy answers, and release signing instructions.

---

## 2. Progress Tracker

- [x] Phase 1: Market research, GitHub repo `Jay-D21/seismopulse`, `README.md`, `SPECIFICATION.md`
- [x] Phase 2: `ARCHITECTURE.md`, `pubspec.yaml` dependencies, Android/iOS permissions & deployment targets, GLSL shader & brand icons
- [x] Phase 3: Core DSP Engine (`lib/core/dsp/`), SQLite Vault & Readiness Engine (`lib/core/storage/`), Exporter (`lib/core/export/`), UI screens & shaders
- [x] Phase 4: Static analysis (`0` issues), 18/18 unit/vault/widget tests passing, 2 polish iterations, Android release `.apk` & `.aab` compiled & verified, iOS target configured
- [x] Phase 5: `/store_release_kit/` finalized, committed & pushed to GitHub, tagged `v1.0.0` Release with APK & AAB binaries attached

---

## 3. Wake-Up Instructions (Next Session)

- All phases for `seismopulse` v1.0.0 are complete (`factory_state.json` set to `AWAITING_USER_APPROVAL`).
- Wait for user command **"GO NEXT"** before archiving `seismopulse` to `/completed_apps/seismopulse/` and launching Cycle #2.
