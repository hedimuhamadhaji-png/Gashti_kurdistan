import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/cloud_sync.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Devin round 8 (8.5/10) fault fixes: dead-session sign-out,
/// push-fail-after-apply retry, 429/Retry-After, wrong MFA code,
/// LoginGuard 5th-failure clarity, secure token storage migration,
/// MFA enrolment refresh/cleanup. No network: fakes + MockClient.

class MemorySessionStore implements SessionStore {
  String? value;
  bool fail = false;
  @override
  Future<String?> read() async {
    if (fail) throw StateError('secure storage unavailable');
    return value;
  }

  @override
  Future<void> write(String v) async {
    if (fail) throw StateError('secure storage unavailable');
    value = v;
  }

  @override
  Future<void> delete() async {
    if (fail) throw StateError('secure storage unavailable');
    value = null;
  }
}

class FakeBackend implements CloudBackend {
  Map<String, dynamic>? serverData;
  CloudException? refreshError;
  CloudException? fetchError;
  CloudException? pushError;
  bool wrongPassword = false;
  bool wrongCode = false;
  List<MfaFactor> factors = [];
  final List<String> unenrolled = [];
  int refreshes = 0;

  CloudSession _session(String email) => CloudSession(
    userId: 'user-1',
    email: email,
    accessToken: 'access',
    refreshToken: 'refresh',
    expiresAt: DateTime.now().add(const Duration(hours: 1)),
  );

  @override
  bool get isConfigured => true;
  @override
  Future<CloudSession> signUp(String e, String p) async => _session(e);
  @override
  Future<CloudSession> signIn(String e, String p) async {
    if (wrongPassword) {
      throw const CloudException(CloudErrorKind.badCredentials);
    }
    return _session(e);
  }

  @override
  Future<CloudSession> refresh(CloudSession s) async {
    refreshes++;
    if (refreshError != null) throw refreshError!;
    return _session(s.email);
  }

  @override
  Future<void> signOut(CloudSession s) async {}
  @override
  Future<Map<String, dynamic>?> fetchProgress(CloudSession s) async {
    if (fetchError != null) throw fetchError!;
    return serverData;
  }

  @override
  Future<void> pushProgress(CloudSession s, Map<String, dynamic> d) async {
    if (pushError != null) throw pushError!;
    serverData = Map<String, dynamic>.from(d);
  }

  @override
  Future<void> deleteAccount(CloudSession s) async {}
  @override
  Future<dynamic> rpc(
    CloudSession s,
    String name, [
    Map<String, dynamic> params = const {},
  ]) async => null;
  @override
  Future<List<MfaFactor>> listMfaFactors(CloudSession s) async => factors;
  @override
  Future<MfaFactor> enrollTotp(CloudSession s) async =>
      const MfaFactor(id: 'factor-new', verified: false, secret: 'SECRET');
  @override
  Future<CloudSession> verifyTotp(
    CloudSession s,
    String factorId,
    String code,
  ) async {
    if (wrongCode) {
      throw const CloudException(CloudErrorKind.wrongMfaCode);
    }
    factors = [MfaFactor(id: factorId, verified: true)];
    return _session(s.email);
  }

