import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/app_state.dart';
import 'package:geshti_kurdistan/games.dart';
import 'package:geshti_kurdistan/word_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('word game: 20 levels x 10 words = 200 unique Kurdish words', () {
    expect(wordLevels.length, 20);
    for (final level in wordLevels) {
      expect(level.words.length, 10, reason: level.ku);
      expect(
        level.ku.isNotEmpty && level.ar.isNotEmpty && level.en.isNotEmpty,
        isTrue,
      );
      for (final (word, emoji) in level.words) {
        expect(word.contains(' '), isFalse, reason: word);
        expect(emoji.isNotEmpty, isTrue);
      }
    }
    final all = [for (final l in wordLevels) ...l.words.map((w) => w.$1)];
    expect(all.length, 200);
    expect(all.toSet().length, 200);
    expect(wordGameTotalWords, 200);
    expect(wordDistractors(0), 0);
    expect(wordDistractors(6), 1);
    expect(wordDistractors(19), 2);
  });

  test('old flat word progress migrates to level 1 position', () async {
    SharedPreferences.setMockInitialValues({'wordIndex': 7, 'wordScore': 5});
    final store = AppStore.instance;
    await store.reload();
    expect(store.wordLevel, 0);
    expect(store.wordPos, 7);
    expect(store.wordScore, 5);
  });

  test('stage completion unlocks next stage and persists', () async {
    SharedPreferences.setMockInitialValues({});
    final store = AppStore.instance;
    await store.reload();
    expect(store.unlockedStage('word'), 0);
    store.completeStage('word', 0, 20);
    expect(store.doneStage('word'), 0);
    expect(store.unlockedStage('word'), 1);
    store.completeStage('memory', 9, 10);
    expect(store.unlockedStage('memory'), 9);
    await store.flush();
    await store.reload();
    expect(store.unlockedStage('word'), 1);
    expect(store.doneStage('memory'), 9);
  });

  test('dama computer move works at every stage level', () {
    final board = DamaBoard.initial();
    for (var level = 1; level <= 10; level++) {
      final move = board.computerMove(Random(level), level: level);
      // Gold to move first; computerMove still returns a legal move.
      expect(move, isNotNull);
    }
  });
}
