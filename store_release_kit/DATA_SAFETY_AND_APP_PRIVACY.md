# Google Play Data Safety & Apple App Privacy Form Guide

Use these exact declarations when completing **App Content → Data Safety** in Google Play Console and **App Privacy** in App Store Connect.

---

## 1. Google Play — Data Safety Answers

| Question | Exact Answer |
| :--- | :--- |
| Does your app collect or share any of the required user data types? | **No** |
| Is all of the user data collected by your app encrypted in transit? | **N/A** (No data is collected or transmitted off-device) |
| Do you provide a way for users to request that their data is deleted? | **N/A** (Users can delete individual sessions or tap **Clear Vault** directly inside the app; no server data exists) |

### Justification Notes (If Requested by Play Review)
- `CAMERA`: Used solely on-device in real time for fingertip photoplethysmography (PPG) mean brightness computation. Frames are processed in RAM and never written to disk or sent over any network.
- `HIGH_SAMPLING_RATE_SENSORS`: Used solely on-device for 100 Hz chest seismocardiography (SCG) micro-vibration analysis.
- **No `INTERNET` permission** is declared by the app manifest itself (and zero network requests are made in Dart or native code).

---

## 2. Apple App Store Connect — App Privacy Answers

| Question | Exact Answer |
| :--- | :--- |
| Do you or your third-party partners collect data from this app? | **No, we do not collect data from this app** |
| App Privacy Label Displayed on Store | **Data Not Collected** |

### Required `Info.plist` Usage Descriptions (Already Configured)
- `NSCameraUsageDescription`: *"SeismoPulse uses the rear camera and flash exclusively on-device to capture optical fingertip photoplethysmography (PPG) pulse waves. No images or video are ever saved or transmitted."*
- `NSMotionUsageDescription`: *"SeismoPulse reads high-rate accelerometer micro-vibrations locally to perform chest seismocardiography (SCG) and respiratory wave analysis."*
