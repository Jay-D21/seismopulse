# Context Log — SeismoPulse

**Project:** SeismoPulse (`com.ilabs.applab.seismopulse`)  
**Repository:** https://github.com/Jay-D21/seismopulse  
**Current Phase:** PHASE_2_ARCHITECTURE -> Transitioning to PHASE_3_IMPLEMENTATION  

---

## 1. Persistent Architectural Decisions

- **Framework:** Flutter `3.38.5` (Dart `3.10.4`) targeting Android (minSdk 24, targetSdk 36) and iOS (deployment target 14.0).
- **Packages Selected:**
  - `sensors_plus ^7.1.1`: 100 Hz triaxial IMU accelerometer (`SensorInterval.fastestInterval`).
  - `camera ^0.12.0+2`: Rear camera frame streaming (`YUV420`/`BGRA8888`) + torch LED for optical PPG.
  - `fftea ^1.5.0+1`: Pure-Dart real FFT for heart/respiratory frequency peaks & LF/HF HRV spectral ratio.
  - `sqflite ^2.4.2+1` (+ `sqflite_common_ffi` dev): Zero-cloud local biometric vault.
  - `flutter_riverpod ^3.3.2`: Riverpod 3 `Notifier` / `NotifierProvider` reactive state architecture.
  - `wakelock_plus`, `permission_handler`, `share_plus`, `path_provider`, `shared_preferences`, `intl`, `path`.
- **Custom Shader:** `shaders/bio_plasma.frag` compiled via Flutter Impeller runtime effect, driven by breathing phase, coherence score, and live heartbeat shockwave ripple.
- **Asset Generation:** `scripts/generate_brand_assets.py` (Python PIL) deterministically builds master 1024x1024 icon, adaptive foregrounds, iOS `AppIcon.appiconset`, Play Store 512x512 icon, and 1024x500 Feature Graphic.

---

## 2. Progress Tracker

- [x] Phase 1: Market research, GitHub repo `Jay-D21/seismopulse`, `README.md`, `SPECIFICATION.md`
- [x] Phase 2: `ARCHITECTURE.md`, `pubspec.yaml` dependencies, Android/iOS permissions & deployment targets, GLSL shader & brand icons generated
- [ ] Phase 3: Implement Core DSP Engine, SQLite Vault & Readiness Engine, Theme & Custom Widgets, Pulse Lab, Coherence Orb, Vault & Export, Guide & Onboarding
- [ ] Phase 4: Static analysis, DSP + widget + edge-case tests, 2 polish iterations, release APK/AAB & iOS verification
- [ ] Phase 5: Store release kit & GitHub `v1.0.0` release

---

## 3. Wake-Up Instructions (Next Session)

1. Implement `lib/core/dsp/` (`biquad_filter.dart`, `fft_analyzer.dart`, `peak_detector.dart`, `hrv_metrics.dart`, `scg_processor.dart`, `ppg_processor.dart`, `synthetic_signals.dart`).
2. Implement `lib/core/storage/` (`vault_database.dart`, `readiness_engine.dart`) and `lib/core/export/session_exporter.dart`.
3. Build UI screens and live sensor controllers.
