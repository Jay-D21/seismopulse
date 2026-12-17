# Release Signing & Store Upload Guide — SeismoPulse

**Package ID / Bundle ID:** `com.ilabs.applab.seismopulse`  
**Version:** `1.0.0+1`  

---

## 1. Pre-Built Visual Assets Included in `/store_release_kit/`

| File | Dimensions | Purpose |
| :--- | :--- | :--- |
| `play_store_icon_512.png` | `512 × 512` PNG | Google Play Store High-Res Icon |
| `app_store_icon_1024.png` | `1024 × 1024` RGB PNG (no alpha) | Apple App Store Icon |
| `feature_graphic_1024x500.png` | `1024 × 500` PNG | Google Play Store Feature Graphic |

*(Adaptive Android foreground/mipmap icons and iOS `AppIcon.appiconset` sizes are already wired into `android/app/src/main/res/` and `ios/Runner/Assets.xcassets/` via `scripts/generate_brand_assets.py`.)*

---

## 2. Android Production Signing Setup (For Play Console Upload)

Before uploading `app-release.aab` to Google Play Console, generate a private upload keystore (keep it **outside** Git):

```powershell
keytool -genkey -v -keystore "$env:USERPROFILE\seismopulse-upload.jks" `
  -alias seismopulse -keyalg RSA -keysize 2048 -validity 10000
```

Create `android/key.properties` (git-ignored):
```properties
storePassword=YOUR_STORE_PASSWORD
keyPassword=YOUR_KEY_PASSWORD
keyAlias=seismopulse
storeFile=C:\\Users\\YOUR_USER\\seismopulse-upload.jks
```

Configure `android/app/build.gradle.kts` `signingConfigs.create("release")` to load `key.properties` when present, then rebuild:
```powershell
flutter build appbundle --release
flutter build apk --release
```

Output locations:
- **AAB:** `build/app/outputs/bundle/release/app-release.aab`
- **APK:** `build/app/outputs/flutter-apk/app-release.apk`

---

## 3. Google Play Console Checklist

1. Create app (`SeismoPulse: SCG & HRV Lab`, Free, Default language English).
2. Host `store_release_kit/PRIVACY_POLICY.md` via GitHub Pages (`https://jay-d21.github.io/seismopulse/privacy`) or raw GitHub URL.
3. Upload `play_store_icon_512.png` and `feature_graphic_1024x500.png`.
4. Copy metadata from `store_release_kit/STORE_LISTING.md`.
5. Complete **Data Safety** using `store_release_kit/DATA_SAFETY_AND_APP_PRIVACY.md` ("No data collected or shared").
6. Complete **Health Apps Declaration** selecting **Activity and fitness / Stress management / General wellness** (explicitly not a medical device).
7. Upload `app-release.aab` to Internal Testing -> Production.

---

## 4. Apple App Store Connect (macOS / Xcode Archive)

On macOS with Xcode 15+:
```bash
flutter pub get
cd ios && pod install && cd ..
flutter build ipa --release
```
1. Open `ios/Runner.xcworkspace` in Xcode, select your Apple Developer Team for **Runner**, verify Bundle Identifier `com.ilabs.applab.seismopulse` and Deployment Target `14.0`.
2. Verify **Product → Archive** succeeds and upload via Organizer or `xcrun altool` / Transporter.
3. In App Store Connect, select **Data Not Collected** per `DATA_SAFETY_AND_APP_PRIVACY.md` and attach `app_store_icon_1024.png` (already embedded in `AppIcon.appiconset`).
