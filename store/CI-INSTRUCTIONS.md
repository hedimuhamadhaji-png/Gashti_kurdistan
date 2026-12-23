# APK/AAB — free CI build (sandbox Gradle cannot build locally)

1. Create a free GitHub repo (private is fine) and push this folder.
2. GitHub → Actions → "Android build" → Run workflow.
3. Download artifact `geshti-kurdistan-android` (APK + AAB).
4. Before Play upload: create a release keystore ONCE, keep it safe
   offline, add it as GitHub secrets (KEYSTORE_BASE64 etc. — see
   .github/workflows/android.yml), and wire signing in
   android/app/build.gradle. Never commit the keystore or passwords.
5. Upload the signed AAB to Play Console closed testing
   (12 testers × 14 days for a new personal account), then production.
   Do not publish until trader phone/address display is decided.
