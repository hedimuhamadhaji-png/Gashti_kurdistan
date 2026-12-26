import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/main.dart';

void main() {
  test('arrange shuffle is a solvable permutation, never pre-solved', () {
    for (final count in [9, 16, 25]) {
      for (var seed = 0; seed < 200; seed++) {
        final tiles = arrangeShuffle(count, Random(seed));
        // Every piece 0..count-1 present exactly once (0 is a real,
        // tappable piece in arrange mode, not a blank).
        expect(tiles.toSet(), {for (var i = 0; i < count; i++) i});
        expect(arrangeWon(tiles), isFalse);
        // Solvable by swaps: sorting by swapping reaches the win.
        final work = [...tiles];
        for (var i = 0; i < count; i++) {
          final j = work.indexOf(i);
          final t = work[i];
          work[i] = work[j];
          work[j] = t;
        }
        expect(arrangeWon(work), isTrue);
      }
    }
  });
}
