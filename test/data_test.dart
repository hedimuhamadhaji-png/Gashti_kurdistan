import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/data.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('imported web game data is complete', () async {
    final data = await GameData.load();
    expect(data.pictures.length, 24);
    expect(data.chapters.length, 10);
    expect(data.levels.length, 1040);
    expect(data.levels.first.level, 1);
    expect(data.levels[999].level, 1000);
    expect(data.levels[1000].premium, isTrue);
    expect(data.quiz.length, 597);
    expect(data.history.length, 20);
    expect(data.album.length, 266);
    for (final q in data.quiz) {
      expect(q.kuText.length, 4);
    }
  });
}
