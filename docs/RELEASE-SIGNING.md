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
   the four secrets above (keystore file itself as base64 secret
   `ANDROID_KEYSTORE_BASE64`, decoded in the workflow to a path).
3. Enable Play App Signing in Play Console on first upload.
4. Never commit the keystore or passwords to the repo
   (`.gitignore` already blocks `*.jks`, `*.keystore`, `key.properties`).
