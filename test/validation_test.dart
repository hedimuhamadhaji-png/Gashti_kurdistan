import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/validation.dart';

void main() {
  group('cleanText / cleanLine', () {
    test('strips control and bidi-override chars', () {
      expect(cleanText('a\u0000b\u202Eevil\u200B', 100), 'abevil');
    });

    test('normalises CRLF, trims and caps length', () {
      expect(cleanText('  hi\r\nthere  ', 100), 'hi\nthere');
      expect(cleanText('abcdef', 3), 'abc');
    });

    test('cleanLine collapses whitespace for name/city', () {
      expect(cleanLine('  Erbil \n city\t', 60), 'Erbil city');
    });

    test('cap counts runes, never splits a surrogate pair', () {
      expect(cleanText('☀️☀️☀️', 2).runes.length, 2);
    });
  });

  group('profile/feedback/search cleaners', () {
    test('enforce shared limits', () {
      expect(cleanPlayerName('x' * 100).length, kMaxPlayerNameLength);
      expect(cleanPlayerCity('x' * 100).length, kMaxPlayerCityLength);
      expect(cleanFeedback('x' * 2000).length, kMaxFeedbackLength);
      expect(cleanSearchQuery('x' * 100).length, kMaxSearchLength);
    });

    test('keep normal Kurdish text untouched', () {
      expect(cleanPlayerName('هێدی حاجی'), 'هێدی حاجی');
      expect(cleanPlayerCity('هەولێر'), 'هەولێر');
    });
  });
}
