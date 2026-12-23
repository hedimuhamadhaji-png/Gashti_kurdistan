import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/app_state.dart';
import 'package:geshti_kurdistan/audio.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('progress encode/decode round trip', () {
    expect(AppStore.decodeInts(AppStore.encodeInts({3, 1, 1000})), {
      1,
      3,
      1000,
    });
    expect(AppStore.decodeInts(null), isEmpty);
    expect(AppStore.decodeInts('bad'), isEmpty);
  });
  test('day key and numerals', () {
    expect(AppStore.dayKey(DateTime(2026, 12, 23)), '2026-12-23');
    expect(locNum(1000, AppLang.ku), '١٠٠٠');
    expect(locNum(1000, AppLang.en), '1000');
    expect(AppLang.en.isRtl, isFalse);
    expect(AppLang.ar.isRtl, isTrue);
  });
  test('card audio manifest has 266 segments in 14 batches', () async {
    final all = await CardAudioPlayer.manifest();
    expect(all.length, 266);
    expect(all.map((c) => c.batch).toSet().length, 14);
    expect(all.first.asset, 'audio/cards/card001.mp3');
    expect((await CardAudioPlayer.forAlbumOrder(266))!.code, 'PLACE-242');
    for (final c in all) {
      expect(c.end, greaterThan(c.start));
    }
  });
  test('history audio placeholder manifest covers articles', () async {
    final map = await HistoryAudio.manifest();
    expect(map.length, 20);
    expect(map.containsKey('shanidar'), isTrue);
  });
}
