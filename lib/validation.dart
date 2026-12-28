// Pure input-validation helpers (no Flutter imports, unit-tested in
// test/validation_test.dart). Mirrors the web server rules in
// kurdish-puzzle-1000/server/src/validation.ts so profile text is
// cleaned the same way on every platform before it is stored/synced.

// C0/C1 controls except \n and \t, DEL, zero-width/bidi formatting
// (U+200B-200F, U+202A-202E, U+2060-2064, U+2066-2069, U+FEFF).
// Bidi overrides can visually impersonate another player or reverse
// surrounding UI text, so they are never stored.
final RegExp _unsafeChars = RegExp(
  r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F-\u009F'
  r'\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u2069\uFEFF]',
);

/// Strip unsafe chars, normalise line endings, trim, cap length.
/// Length is capped by runes so Kurdish/Arabic text is never cut
/// mid-surrogate-pair.
String cleanText(String value, int maxLength) {
  var out = value.replaceAll(RegExp(r'\r\n?'), '\n');
  out = out.replaceAll(_unsafeChars, '').trim();
  if (out.runes.length > maxLength) {
    out = String.fromCharCodes(out.runes.take(maxLength)).trimRight();
  }
  return out;
}

/// Single-line variant (name/city): also collapses whitespace.
String cleanLine(String value, int maxLength) =>
    cleanText(value.replaceAll(RegExp(r'\s+'), ' '), maxLength);

/// Profile limits shared by the account form and [AppStore.setProfile].
const int kMaxPlayerNameLength = 40;
const int kMaxPlayerCityLength = 60;
const int kMaxFeedbackLength = 1000;
const int kMaxSearchLength = 60;

String cleanPlayerName(String value) => cleanLine(value, kMaxPlayerNameLength);
String cleanPlayerCity(String value) => cleanLine(value, kMaxPlayerCityLength);
String cleanFeedback(String value) => cleanText(value, kMaxFeedbackLength);
String cleanSearchQuery(String value) => cleanLine(value, kMaxSearchLength);
