# Kurd Journey — Licence scope summary (23 December 2026)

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

## Voice narration — Google AI Studio Iapetus (AI-generated, disclosed)
- 266 album-card MP3s + 19 history MP3s, pre-generated and bundled;
  the app never calls the API at runtime and records nothing.
- Terms basis (Gemini API Additional Terms, researched 23 December
  2026): professional/business use intended; Google claims no ownership
  of generated content; distributor is responsible for use/sharing.
  No express "bundle in a commercial app" licence exists — residual
  risk documented in `kurd-journey-voice-terms.md`.
- Assume SynthID watermark present; do not attempt removal.
- In-app + privacy-policy disclosure: AI-generated voice (Google AI).
- Safest pre-monetisation step: regenerate final audio through a
  billing-linked Paid Services project (~£1.30/hour) and keep a
  date/model/voice/script record per file.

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
