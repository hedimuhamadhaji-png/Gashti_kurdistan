import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/data.dart';
import 'package:geshti_kurdistan/jigsaw.dart';
import 'package:geshti_kurdistan/main.dart';
import 'package:geshti_kurdistan/online.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Store screenshots rendered from the real app (golden files).
/// Regenerate: flutter test --update-goldens test/screenshots_test.dart
/// then copy test/goldens/*.png to store/screenshots/.
void main() {
  // Golden pixels differ between machines (font/image rendering), so these
  // screenshot tests only run locally, never on CI.
  final onCi =
      Platform.environment['CI'] == 'true' ||
      Platform.environment.containsKey('GITHUB_ACTIONS');
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  setUpAll(() async {
    for (final (family, file) in [
      ('NotoSansArabic', 'assets/fonts/NotoSansArabic-Regular.ttf'),
      ('NotoKufiArabic', 'assets/fonts/NotoKufiArabic-Bold.ttf'),
    ]) {
      final loader = FontLoader(family)
        ..addFont(
          File(file).readAsBytes().then((b) => ByteData.sublistView(b)),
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
          fontFamily: 'NotoSansArabic',
          colorScheme: ColorScheme.fromSeed(
            seedColor: kGreen,
            brightness: Brightness.dark,
          ),
        ),
        home: page,
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 6)),
    );
    await tester.pump(const Duration(milliseconds: 800));
    await expectLater(
      find.byType(MaterialApp).first,
      matchesGoldenFile('goldens/$name.png'),
    );
  }

  testWidgets('screenshot home', (tester) async {
    await shot(tester, const GeshtiApp(), '01-home');
  }, skip: onCi);
  testWidgets('screenshot jigsaw', (tester) async {
    await tester.runAsync(() => GameData.load());
    await shot(tester, const JigsawPage(), '02-jigsaw');
  }, skip: onCi);
  testWidgets('screenshot duel', (tester) async {
    await shot(tester, const DuelPage(), '03-duel');
  }, skip: onCi);
  testWidgets('screenshot rewards', (tester) async {
    await shot(tester, const RewardsPage(), '04-rewards');
  }, skip: onCi);
}
