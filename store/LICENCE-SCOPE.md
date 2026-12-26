# Kurd Journey — Licence scope summary (updated 26 December 2026)

Full register: `kurd-journey-licence-register.md` (workspace your_files).
This file is the in-repo scope statement for reviewers.

## Images — licence-clean, attribution in app
- 216 Wikimedia Commons photos, Public domain / CC0 / CC BY / CC BY-SA
  only (no NC/ND/GFDL). Per-image author, licence and source URL in
  `assets/data/image_credits.json` and in-app Settings → Image Credits
  (سەرچاوەی وێنەکان). Cropped/resized adaptations noted there; CC BY-SA
  images remain under their licence. Keep the credits page in every
  release — it is the attribution mechanism.
- 52 illustrated place cards, 5 culture illustrations and the flag are
  original programmatic drawings (own work).
- Map: "Great Kurdistan Map" by Niron Darwesh, CC BY-SA 4.0, resized;
  boundaries are the author's interpretation — review sensitivity
  before release.
- App icon supplied by HeDi; provenance confirmation still his to give.

## Fonts — SIL OFL 1.1, texts bundled
Vazirmatn, Noto Kufi Arabic, Noto Sans Arabic. OFL texts in
`assets/fonts/OFL-*.txt`, declared as assets, listed on the in-app
open-source licences page. OFL permits bundling/sale with software;
fonts are not sold alone.

## Voice narration — REMOVED from this version (26 December 2026)
- No narration audio is bundled: `pubspec.yaml` bundles only
  `assets/audio/music/`; album/history listen buttons are disabled
  with a trilingual "Voice coming soon" label, and a test asserts no
  `assets/audio/cards/` or `assets/audio/history/` in the bundle.
- The privacy policy (effective 26 December 2026) says the same; it
  no longer claims bundled AI-generated voice.
- Before any future narration release: settle the voice terms
  (researched 23 December 2026, `kurd-journey-voice-terms.md`),
  regenerate through a billing-linked Paid Services project if
  needed, disclose AI voice in-app + policy, and keep a
  date/model/voice/script record per file. Do not re-bundle the old
  MP3s without that check (text corrections on 26 December 2026 also
  left old recordings no longer matching the corrected text).

## Music — original
3 synthesized loops (blwer/shamshal/santur) generated for this app;
no samples, no third-party recordings.

## Code packages
Flutter (BSD-3), shared_preferences / audioplayers / image_picker /
cupertino_icons (BSD/MIT family per pub.dev). Flutter's built-in
licence page (`showLicensePage` data via LicenseRegistry) covers
package notices; fonts covered above.

## Text content
Quiz/album/history text written for the app; history articles cite
sources in-app. If any article is later found adapted from a
CC BY-SA source, attribute/share-alike or rewrite before release.
