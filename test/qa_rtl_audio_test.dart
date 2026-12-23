import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/app_state.dart';
import 'package:geshti_kurdistan/audio.dart';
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
    expect(find.textContaining('Buy'), findsNothing);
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

  test('card audio manifest segments are valid and batches exist', () async {
    final cards = await CardAudioPlayer.manifest();
    expect(cards.length, 266);
    for (final c in cards) {
      expect(c.end, greaterThan(c.start), reason: c.code);
      expect(c.batch, inInclusiveRange(1, 14), reason: c.code);
    }
    for (final asset in cards.map((c) => 'assets/${c.asset}').toSet()) {
      final data = await rootBundle.load(asset);
      expect(data.lengthInBytes, greaterThan(0), reason: asset);
    }
  });

  test('history and music audio assets exist', () async {
    final history = await HistoryAudio.manifest();
    expect(history, isNotEmpty);
    for (final asset in history.values.whereType<String>()) {
      final data = await rootBundle.load('assets/$asset');
      expect(data.lengthInBytes, greaterThan(0), reason: asset);
    }
    for (final name in ['blwer', 'shamshal', 'santur']) {
      final data = await rootBundle.load('assets/audio/music/$name.mp3');
      expect(data.lengthInBytes, greaterThan(0), reason: name);
    }
  });
}
