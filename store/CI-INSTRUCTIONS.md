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
4. The AAB + auto versionCode workflow, including the signing
   guard, is LIVE: HeDi pasted `docs/android-workflow-for-paste.yml`
   over `.github/workflows/android.yml` on 26 December 2026
   (verified in the repo 28 December 2026), so CI FAILS if any
   signing secret is missing instead of debug-signing, with the
   gradle guard (`REQUIRE_RELEASE_SIGNING`) as the second lock.
   No paste is pending for the guard. The live file's header
   comment still says "FOR HEDI TO PASTE"; the corrected header is
   in `docs/android-workflow-for-paste.yml` and pasting it over is
   a comment-only change (Muse cannot push workflow files).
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
