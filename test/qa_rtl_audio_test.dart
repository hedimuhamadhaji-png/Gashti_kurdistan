import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/app_state.dart';
import 'package:geshti_kurdistan/main.dart';
import 'package:geshti_kurdistan/online.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// QA gates: RTL/LTR direction per language, no commercial wording on
/// the rewards page, duel gated as coming soon, and every bundled
/// audio asset referenced by the manifests actually exists.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => AppStore.instance.lang = AppLang.ku);

  test('language direction: Kurdish/Arabic RTL, English LTR', () {
    expect(AppLang.ku.isRtl, isTrue);
    expect(AppLang.ar.isRtl, isTrue);
    expect(AppLang.en.isRtl, isFalse);
    expect(AppLang.ku.languageTag, 'ckb');
  });

  testWidgets('app root is RTL in Kurdish and LTR in English', (tester) async {
    AppStore.instance.lang = AppLang.ku;
    await tester.pumpWidget(const GeshtiApp());
    // Directionality in effect for the home content.
    var dir = Directionality.of(tester.element(find.text('Kurd Journey')));
    expect(dir, TextDirection.rtl);

    AppStore.instance.lang = AppLang.en;
    await tester.pumpWidget(const GeshtiApp());
    dir = Directionality.of(tester.element(find.text('Kurd Journey')));
    expect(dir, TextDirection.ltr);
  });

  testWidgets('rewards page has no prices or shop wording', (tester) async {
    AppStore.instance.lang = AppLang.en;
    await tester.pumpWidget(const MaterialApp(home: RewardsPage()));
    expect(find.text('Rewards'), findsOneWidget);
    expect(find.textContaining('£'), findsNothing);
    expect(find.textContaining('Shop'), findsNothing);
    // Hints are bought with game coins («بیکڕە»/Buy, HeDi 26 Dec);
    // still no real-money prices, shop or ads.
    expect(find.text('Buy'), findsWidgets);
    expect(find.textContaining('Watch an ad'), findsNothing);
  });

  testWidgets('duel page is coming soon with actions disabled', (tester) async {
    AppStore.instance.lang = AppLang.en;
    await tester.pumpWidget(const MaterialApp(home: DuelPage()));
    await tester.pump();
    expect(find.text('Coming soon'), findsOneWidget);
    final create = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Create duel code'),
    );
    expect(create.onPressed, isNull);
    final accept = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Accept duel'),
    );
    expect(accept.onPressed, isNull);
  });

  test('narration voices removed: not bundled, label says coming soon',
      () async {
    // HeDi removed all voices 26 Dec 2026; they return in a later update.
    expect(S(AppLang.ku).voiceSoon, 'دەنگ بەم زووانە دێت');
    expect(S(AppLang.ar).voiceSoon, 'الصوت قادم قريباً');
    expect(S(AppLang.en).voiceSoon, 'Voice coming soon');
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final keys = manifest.listAssets();
    expect(keys.where((k) => k.startsWith('assets/audio/cards/')), isEmpty);
    expect(keys.where((k) => k.startsWith('assets/audio/history/')), isEmpty);
    expect(keys, contains('assets/audio/music/blwer.mp3'));
  });

  test('music audio assets still exist', () async {
    for (final name in ['blwer', 'shamshal', 'santur']) {
      final data = await rootBundle.load('assets/audio/music/$name.mp3');
      expect(data.lengthInBytes, greaterThan(0), reason: name);
    }
  });
}
