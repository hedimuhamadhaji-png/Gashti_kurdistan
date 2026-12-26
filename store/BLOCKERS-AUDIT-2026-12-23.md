# Kurd Journey — Claude/Gemini blockers audit (23 December 2026,
# updated 26 December 2026 after Devin round 4)

Fixes for the re-critique blockers (Claude 6/10, Gemini 5.5/10).
Evidence below is from the code at this commit; tests in
`test/blockers_e2e_test.dart` guard each claim in CI.

## 1. Privacy policy — finalised, hostable URL ready
- Final text: `docs/privacy-policy.html` (effective 26 December 2026,
  contact hedimhaji@gmail.com). Matches in-app Privacy page (ku/ar/en):
  offline, no accounts, no ads/IAP, on-device data list incl.
  feedback/duel/check-in, photo in-memory only, Android backup disabled,
  delete-all + uninstall. Narration is removed from this version, so
  the policy states no voice narration is bundled ("Voice coming
  soon") instead of the old bundled AI-voice claim; the guard test
  now requires the new wording/date and forbids the old claim.
- Hosted URL once this commit is pushed (repo is public):
  `https://raw.githubusercontent.com/hedimuhamadhaji-png/Gashti_kurdistan/main/docs/privacy-policy.html`
  Use this as the Play Console privacy-policy URL, or enable GitHub Pages
  (Settings → Pages → main/docs) for a cleaner URL. Verify the URL loads
  in a private browser window before submitting.
- Play Data safety: collect/share = **No** (nothing leaves device),
  ads = No, IAP = No, account creation = No. Re-answer before any
  online/ads/IAP release.

## 2. Residual shop/ads SDKs & permissions — none
- `pubspec.yaml` deps only: flutter, flutter_localizations, material_ui,
  cupertino_ui, cupertino_icons, shared_preferences, audioplayers,
  image_picker. No AdMob/google_mobile_ads, no in_app_purchase/billing,
  no analytics/crash SDK, no http/Firebase.
- Code grep: no `PlaceholderAds`, `PlaceholderIap`, `ShopPage`, £ prices,
  rewarded-ad or remove-ads UI. (`_rewarded` flags are coin-reward
  once-only guards, not ads.)
- Main AndroidManifest: **zero `<uses-permission>`** (INTERNET was
  added 25 December 2026, then removed 26 December 2026 after Devin
  round 3 confirmed `lib/` makes no network calls; no location,
  camera, mic, contacts, storage, AD_ID). The app works offline and
  sends no data; re-add INTERNET and re-answer Play Data safety
  before any online/ads release.
- iOS: added `NSPhotoLibraryUsageDescription` (gallery pick for custom
  jigsaw); no other usage keys.
- Guard test asserts all of the above from the files themselves.

## 3. End-to-end evidence (tests, run in CI on every push)
`test/blockers_e2e_test.dart` + existing suites cover:
- **Deletion cascade:** every prefs key incl. syncQueue/duels/word/
  settings/future keys gone, in-memory stores reset, second delete no-op
  (`delete_account_test.dart`).
- **Duel gate on the real page:** DuelPage shows Coming soon, create
  button disabled, code field disabled, accept disabled; flag false.
- **Voice removed:** no card/history audio in the bundle
  (`test/qa_rtl_audio_test.dart` asserts the asset manifest has no
  `assets/audio/cards/` or `assets/audio/history/`); listen buttons
  disabled with trilingual "Voice coming soon".
- **Performance budgets:** pictures+places images ≤ 13 MB total,
  data JSON parse of all 5 files < 2 s in test,
  manifest load cached (identical future).
- Full suite: `CI=true flutter test` (goldens skipped on CI).

## 4. Licence scope — see store/LICENCE-SCOPE.md
Images licence-clean with in-app attribution; fonts OFL with texts
bundled; narration removed (no voice terms in this version);
music original synthesized; packages BSD/MIT/Apache via Flutter notices.

## Still outside code (HeDi / Play Console)
- Closed test 12 testers × 14 days if Play requires it.
- Trader display: shop number +44 7879 094050 already set public
  23 December 2026; address unchanged (HeDi accepted).
- Target-audience/content-rating answers in Play Console.
- Real-device QA pass. Store screenshots refreshed 26 December 2026
  (7 real-app captures, duel/shop removed); HeDi may swap in phone
  captures.
- Voice (future release only): regenerate via a billing-linked
  (Paid Services) project before monetised release (~£1.30/hour)
  and re-disclose in the policy.
