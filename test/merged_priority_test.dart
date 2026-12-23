import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/account.dart';
import 'package:geshti_kurdistan/app_state.dart';
import 'package:geshti_kurdistan/data.dart';
import 'package:geshti_kurdistan/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await GameData.load();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final s = AppStore.instance;
    s.missedItems.clear();
    s.checkinDays.clear();
    s.graceDays.clear();
    s.completedLevels.clear();
    s.onboardingSeen = false;
    s.coins = 100;
    await s.reload();
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    s.missedItems.clear();
    s.onboardingSeen = false;
  });

  test('missed queue: record, count down, remove, sort', () {
    final s = AppStore.instance;
    s.recordMissed('quiz:5');
    s.recordMissed('quiz:5');
    s.recordMissed('quiz:9');
    s.recordMissed('album:pic01');
    expect(s.missedCount, 3);
    expect(s.missedKeys('quiz'), ['quiz:5', 'quiz:9']);
    s.recordCorrect('quiz:5');
    expect(s.missedItems['quiz:5'], 1);
    s.recordCorrect('quiz:5');
    expect(s.missedItems.containsKey('quiz:5'), isFalse);
    s.recordCorrect('quiz:999'); // unknown: no-op
    expect(s.missedCount, 2);
  });

  test('streak/progress/missed/onboarding persist across reload', () async {
    final s = AppStore.instance;
    final today = DateTime(2026, 12, 23);
    s.checkIn(today.subtract(const Duration(days: 1)));
    s.checkIn(today);
    s.completeLevel(7);
    s.recordMissed('quiz:42');
    s.markOnboardingSeen();
    await s.flush();
    // Simulate relaunch: wipe in-memory, re-read from disk.
    s.checkinDays.clear();
    s.completedLevels.clear();
    s.missedItems.clear();
    s.onboardingSeen = false;
    await s.reload();
    expect(s.streak(today), 2);
    expect(s.completedLevels, contains(7));
    expect(s.missedItems['quiz:42'], 1);
    expect(s.onboardingSeen, isTrue);
  });

  test('delete wipes missed queue and onboarding', () async {
    final s = AppStore.instance;
    s.recordMissed('quiz:1');
    s.markOnboardingSeen();
    await s.flush();
    await s.deleteLocalAccount();
    expect(s.missedItems, isEmpty);
    expect(s.onboardingSeen, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isEmpty);
  });

  test('Kurdish data audit: no placeholders or empty quiz text', () {
    final quiz =
        jsonDecode(File('assets/data/quiz.json').readAsStringSync()) as List;
    expect(quiz, hasLength(597));
    for (final q in quiz) {
      final ku = (q['text']['ku'] as List).cast<String>();
      expect(ku, hasLength(4));
      for (final t in ku) {
        expect(t.trim(), isNotEmpty);
        expect(t, isNot(contains('TODO')));
        expect(t.toLowerCase(), isNot(contains('placeholder')));
        expect(t.toLowerCase(), isNot(contains('lorem')));
      }
      expect(ku.sublist(1).toSet(), hasLength(3));
    }
    final rojbas = quiz.firstWhere(
      (q) => (q['text']['ku'] as List).first.toString().contains('ڕۆژباش'),
    );
    expect(rojbas['text']['ku'][1], 'بەیانی باش');
    expect(rojbas['text']['en'][1], contains('Good morning'));
  });

  testWidgets('leaders tab is distinct and shows review queue', (tester) async {
    AppStore.instance.recordMissed('quiz:3');
    await tester.pumpWidget(const MaterialApp(home: LeadersPage()));
    await tester.pump();
    expect(find.textContaining('پێشەنگەکان'), findsWidgets);
    expect(find.textContaining('دووبارەکردنەوەی هەڵەکان'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('onboarding shows first run and dismisses', (tester) async {
    await tester.pumpWidget(const GeshtiApp());
    await tester.pump();
    await tester.scrollUntilVisible(find.textContaining('بەخێربێیت'), 200);
    expect(find.textContaining('بەخێربێیت'), findsOneWidget);
    await tester.tap(find.text('دوایی'));
    await tester.pump();
    expect(find.textContaining('بەخێربێیت'), findsNothing);
    expect(AppStore.instance.onboardingSeen, isTrue);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  });
}
