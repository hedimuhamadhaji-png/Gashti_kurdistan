# گەشتی کوردستان — Kurd Journey

یارییەکی کوردییە: ١٠٠٠ ئاست (+٤٠ ئاستی تایبەت)، ٥٩٧ پرسیار، ئەلبوومی
٢٦٦ کارت بە دەنگەوە، ٢٠ بابەتی مێژوو، دامە، بیرەوەری، یاری وشە و
پەزڵی پارچەکان. بە سێ زمان: کوردی (سۆرانی)، عەرەبی، ئینگلیزی.

دروستکراوە لەلایەن هێدی حاجی • Hedi Haji

## دەستپێکردن (بۆ گەشەپێدەر)

```sh
sh tool/restore_assets.sh   # binary assets from ci-assets/*.b64
flutter pub get
flutter test
flutter run
```

وێنەکان: مۆڵەتی هەر وێنەیەک لە `assets/data/image_credits.json`دایە
(Wikimedia Commons بە مۆڵەتی ئازاد یان کاری ڕەسەنی پڕۆژەکە)؛ پشکنین:
`python3 tool/audit_licences.py`

واژۆی بڵاوکردنەوە: `docs/RELEASE-SIGNING.md`

---

## English

Kurd Journey (گەشتی کوردستان) is a Kurdish puzzle, quiz and history
game by **Hedi Haji**: 1,000 levels (+40 premium), 597 quiz questions,
a 266-card voiced album, 20 history topics, Kurdish dama, memory and
word games, and a jigsaw. Trilingual: Kurdish (Sorani, `ckb`, RTL,
Vazirmatn), Arabic and English. Package id:
`com.hedihaji.geshti_kurdistan`. Platforms: Android, iOS, web,
Windows, Linux, macOS scaffolding included (Windows/macOS app icons
are restored from `ci-assets/*.b64` by the same restore step).
Album card names/descriptions are Kurdish, with Arabic/English for
the 30 cards that match the trilingual pictures data; other cards
show a localised 'in Kurdish' note in Arabic/English mode.

Fresh clone: run `sh tool/restore_assets.sh` first (decodes the
base64 binary assets in `ci-assets/`), then `flutter pub get`,
`flutter test`, `flutter run`. Image licences are documented per
image in `assets/data/image_credits.json` and shown in-app under
Image Sources. Release signing: see `docs/RELEASE-SIGNING.md` — no
keystore or password is committed to this repo.


> Signing: permanent release keystore secrets added 26 December 2026; CI release builds are signed with the permanent key and publish a .sha256 checksum.
