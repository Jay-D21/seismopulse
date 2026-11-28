# Market & Technical Research Log — SeismoPulse (Cycle #1)

**Date:** 2026-11-28  
**Researcher:** Autonomous Bleeding-Edge App Lab  
**Mission:** Uncover high-pain consumer/developer gaps across diverse internet communities and synthesize an extraordinary, 100% zero-cost cross-platform mobile application.

---

## 1. Sources Explored

| Source / Ecosystem | Focus Area | Key Pain Points & Signals Discovered |
| :--- | :--- | :--- |
| **Reddit (`r/ios`, `r/androidapps`, `r/appledevelopers`)** | Subscription fatigue & paywall backlash | Massive consumer resentment toward single-purpose utilities (scanners, audio recorders, photo meters, vitals trackers) charging $4.99–$9.99/week or $60–$180/year for purely local processing with zero server costs. |
| **Reddit (`r/Welltory`, `r/Biohackers`, `r/SnoreLab`, `r/Sleep`, `r/QuantifiedSelf`)** | Health, HRV & wellness trackers | Users furious over Welltory auto-renewal traps, 3-day refund policies, cloud data harvesting of sensitive biometrics, and subscription paywalls locking basic RMSSD/SDNN HRV & breathing coherence behind paywalls. |
| **Reddit (`r/Accessibility`, `r/tinnitus`, `r/ADHD`)** | Assistive & neurodivergent tools | Users praising free/open tools (`myNoise`, `tinnyTIM`, `Goblin.tools`) while calling out predatory "ADHD tax" subscriptions on calm/breathing/focus apps (`Endel`, `Brain.fm`, `Fabulous`). |
| **Reddit (`r/AudioEngineering`, `r/AnalogCommunity`, `r/Photography`, `r/scams`)** | Sensor & hardware utilities | Users exposing snake-oil $9.99/week "EMF/Camera/Vibration" apps, while film photographers (`r/AnalogCommunity`) and audio hobbyists (`r/AudioEngineering`) struggle with subscription-locked light meters & acoustic analyzers. |
| **arXiv (2024–2026 Papers)** | Contactless mobile sensing & DSP | Breakthrough papers on smartphone **Seismocardiography (SCG) / Ballistocardiography (BCG)** using 100 Hz triaxial chest accelerometers (`MSCardio_SCG_Dataset`, `HeartScan/openSCG`), **acoustic Doppler breathing sonar**, and **echoic indoor SLAM**. |
| **Hacker News (`Show HN` / `Ask HN`)** | Edge-AI & zero-cloud utilities | Strong maker appetite for zero-cloud, local-DSP tools (`r2t2` data-over-sound, `The Quiet Map` seismic vibration, local PPG/SCG vitals, privacy-first hardware auditors). |
| **GitHub & `pub.dev` (2025–2026)** | Flutter rendering & signal tooling | Mature Impeller GLSL `FragmentProgram` shaders (`flutter_shaders_ui`), `sensors_plus` ^7.1.1 (100 Hz IMU), `camera` real-time YUV stream, `fftea` ^1.5.0+1 pure-Dart FFT, and `sqflite` ^2.4.5+1. |

---

## 2. Five Evaluated App Concepts

| # | Concept | Core "Wait, a phone can do THAT?!" Mechanic | Usefulness (10) | Crazy Factor (10) | Zero-Cost Feasibility (10) | Market Gap (10) | Total (/40) | Verdict |
| :---: | :--- | :--- | :---: | :---: | :---: | :---: | :---: | :--- |
| **1** | **SeismoPulse** | Dual-modal **Chest Seismocardiography (100 Hz IMU reads mechanical heartbeats + lung expansion with NO camera!)** + **Fingertip Camera Optical PPG HRV/LF-HF FFT Lab** + **GLSL Coherence Plasma Orb** | **9.5** | **10.0** | **10.0** | **9.5** | **39.0** | **SELECTED (#1)** |
| **2** | **VibroSpec** | 3-axis MEMS mechanical vibrometer, Klipper 3D-printer resonance analyzer, and gyroscope turntable RPM & wow/flutter meter | 8.0 | 9.0 | 9.5 | 8.0 | 34.5 | Runner-up |
| **3** | **EchoRoom** | Acoustic Room Impulse Response (RT60, bass standing-wave modes) via sine sweeps + ultrasonic breathing sonar | 8.5 | 9.5 | 7.5 (OEM mic AGC variance) | 8.5 | 34.0 | Rejected (HW variance) |
| **4** | **AcousticDrop** | Zero-network air-gapped data-over-sound FSK/chirp messenger & classroom broadcast modem | 7.0 | 9.5 | 8.5 | 7.5 | 32.5 | Rejected (niche utility) |
| **5** | **TrueMeter** | Raw-linear camera spot light meter, LED PWM flicker Hz detector & Zone System false-color shader | 8.5 | 8.0 | 7.0 (Camera2/AVFoundation bridge needed) | 8.0 | 31.5 | Rejected (plugin limits) |

---

## 3. Why **SeismoPulse** Won

1. **Unbelievable Hardware Trick:** Almost nobody knows a standard smartphone placed flat on the sternum acts as a **100 Hz mechanical seismocardiograph (SCG)**—literally capturing aortic valve opening (AO) micro-shockwaves and thoracic breathing displacement without touching the camera or owning a smartwatch.
2. **Dual-Sensor Scientific Depth:** Pairing **Chest SCG** with **Rear-Camera Optical PPG** (using flash-illuminated fingertip blood volume pulse absorption) turns the phone into a complete **Autonomic Nervous System & HRV Bio-Lab** computing RMSSD, SDNN, pNN50, Respiratory Rate, and FFT-based LF/HF Spectral Sympathovagal Balance.
3. **100% Zero-Cost & Local-First Ethics:** Replaces $100–$180/year subscription traps (Welltory, Endel, HRV trackers) with zero accounts, zero cloud telemetry, SQLite local longitudinal storage, morning baseline Z-score readiness, and instant CSV/Markdown clinical-style exports.
4. **Custom GPU Shaders & Haptics:** Combines a real-time Impeller GLSL Fragment Shader **Bio-Plasma Coherence Orb** synced to 0.1 Hz (6 breaths/min) resonance pacing with a 60 FPS live oscilloscope showing raw vs. filtered cardiac waveforms and detected beat peaks.