  @override
  Future<void> unenrollTotp(CloudSession s, String factorId) async {
    unenrolled.add(factorId);
    factors = factors.where((f) => f.id != factorId).toList();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeBackend backend;
  late MemorySessionStore store;
  late Map<String, dynamic> local;
  late CloudSyncController controller;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    backend = FakeBackend();
    store = MemorySessionStore();
    local = {'coins': 10};
    controller = CloudSyncController(
      backend: backend,
      sessionStore: store,
      readLocal: () => Map<String, dynamic>.from(local),
      applyLocal: (d) => local = Map<String, dynamic>.from(d),
    );
  });
  tearDown(() => controller.dispose());

  CloudSession expired() => CloudSession(
    userId: 'user-1',
    email: 'a@b.com',
    accessToken: 'access',
    refreshToken: 'refresh',
    expiresAt: DateTime.now().subtract(const Duration(hours: 1)),
  );

  group('dead session signs out instead of retrying forever', () {
    test('revoked refresh token clears session + dirty', () async {
      await controller.signIn('a@b.com', 'password-1');
      expect(store.value, isNotNull);
      controller.session = expired();
      controller.markDirty();
      await Future<void>.delayed(Duration.zero);
      expect(controller.hasPendingChanges, isTrue);
      backend.refreshError = const CloudException(
        CloudErrorKind.badCredentials,
      );
      expect(await controller.syncNow(), isFalse);
      expect(controller.isSignedIn, isFalse);
      expect(controller.sessionExpired, isTrue);
      expect(controller.hasPendingChanges, isFalse);
      expect(controller.status, CloudSyncStatus.idle);
      expect(store.value, isNull);
      final p = await SharedPreferences.getInstance();
      expect(p.getString('cloudSession'), isNull);
      expect(p.getBool('cloudSyncDirty'), isFalse);
      // Local progress untouched.
      expect(local['coins'], 10);
    });

    test('401 from an authed call clears the session', () async {
      await controller.signIn('a@b.com', 'password-1');
      backend.fetchError = const CloudException(CloudErrorKind.badCredentials);
      expect(await controller.syncNow(), isFalse);
      expect(controller.isSignedIn, isFalse);
      expect(controller.sessionExpired, isTrue);
    });

    test('network failure does NOT sign out', () async {
      await controller.signIn('a@b.com', 'password-1');
      backend.fetchError = const CloudException(CloudErrorKind.network);
      expect(await controller.syncNow(), isFalse);
      expect(controller.isSignedIn, isTrue);
      expect(controller.sessionExpired, isFalse);
      expect(controller.status, CloudSyncStatus.offline);
    });
  });

  test('push failure after apply marks dirty so retry fires', () async {
    backend.serverData = {'coins': 99};
    await controller.signIn('a@b.com', 'password-1');
    expect(controller.hasPendingChanges, isFalse);
    backend.pushError = const CloudException(CloudErrorKind.unknown);
    expect(await controller.syncNow(), isFalse);
    expect(local['coins'], 99); // merged state applied locally
    expect(controller.hasPendingChanges, isTrue); // but retry queued
    backend.pushError = null;
    expect(await controller.syncNow(), isTrue);
    expect(controller.hasPendingChanges, isFalse);
  });

  group('server error mapping (_decode)', () {
    SupabaseRestBackend rest(http.Client client) => SupabaseRestBackend(
      const SupabaseConfig(
        url: 'https://example.supabase.co',
        anonKey: 'sb_publishable_test_key_123456',
      ),
      client: client,
    );

    test('429 maps to rateLimited with Retry-After', () async {
      final b = rest(
        MockClient(
          (_) async => http.Response(
            jsonEncode({'msg': 'Too many requests'}),
            429,
            headers: {'retry-after': '120'},
          ),
        ),
      );
      await expectLater(
        b.signIn('a@b.com', 'password-1'),
        throwsA(
          isA<CloudException>()
              .having((e) => e.kind, 'kind', CloudErrorKind.rateLimited)
              .having((e) => e.retryAfterSeconds, 'retryAfter', 120),
        ),
      );
      b.close();
    });

    test('wrong TOTP code maps to wrongMfaCode', () async {
      final b = rest(
        MockClient((req) async {
          if (req.url.path.endsWith('/challenge')) {
            return http.Response(jsonEncode({'id': 'ch-1'}), 200);
          }
          return http.Response(
            jsonEncode({'msg': 'Invalid TOTP code entered'}),
            422,
          );
        }),
      );
      await expectLater(
        b.verifyTotp(expired(), 'factor-1', '000000'),
        throwsA(
          isA<CloudException>().having(
            (e) => e.kind,
            'kind',
            CloudErrorKind.wrongMfaCode,
          ),
        ),
      );
      b.close();
    });

    test('aal2 rejection maps to mfaRequired', () async {
      final b = rest(
        MockClient(
          (_) async =>
              http.Response(jsonEncode({'message': 'mfa required: aal2'}), 403),
        ),
      );
      await expectLater(
        b.deleteAccount(expired()),
        throwsA(
          isA<CloudException>().having(
            (e) => e.kind,
            'kind',
            CloudErrorKind.mfaRequired,
          ),
        ),
      );
      b.close();
    });
  });

  test('LoginGuard 5th failure says wrong password AND lockout', () async {
    backend.wrongPassword = true;
    for (var i = 0; i < 4; i++) {
      await expectLater(
        controller.signIn('a@b.com', 'wrong'),
        throwsA(
          isA<CloudException>().having(
            (e) => e.kind,
            'kind',
            CloudErrorKind.badCredentials,
          ),
        ),
      );
    }
    await expectLater(
      controller.signIn('a@b.com', 'wrong'),
      throwsA(
        isA<CloudException>()
            .having((e) => e.kind, 'kind', CloudErrorKind.rateLimited)
            .having((e) => e.wrongPasswordFirst, 'flag', isTrue)
            .having((e) => e.retryAfterSeconds, 'retryAfter', isNotNull),
      ),
    );
  });

  group('secure token storage', () {
    test('legacy prefs session migrates to secure store', () async {
      final legacy = jsonEncode({
        'userId': 'user-1',
        'email': 'a@b.com',
        'accessToken': 'access',
        'refreshToken': 'refresh',
        'expiresAt':
            DateTime.now().add(const Duration(hours: 1)).toIso8601String(),
      });
      SharedPreferences.setMockInitialValues({'cloudSession': legacy});
      await controller.init();
      expect(controller.isSignedIn, isTrue);
      expect(store.value, legacy);
      final p = await SharedPreferences.getInstance();
      expect(p.getString('cloudSession'), isNull);
    });

    test('secure-storage failure falls back to prefs, sign-in works', () async {
      store.fail = true;
      await controller.signIn('a@b.com', 'password-1');
      expect(controller.isSignedIn, isTrue);
      final p = await SharedPreferences.getInstance();
      expect(p.getString('cloudSession'), isNotNull);
    });
  });

  group('MFA UX', () {
    test('wrong code keeps session and pending factor', () async {
      backend.factors = [const MfaFactor(id: 'factor-1', verified: true)];
      await controller.signIn('a@b.com', 'password-1');
      expect(controller.mfaPending, isTrue);
      backend.wrongCode = true;
      await expectLater(
        controller.verifyMfa('000000'),
        throwsA(
          isA<CloudException>().having(
            (e) => e.kind,
            'kind',
            CloudErrorKind.wrongMfaCode,
          ),
        ),
      );
      expect(controller.isSignedIn, isTrue);
      expect(controller.mfaPending, isTrue);
      backend.wrongCode = false;
      await controller.verifyMfa('123456');
      expect(controller.mfaPending, isFalse);
      expect(controller.mfaEnabled, isTrue);
    });

    test('confirm enrolment refreshes an expired session first', () async {
      await controller.signIn('a@b.com', 'password-1');
      controller.session = expired();
      await controller.confirmMfaEnrolment('factor-new', '123456');
      expect(backend.refreshes, greaterThan(0));
      expect(controller.mfaEnabled, isTrue);
    });

    test('cancel enrolment unenrolls the unverified factor', () async {
      await controller.signIn('a@b.com', 'password-1');
      backend.factors = [const MfaFactor(id: 'factor-new', verified: false)];
      await controller.cancelMfaEnrolment('factor-new');
      expect(backend.unenrolled, contains('factor-new'));
    });

    test('starting enrolment cleans old unverified factors', () async {
      await controller.signIn('a@b.com', 'password-1');
      backend.factors = [const MfaFactor(id: 'stale', verified: false)];
      final f = await controller.startMfaEnrolment();
      expect(f.id, 'factor-new');
      expect(backend.unenrolled, contains('stale'));
    });
  });
}
