import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/jigsaw.dart';
import 'package:geshti_kurdistan/app_state.dart';
import 'package:geshti_kurdistan/online.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _OkTransport implements SyncTransport {
  @override
  Future<bool> send(List<SyncOp> ops) async => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('sync queue keeps ops offline, flushes when transport ok', () async {
    final q = SyncQueue.instance;
    await q.load();
    final before = q.pending;
    q.enqueue('progress', {'level': 1});
    expect(q.pending, before + 1);
    expect(await q.flush(), 0); // offline placeholder
    expect(q.pending, before + 1);
    q.transport = _OkTransport();
    expect(await q.flush(), before + 1);
    expect(q.pending, 0);
    q.transport = const OfflineTransport();
  });

  test('duel code round-trips and fewer moves wins', () async {
    await DuelStore.instance.load();
    final c = DuelStore.instance.create(moves: 20, seconds: 60);
    expect(c.code, startsWith('GK-'));
    final accepted = DuelStore.instance.accept(
      c.code, moves: 15, seconds: 90, challengerMoves: 20, challengerSeconds: 60);
    expect(accepted.won, isTrue);
    expect(accepted.seed, c.seed);
  });

  test('rewards: coins earned in game exchange for hints, nothing sold', () {
    final s = AppStore.instance;
    final coins = s.coins;
    final hints = s.hints;
    expect(s.exchangeCoinsForHints(1, coins + 1), isFalse);
    expect(s.coins, coins);
    expect(s.exchangeCoinsForHints(2, 30), isTrue);
    expect(s.coins, coins - 30);
    expect(s.hints, hints + 2);
  });

  test('async duel is gated until the online backend is live', () {
    expect(kOnlineDuelEnabled, isFalse);
  });

  test('culture placeholders cover missing categories', () {
    expect(culturePlaceholders.length, 5);
    expect(culturePlaceholders.every((p) => p.category == 'culture'), isTrue);
  });
}
