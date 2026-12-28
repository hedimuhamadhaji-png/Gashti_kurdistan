import 'dart:ui' show Tristate;
import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/app_state.dart';
import 'package:geshti_kurdistan/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    AppStore.instance.lang = AppLang.ku;
    AppStore.instance.completedLevels.clear();
    AppStore.instance.missedItems.clear();
    AppStore.instance.onboardingSeen = false;
  });

  testWidgets('home redesign: 360dp, 1.3x text, no overflow', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    AppStore.instance
      ..lang = AppLang.ku
      ..onboardingSeen = true
      ..completedLevels.addAll([1, 2, 4]);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 800),
          textScaler: TextScaler.linear(1.3),
        ),
        child: const GeshtiApp(),
      ),
    );
    await tester.pump();

    // Hero shows the real current level (first uncompleted = 3).
    expect(find.text('بەردەوام بە'), findsOneWidget);
    expect(find.text('ئاستی ٣'), findsOneWidget);
    expect(find.text('دەست پێ بکە'), findsWidgets);
    expect(find.text('پەزڵی ڕۆژانە'), findsOneWidget);
    // No voice-coming-soon text on home cards, no rewards card.
    expect(find.textContaining('دەنگ بەم زووانە دێت'), findsNothing);
    expect(find.text('خەڵات و ئاماژە'), findsNothing);
    // Mistakes row hidden at zero.
    expect(find.text('هەڵەکانم'), findsNothing);

    // Scroll the whole home screen; any overflow throws here.
    for (var i = 0; i < 8; i++) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -600));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    }
    expect(find.text('ڕکابەریی هاوڕێ'), findsOneWidget);
    // Friend-duel badge (the riddles card carries the same badge
    // higher up, covered by its own test below).
    expect(find.text('بەم زووانە دێت'), findsWidgets);
    // Music/difficulty moved to Settings, daily calendar to Rewards:
    // none of them lengthen Home any more.
    expect(find.textContaining('بێ مۆسیقا'), findsNothing);
    expect(find.textContaining('ئاستی سەختی'), findsNothing);
    expect(find.text('تۆمارکردنی ڕۆژانە'), findsNothing);
  });

  testWidgets('riddles card: shown, coming soon, disabled', (tester) async {
    AppStore.instance
      ..lang = AppLang.ku
      ..onboardingSeen = true;
    await tester.pumpWidget(const GeshtiApp());
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('مەتەڵی کوردی'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.text('مەتەڵی کوردی'), findsOneWidget);
    expect(find.text('مەتەڵە دێرینەکانی کوردستان'), findsOneWidget);
    expect(find.text('بەم زووانە دێت'), findsWidgets);
    // Disabled: announced as a disabled button, tapping goes nowhere.
    final semantics = tester.getSemantics(find.text('مەتەڵی کوردی'));
    expect(semantics.flagsCollection.isButton, isTrue);
    expect(semantics.flagsCollection.isEnabled, Tristate.isFalse);
    await tester.tap(find.text('مەتەڵی کوردی'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('مەتەڵی کوردی'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('klawen card: shown, coming soon, disabled', (tester) async {
    AppStore.instance
      ..lang = AppLang.ku
      ..onboardingSeen = true;
    await tester.pumpWidget(const GeshtiApp());
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('کڵاوکڵاوێن'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.text('کڵاوکڵاوێن'), findsOneWidget);
    expect(find.text('مستیلەکە لەژێر کڵاوەکە بدۆزەرەوە'), findsOneWidget);
    expect(find.text('بەم زووانە دێت'), findsWidgets);
    // Disabled: announced as a disabled button, tapping goes nowhere.
    final semantics = tester.getSemantics(find.text('کڵاوکڵاوێن'));
    expect(semantics.flagsCollection.isButton, isTrue);
    expect(semantics.flagsCollection.isEnabled, Tristate.isFalse);
    await tester.tap(find.text('کڵاوکڵاوێن'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('کڵاوکڵاوێن'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mistakes row shows real waiting count', (tester) async {
    AppStore.instance
      ..lang = AppLang.ku
      ..onboardingSeen = true
      ..missedItems.addAll({'quiz:1': 1, 'quiz:2': 2});
    await tester.pumpWidget(const GeshtiApp());
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('هەڵەکانم'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('هەڵەکانم'), findsOneWidget);
    expect(find.text('٢ پرسیار چاوەڕێن'), findsOneWidget);
  });
}
