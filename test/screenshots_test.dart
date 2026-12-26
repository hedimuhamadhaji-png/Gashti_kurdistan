import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/app_state.dart';
import 'package:geshti_kurdistan/data.dart';
import 'package:geshti_kurdistan/games.dart';
import 'package:geshti_kurdistan/jigsaw.dart';
import 'package:geshti_kurdistan/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Store screenshots rendered from the real app (golden files),
/// 412x915 phone size. Seven real screens of the redesigned app:
/// home, levels, jigsaw, quiz, album, history, dama. (The stale
/// duel/shop screenshots were removed 26 December 2026: duel is
/// coming soon and there is no shop.)
/// Note: quiz question and jigsaw tray order are random, so those two
/// goldens differ on every regeneration — the committed PNGs are the
/// store captures, not a pixel-stable regression gate (skipped on CI).
/// Regenerate: flutter test --update-goldens test/screenshots_test.dart
/// then copy test/goldens/*.png to store/screenshots/ and re-encode
/// ci-assets/store/screenshots/*.png.b64 (base64 -w0).
void main() {
  // Golden pixels differ between machines (font/image rendering), so these
  // screenshot tests only run locally, never on CI.
  final onCi =
      Platform.environment['CI'] == 'true' ||
      Platform.environment.containsKey('GITHUB_ACTIONS');
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppStore.instance
      ..lang = AppLang.ku
      ..onboardingSeen = true
      ..coins = 250
      ..hints = 5;
    AppStore.instance.completedLevels.addAll([1, 2, 3, 4, 5]);
    AppStore.instance.missedItems.clear();
  });
  setUpAll(() async {
    for (final (family, file) in [
      ('NotoSansArabic', 'assets/fonts/NotoSansArabic-Regular.ttf'),
      ('NotoKufiArabic', 'assets/fonts/NotoKufiArabic-Bold.ttf'),
      ('Vazirmatn', 'assets/fonts/Vazirmatn-Bold.ttf'),
    ]) {
      final loader = FontLoader(
        family,
      )..addFont(File(file).readAsBytes().then((b) => ByteData.sublistView(b)));
      await loader.load();
    }
    await GameData.load();
    // Material icons font (otherwise icons render as boxes in goldens).
    final icons = File(
      '${Platform.environment['FLUTTER_ROOT'] ?? '${Platform.environment['HOME']}/workspace/flutter-sdk'}'
      '/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (icons.existsSync()) {
      final loader = FontLoader('MaterialIcons')
        ..addFont(
          icons.readAsBytes().then((b) => ByteData.sublistView(b)),
        );
      await loader.load();
    }
  });

  Future<void> shot(WidgetTester tester, Widget page, String name) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: kBg,
          fontFamily: 'Vazirmatn',
          fontFamilyFallback: const ['NotoSansArabic'],
          colorScheme: ColorScheme.fromSeed(
            seedColor: kGreen,
            brightness: Brightness.dark,
          ),
        ),
        home: Directionality(textDirection: TextDirection.rtl, child: page),
      ),
    );
    // Let real image decoding finish (webp thumbnails decode async),
    // pumping between waits so completed images paint.
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 4)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
    }
    await expectLater(
      find.byType(MaterialApp).first,
      matchesGoldenFile('goldens/$name.png'),
    );
  }

  testWidgets('screenshot home', (tester) async {
    await shot(tester, const GeshtiApp(), '01-home');
  }, skip: onCi);
  testWidgets('screenshot levels', (tester) async {
    await shot(
      tester,
      const Scaffold(body: SafeArea(child: LevelsPage())),
      '02-levels',
    );
  }, skip: onCi);
  testWidgets('screenshot jigsaw', (tester) async {
    await shot(tester, const JigsawPage(), '03-jigsaw');
  }, skip: onCi);
  testWidgets('screenshot quiz', (tester) async {
    await shot(
      tester,
      const Scaffold(body: SafeArea(child: QuizPage())),
      '04-quiz',
    );
  }, skip: onCi);
  testWidgets('screenshot album', (tester) async {
    await shot(
      tester,
      const Scaffold(body: SafeArea(child: AlbumPage())),
      '05-album',
    );
  }, skip: onCi);
  testWidgets('screenshot history', (tester) async {
    await shot(
      tester,
      const Scaffold(body: SafeArea(child: HistoryPage())),
      '06-history',
    );
  }, skip: onCi);
  testWidgets('screenshot dama', (tester) async {
    await shot(tester, const DamaPage(), '07-dama');
  }, skip: onCi);
}
