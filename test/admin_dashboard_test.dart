import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/admin_dashboard.dart';

void main() {
  group('AdminStats.parse', () {
    test('parses counts', () {
      final s = AdminStats.parse({
        'total_users': 13,
        'progress_rows': 9,
        'admins': 1,
      });
      expect(s, isNotNull);
      expect(s!.totalUsers, 13);
      expect(s.progressRows, 9);
      expect(s.admins, 1);
    });

    test('null / non-map (non-admin answer) parses to null', () {
      expect(AdminStats.parse(null), isNull);
      expect(AdminStats.parse('nope'), isNull);
      expect(AdminStats.parse(42), isNull);
    });

    test('missing keys default to zero', () {
      final s = AdminStats.parse(<String, dynamic>{});
      expect(s!.totalUsers, 0);
      expect(s.progressRows, 0);
      expect(s.admins, 0);
    });
  });

  group('AdminUserRow.parseList', () {
    test('parses rows with dates and progress flag', () {
      final rows = AdminUserRow.parseList([
        {
          'user_id': 'u1',
          'email': 'a@example.com',
          'created_at': '2026-12-28T10:00:00Z',
          'last_sign_in_at': '2026-12-28T18:00:00Z',
          'has_progress': true,
        },
        {
          'user_id': 'u2',
          'email': 'b@example.com',
          'created_at': '2026-12-27T09:00:00Z',
          'last_sign_in_at': null,
          'has_progress': false,
        },
      ]);
      expect(rows, hasLength(2));
      expect(rows.first.email, 'a@example.com');
      expect(rows.first.hasProgress, isTrue);
      expect(rows.first.createdAt, isNotNull);
      expect(rows.last.hasProgress, isFalse);
      expect(rows.last.lastSignInAt, isNull);
    });

    test('non-list and junk rows are ignored', () {
      expect(AdminUserRow.parseList(null), isEmpty);
      expect(AdminUserRow.parseList({'x': 1}), isEmpty);
      expect(AdminUserRow.parseList(['junk', 7]), isEmpty);
    });
  });
}
