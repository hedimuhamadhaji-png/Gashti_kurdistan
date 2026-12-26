import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/account.dart';
import 'package:geshti_kurdistan/app_state.dart';
import 'package:geshti_kurdistan/data.dart';
import 'package:geshti_kurdistan/extra.dart';
import 'package:geshti_kurdistan/games.dart';
import 'package:geshti_kurdistan/jigsaw.dart';
import 'package:geshti_kurdistan/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Devin round-4 fixes (26 December 2026): escalating daily rewards
/// actually granted, album mistakes reviewable, map/album search in
/// ku/ar/en, localised seasonal/jigsaw strings, bottom-nav language
/// refresh, Leaders review card tappable.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final s = AppStore.instance;
  // Loaded in setUpAll (real async zone): awaiting GameData.load()
  // inside a widget test's fake-async zone deadlocks.
  late String photoCardId;
  setUpAll(() async {
    final data = await GameData.load();
    photoCardId = data.album.firstWhere((c) => c.photoAsset != null).id;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    s.checkinDays.clear();
    s.graceDays.clear();
    s.goalRewardDays.clear();
    s.activityLog.clear();
    s.missedItems.clear();
    s.dailyGoal = 10; // keep goal reward out of check-in assertions
    s.coins = 0;
    s.hints = 0;
    s.lang = AppLang.ku;
  });
  tearDown(() => s.lang = AppLang.ku);

  test('check-in grants advertised 20/30/hint/50/2hints/80/150+3 cycle', () {
    final start = DateTime(2026, 12, 1);
    const expected = [
      (20, 0),
      (30, 0),
      (0, 1),
      (50, 0),
      (0, 2),
      (80, 0),
      (150, 3),
      (20, 0), // day 8 repeats the calendar
    ];
    for (var i = 0; i < expected.length; i++) {
      final day = start.add(Duration(days: i));
      // Position/reward shown before claiming matches the grant.
      expect(s.checkInRewardPosition(day), i % 7 + 1, reason: 'day ${i + 1}');
      expect(s.checkInReward(day).coins, expected[i].$1);
      expect(s.checkInReward(day).hints, expected[i].$2);
      final coinsBefore = s.coins;
      final hintsBefore = s.hints;
      expect(s.checkIn(day), isTrue);
      expect(
        s.coins - coinsBefore,
        expected[i].$1,
        reason: 'coins day ${i + 1}',
      );
      expect(
        s.hints - hintsBefore,
        expected[i].$2,
        reason: 'hints day ${i + 1}',
      );
      expect(s.checkIn(day), isFalse); // once per day, no double grant
      expect(s.coins - coinsBefore, expected[i].$1);
    }
  });

  test('grace day keeps reward position; two missed days restart', () {
    final d = DateTime(2026, 12, 10);
    expect(s.checkIn(d), isTrue); // day 1: +20
    // Miss one day, check in the next: streak day 2 reward (+30).
    final afterGrace = d.add(const Duration(days: 2));
    expect(s.checkInRewardPosition(afterGrace), 2);
    final coins = s.coins;
    expect(s.checkIn(afterGrace), isTrue);
    expect(s.coins - coins, 30);
    // Miss two days in a row: back to day 1 (+20).
    final afterBreak = afterGrace.add(const Duration(days: 3));
    expect(s.checkInRewardPosition(afterBreak), 1);
    final coins2 = s.coins;
    expect(s.checkIn(afterBreak), isTrue);
    expect(s.coins - coins2, 20);
  });

  test('reward chip/text localised in ku/ar/en', () {
    expect(dailyRewardChip(1, AppLang.ku), 'ڕۆژ ١ ٢٠🪙');
    // Day and reward are separate lines on the calendar chips.
    expect(dailyRewardDayLabel(1, AppLang.ku), 'ڕۆژ ١');
    expect(dailyRewardAmountLabel(1, AppLang.ku), '٢٠🪙');
    expect(dailyRewardDayLabel(7, AppLang.en), 'Day 7');
    expect(dailyRewardAmountLabel(7, AppLang.en), '150🪙 3💡');
    expect(dailyRewardChip(3, AppLang.en), 'Day 3 1💡');
    expect(dailyRewardChip(7, AppLang.en), 'Day 7 150🪙 3💡');
    expect(dailyRewardChip(7, AppLang.ar), contains('يوم'));
    expect(
      dailyRewardText(AppStore.dailyRewards[6], AppLang.en),
      '+150 coins +3 hints',
    );
    expect(dailyRewardText(AppStore.dailyRewards[2], AppLang.en), '+1 hint');
  });

  test('album/map search matches ku, ar and en names', () async {
    final data = await GameData.load();
    final citadel = data.album.firstWhere((c) => c.id == 'pic01');
    expect(citadel.matchesName('قەڵای'), isTrue);
    expect(citadel.matchesName('قلعة'), isTrue);
    expect(citadel.matchesName('erbil'), isTrue); // case-insensitive
    expect(citadel.matchesName('ERBIL CITADEL'), isTrue);
    expect(citadel.matchesName('zzzz'), isFalse);
    expect(citadel.matchesName(''), isTrue);
    // Map list is all 242 places, not capped at 60.
    final places = data.album.where((c) => c.kind == 'place').toList();
    expect(places, hasLength(242));
    expect(places.where((c) => c.matchesName('')).length, 242);
  });

  test('album review questions built from missed album keys', () async {
    final data = await GameData.load();
    final withPhoto = data.album.where((c) => c.photoAsset != null).toList();
    final missed = ['album:${withPhoto[0].id}', 'album:${withPhoto[5].id}'];
    final review = buildAlbumReview(data.album, missed, Random(3));
    expect(review, hasLength(2));
    expect(review.map((q) => q.card.id), [withPhoto[0].id, withPhoto[5].id]);
    for (final q in review) {
      expect(q.options, hasLength(4));
      expect(q.options.where((c) => q.isCorrect(c)), hasLength(1));
    }
    // Unknown ids are skipped, never crash.
    expect(buildAlbumReview(data.album, ['album:nope'], Random(3)), isEmpty);
  });

  test('seasonal banner and jigsaw names follow language', () async {
    s.lang = AppLang.en;
    expect(seasonalEvent(DateTime(2026, 3, 21))!.title, 'Happy Newroz!');
    expect(seasonalEvent(DateTime(2026, 12, 21))!.title, 'Happy Yalda Night!');
    // Yalda greeting expires after the night: gone by 26 December.
    expect(seasonalEvent(DateTime(2026, 12, 26)), isNull);
    expect(seasonalEvent(DateTime(2026, 12, 19)), isNull);
    s.lang = AppLang.ar;
    expect(seasonalEvent(DateTime(2026, 9, 1))!.title, 'خريف كردستان');
    s.lang = AppLang.ku;
    expect(seasonalEvent(DateTime(2026, 3, 21))!.title, 'نەورۆز پیرۆز بێت!');

    final data = await GameData.load();
    final pics = allJigsawPictures(data);
    expect(pics.first.nameFor('en'), 'Erbil Citadel');
    expect(pics.first.nameFor('ar'), 'قلعة أربيل');
    expect(pics.first.nameFor('ku'), pics.first.name);
    // Album places without ar/en keep the Kurdish name (no fabrication).
    final kurdishOnly = pics.firstWhere(
      (p) => p.category == 'places' && p.nameEn == null,
    );
    expect(kurdishOnly.nameFor('en'), kurdishOnly.name);
    expect(culturePlaceholders.first.nameFor('en'), contains('coming soon'));
  });

  testWidgets('bottom-nav labels refresh on language switch', (tester) async {
    s.lang = AppLang.ku;
    s.onboardingSeen = true;
    await tester.pumpWidget(const GeshtiApp());
    await tester.pump();
    expect(find.text('سەرەکی'), findsOneWidget);
    s.setLang(AppLang.en);
    await tester.pump();
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Levels'), findsOneWidget);
    expect(find.text('Rewards'), findsOneWidget);
    expect(find.text('سەرەکی'), findsNothing);
    s.setLang(AppLang.ar);
    await tester.pump();
    expect(find.text('الرئيسية'), findsOneWidget);
  });

  testWidgets('leaders review card is tappable when misses exist', (
    tester,
  ) async {
    var tapped = 0;
    s.recordMissed('album:pic01');
    await tester.pumpWidget(
      MaterialApp(home: LeadersPage(onReviewMistakes: () => tapped++)),
    );
    await tester.pump();
    await tester.tap(find.textContaining('دووبارەکردنەوەی هەڵەکان'));
    await tester.pump();
    expect(tapped, 1);
  });

  testWidgets('review hub opens album review for album misses', (tester) async {
    s.recordMissed('album:$photoCardId');
    await tester.pumpWidget(const MaterialApp(home: ReviewMistakesPage()));
    await tester.pump();
    expect(find.text('هەڵەکانی ئەلبووم'), findsOneWidget);
    expect(find.text('هەڵەکانی پرسیار'), findsOneWidget);
    await tester.tap(find.text('هەڵەکانی ئەلبووم'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // Album review page opened (not the quiz page).
    expect(find.byType(AlbumMiniQuizPage), findsOneWidget);
    expect(find.byType(QuizPage), findsNothing);
  });

  testWidgets('daily page button shows today reward, not flat +50', (
    tester,
  ) async {
    s.lang = AppLang.en;
    await tester.pumpWidget(const MaterialApp(home: DailyCheckinPage()));
    await tester.pump();
    // Fresh streak = day 1 = +20 coins; chips show the whole calendar.
    expect(find.textContaining('Daily check-in +20 coins'), findsOneWidget);
    // Calendar chips: day on top line, reward below.
    expect(find.text('Day 7'), findsOneWidget);
    expect(find.text('150🪙 3💡'), findsOneWidget);
    expect(find.textContaining('+50 coins'), findsNothing);
  });
}
