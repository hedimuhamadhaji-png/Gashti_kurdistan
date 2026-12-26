# APK/AAB — free CI build (GitHub Actions)

Repo: https://github.com/hedimuhamadhaji-png/Gashti_kurdistan (public)

1. Every push to `main` (or Actions → "Android build" → Run workflow)
   builds a signed release APK **and** AAB. versionCode auto-increments
   via `--build-number=${{ github.run_number }}`.
2. Download from the GitHub release `test-<run number>`:
   `geshti-kurdistan-test.apk` (+ `.sha256`) for direct install and
   `geshti-kurdistan.aab` (+ `.sha256`) for Google Play upload.
   The workflow artifact is named `geshti-kurdistan-android` (APK + AAB).
3. Signing is DONE (26 December 2026): permanent keystore created,
   backup in HeDi's private Drive folder «فایلەکانی یاریەکان», and the
   four GitHub Secrets are added — `ANDROID_KEYSTORE_BASE64`,
   `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`,
   `ANDROID_KEY_PASSWORD`. Never commit the keystore or passwords.
   Verified signed build: test-85 (cert CN=Hedi Haji).
4. The AAB + auto versionCode workflow update is prepared in
   `docs/android-workflow-for-paste.yml` and must be pasted by HeDi into
   `.github/workflows/android.yml` (Muse cannot push workflow files).
   Until that paste, CI builds APK only with fixed versionCode.
5. Upload the signed AAB to Play Console closed testing
   (12 testers × 14 days for a new personal account), then production.
   Trader display settled 23 December 2026: free download, in-app ads
   later, shop number instead of personal number.
