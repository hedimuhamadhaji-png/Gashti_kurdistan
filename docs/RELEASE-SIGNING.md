# Release signing — Kurd Journey

Release builds use a real keystore only when these environment
variables / GitHub Secrets are present; otherwise they fall back to
the debug key for local/test builds only (never upload a debug-signed
build to Google Play):

- `ANDROID_KEYSTORE_PATH` — path to the `.jks`/`.keystore` file
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`

## Steps for HeDi (one time, before first Play upload)

1. Create the upload keystore on your own computer and keep TWO
   backups (losing it means you cannot update the app):
   `keytool -genkeypair -v -keystore kurd-journey-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`
2. In GitHub repo Settings → Secrets and variables → Actions, add
   these secrets: `ANDROID_KEYSTORE_BASE64` (the keystore file
   itself, base64), `ANDROID_KEYSTORE_PASSWORD`,
   `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.
3. DONE 26 December 2026: HeDi pasted the prepared workflow into
   `.github/workflows/android.yml` and added all four secrets; signed
   build test-85 verified (cert CN=Hedi Haji). The live workflow
   builds the Play AAB + APK with auto-incrementing versionCode
   (`--build-number=run_number`) and publishes both with `.sha256`.
   The signing-guard update in `docs/android-workflow-for-paste.yml`
   (26 December 2026, Devin round 4) is part of that live workflow
   (verified in the repo 28 December 2026): CI fails if any signing
   secret is missing, instead of warning and debug-signing. No paste
   is pending for the guard; only the live file's header comment
   still says "FOR HEDI TO PASTE", and pasting the corrected docs
   file over it is comment-only (Muse cannot push workflow
   files). The matching gradle guard is already in
   `android/app/build.gradle.kts`: with `REQUIRE_RELEASE_SIGNING=true`
   a release build throws instead of falling back to the debug key;
   local builds without that env keep the debug fallback.
4. Enable Play App Signing in Play Console on first upload.
5. Never commit the keystore or passwords to the repo
   (`.gitignore` already blocks `*.jks`, `*.keystore`, `key.properties`).
