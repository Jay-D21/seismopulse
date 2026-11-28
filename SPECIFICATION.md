# SeismoPulse — Product & Technical Specification

**Version:** 1.0.0  
**Package ID:** `com.ilabs.applab.seismopulse`  
**Target Platforms:** Android (API 24+, Release APK & AAB) & iOS (14.0+, Xcode archive-ready)  

---

## 1. Core Functional Modes

### Mode A: Chest Seismocardiography (SCG) — Contact Mechanical Bio-Radar
- **Input:** Triaxial Accelerometer (`sensors_plus` at fastest / ~100 Hz interval).
- **Placement Guidance:** Interactive supine chest placement guide + automatic flat-orientation & stillness check (`|g - 9.81| < 0.8 m/s²` and RMS jerk threshold).
- **DSP Pipeline:**
  1. Irregular timestamp resampling via linear interpolation onto a uniform `100 Hz` grid.
  2. Axis fusion: Z-axis dominant projection + PCA/magnitude residual stabilization.
  3. **Cardiac Band:** 4th-order Butterworth bandpass (`0.8 Hz – 22.0 Hz`) isolating mechanical heart valve & thoracic impulses.
  4. **Respiratory Band:** 2nd-order low-pass / Savitzky-smooth envelope (`0.1 Hz – 0.55 Hz`, 6–33 breaths/min).
  5. **Beat Detector:** Adaptive percentile envelope threshold + `320 ms` physiological refractory guard (caps at ~187 BPM) + artifact rejection (`IBI` outside `300–1800 ms` or >30% sudden jump flagged).
  6. **Signal Quality Index (SQI):** `0–100%` combining stillness penalty, spectral SNR around heart-rate harmonic, and IBI consistency.
- **Outputs:** Live 60 FPS SCG Oscilloscope, Instant & Rolling BPM, Respiratory Rate (BrPM), IBI series, RMSSD, SDNN, SQI, and Session Summary.

### Mode B: Optical Camera PPG + HRV Spectral Analyzer
- **Input:** Rear Camera (`camera` `startImageStream` YUV420 / BGRA8888) + Torch LED illumination.
- **ROI Extraction:** Center `40% × 40%` region-of-interest mean Red & Green channel intensities, plus finger-presence detector (mean red luminance > threshold & red-over-blue dominance ratio).
- **DSP Pipeline:**
  1. Uniform `30 Hz` linear resampling of timestamped frame intensities.
  2. Inverted pulsatile absorption (`-ln(I / I_dc)` or detrended inverted red/green signal).
  3. 4th-order Butterworth bandpass (`0.65 Hz – 4.0 Hz`, 39–240 BPM).
  4. Sub-frame **parabolic peak interpolation** for millisecond-level Inter-Beat Interval (IBI) precision.
  5. **Time-Domain HRV:** RMSSD (ms), SDNN (ms), pNN50 (%), Mean IBI (ms).
  6. **Frequency-Domain HRV (`fftea`):** Uniform `4 Hz` cubic/linear resampled IBI tachogram -> Hann window -> Real FFT -> **LF Power (0.04–0.15 Hz)**, **HF Power (0.15–0.40 Hz)**, and **LF/HF Autonomic Ratio**.
- **Outputs:** Live PPG Pulse Wave Oscilloscope, Spectral Power Bar (`VLF / LF / HF`), BPM, RMSSD, SDNN, pNN50, LF/HF, Stress/Recovery Balance Indicator.

### Mode C: Resonance Breathing & Coherence Shader Lab
- **Visual Engine:** Custom Impeller GLSL Fragment Shader (`shaders/bio_plasma.frag`) rendering an organic fluid-plasma bio-orb driven by breathing phase (`0.0 -> 1.0` inhale, hold, exhale), coherence score, and real-time pulse ripple!
- **Pacing Presets:**
  - *Resonance 0.1 Hz* (5.5s Inhale / 5.5s Exhale — 5.5 BrPM)
  - *Cardiac Coherence* (5.0s Inhale / 5.0s Exhale — 6.0 BrPM)
  - *Box Calm* (4s In / 4s Hold / 4s Out / 4s Hold)
  - *4-7-8 Parasympathetic* (4s In / 7s Hold / 8s Out)
- **Live Sensor Coupling:** Optional simultaneous Chest SCG or Camera PPG monitoring during breathing to score real-time heart-rate-to-breath phase synchronization (**Coherence %**), plus subtle haptic phase transition ticks!

### Mode D: Biometric Vault, Readiness Z-Score & Clinical-Style Export
- **Storage:** Local SQLite (`sqflite`) storing `sessions` (timestamp, mode, duration, bpm, rmssd, sdnn, pnn50, lf_hf, resp_rate, sqi, readiness_score, notes, waveform_preview_json, ibi_json).
- **Readiness Engine:** Computes user's rolling 14-day morning baseline mean & standard deviation of `ln(RMSSD)` and Resting BPM to derive a **0–100 Readiness & Recovery Score** with actionable non-medical insight labels (*Primed*, *Balanced*, *Recovering*, *High Strain*).
- **Verification / Demo Signal Lab:** Includes a built-in **Synthetic Calibration Simulator** toggle in Settings/Lab (clearly badged `CALIBRATION SIM`) so users/reviewers on emulators or without chest placement can also inspect and test the live DSP pipeline with realistic physiological waveforms, while hardware sensors run live on real phones!
- **Export:** One-tap share/export of any session or full history as **CSV** or formatted **Markdown Report** via `share_plus`.

---

## 2. UI/UX & Design Language

- **Aesthetic:** *Bioluminescent Precision Instrument* — deep obsidian AMOLED canvas (`#06090F`), elevated glass-slate surfaces (`#0E1522`), hairline borders (`#1C2940`), phosphor mint (`#00F5A0`) for parasympathetic coherence, cyan telemetry (`#00D9F5`), amber strain (`#FFB020`), and crimson alert (`#FF4D6D`).
- **Navigation:** Clean 4-tab instrument dock:
  1. **Pulse Lab** (Dual-mode SCG Chest / Camera PPG capture + Live Oscilloscope + SQI ring)
  2. **Coherence** (GLSL Plasma Orb Breathing Pacer + optional live coherence lock)
  3. **Vault** (SQLite history, 14-day Readiness Z-score card, trend sparklines, session detail & CSV/MD export)
  4. **Guide & Calibration** (Placement physics explainer, waveform anatomy, DSP parameters, calibration sim mode, medical disclaimer)
- **Onboarding & Safety:** First-launch 3-card interactive intro explaining the physics of SCG/PPG, zero-cloud privacy promise, and non-medical wellness disclaimer acknowledgment.
