import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/app_state.dart';
import 'package:geshti_kurdistan/cloud_account.dart';
import 'package:geshti_kurdistan/cloud_sync.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// In-memory session store: widget tests run in a fake-async zone
/// where the real secure-storage platform channel never answers.
class MemorySessionStore implements SessionStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String v) async => value = v;
  @override
  Future<void> delete() async => value = null;
}

/// Fake backend: no network in tests.
class FakeBackend implements CloudBackend {
  FakeBackend({this.configured = true});

  final bool configured;
  Map<String, dynamic>? serverData;
  bool failNetwork = false;
  int pushes = 0;
  bool deleted = false;

  CloudSession _session(String email) => CloudSession(
    userId: 'user-1',
    email: email,
    accessToken: 'access',
    refreshToken: 'refresh',
    expiresAt: DateTime.now().add(const Duration(hours: 1)),
  );

  void _maybeFail() {
    if (failNetwork) {
      throw const CloudException(CloudErrorKind.network);
    }
  }

  @override
  bool get isConfigured => configured;

  @override
  Future<CloudSession> signUp(String email, String password) async {
    _maybeFail();
    return _session(email);
  }

  @override
  Future<CloudSession> signIn(String email, String password) async {
    _maybeFail();
    if (password == 'wrong-password') {
      throw const CloudException(CloudErrorKind.badCredentials);
    }
    return _session(email);
  }

  @override
  Future<CloudSession> refresh(CloudSession session) async =>
      _session(session.email);

  @override
  Future<void> signOut(CloudSession session) async {}

  @override
  Future<Map<String, dynamic>?> fetchProgress(CloudSession session) async {
    _maybeFail();
    return serverData;
  }

  @override
  Future<void> pushProgress(
    CloudSession session,
    Map<String, dynamic> data,
  ) async {
    _maybeFail();
    pushes++;
    serverData = Map<String, dynamic>.from(data);
  }

  @override
  Future<void> deleteAccount(CloudSession session) async {
    deleted = true;
    serverData = null;
  }

  @override
  Future<List<MfaFactor>> listMfaFactors(CloudSession session) async => [];
  @override
  Future<MfaFactor> enrollTotp(CloudSession session) =>
      throw const CloudException(CloudErrorKind.unknown);
  @override
  Future<CloudSession> verifyTotp(
    CloudSession session,
    String factorId,
    String code,
  ) => throw const CloudException(CloudErrorKind.unknown);
  @override
  Future<void> unenrollTotp(CloudSession session, String factorId) async {}

  /// Canned RPC answers for the admin dashboard tests.
  Map<String, dynamic> rpcAnswers = {};

