# Privacy Policy — SeismoPulse

**Effective Date:** December 9, 2026  
**Application:** SeismoPulse (`com.ilabs.applab.seismopulse`)  
**Developer:** iLabs App Lab (Open-Source Project — https://github.com/Jay-D21/seismopulse)

---

## 1. Zero-Data-Collection Guarantee

SeismoPulse is engineered from the ground up with a **100% offline, zero-cloud architecture**. We do **not** operate backend servers, analytics SDKs, crash-reporting trackers, advertising networks, or user accounts.

- **No Personal Data Collected:** We do not collect your name, email address, phone number, location, device identifiers, IP address, or usage telemetry.
- **No Network Transmission:** SeismoPulse never transmits biometric waveforms, heart rate, HRV metrics, camera frames, accelerometer readings, or notes off your device.

---

## 2. How Permissions Are Used (Strictly On-Device)

### Camera & Flash (`CAMERA` / `FLASHLIGHT`)
- Used **only** during active **Optical PPG** sessions to illuminate your fingertip and compute mean center-ROI RGB brightness values in volatile memory (`RAM`).
- **No photographs, video frames, or raw images are ever saved to disk, cached, or transmitted.**

### Motion & High-Rate Sensors (`HIGH_SAMPLING_RATE_SENSORS` / `NSMotionUsageDescription`)
- Used **only** during active **Chest SCG** and **Coherence Lock** sessions to read triaxial accelerometer micro-vibrations locally in real time.
- Raw accelerometer samples are processed in memory and discarded immediately after the session completes.

---

## 3. Local Storage & User Control

When you complete a scan or coherence session, numeric summary metrics (timestamp, mode, duration, BPM, RMSSD, SDNN, pNN50, LF/HF ratio, respiratory rate, SQI, coherence score, readiness score, optional notes, and downsampled waveform/IBI preview arrays) are stored **exclusively inside a private SQLite database on your device**.

You have total control over your local data:
- **Edit or Delete Individual Sessions:** Open any session in the **Vault** tab to modify notes or permanently delete the record.
- **Clear Entire Vault:** Tap **Clear Vault** in the **Vault** tab to permanently erase all local records.
- **Export:** When you explicitly tap **Export** (CSV or Markdown), a temporary export file is generated locally and handed to your operating system's native share sheet so you decide where (or whether) to send it.

---

## 4. Children's Privacy

SeismoPulse does not knowingly collect any personal information from anyone, including children under 13, because zero data is ever collected or transmitted.

---

## 5. Changes to This Policy

Updates to this Privacy Policy will be published in the official repository under `/store_release_kit/PRIVACY_POLICY.md`.

## 6. Contact

For questions or privacy inquiries, please open an issue at:  
https://github.com/Jay-D21/seismopulse/issues
