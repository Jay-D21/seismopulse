# SeismoPulse — Technical Architecture Blueprint

**Version:** 1.0.0  
**Architecture Style:** Local-First Layered Reactive DSP Architecture (Pure-Dart Signal Engine + Riverpod State + Impeller Shaders + SQLite Vault)  
**Zero-Cost Guarantee:** 100% on-device compute & storage; zero network calls, zero third-party SDKs requiring API keys, zero cloud costs.

---

## 1. Directory Structure

```text
seismopulse/
├── shaders/
│   └── bio_plasma.frag               # Impeller GLSL shader for 0.1 Hz Resonance Bio-Orb
├── assets/
│   ├── branding/
│   │   ├── app_icon.png              # 1024x1024 master vector-rendered icon
│   │   └── icon_foreground.png       # Adaptive Android foreground layer
│   └── docs/                         # Bundled scientific reference metadata
├── lib/
│   ├── main.dart                     # App entrypoint, theme, onboarding gate
│   ├── core/
│   │   ├── theme/
│   │   │   └── app_theme.dart        # Bioluminescent obsidian & phosphor-mint design tokens
│   │   ├── dsp/
│   │   │   ├── biquad_filter.dart    # Second-order IIR Butterworth cascades (HP, LP, BP)
│   │   │   ├── fft_analyzer.dart     # Windowed FFT via `fftea` for BPM & LF/HF HRV power
│   │   │   ├── peak_detector.dart    # Adaptive percentile peak detector + parabolic refinement
│   │   │   ├── hrv_metrics.dart      # RMSSD, SDNN, pNN50, LF/HF, Coherence & SQI calculator
│   │   │   ├── scg_processor.dart    # 100 Hz chest IMU SCG cardiac + respiratory DSP pipeline
│   │   │   ├── ppg_processor.dart    # 30 Hz camera optical PPG ROI + bandpass + IBI pipeline
│   │   │   └── synthetic_signals.dart# Physically realistic SCG & PPG waveform generator (calibration & tests)
│   │   ├── storage/
│   │   │   ├── vault_database.dart   # SQLite (`sqflite`) persistence for sessions & baselines
│   │   │   └── readiness_engine.dart # 14-day rolling ln(RMSSD) + RHR Z-score engine
│   │   └── export/
│   │       └── session_exporter.dart # CSV & Markdown clinical-style report formatter + share_plus
│   ├── features/
│   │   ├── onboarding/               # Physics intro & non-medical wellness disclaimer gate
│   │   ├── pulse_lab/                # Dual-modal SCG Chest & Camera PPG live capture + Oscilloscope
│   │   ├── coherence/                # GLSL Plasma Orb Resonance Breathing Coach + live coherence lock
│   │   ├── vault/                    # Readiness dashboard, trend sparklines, session detail & export
│   │   └── guide/                    # Placement diagrams, waveform anatomy, DSP specs & Calibration Sim
│   └── shared/
│       └── widgets/                  # Oscilloscope painter, SQI gauge, metric tiles, spectrum bar
├── scripts/
│   └── generate_brand_assets.py      # Deterministic Python PIL asset & store-graphic generator
├── store_release_kit/                # Play Store & App Store launch assets, legal & signing docs
├── logs/                             # Persistent agent research, context & build/test logs
└── test/                             # Unit, DSP accuracy, edge-case & widget test suites
```

---

## 2. Signal Processing Mathematics

### 2.1 Uniform Resampling
Hardware sensor callbacks (`sensors_plus`) and camera frames (`camera`) arrive at jittery intervals. Both `ScgProcessor` and `PpgProcessor` track monotonic timestamps (microseconds) and linearly interpolate samples onto an exact uniform grid ($f_s = 100\text{ Hz}$ for SCG, $f_s = 30\text{ Hz}$ for PPG) before filtering.