  @override
  Future<dynamic> rpc(
    CloudSession session,
    String name, [
    Map<String, dynamic> params = const {},
  ]) async {
    _maybeFail();
    return rpcAnswers[name];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('mergeProgress never loses progress', () {
    test('counters take max, sets union, maps take max per key', () {
      final merged = mergeProgress(
        {
          'coins': 50,
          'hints': 1,
          'quizBest': 9,
          'completedLevels': [1, 2],
          'checkinDays': ['2026-12-28'],
          'stageDone': {'quiz': 1},
          'wordLevel': 2,
          'wordPos': 3,
          'playerName': '',
          'playerCity': 'هەولێر',
        },
        {
          'coins': 120,
          'hints': 5,
          'quizBest': 4,
          'completedLevels': [2, 3],
          'checkinDays': ['2026-12-27'],
          'stageDone': {'quiz': 0, 'word': 2},
          'wordLevel': 1,
          'wordPos': 9,
          'playerName': 'هێدی',
          'playerCity': 'سلێمانی',
        },
      );
      expect(merged['coins'], 120);
      expect(merged['hints'], 5);
      expect(merged['quizBest'], 9);
      expect(merged['completedLevels'], [1, 2, 3]);
      expect(merged['checkinDays'], ['2026-12-27', '2026-12-28']);
      expect(merged['stageDone'], {'quiz': 1, 'word': 2});
      // Further word position wins (level 2 > level 1).
      expect(merged['wordLevel'], 2);
      expect(merged['wordPos'], 3);
      // Empty local name fills from server; set local city wins.
      expect(merged['playerName'], 'هێدی');
      expect(merged['playerCity'], 'هەولێر');
    });

    test('null remote returns local unchanged', () {
      expect(mergeProgress({'coins': 7}, null)['coins'], 7);
    });
  });

  group('controller offline queue', () {
    late FakeBackend backend;
    late Map<String, dynamic> local;
    late CloudSyncController controller;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      backend = FakeBackend();
      local = {
        'coins': 10,
        'completedLevels': [1],
      };
      controller = CloudSyncController(
        backend: backend,
        sessionStore: MemorySessionStore(),
        readLocal: () => Map<String, dynamic>.from(local),
        applyLocal: (data) => local = Map<String, dynamic>.from(data),
      );
    });

    tearDown(() => controller.dispose());

    test('sign-in pulls, merges and pushes', () async {
      backend.serverData = {
        'coins': 99,
        'completedLevels': [2],
      };
      await controller.signIn('a@b.com', 'password-1');
      expect(controller.isSignedIn, isTrue);
      expect(local['coins'], 99);
      expect(local['completedLevels'], [1, 2]);
      expect(backend.serverData?['coins'], 99);
      expect(controller.status, CloudSyncStatus.synced);
      expect(controller.hasPendingChanges, isFalse);
    });

    test('offline change stays queued, syncs on reconnect', () async {
      await controller.signIn('a@b.com', 'password-1');
      backend.failNetwork = true;
      local['coins'] = 42;
      controller.markDirty();
      // Let the persisted dirty flag land.
      await Future<void>.delayed(Duration.zero);
      expect(controller.hasPendingChanges, isTrue);
      expect(await controller.syncNow(), isFalse);
      expect(controller.status, CloudSyncStatus.offline);
      expect(controller.hasPendingChanges, isTrue);
      // Local progress untouched while offline.
      expect(local['coins'], 42);

      backend.failNetwork = false;
      expect(await controller.syncNow(), isTrue);
      expect(controller.hasPendingChanges, isFalse);
      expect(backend.serverData?['coins'], 42);
    });

    test('unconfigured controller is a no-op', () async {
      final offline = CloudSyncController(
        backend: FakeBackend(configured: false),
        sessionStore: MemorySessionStore(),
        readLocal: () => {},
        applyLocal: (_) {},
      );
      addTearDown(offline.dispose);
      await offline.init();
      offline.markDirty();
      expect(offline.isConfigured, isFalse);
      expect(offline.isSignedIn, isFalse);
      expect(await offline.syncNow(), isFalse);
    });

    test('delete online account clears session, keeps local', () async {
      await controller.signIn('a@b.com', 'password-1');
      await controller.deleteOnlineAccount();
      expect(backend.deleted, isTrue);
      expect(controller.isSignedIn, isFalse);
      expect(local['coins'], 10);
    });
  });

  group('account card states', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({'lang': 'en'});
      await AppStore.instance.reload();
      AppStore.instance.lang = AppLang.en;
    });

    Future<void> pumpCard(
      WidgetTester tester,
      CloudSyncController controller,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: CloudAccountCard(controller: controller)),
        ),
      );
      await tester.pump();
    }

    testWidgets('unconfigured: coming soon, no fake buttons', (tester) async {
      final controller = CloudSyncController(
        backend: FakeBackend(configured: false),
        sessionStore: MemorySessionStore(),
        readLocal: () => {},
        applyLocal: (_) {},
      );
      addTearDown(controller.dispose);
      await pumpCard(tester, controller);
      expect(find.textContaining('coming soon'), findsOneWidget);
      expect(find.text('Sign in'), findsNothing);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('signed out: email/password sign-in shown', (tester) async {
      final controller = CloudSyncController(
        backend: FakeBackend(),
        sessionStore: MemorySessionStore(),
        readLocal: () => {},
        applyLocal: (_) {},
      );
      addTearDown(controller.dispose);
      await pumpCard(tester, controller);
      expect(find.byType(TextField), findsNWidgets(2));
      expect(find.text('Sign in'), findsOneWidget);
    });

    testWidgets('signed in: email, sync status, sync/sign-out', (tester) async {
      var local = <String, dynamic>{'coins': 5};
      final controller = CloudSyncController(
        backend: FakeBackend(),
        sessionStore: MemorySessionStore(),
        readLocal: () => local,
        applyLocal: (data) => local = data,
      );
      addTearDown(controller.dispose);
      await controller.signIn('hedi@example.com', 'password-1');
      await pumpCard(tester, controller);
      expect(find.text('hedi@example.com'), findsOneWidget);
      expect(find.textContaining('Synced'), findsOneWidget);
      expect(find.text('Sync now'), findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);
      expect(find.text('Delete account and data'), findsOneWidget);
    });
  });
}
