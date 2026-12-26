# Kurd Journey — Claude/Gemini blockers audit (23 December 2026)

Fixes for the re-critique blockers (Claude 6/10, Gemini 5.5/10).
Evidence below is from the code at this commit; tests in
`test/blockers_e2e_test.dart` guard each claim in CI.

## 1. Privacy policy — finalised, hostable URL ready
- Final text: `docs/privacy-policy.html` (effective 23 December 2026,
  contact hedimhaji@gmail.com). Matches in-app Privacy page (ku/ar/en):
  offline, no accounts, no ads/IAP, on-device data list incl.
  feedback/duel/check-in, photo in-memory only, Android backup disabled,
  delete-all + uninstall, AI voice disclosed.
- Hosted URL once this commit is pushed (repo is public):
  `https://raw.githubusercontent.com/hedimuhamadhaji-png/Gashti_kurdistan/main/docs/privacy-policy.html`
  Use this as the Play Console privacy-policy URL, or enable GitHub Pages
  (Settings → Pages → main/docs) for a cleaner URL. Verify the URL loads
  in a private browser window before submitting.
- Play Data safety: collect/share = **No** (nothing leaves device),
  ads = No, IAP = No, account creation = No. Re-answer before any
  online/ads/IAP release.

## 2. Residual shop/ads SDKs & permissions — INTERNET only
- `pubspec.yaml` deps only: flutter, flutter_localizations, material_ui,
  cupertino_ui, cupertino_icons, shared_preferences, audioplayers,
  image_picker. No AdMob/google_mobile_ads, no in_app_purchase/billing,
  no analytics/crash SDK, no http/Firebase.
- Code grep: no `PlaceholderAds`, `PlaceholderIap`, `ShopPage`, £ prices,
  rewarded-ad or remove-ads UI. (`_rewarded` flags are coin-reward
  once-only guards, not ads.)
- Main AndroidManifest: **exactly one `<uses-permission>`:
  INTERNET** (added 25 December 2026 for future online features /
  test ads on web; no location, camera, mic, contacts, storage,
  AD_ID). No data is sent by the current build; re-answer Play
  Data safety before any online/ads release. (Earlier audit text
  claiming zero permissions is superseded.)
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
- **Voice coverage:** manifest = 266 cards, every per-card MP3 asset
  exists and is non-trivial (>10 KB), orders 1..266 unique, asset names
  card001..card266; history manifest 19 present + traditional-games null.
- **Performance budgets:** pictures+places images ≤ 13 MB total,
  card audio ≤ 22 MB, data JSON parse of all 5 files < 2 s in test,
  manifest load cached (identical future).
- Full suite: `CI=true flutter test` (goldens skipped on CI).

## 4. Licence scope — see store/LICENCE-SCOPE.md
Images licence-clean with in-app attribution; fonts OFL with texts
bundled; voice terms documented with residual risk + safest route;
music original synthesized; packages BSD/MIT/Apache via Flutter notices.

## Still outside code (HeDi / Play Console)
- Closed test 12 testers × 14 days if Play requires it.
- Trader display: shop number +44 7879 094050 already set public
  23 December 2026; address unchanged (HeDi accepted).
- Target-audience/content-rating answers in Play Console.
- Real-device QA pass + store screenshots from a real device.
- Voice: safest is regenerating final audio via a billing-linked
  (Paid Services) project before monetised release (~£1.30/hour).
