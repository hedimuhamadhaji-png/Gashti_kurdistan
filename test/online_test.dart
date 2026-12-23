import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/jigsaw.dart';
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

  test('shop products and placeholder monetisation charge nothing', () async {
    expect(shopProducts.length, 4);
    expect(await const PlaceholderIap().buy(shopProducts.first), isFalse);
    expect(const PlaceholderAds().enabled, isFalse);
    expect(await const PlaceholderAds().showRewarded(), isFalse);
  });

  test('culture placeholders cover missing categories', () {
    expect(culturePlaceholders.length, 5);
    expect(culturePlaceholders.every((p) => p.category == 'culture'), isTrue);
  });
}
