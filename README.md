# SeismoPulse — Dual-Modal Seismocardiography & Optical PPG Bio-Lab

> **"Wait, a phone can do THAT?!"** — Turn your smartphone's 100 Hz inertial accelerometer and rear camera into a zero-cost, 100% offline cardiac vibration oscilloscope, HRV spectral analyzer, and GPU-shader resonance breathing coach.

[![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20iOS-00F5A0.svg)]()
[![Cost](https://img.shields.io/badge/Cost-%240%20Forever-00D9F5.svg)]()
[![Privacy](https://img.shields.io/badge/Cloud-Zero%20Telemetry-7B61FF.svg)]()

---

## Why SeismoPulse Exists

Modern wellness and HRV apps charge **$80–$180/year** for basic heart-rate variability metrics, lock your own biometric history behind paywalls, and stream your health data to remote servers. **SeismoPulse** replaces predatory biometric subscriptions with an open, 100% on-device scientific instrument:

1. **Chest Seismocardiography (SCG) — Zero Camera Needed:**
   Lay your phone flat on your sternum for 30 seconds. A 100 Hz triaxial accelerometer DSP pipeline (4th-order Butterworth IIR bandpass + adaptive refractory peak detection + respiratory envelope extraction) reads the mechanical micro-vibrations of your heartbeat and lung cycle directly through your chest wall.
2. **Optical Fingertip PPG + HRV Spectral Lab:**
   Rest your index fingertip gently over the rear camera and flash. Real-time center-ROI RGB absorption extraction + parabolic peak interpolation computes **BPM, RMSSD, SDNN, pNN50, LF/HF Autonomic Balance (via FFT)**, and a **Signal Quality Index (SQI)**.
3. **0.1 Hz Resonance Breathing Bio-Shader:**
   A real-time Impeller GLSL fragment shader renders a bioluminescent liquid-plasma orb paced at your resonant frequency (default 6.0 breaths/min) with tactile haptic cues and live coherence feedback.
4. **Local-First Biometric Vault & Readiness Baseline:**
   Stores every session locally in SQLite, calibrates a rolling 14-day morning baseline Z-score Readiness Index, and exports full **CSV** or **Markdown** session reports with one tap.
5. **100% Offline & Zero-Cost Forever:**
   No accounts. No servers. No ads. No subscriptions.

---

## Disclaimer

SeismoPulse is built for **general wellness, fitness, biofeedback, and educational research**. It is **not** a medical device and is not intended to diagnose, treat, cure, or prevent any disease.

---

## Documentation

- [SPECIFICATION.md](SPECIFICATION.md) — Full functional, DSP, UI/UX, and compliance specification
- [ARCHITECTURE.md](ARCHITECTURE.md) — Module layout, DSP math, shader pipeline, and database schema
- [logs/RESEARCH_LOG.md](logs/RESEARCH_LOG.md) — Market research & concept evaluation
- [logs/CONTEXT_LOG.md](logs/CONTEXT_LOG.md) — Engineering decisions & live state
- [logs/BUILD_AND_TEST_LOG.md](logs/BUILD_AND_TEST_LOG.md) — Verification, test runs & release build outputs
- [store_release_kit/](store_release_kit/) — Store listing, privacy policy, terms, icons & signing guide
