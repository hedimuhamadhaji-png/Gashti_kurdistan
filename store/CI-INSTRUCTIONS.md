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
4. The AAB + auto versionCode workflow is LIVE (pasted by HeDi,
   verified in the repo 26 December 2026). A further update prepared
   26 December 2026 in `docs/android-workflow-for-paste.yml` makes CI
   FAIL if any signing secret is missing (instead of debug-signing);
   HeDi must paste that whole file over `.github/workflows/android.yml`
   (Muse cannot push workflow files). Until that paste, the live
   workflow only warns and debug-signs if secrets go missing — the
   gradle guard (`REQUIRE_RELEASE_SIGNING`) is already in the repo.
5. Upload the signed AAB to Play Console closed testing
   (12 testers × 14 days for a new personal account), then production.
   Trader display settled 23 December 2026: free download, in-app ads
   later, shop number instead of personal number.
6. `android/gradlew`/`gradlew.bat` are gitignored and absent from a
   clean clone (only `android/gradle/wrapper/` is in the repo);
   `chmod +x android/gradlew` in CI/restore is a harmless no-op
   there. Clean-clone CI builds succeed anyway (verified by the
   signed test releases), because the Flutter tool regenerates the
   wrapper script before building. Checked 26 December 2026
   (Devin round 4 guess).
