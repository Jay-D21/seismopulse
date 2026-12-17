# SeismoPulse — Store Listing & Viral Launch Copy

---

## 1. Google Play & Apple App Store Metadata

### App Title (29 / 30 chars)
```text
SeismoPulse: SCG & HRV Lab
```

### Short Description (78 / 80 chars)
```text
Chest seismocardiography, optical PPG HRV, and 0.1 Hz coherence—100% offline.
```

### Category & Tags
- **Primary Category:** Health & Fitness
- **Secondary Category:** Lifestyle / Tools
- **Price:** Free ($0.00 — Zero In-App Purchases, Zero Subscriptions, Zero Ads)
- **Content Rating:** Everyone / 4+

### Full Description (3,640 / 4,000 chars)
```text
Turn your smartphone's 100 Hz inertial accelerometer and rear camera into a zero-cost, 100% offline cardiac micro-vibration oscilloscope, HRV spectral analyzer, and GPU-shader resonance breathing coach.

Most HRV and recovery apps lock your own biometric history behind $80–$180/year subscriptions and stream sensitive physiological data to remote cloud servers. SeismoPulse replaces subscriptions and cloud telemetry with pure on-device Digital Signal Processing (DSP) and local SQLite persistence.

━━━ 4 SCIENTIFIC INSTRUMENTS IN ONE OFFLINE LAB ━━━

1. CHEST SEISMOCARDIOGRAPHY (100 Hz SCG — ZERO CAMERA NEEDED)
Lie flat on your back and rest your phone screen-up on your lower sternum. Every heartbeat sends subtle mechanical shockwaves (aortic valve opening & closure) through your ribcage.
• Uniform 100 Hz linear resampling of jittery MEMS accelerometer callbacks
• 4th-order Butterworth IIR bandpass isolation (1–20 Hz cardiac / 0.10–0.55 Hz breathing)
• Automatic supine tilt & motion-artifact detection
• Live dual-trace oscilloscope with beat peak markers & Signal Quality Index (SQI)

2. OPTICAL FINGERTIP PPG + HRV SPECTRAL ANALYZER
Gently cover the rear camera lens and flash with your index fingertip to capture arterial blood volume pulses at 30 Hz.
• Center 40%×40% ROI RGB hemoglobin absorption extraction (zero images or video saved)
• Sub-frame parabolic peak interpolation for millisecond-precision Inter-Beat Intervals (IBI)
• Full Time-Domain HRV: BPM, Mean IBI, RMSSD (vagal tone), SDNN, and pNN50
• Frequency-Domain HRV via Hann-windowed FFT: LF power (0.04–0.15 Hz), HF power (0.15–0.40 Hz), and LF/HF Autonomic Balance
• Non-linear Poincaré HRV Phase-Space Geometry (SD1 / SD2 scatter cloud)

3. 0.1 Hz RESONANCE BREATHING & BIO-PLASMA SHADER ORB
Practice resonant breathing guided by a real-time custom GLSL fragment shader orb that expands, shifts color with coherence, and emits radial pulse shockwaves.
• Built-in protocols: 0.1 Hz Resonance (5.5s/5.5s), Coherence 6.0 (5s/5s), Box Calm (4-4-4-4), and 4-7-8 Parasympathetic
• Optional Chest SCG Coherence Lock: couple the orb's shockwaves and coherence score directly to your live heartbeat
• Subtle tactile haptic cues for eyes-closed breathing sessions

4. PRIVATE BIOMETRIC VAULT, 14-DAY READINESS & CLINICAL-STYLE EXPORT
• 100% local SQLite vault—no accounts, no login, no internet permission required
• Rolling 14-day personal baseline Z-score of ln(RMSSD) & Resting BPM producing a 0–100 Readiness Index
• Built-in DSP Calibration Signal Lab (synthetic 100 Hz SCG & 30 Hz PPG generator) to inspect waveform physics anytime
• One-tap export of full session history to CSV or formatted Markdown reports with Poincaré SD1/SD2

━━━ PRIVACY & WELLNESS NOTICE ━━━
SeismoPulse operates 100% offline with zero telemetry, zero ads, and zero cloud storage. All sensor processing happens in volatile memory and only the numeric metrics you choose to save are stored locally on your device.

SeismoPulse is designed strictly for general wellness, fitness, biofeedback, and educational exploration. It is NOT a medical device and must not be used to diagnose, treat, cure, or prevent any disease or medical condition.
```

