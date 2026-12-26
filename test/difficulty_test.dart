import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/app_state.dart';
import 'package:geshti_kurdistan/games.dart';
import 'package:geshti_kurdistan/stage_bar.dart';
import 'package:geshti_kurdistan/word_data.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'per-game difficulty saves, persists and falls back to global',
    () async {
      SharedPreferences.setMockInitialValues({'difficulty': 'hard'});
      final store = AppStore.instance;
      await store.reload();
      // No in-game choice yet: every game follows the global default.
      expect(store.difficultyFor('word'), 'hard');
      expect(store.difficultyFor('dama'), 'hard');

      store.setGameDifficulty('word', 'easy');
      store.setGameDifficulty('dama', 'medium');
      expect(store.difficultyFor('word'), 'easy');
      expect(store.difficultyFor('dama'), 'medium');
      expect(store.difficultyFor('quiz'), 'hard'); // untouched game
      await store.flush();
      await store.reload();
      expect(store.difficultyFor('word'), 'easy');
      expect(store.difficultyFor('dama'), 'medium');

      // Settings difficulty applies to all games at once.
      store.setDifficulty('easy');
      for (final game in AppStore.difficultyGames) {
        expect(store.difficultyFor(game), 'easy', reason: game);
      }
      // Invalid values are ignored.
      store.setGameDifficulty('word', 'impossible');
      expect(store.difficultyFor('word'), 'easy');
    },
  );

  test('difficulty actually changes each game', () {
    // Word: easy = no extra letters, hard = more than medium.
    expect(wordDistractorsFor(0, 'easy'), 0);
    expect(wordDistractorsFor(19, 'easy'), 0);
    expect(wordDistractorsFor(19, 'medium'), 2);
    expect(wordDistractorsFor(19, 'hard'), 4);
    expect(wordDistractorsFor(0, 'hard'), 2);

    // Memory: fewer pairs on easy, more on hard, capped at 12.
    expect(memoryPairs(0, 'easy'), 3);
    expect(memoryPairs(4, 'easy'), 5);
    expect(memoryPairs(4, 'medium'), 7);
    expect(memoryPairs(4, 'hard'), 9);
    expect(memoryPairs(9, 'hard'), 12);

    // Dama: computer weaker on easy, stronger on hard.
    expect(damaEffectiveLevel(4, 'easy'), 2);
    expect(damaEffectiveLevel(4, 'medium'), 5);
    expect(damaEffectiveLevel(4, 'hard'), 8);
    expect(damaEffectiveLevel(0, 'easy'), 1);
    expect(damaEffectiveLevel(9, 'hard'), 10);
    // Hard computer always returns a legal move.
    final board = DamaBoard.initial();
    expect(
      board.computerMove(Random(1), level: 10, difficulty: 'hard'),
      isNotNull,
    );
    expect(
      board.computerMove(Random(1), level: 1, difficulty: 'easy'),
      isNotNull,
    );
  });

  testWidgets('DifficultyBar shows ئاسان/مامناوەند/سەخت and saves choice', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = AppStore.instance;
    await store.reload();
    String? changed;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DifficultyBar(game: 'word', onChanged: (v) => changed = v),
        ),
      ),
    );
    expect(find.text('ئاسان'), findsOneWidget);
    expect(find.text('مامناوەند'), findsOneWidget);
    expect(find.text('سەخت'), findsOneWidget);
    await tester.tap(find.text('سەخت'));
    await tester.pump();
    expect(changed, 'hard');
    expect(store.difficultyFor('word'), 'hard');
    await tester.tap(find.text('ئاسان'));
    await tester.pump();
    expect(changed, 'easy');
    expect(store.difficultyFor('word'), 'easy');
  });
}
