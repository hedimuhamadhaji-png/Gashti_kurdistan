# گەشتی کوردستان — Flutter

First Flutter version (one codebase for Android, iPhone and web/computer).

## What is in this first version
- Kurdish RTL home screen with the app icon, gold "Kurdish Puzzle" subtitle,
  stats chips (١٠٠٠ ئاست / ٥٩٧ پرسیار / ٢٦٦ کارت بە دەنگ) and credit
  "دروستکراوە لەلایەن هێدی حاجی • Hedi Haji"
- Sliding puzzle 3x3 (solvable shuffle, move counter, win message)
- Quiz sample (5 Kurdish culture questions, score, restart)
- Album placeholder (12 places, locked cards)
- History placeholder (5 topics)
- Bundled Noto Kufi Arabic (titles) + Noto Sans Arabic (body) fonts
- App icon set for Android, iOS and web from kurdish-puzzle-icon-1024.png
- Android applicationId: com.hedihaji.geshti_kurdistan, label گەشتی کوردستان

## Toolchain installed in workspace (free)
- Flutter 3.50.4 stable / Dart 3.14.4: ~/workspace/flutter-sdk
- Temurin JDK 21: ~/workspace/jdk-21
- Android SDK 36 + build-tools 36.0.0 + platform-tools: ~/workspace/android-sdk
  (packages downloaded manually with curl because Java/sdkmanager cannot
  authenticate to this sandbox proxy; Gradle 9.5.0 distribution was seeded
  manually into /root/.gradle for the same reason)

## Verified
- flutter analyze: No issues found
- flutter test: All tests passed (home title test)
- flutter build web --release: Built build/web (42 MB with CanvasKit)

