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
   build test-85 verified (cert CN=Hedi Haji). A newer prepared
   workflow in `docs/android-workflow-for-paste.yml` adds the Play AAB
   build + auto-incrementing versionCode and still needs HeDi to paste
   it over `.github/workflows/android.yml` (Muse cannot push workflow
   files). It decodes `ANDROID_KEYSTORE_BASE64` to a temp path and
   passes the signing env to the build; without the secret it warns
   and the build stays debug-signed (test only).
4. Enable Play App Signing in Play Console on first upload.
5. Never commit the keystore or passwords to the repo
   (`.gitignore` already blocks `*.jks`, `*.keystore`, `key.properties`).
