import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/data.dart';
import 'package:geshti_kurdistan/jigsaw.dart';

void main() {
  test('jigsaw edges complement neighbours, flat borders', () {
    for (final (cols, rows) in [(4, 3), (6, 4), (8, 6)]) {
      final e = generateEdges(cols, rows, Random(7));
      expect(e.length, cols * rows);
      for (var r = 0; r < rows; r++) {
        for (var c = 0; c < cols; c++) {
          final p = e[r * cols + c];
          if (r == 0) expect(p.top, 0);
          if (r == rows - 1) expect(p.bottom, 0);
          if (c == 0) expect(p.left, 0);
          if (c == cols - 1) expect(p.right, 0);
          if (c < cols - 1) expect(p.right, -e[r * cols + c + 1].left);
          if (r < rows - 1) expect(p.bottom, -e[(r + 1) * cols + c].top);
        }
      }
    }
  });
  test('jigsaw includes all cultural + place pictures', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final data = await GameData.load();
    final all = allJigsawPictures(data);
    expect(all.length, 269); // 24 level + map/games/flag + 242 places
    expect(all.where((p) => p.category == 'culture').length, 27);
    expect(all.where((p) => p.category == 'places').length, 242);
  });
}
