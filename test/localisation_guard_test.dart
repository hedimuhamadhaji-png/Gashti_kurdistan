import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/data.dart';

void main() {
  test('album card localised name/text with Kurdish fallback', () {
    final localised = AlbumCard.fromJson({
      'id': 'x',
      'kind': 'picture',
      'name': 'قەڵای هەولێر',
      'text': 'ku text',
      'name_ar': 'قلعة أربيل',
      'name_en': 'Erbil Citadel',
      'text_ar': 'ar text',
      'text_en': 'en text',
      'order': 1,
    });
    expect(localised.nameFor('en'), 'Erbil Citadel');
    expect(localised.nameFor('ar'), 'قلعة أربيل');
    expect(localised.textFor('en'), 'en text');
    expect(localised.hasLang('en'), isTrue);

    final kurdishOnly = AlbumCard.fromJson({
      'id': 'y',
      'kind': 'place',
      'name': 'ئامەد',
      'text': 'ku only',
      'order': 2,
    });
    expect(kurdishOnly.nameFor('en'), 'ئامەد');
    expect(kurdishOnly.textFor('ar'), 'ku only');
    expect(kurdishOnly.hasLang('en'), isFalse);
    expect(kurdishOnly.hasLang('ku'), isTrue);
  });

  test('album.json carries ar/en for the 30 picture-matched cards', () {
    final album =
        jsonDecode(File('assets/data/album.json').readAsStringSync())
            as List<dynamic>;
    expect(album.length, 266);
    final localised = album
        .where((c) => (c as Map)['name_en'] != null && c['text_en'] != null)
        .length;
    expect(localised, 30);
  });

  test('premium guard lives in PuzzlePlayPage, not only the tap handler', () {
    final main = File('lib/main.dart').readAsStringSync();
    final page = main.substring(main.indexOf('class _PuzzlePlayPageState'));
    expect(page.contains('if (widget.level.premium)'), isTrue);
    expect(page.contains('premiumLocked'), isTrue);
  });

  test('generated files are gitignored', () {
    final ignore = File('.gitignore').readAsStringSync();
    for (final pattern in [
      '.flutter-plugins-dependencies',
      'GeneratedPluginRegistrant',
      'generated_plugin_registrant',
      'ios/Flutter/ephemeral/',
      'Generated.xcconfig',
    ]) {
      expect(ignore.contains(pattern), isTrue, reason: pattern);
    }
  });

  test('windows/macos icons restore from ci-assets', () {
    for (final p in [
      'ci-assets/windows/runner/resources/app_icon.ico.b64',
      'ci-assets/macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_1024.png.b64',
      'ci-assets/macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_16.png.b64',
    ]) {
      expect(File(p).existsSync(), isTrue, reason: p);
      expect(File(p).lengthSync(), greaterThan(100), reason: p);
    }
  });

  test('no hardcoded Kurdish snackbars/error prefix in main.dart', () {
    final lines = File('lib/main.dart').readAsLinesSync();
    for (final needle in [
      'سەیرکردنی خۆڕایی نەماوە',
      'ئاماژەت نەماوە',
      "Text('هەڵە:",
    ]) {
      for (var i = 0; i < lines.length; i++) {
        if (!lines[i].contains(needle)) continue;
        // dart format may split tr( onto the line above the string.
        final window = lines.sublist(i > 0 ? i - 1 : i, i + 1).join();
        expect(window.contains('tr('), isTrue,
            reason: 'hardcoded Kurdish string: ${lines[i]}');
      }
    }
  });
}
