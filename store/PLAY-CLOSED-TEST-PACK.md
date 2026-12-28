# Kurd Journey — Play closed-test pack (prepared 23 December 2026,
# updated 26 December 2026 after Devin round 4)

Package `com.hedihaji.geshti_kurdistan` · version `1.0.1+2` (CI sets
versionCode from the run number) · developer Hedi Haji
Status: app not yet created/uploaded in Play Console. Nothing published. Trader public phone already set to
shop number +44 7879 094050, address unchanged (HeDi decision 23 Dec).

## 1. Release AAB signing — DONE (26 December 2026)
Permanent upload keystore created by HeDi, backed up in his private
Drive folder, and the four GitHub Secrets added
(`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`,
`ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`). The live CI workflow
builds a signed release APK **and** AAB on every push to `main`,
with `--build-number=${{ github.run_number }}` so versionCode
auto-increments, and publishes both plus `.sha256` files as the
`test-<run number>` GitHub release. Signed build verified
(cert CN=Hedi Haji). Never commit the keystore or passwords.
- The signing-guard workflow is already live: HeDi pasted
  `docs/android-workflow-for-paste.yml` over
  `.github/workflows/android.yml` on 26 December 2026 (verified in
  the repo 28 December 2026), so CI fails if signing secrets are
  missing instead of debug-signing; the gradle guard is the second
  lock. No paste is pending for the guard — the live file's header
  comment still says "FOR HEDI TO PASTE", and pasting the corrected
  `docs/android-workflow-for-paste.yml` over it is comment-only
  (Muse has no workflows permission).
- Enable Play App Signing in Play Console on first AAB upload.

## 2. Store listing (ready text in store-listing-draft.md)
- Title: `Kurd Journey` (12/30 chars)
- Short ku/en/ar: ready, ≤80 chars (53/55 checked ku/en)
- Full ku + en: ready. **Arabic full description still missing.**
- Category suggestion: Puzzle (Games) · Tags: puzzle, jigsaw, quiz, Kurdish
- Contact email: hedimhaji@gmail.com (confirm this is the support email)
- Icon: `assets/icon.png` 512×512 ✓ · Feature graphic 1024×500 ✓
- Screenshots: 7 fresh real-app captures (412×915) in
  `store/screenshots/` — 01-home, 02-levels, 03-jigsaw, 04-quiz,
  05-album, 06-history, 07-dama (26 December 2026, rendered from the
  redesigned app by `test/screenshots_test.dart`). Stale duel/shop
  shots removed — do not upload those. Play needs min 2 phone
  screenshots; 4–8 recommended.

## 3. Privacy policy URL — live, verified HTTP 200
https://raw.githubusercontent.com/hedimuhamadhaji-png/Gashti_kurdistan/main/docs/privacy-policy.html
Effective 26 December 2026, contact hedimhaji@gmail.com, no placeholders.
Narration removed from this version, so the policy states no voice
narration is bundled ("Voice coming soon").
Cleaner option: enable GitHub Pages (main/docs) — HeDi action in GitHub UI;
verify URL in private window before submitting either.

## 4. Data safety answers (match current build: offline, zero permissions)
- Does app collect/share user data? **No** (all on-device; allowBackup=false)
- Data types collected/shared: none. No ads, no IAP, no account creation.
- Data encrypted in transit: N/A (nothing transmitted)
- Deletion: in-app delete-all wipes local data; no server account to delete
- Ads declaration: contains ads = **No** (revisit if AdMob added later —
  that changes Data safety, privacy policy, and trader/consent setup)

## 5. Other Play declarations to complete in Console
- Content rating questionnaire: Everyone expected; no violence/gambling;
  history mentions Anfal/Halabja factually; coins have no real value
- Target audience: **HeDi decision needed** (not designed for children —
  recommending 13+/not-for-kids avoids Families policy; confirm)
- App access: all features available without login (duel shows Coming soon)
- Closed test track: create track, add **12 tester email addresses**
  (HeDi to supply — Android/Gmail accounts), upload signed AAB, roll out,
  share opt-in link; testers install via that link and stay opted in 14 days
- Store listing, Data safety, rating, target audience must be complete
  before closed-test rollout is accepted for review

## Blockers needing HeDi
1. Optional, comment-only: paste `docs/android-workflow-for-paste.yml`
   over `.github/workflows/android.yml` (whole file) to replace the
   stale "FOR HEDI TO PASTE" header. The signing guard itself is
   already live; signing/secrets are done.
2. Supply 12 tester email addresses (Android users) + backups.
3. Confirm support email hedimhaji@gmail.com + target-audience choice.
4. Arabic full description approval; icon provenance confirmation.
5. Play Console: create the app, upload the signed AAB, complete
   declarations + closed-track creation (browser task, with him).