### ASO Keywords (Apple App Store — 99 / 100 chars)
```text
hrv,seismocardiography,ppg,heart rate variability,rmssd,coherence breathing,biofeedback,offline,ecg
```

---

## 2. Viral Launch Copy

### Product Hunt Launch Post
**Tagline:** *Chest seismocardiography + optical PPG HRV + GPU shader breathwork — 100% offline & $0 forever.*

**Maker Comment:**
> Hey Product Hunt! We got tired of paying $10+/month just to read our own morning HRV or do 0.1 Hz coherence breathing while our biometric data gets shipped to cloud servers.
>
> So we built **SeismoPulse**—an open, zero-cost bio-lab powered entirely by the sensors already in your pocket:
> - **Chest SCG (100 Hz):** Rest your phone flat on your sternum and a 4th-order Butterworth IIR cascade separates aortic valve micro-vibrations from chest-wall respiration.
> - **Camera PPG (30 Hz):** Center-ROI optical absorption + parabolic sub-frame peak interpolation computes RMSSD, SDNN, pNN50, Poincaré SD1/SD2, and LF/HF FFT power on-device.
> - **Impeller GLSL Bio-Orb:** A custom fragment shader orb paced at 0.1 Hz that ripples in real time with your live heartbeat.
> - **Zero Cloud:** Local SQLite vault, 14-day Z-score Readiness, and one-tap CSV/Markdown export.
>
> Open-source on GitHub (`Jay-D21/seismopulse`), built with Flutter, pure-Dart DSP, and zero backend infrastructure. Would love your feedback!

### Reddit Launch Post (`r/QuantifiedSelf` / `r/biohacking` / `r/FlutterDev`)
**Title:** *I built a $0, 100% offline Chest Seismocardiography (100 Hz accelerometer) + Camera PPG HRV & 0.1 Hz Shader Coach in Flutter — no subscriptions, no cloud*

**Body:**
> Most HRV apps charge $80–$180/year for basic RMSSD + breathing timers and phone home with every beat.
>
> **SeismoPulse** turns your phone's 100 Hz MEMS accelerometer into a **chest seismocardiograph (SCG)** and pairs it with a **30 Hz camera PPG + FFT spectral analyzer**—all running locally in pure Dart + an Impeller GLSL fragment shader:
> - **Resampling + 4th-order Butterworth IIR cascades** (1–20 Hz SCG cardiac, 0.10–0.55 Hz respiration, 0.65–4.0 Hz PPG)
> - **Parabolic sub-sample peak detection** + ±28% ectopic/artifact rejection
> - **Real FFT LF/HF autonomic spectrum (`fftea`)** + **Poincaré SD1/SD2 phase-space scatter plots**
> - **Rolling 14-day ln(RMSSD) & RHR Z-score Readiness engine** stored in local SQLite
> - **One-tap CSV & Markdown report export** + built-in **Calibration Signal Lab** so you can test the DSP pipeline even on an emulator.
>
> Full source & release APK/AAB on GitHub: https://github.com/Jay-D21/seismopulse  
> *(Wellness & biofeedback tool only — not a medical device.)*

### X / Twitter Launch Thread
1. Wait, your phone's accelerometer can feel your heart valves opening? 🫀📱
   Meet **SeismoPulse**: a $0, 100% offline Chest Seismocardiography (100 Hz SCG) + Optical Camera PPG + HRV Spectral Lab. No subscriptions. No cloud. No ads.
2. Under the hood: uniform resampling, 4th-order Butterworth IIR cascades, parabolic sub-frame peak interpolation, Hann-windowed FFT LF/HF power, Poincaré SD1/SD2 geometry, and a custom Impeller GLSL plasma breath orb coupled to live beats.
3. All data stays in your device's SQLite vault with a 14-day Readiness Z-score and 1-tap CSV/Markdown export. Open-source & downloadable now: https://github.com/Jay-D21/seismopulse