### 2.2 4th-Order Zero-Transient Butterworth Cascade
Implemented via cascaded Direct Form II Transposed biquad sections (`BiquadFilter` in `lib/core/dsp/biquad_filter.dart`) using standard bilinear transform coefficients ($Q_1 = 0.5412$, $Q_2 = 1.3066$ for 4th-order Butterworth maximally flat passband):
- **SCG Cardiac Bandpass:** High-pass $0.8\text{ Hz}$ + Low-pass $22.0\text{ Hz}$ isolates sharp mitral/aortic mechanical impulses while removing gravity & breathing drift.
- **SCG Respiratory Bandpass:** Low-pass $0.55\text{ Hz}$ + High-pass $0.10\text{ Hz}$ isolates $6\text{–}33\text{ BrPM}$ chest-wall displacement.
- **PPG Bandpass:** High-pass $0.65\text{ Hz}$ ($39\text{ BPM}$) + Low-pass $4.0\text{ Hz}$ ($240\text{ BPM}$) isolates pulsatile arterial absorption.

### 2.3 Sub-Sample Peak Detection & HRV Metrics
1. Adaptive threshold $\tau = \mu + k \cdot \sigma$ over a sliding window combined with a physiological refractory guard ($320\text{ ms}$).
2. **Parabolic Interpolation:** For peak sample $n$ with neighbors $y_{n-1}, y_n, y_{n+1}$, sub-sample offset:
   $$\delta = \frac{1}{2} \cdot \frac{y_{n-1} - y_{n+1}}{y_{n-1} - 2y_n + y_{n+1}}$$
   gives millisecond-accurate Inter-Beat Intervals ($IBI_i$) even at $30\text{ Hz}$ camera frame rates.
3. **Artifact Filtering:** Physiological bounds ($300\text{ ms} \le IBI \le 1800\text{ ms}$) plus median-deviation outlier rejection ($\pm 28\%$ from local 5-beat median).
4. **HRV Time-Domain:**
   - $\text{SDNN} = \sqrt{\frac{1}{N-1}\sum (IBI_i - \overline{IBI})^2}$
   - $\text{RMSSD} = \sqrt{\frac{1}{M}\sum (\Delta IBI_j)^2}$
   - $\text{pNN50} = \frac{\text{count}(|\Delta IBI_j| > 50\text{ ms})}{M} \times 100\%$
5. **HRV Frequency-Domain (`fftea`):**
   - Interpolate $IBI$ tachogram to $4\text{ Hz}$, subtract mean, apply Hann window, zero-pad to 256+ bins, compute real FFT power spectral density:
   - $\text{LF} = \sum_{0.04}^{0.15\text{ Hz}} P(f)$, $\text{HF} = \sum_{0.15}^{0.40\text{ Hz}} P(f)$, $\text{Ratio} = \text{LF}/\text{HF}$.

---

## 3. Impeller GLSL Shader Pipeline (`shaders/bio_plasma.frag`)

Uses Flutter's `ui.FragmentProgram.fromAsset('shaders/bio_plasma.frag')` with uniforms:
- `uSize (vec2)`: canvas physical dimensions
- `uTime (float)`: continuous animation clock
- `uBreathPhase (float)`: normalized respiratory expansion $[0.0, 1.0]$
- `uCoherence (float)`: cardiac coherence score $[0.0, 1.0]$ shifting palette from amber/violet to bioluminescent mint/cyan
- `uPulseRipple (float)`: decaying radial shockwave triggered on each detected heartbeat!

---

## 4. Local Database Schema (`sqflite`)

Table `sessions`:
- `id` INTEGER PRIMARY KEY AUTOINCREMENT
- `created_at` INTEGER NOT NULL (epoch ms)
- `mode` TEXT NOT NULL (`scg`, `ppg`, `coherence`)
- `duration_sec` INTEGER NOT NULL
- `bpm` REAL NOT NULL
- `rmssd` REAL NOT NULL
- `sdnn` REAL NOT NULL
- `pnn50` REAL NOT NULL
- `lf_hf` REAL NOT NULL
- `resp_rate` REAL NOT NULL
- `sqi` REAL NOT NULL
- `coherence_score` REAL NOT NULL
- `readiness_score` REAL NOT NULL
- `is_simulated` INTEGER NOT NULL DEFAULT 0
- `notes` TEXT NOT NULL DEFAULT ''
- `ibi_json` TEXT NOT NULL
- `waveform_json` TEXT NOT NULL
