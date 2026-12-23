import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/games.dart';

void main() {
  test('dama initial and capture', () {
    final b = DamaBoard.initial();
    expect(b.count(true), 16);
    expect(b.count(false), 16);
    expect(b.moves(), isNotEmpty);
    final cells = List<Piece>.filled(64, Piece.none);
    cells[5 * 8 + 3] = Piece.gold;
    cells[4 * 8 + 3] = Piece.green;
    final board = DamaBoard(cells);
    final cap = board.moves().where((m) => m.isCapture);
    expect(cap, isNotEmpty);
    expect(board.apply(cap.first).count(false), 0);
  });
  test('daily and streak', () {
    expect(dailyLevel(DateTime(2026, 12, 23)), inInclusiveRange(1, 1000));
    expect(
      dailyLevel(DateTime(2026, 12, 23)),
      dailyLevel(DateTime(2026, 12, 23)),
    );
    final today = DateTime(2026, 12, 23);
    expect(
      checkinStreak({today, today.subtract(const Duration(days: 1))}, today),
      2,
    );
  });
}