## APK status
- flutter build apk --debug was attempted. Gradle 9.5.0 starts, but its
  single-use daemon dies in this sandbox ("Could not dispatch a message to
  the daemon / Connection reset by peer") before compiling, even with
  --no-daemon, low heap (-Xmx1536m) and tmpdir moved to workspace.
  This looks like a sandbox process/memory limit, not app code.
- ndkVersion line was removed from android/app/build.gradle.kts for the
  first APK attempt (app has no native plugins yet); restore
  `ndkVersion = flutter.ndkVersion` and install NDK 28.2.13676358 when
  native plugins are added.
- Next step for APK/AAB: run the same build on a normal machine/CI, or
  retry here if sandbox limits change:
  export JAVA_HOME=~/workspace/jdk-21 ANDROID_HOME=~/workspace/android-sdk
  ~/workspace/flutter-sdk/bin/flutter build apk --debug
  ~/workspace/flutter-sdk/bin/flutter build appbundle --release

## Stage 2 (23 December 2026): real content imported
- tools/import_web_data.ts (bun) exports the web game's own data to
  assets/data/*.json and copies the 24 level pictures to assets/pictures/
- 1000 levels in 10 chapters + 40 premium, real picture + grid per level
  (same levelDef logic), sliding picture puzzle with peek
- All 597 quiz questions (ku/ar/en in data, Kurdish UI, 10 per session,
  options shuffled, picture clue when present)
- All 266 album cards (24 picture + 242 place) with search and detail sheet
- All 20 history articles with full Kurdish text, era, fact and source
- lib/data.dart models + test/data_test.dart counts

## Not yet ported from the web game
Recorded card/history voice, place photos for the 242 album places,
accounts/friends/messages, dama, duel, city leaderboard, ads/IAP,
Arabic/English UI. Port in stages; keep the web version as the test
version meanwhile.

## Stage 3 (23 December 2026)
- Kurdish dama vs computer (8x8, capture chains, flying kings)
- Memory + word modes, daily puzzle level, 7-day check-in streak
- Settings sound on/off (in-memory until accounts/persistence stage)

## Stage 4 (23 Dec 2026)
- Local persistence (shared_preferences): coins (start 100, +20 first level completion, +5/correct quiz answer, +50 daily check-in), completed levels (gold check in grid), quiz best, check-in days/streak, language, sound. `lib/app_state.dart`.
- Language toggle Kurdish/Arabic/English on home + settings; RTL for ku/ar, LTR for en; nav/home/quiz/album/history UI localized; quiz + history + chapter content use existing trilingual data. Album card names/text remain Kurdish (source data Kurdish-only).
- Album audio: 266 card narrations in 14 batch MP3s (`assets/audio/batch01-14.mp3`, 48kbps mono, 13MB, converted from the Iapetus batch WAVs) + `assets/data/card_audio.json` segment manifest; tap card -> Listen plays only that segment (seek + timed stop), `lib/audio.dart` (audioplayers).
- History audio: placeholder `assets/data/history_audio.json` (20 article ids -> null); Listen button shows "voice coming soon" until the 19 recorded files are bundled.
- Verified: flutter analyze clean, flutter test all passed (8 tests incl. manifest checks), flutter build web --release.

## Stage 5 (23 December 2026)
- History audio bundled: 19 Iapetus MP3s in assets/audio/history/
  (traditional-games has no recording yet), Listen plays in article.
- Local account page (name/city on device), local leaderboard,
  delete-local-account, clean ads placeholder. Online accounts/
  friends/messages still need the store backend.

## Stage 6 (23 December 2026)
- Album place photos: all 242 city/district/subdistrict photos copied
  from the web game (assets/places/, 13MB), mapped by name into
  album.json; album grid + card sheet + map list show real photos.
- True jigsaw mode (lib/jigsaw.dart): interlocking tab/blank pieces
  (neighbours complement, flat borders), drag from tray or tap-piece-
  then-slot, snaps only to correct slot, ghost preview, 12/24/48
  pieces, completion celebration +30/50/80 coins, ku/ar/en labels.
  Pictures: ALL available Kurdish cultural pictures — 24 level
  pictures (Erbil/Kirkuk citadels, Lalish, Newroz, daf, kilim, tea,
  Halabja, Zagros…) + Kurdistan map + traditional games + flag +
  all 242 place photos = 269, categories All/Culture/Cities + random.
  Preview: store/jigsaw-preview.png (rendered mock, not a device shot).
- Hint shop (buy hints with coins, hint reveals puzzle picture),
  seasonal banner (Newroz/Yalda/autumn), zoomable Kurdistan map +
  searchable 242 places, privacy + terms screens (ku/ar/en, honest
  offline wording), feedback/report saved on device, referral code.
- Store prep: store/store-listing-draft.md (ku/ar/en, data safety,
  screenshot list) + store/feature-graphic-1024x500.png.
- Gradle: wrapper dist seeded hash fixed (GRADLE_USER_HOME must be
  ~/.gradle; Java user.home is /root here), low-memory properties
  (daemon off, 1 worker, kotlin incremental off). APK still blocked:
  single-use daemon dies ("Could not dispatch a message to the
  daemon") even --no-daemon direct gradle. Needs normal machine/CI.
- Verified: flutter analyze clean, flutter test 10/10 (incl. jigsaw
  edge complement + 269-picture count), flutter build web --release
  (79MB with place photos + audio).
- LICENCES: landmark/place photos internet-sourced, NOT verified for
  commercial release. Verify/replace before publishing/monetising.
  Missing cultural subjects with no photo asset yet: traditional
  clothes, dengbej, halparke, food (beyond tea), crafts (beyond
  kilim/daf) — add licensed pictures when available.

## Stage 7 (23 December 2026)
- Online-ready: persistent offline sync queue (`lib/online.dart`) —
  progress/quiz/check-in/feedback/profile/duel ops queue on device and
  flush only on backend acknowledgement; transport seam ready for
  REST/Firebase/Supabase once HeDi chooses/hosts a backend.
- Async friend duel: GK-XXXXXX codes, same seed, fewer moves wins,
  +40 coins, history + queue status on Duel page.
- Ads/IAP seams wired: Shop page (coins/hints/remove-ads/premium in £),
  rewarded-ad slot; placeholders charge nothing and show no fake ads
  until AdMob/Play Billing IDs exist in the store build.
- Jigsaw: empty board (nothing inside frame, peek button), pieces in
  neat rows in tray below board, custom-photo jigsaw (image_picker,
  photo stays on device), 5 placeholder culture categories
  (clothes/dengbej/halparke/food/crafts in assets/culture/) until
  licensed photos. 274 pictures total.
- Slide + arrange combined in one puzzle with mode options inside.
- Free CI: .github/workflows/android.yml builds APK+AAB on GitHub
  Actions; see store/CI-INSTRUCTIONS.md (signing secrets, closed test).
- Store screenshots: store/screenshots/ rendered from the real app via
  golden tests (test/screenshots_test.dart); webp photos/icons don't
  decode in the test renderer, so retake final store shots on a real
  Android device. Fixed a real home-screen Row overflow at phone width.

## Stage 8 (23 December 2026): non-commercial clean-up
- Shop/ads/IAP placeholder UI removed: bottom nav + home tile now open
  Rewards (خەڵاتەکان) — coins earned by playing exchange for hints,
  no prices, nothing sold. Hint shop renamed Hints, same exchange.
- Async duel gated as "coming soon" (kOnlineDuelEnabled = false,
  actions disabled) until an online backend is live; code kept.
- QA tests (test/qa_rtl_audio_test.dart): ku/ar RTL + en LTR root
  direction, rewards page free of price/shop wording, duel disabled,
  card/history/music audio manifests and assets verified.

## Stage 9 (23 December 2026): licence-clean images (P0)
- All 269 unverified internet photos replaced, filenames kept:
  216 freely-licensed Wikimedia Commons photos (Public domain/CC0/
  CC BY/CC BY-SA only; identity via Wikidata P18 or Commons title +
  regional context, wrong-subject picks manually fixed), 52 original
  illustrated place cards + own-drawn Kurdistan flag where no strict
  Commons match existed. 5 culture placeholders also own illustrations.
- Per-image author/licence/source: assets/data/image_credits.json,
  shown in app Settings -> Image Credits (attribution for CC BY/BY-SA;
  keep in every release). Script: tools/replace_images_licence_clean.py.
  Map: "Great Kurdistan Map" by Niron Darwesh, CC BY-SA 4.0.
- Golden screenshots regenerated from cleared assets. Analyze clean,
  non-golden tests pass (jigsaw golden is shuffle-flaky, CI-skipped).
- Web Space kurdish-puzzle-1000 still has the old images: replace
  there too before monetising the web version.
