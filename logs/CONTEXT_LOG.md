# Context Log — SeismoPulse

**Project:** SeismoPulse (`com.ilabs.applab.seismopulse`)  
**Repository:** https://github.com/Jay-D21/seismopulse  
**Current Phase:** PHASE_1_RESEARCH_AND_REPO -> Transitioning to PHASE_2_ARCHITECTURE  

---

## 1. Persistent Architectural Decisions

- **Framework:** Flutter `3.38.5` (Dart `3.10.4`) targeting Android (API 24+ / targetSdk 35-36) and iOS (14.0+).
- **Why Flutter + Impeller:** Allows high-FPS `CustomPainter` live bio-oscilloscopes, native GLSL fragment shaders (`FragmentProgram`), deterministic pure-Dart DSP isolates/units, and clean cross-platform sensor/camera access.
- **Core Signal Processing Strategy:**
  - Pure-Dart DSP engine (`lib/core/dsp/`) decoupled completely from Flutter UI so every filter, FFT spectrum, and peak detector can be verified against physically realistic synthetic SCG/PPG signals in `flutter test`.
  - **Chest SCG Pipeline:** 3-axis accelerometer (`sensors_plus` @ `SensorInterval.fastestInterval` / ~100 Hz), irregular timestamp resampling to uniform 100 Hz grid via linear interpolation, 4th-order Butterworth IIR bandpass (`0.8 Hz – 25.0 Hz`) for mechanical cardiac impulses + low-pass envelope (`0.1 Hz – 0.55 Hz`) for thoracic respiration, adaptive refractory peak detection, and motion-artifact SQI rejection.
  - **Optical PPG Pipeline:** Rear camera YUV420/BGRA8888 center-ROI mean red/green channel extraction with torch ON (`camera`), uniform 30 Hz resampling, DC baseline removal + Butterworth bandpass (`0.65 Hz – 4.0 Hz`, 39–240 BPM), parabolic peak interpolation for sub-frame IBI accuracy, and Welch/Hann FFT (`fftea`) for LF (0.04–0.15 Hz) & HF (0.15–0.40 Hz) autonomic power.
- **State & Storage:** `sqflite` local-first relational database for sessions, IBI arrays, and rolling 14-day morning baseline Z-scores; `flutter_riverpod` for reactive state; zero cloud, zero auth, zero analytics.

---

## 2. Progress Tracker

- [x] Phase 1: Multi-source market research across Reddit, HN, arXiv, Product Hunt, GitHub, pub.dev
- [x] Phase 1: Flutter project scaffolded (`seismopulse`)
- [x] Phase 1: `RESEARCH_LOG.md`, `README.md`, `SPECIFICATION.md`, `CONTEXT_LOG.md`, `BUILD_AND_TEST_LOG.md` drafted
- [ ] Phase 1: Create GitHub repo `Jay-D21/seismopulse` and push initial commit
- [ ] Phase 2: `ARCHITECTURE.md` + `pubspec.yaml` dependencies + Android/iOS permissions
- [ ] Phase 3: Implement DSP engine, SQLite vault, GLSL shaders, Oscilloscope, SCG/PPG capture, Resonance Coach, History & Export
- [ ] Phase 4: Static analysis, comprehensive DSP/widget/edge-case tests, 2 polish iterations, release APK/AAB & iOS verification
- [ ] Phase 5: Store release kit, icons/feature graphic, GitHub Release `v1.0.0`

---

## 3. Wake-Up Instructions (Next Session)

1. Confirm `Jay-D21/seismopulse` remote is pushed.
2. Add packages (`sensors_plus`, `camera`, `fftea`, `sqflite`, `path_provider`, `share_plus`, `permission_handler`, `wakelock_plus`, `flutter_riverpod`, `intl`) and write `ARCHITECTURE.md`.
3. Begin building `lib/core/dsp/` and verify every DSP stage with deterministic unit tests before wiring live hardware streams.
