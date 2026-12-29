import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/cloud_sync.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LoginGuard (anti-attack)', () {
    test('locks after 5 failures, escalates, resets on success', () {
      final g = LoginGuard();
      final now = DateTime(2026, 12, 29, 12);
      for (var i = 0; i < 4; i++) {
        g.recordFailure(now);
      }
      expect(g.isLocked(now), isFalse);
      g.recordFailure(now);
      expect(g.isLocked(now), isTrue);
      expect(g.remaining(now).inMinutes, 5);
      expect(g.isLocked(now.add(const Duration(minutes: 6))), isFalse);
      g.recordFailure(now);
      expect(g.remaining(now).inMinutes, 15);
      g.reset();
      expect(g.failures, 0);
      expect(g.isLocked(now), isFalse);
    });
  });

  group('backup export/import', () {
    test('round-trips and merges without losing progress', () {
      SharedPreferences.setMockInitialValues({});
      var local = <String, dynamic>{'coins': 50, 'completedLevels': [1, 2]};
      final c = CloudSyncController(
        readLocal: () => local,
        applyLocal: (d) => local = d,
      );
      final backup = c.exportBackupJson();
      local = {'coins': 10, 'completedLevels': [3]};
      c.importBackupJson(backup);
      expect(local['coins'], 50);
      expect((local['completedLevels'] as List).toSet(), {1, 2, 3});
      expect(() => c.importBackupJson('{"nope":1}'), throwsFormatException);
      expect(jsonDecode(backup)['app'], 'kurd-journey');
    });
  });
}
