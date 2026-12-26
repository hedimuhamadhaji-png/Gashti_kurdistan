import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/app_state.dart';
import 'package:geshti_kurdistan/data.dart';
import 'package:geshti_kurdistan/games.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final today = DateTime(2026, 12, 23);
  DateTime ago(int d) => today.subtract(Duration(days: d));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final s = AppStore.instance;
    s.checkinDays.clear();
    s.graceDays.clear();
    s.goalRewardDays.clear();
    s.activityLog.clear();
    s.dailyGoal = 3;
    s.reminderOptIn = false;
    s.reminderHour = 18;
    s.albumQuizBest = 0;
    s.coins = 100;
  });

  test('streak grace: one missed day bridged, two break it', () {
    final s = AppStore.instance;
    s.checkinDays.addAll([
      AppStore.dayKey(ago(4)),
      AppStore.dayKey(ago(3)),
      // ago(2) missed -> grace
      AppStore.dayKey(ago(1)),
      AppStore.dayKey(today),
    ]);
    expect(s.streak(today), 4);
    expect(checkinStreak({ago(4), ago(3), ago(1), today}, today), 4);
    // Two missed in a row breaks.
    s.checkinDays.remove(AppStore.dayKey(ago(1)));
    expect(s.streak(today), 1);
  });

  test('checkIn records grace day and counts toward goal', () {
    final s = AppStore.instance;
    s.checkinDays.add(AppStore.dayKey(ago(2)));
    expect(s.checkIn(today), isTrue);
    expect(s.graceUsedOn(ago(1)), isTrue);
    expect(s.streak(today), 2);
    expect(s.activitiesOn(today), 1);
    expect(s.checkIn(today), isFalse); // once per day
  });

  test('daily goal: progress, reward once, selector clamps', () {
    final s = AppStore.instance;
    s.setDailyGoal(2);
    expect(s.goalProgress(today), 0);
    expect(s.recordActivity(today), isFalse);
    expect(s.goalProgress(today), 0.5);
    final coins = s.coins;
    expect(s.recordActivity(today), isTrue); // goal met, +30
    expect(s.coins, coins + 30);
    expect(s.recordActivity(today), isFalse); // no double reward
    expect(s.coins, coins + 30);
    expect(s.goalMet(today), isTrue);
    s.setDailyGoal(99);
    expect(s.dailyGoal, 10);
  });

  test('reminder is opt-in, hour-gated, off when goal met', () {
    final s = AppStore.instance;
    final evening = DateTime(2026, 12, 23, 19);
    expect(s.reminderDue(evening), isFalse); // not opted in
    s.setReminder(optIn: true, hour: 18);
    expect(s.reminderDue(DateTime(2026, 12, 23, 10)), isFalse);
    expect(s.reminderDue(evening), isTrue);
    s.setDailyGoal(1);
    s.recordActivity(today);
    expect(s.reminderDue(evening), isFalse);
  });

  test('album mini-quiz builds 5 questions with 4 distinct options', () async {
    final data = await GameData.load();
    final quiz = buildAlbumQuiz(data.album, Random(7));
    expect(quiz, hasLength(5));
    for (final q in quiz) {
      expect(q.options, hasLength(4));
      expect(q.options.map((c) => c.id).toSet(), hasLength(4));
      expect(q.options.where((c) => q.isCorrect(c)), hasLength(1));
      expect(q.card.photoAsset, isNotNull);
    }
    final s = AppStore.instance;
    s.recordAlbumQuiz(4);
    expect(s.albumQuizBest, 4);
    expect(s.activitiesOn(DateTime.now()), greaterThan(0));
  });

  testWidgets('daily page shows streak, goal, reminder, mini-quiz', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: DailyCheckinPage()));
    await tester.pump();
    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );
    expect(find.textContaining('زنجیرە'), findsWidgets);
    expect(find.textContaining('ئاستی ڕۆژانە'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('ئامانجی ئەمڕۆ'),
      200,
      scrollable: vertical,
    );
    expect(find.textContaining('ئامانجی ئەمڕۆ'), findsWidgets);
    await tester.scrollUntilVisible(
      find.textContaining('بیرخستنەوەی ڕۆژانە'),
      200,
      scrollable: vertical,
    );
    expect(find.textContaining('بیرخستنەوەی ڕۆژانە'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('پرسیاری خێرای ئەلبووم'),
      200,
      scrollable: vertical,
    );
    expect(find.textContaining('پرسیاری خێرای ئەلبووم'), findsOneWidget);
  });

  test('delete wipes daily-feature state too', () async {
    final s = AppStore.instance;
    s.checkIn(today);
    s.setReminder(optIn: true);
    s.recordAlbumQuiz(5);
    await s.deleteLocalAccount();
    expect(s.graceDays, isEmpty);
    expect(s.activityLog, isEmpty);
    expect(s.reminderOptIn, isFalse);
    expect(s.albumQuizBest, 0);
    expect(s.dailyGoal, 3);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isEmpty);
  });
}
