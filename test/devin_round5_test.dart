import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/app_state.dart';
import 'package:geshti_kurdistan/data.dart';
import 'package:geshti_kurdistan/games.dart';
import 'package:geshti_kurdistan/main.dart';
import 'package:geshti_kurdistan/stage_bar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Devin round-5 fixes (26 December 2026): quiz difficulty cannot
/// bypass stage locks, word-game auto-advance timer cannot skip a
/// word, stale dama AI moves cannot land on a fresh board, puzzle
/// reward is bound to the solved board's difficulty, and the memory
/// flip-back timer cannot clear a new game's cards.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final s = AppStore.instance;
  late GameData data;
  setUpAll(() async => data = await GameData.load());

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    s.lang = AppLang.en;
    s.difficulty = 'medium';
    s.gameDifficulties.clear();
    s.stageUnlocked.clear();
    s.stageDone.clear();
    s.missedItems.clear();
    s.completedLevels.clear();
    s.coins = 0;
    s.wordLevel = 0;
    s.wordPos = 0;
    s.wordScore = 0;
  });
  tearDown(() => s.lang = AppLang.ku);

  void tallView(WidgetTester tester) {
    tester.view.physicalSize = const Size(412, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  test('quizStageClamped never exceeds the unlocked stage', () {
    expect(quizStageClamped(2, 0), 0); // saved hard, nothing unlocked
    expect(quizStageClamped(2, 1), 1);
    expect(quizStageClamped(2, 2), 2);
    expect(quizStageClamped(0, 2), 0); // choosing easy stays easy
    expect(quizStageClamped(1, 2), 1);
    expect(quizStageClamped(-1, 0), 0);
    expect(quizStageClamped(5, 9), 2);
  });

  test('puzzle reward is bound to the solved board difficulty', () {
    expect(AppStore.levelReward('easy'), 10);
    expect(AppStore.levelReward('medium'), 20);
    expect(AppStore.levelReward('hard'), 40);
    // Global difficulty switched to hard after an easy board was
    // started: completing that board still pays the easy reward.
    s.difficulty = 'hard';
    expect(s.completeLevel(991, difficulty: 'easy'), isTrue);
    expect(s.coins, 10);
    // Legacy callers without a board difficulty use the global one.
    expect(s.completeLevel(992), isTrue);
    expect(s.coins, 50);
    // No double reward for the same level.
    expect(s.completeLevel(991, difficulty: 'hard'), isFalse);
    expect(s.coins, 50);
  });

  test('puzzle completion passes the board difficulty, not the global', () {
    final main = File('lib/main.dart').readAsStringSync();
    expect(main, contains('_boardDifficulty'));
    expect(
      main,
      contains("difficulty: matchesGrid ? _boardDifficulty : 'easy'"),
    );
    // Changing difficulty rebuilds the board and resets progress.
    final apply = main.substring(
      main.indexOf('void _applyDifficulty'),
      main.indexOf('late List<int> _tiles'),
    );
    expect(apply, contains('_moves = 0'));
    expect(apply, contains('_seconds = 0'));
    expect(apply, contains('_rewarded = false'));
    expect(apply, contains('_shuffle'));
  });

  testWidgets('quiz: saved hard difficulty cannot open locked stage', (
    tester,
  ) async {
    tallView(tester);
    s.setGameDifficulty('quiz', 'hard'); // e.g. from Settings
    expect(s.unlockedStage('quiz'), 0);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: QuizPage())),
    );
    // GameData's cached future delivers in the real async zone.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
    // Clamped to stage 0, saved choice corrected, easy = 2 options.
    expect(tester.widget<StageBar>(find.byType(StageBar)).current, 0);
    expect(s.difficultyFor('quiz'), 'easy');
    expect(find.byType(FilledButton), findsNWidgets(2));
    // Choosing Hard in the bar is clamped the same way.
    await tester.tap(find.text('Hard'));
    await tester.pump();
    expect(tester.widget<StageBar>(find.byType(StageBar)).current, 0);
    expect(s.difficultyFor('quiz'), 'easy');
    expect(s.unlockedStage('quiz'), 0);
    expect(s.doneStage('quiz'), -1);
    expect(find.byType(FilledButton), findsNWidgets(2));
  });

  testWidgets('word: Next during auto-advance timer does not skip a word', (
    tester,
  ) async {
    tallView(tester);
    s.setGameDifficulty('word', 'easy'); // only the word's letters
    await tester.pumpWidget(const MaterialApp(home: WordPage()));
    await tester.pump();
    expect(find.textContaining('Word 1 / 10'), findsOneWidget);
    // Solve چا.
    await tester.tap(find.text('چ'));
    await tester.pump();
    await tester.tap(find.text('ا'));
    await tester.pump();
    expect(find.textContaining('Correct: چا'), findsOneWidget);
    expect(s.wordScore, 1);
    // Clear is locked once solved (no re-solve for extra score).
    final clear = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Clear'),
    );
    expect(clear.onPressed, isNull);
    // Manual Next inside the 1.1s auto-advance window: advance once.
    await tester.ensureVisible(find.text('Next word'));
    await tester.tap(find.text('Next word'));
    await tester.pump();
    expect(find.textContaining('Word 2 / 10'), findsOneWidget);
    // The stale timer must not fire and skip word 2.
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('Word 2 / 10'), findsOneWidget);
    expect(s.wordScore, 1);
  });

  testWidgets('dama: stale AI move cannot land on a fresh board', (
    tester,
  ) async {
    tallView(tester);
    await tester.pumpWidget(const MaterialApp(home: DamaPage()));
    await tester.pump();
    final cells = find.descendant(
      of: find.byType(GridView),
      matching: find.byType(InkWell),
    );
    expect(cells, findsNWidgets(64));
    // Gold piece row 5 col 0 (40) forward to row 4 col 0 (32);
    // the computer starts thinking (450ms delay).
    await tester.tap(cells.at(40));
    await tester.pump();
    await tester.tap(cells.at(32));
    await tester.pump();
    expect(find.textContaining('Computer is thinking'), findsOneWidget);
    // New game before the AI move lands.
    await tester.ensureVisible(find.text('New game'));
    await tester.tap(find.text('New game'));
    await tester.pump();
    expect(find.textContaining('Your turn'), findsOneWidget);
    // Let the stale AI timer fire: board must stay at the start
    // position (all 16 gold pieces still on rows 5-6).
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('Your turn'), findsOneWidget);
    final gridRect = tester.getRect(find.byType(GridView));
    final goldCenters = <Offset>[];
    for (final e
        in find
            .descendant(
              of: find.byType(GridView),
              matching: find.byType(Container),
            )
            .evaluate()) {
      final w = e.widget as Container;
      final deco = w.decoration as BoxDecoration?;
      if (deco?.color == kGold && deco?.shape == BoxShape.circle) {
        goldCenters.add(tester.getCenter(find.byWidget(w)));
      }
    }
    expect(goldCenters, hasLength(16));
    final row5Top = gridRect.top + gridRect.height * 5 / 8;
    for (final c in goldCenters) {
      expect(c.dy, greaterThan(row5Top), reason: 'gold piece left start rows');
    }
  });

  testWidgets('memory: flip-back timer cannot clear a new game', (
    tester,
  ) async {
    tallView(tester);
    s.setGameDifficulty('memory', 'easy'); // 3 pairs, 1400ms flip-back
    await tester.pumpWidget(const MaterialApp(home: MemoryPage()));
    await tester.pump();
    final emojis = wordPool.map((w) => w.$2).toSet();
    List<String> shown() =>
        tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data ?? '')
            .where(emojis.contains)
            .toList();
    Finder cards() => find.descendant(
      of: find.byType(GridView),
      matching: find.byType(InkWell),
    );

    // Open pairs until a mismatch is showing (restart and retry in
    // the rare case every fixed pairing happens to match).
    var mismatch = false;
    for (var attempt = 0; attempt < 12 && !mismatch; attempt++) {
      for (var i = 0; i < 6 && !mismatch; i += 2) {
        if (shown().length >= 2) break;
        await tester.tap(cards().at(i));
        await tester.pump();
        await tester.tap(cards().at(i + 1));
        await tester.pump();
        final open = shown();
        if (open.length == 2 && open[0] != open[1]) mismatch = true;
      }
      if (!mismatch) {
        await tester.ensureVisible(find.text('Again'));
        await tester.tap(find.text('Again'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
      }
    }
    expect(mismatch, isTrue, reason: 'never dealt a mismatch to test with');

    // Reset during the flip-back window, then open a card in the
    // new game: the stale timer must not flip it back.
    await tester.ensureVisible(find.text('Again'));
    await tester.tap(find.text('Again'));
    await tester.pump();
    await tester.tap(cards().at(0));
    await tester.pump();
    expect(shown(), hasLength(1));
    await tester.pump(const Duration(seconds: 2));
    expect(shown(), hasLength(1));
  });

  testWidgets('puzzle: changing difficulty rebuilds board at new grid', (
    tester,
  ) async {
    tallView(tester);
    s.setGameDifficulty('puzzle', 'easy');
    final level = data.levels.firstWhere((l) => l.level == 1);
    expect(level.grid('easy'), 3);
    expect(level.grid('hard'), 4);
    await tester.pumpWidget(
      MaterialApp(home: PuzzlePlayPage(data: data, level: level)),
    );
    await tester.pump(); // post-frame shuffle
    Finder tiles() => find.descendant(
      of: find.byType(GridView),
      matching: find.byType(InkWell),
    );
    expect(tiles(), findsNWidgets(8)); // 3x3 slide, one blank
    expect(find.textContaining('Moves: 0'), findsOneWidget);
    await tester.tap(find.text('Hard'));
    await tester.pump();
    // Board rebuilt at the hard grid, progress reset.
    expect(tiles(), findsNWidgets(15)); // 4x4 slide, one blank
    expect(find.textContaining('Moves: 0'), findsOneWidget);
    expect(find.textContaining('4×4'), findsOneWidget);
    // Dispose so the 1s puzzle timer is cancelled.
    await tester.pumpWidget(const SizedBox());
  });
}
