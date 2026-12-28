import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/app_state.dart';
import 'package:geshti_kurdistan/audio.dart';
import 'package:geshti_kurdistan/online.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// E2E guards for the Claude/Gemini launch blockers (23 December 2026):
/// no residual shop/ads SDKs or permissions, duel gate on the real page,
/// complete voice coverage, performance/size budgets, final privacy text.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('no shop/ads/analytics SDKs or UI remain', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final banned in [
      'google_mobile_ads',
      'admob',
      'in_app_purchase',
      'firebase',
      'analytics',
      'sentry',
      // 'http' is allowed since 28 Dec 2026: optional Supabase sync.
    ]) {
      expect(pubspec.toLowerCase(), isNot(contains(banned)), reason: banned);
    }
    final lib = Directory('lib')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .map((f) => f.readAsStringSync())
        .join('\n');
    for (final banned in [
      'PlaceholderAds',
      'PlaceholderIap',
      'ShopPage',
      '£',
      'AdMob',
      'rewarded ad',
    ]) {
      expect(lib, isNot(contains(banned)), reason: banned);
    }
  });

  test('release manifest permissions are biometric + internet only', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    // USE_BIOMETRIC (app-lock) + INTERNET (optional online account
    // sync, 28 Dec 2026). Nothing else, ever, without a policy update.
    expect('<uses-permission'.allMatches(manifest).length, 2);
    expect(manifest, contains('android.permission.USE_BIOMETRIC'));
    expect(manifest, contains('android.permission.INTERNET'));
    expect(manifest, contains('android:allowBackup="false"'));
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(plist, contains('NSPhotoLibraryUsageDescription'));
    for (final banned in [
      'NSCameraUsageDescription',
      'NSMicrophoneUsageDescription',
      'NSLocationWhenInUseUsageDescription',
      'NSContactsUsageDescription',
    ]) {
      expect(plist, isNot(contains(banned)), reason: banned);
    }
  });

  testWidgets('duel page is gated: coming soon, all actions disabled', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    AppStore.instance.lang = AppLang.en;
    await tester.pumpWidget(const MaterialApp(home: DuelPage()));
    await tester.pump();
    expect(kOnlineDuelEnabled, isFalse);
    expect(find.text('Coming soon'), findsOneWidget);
    final create = tester.widget<FilledButton>(find.byType(FilledButton).first);
    expect(create.onPressed, isNull);
    final field = tester.widget<TextField>(find.byType(TextField).first);
    expect(field.enabled, isFalse);
    final accept = tester.widget<OutlinedButton>(
      find.byType(OutlinedButton).first,
    );
    expect(accept.onPressed, isNull);
    AppStore.instance.lang = AppLang.ku;
  });

  test('voice coverage: 266 card MP3s present, unique, non-trivial', () async {
    final cards = await CardAudioPlayer.manifest();
    expect(cards, hasLength(266));
    expect(cards.map((c) => c.order).toSet(), hasLength(266));
    for (final card in cards) {
      final file = File('assets/${card.asset}');
      expect(file.existsSync(), isTrue, reason: card.asset);
      expect(file.lengthSync(), greaterThan(10000), reason: card.asset);
      expect(card.end, greaterThan(card.start), reason: card.code);
    }
    final history =
        jsonDecode(
              await rootBundle.loadString('assets/data/history_audio.json'),
            )
            as Map<String, dynamic>;
    final present = history.values.where((v) => v != null).length;
    expect(present, 19);
    expect(history['traditional-games'], isNull);
  });

  test('performance budgets: image/audio size and data parse time', () async {
    int dirBytes(String path) => Directory(path)
        .listSync(recursive: true)
        .whereType<File>()
        .fold(0, (sum, f) => sum + f.lengthSync());
    final images = dirBytes('assets/pictures') + dirBytes('assets/places');
    expect(images, lessThan(13 * 1024 * 1024), reason: 'images $images');
    expect(dirBytes('assets/audio/cards'), lessThan(22 * 1024 * 1024));
    final sw = Stopwatch()..start();
    for (final name in [
      'levels',
      'quiz',
      'album',
      'history',
      'pictures',
      'card_audio',
    ]) {
      jsonDecode(await rootBundle.loadString('assets/data/$name.json'));
    }
    sw.stop();
    expect(sw.elapsedMilliseconds, lessThan(2000));
    // Manifest future is cached/shared, not re-parsed per rebuild.
    expect(
      identical(CardAudioPlayer.manifest(), CardAudioPlayer.manifest()),
      isTrue,
    );
  });

  test('final privacy policy file matches app claims', () {
    final html = File('docs/privacy-policy.html').readAsStringSync();
    for (final claim in [
      'works offline',
      'no user accounts',
      'shows no ads',
      'no in-app purchases',
      'Android automatic backup is disabled',
      'Delete account',
      'no voice narration',
      'Voice coming soon',
      'hedimhaji@gmail.com',
      '26 December 2026',
    ]) {
      expect(html, contains(claim), reason: claim);
    }
    // Narration was removed from the bundle (26 December 2026): the
    // policy must not claim bundled AI voice, nor carry the old date.
    expect(html, isNot(contains('AI-generated voice')));
    expect(html, isNot(contains('bundled with the app; the app does')));
    expect(html, isNot(contains('23 December 2026')));
    expect(html, isNot(contains('[SUPPORT EMAIL]')));
    expect(html, isNot(contains('[DATE]')));
  });
}
