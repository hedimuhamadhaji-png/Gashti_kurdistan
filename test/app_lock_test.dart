import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/app_lock.dart';
import 'package:geshti_kurdistan/app_state.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeBiometrics implements BiometricService {
  FakeBiometrics({
    this.can = true,
    this.enrolled = true,
    this.authResult = true,
  });
  bool can;
  bool enrolled;
  bool authResult;
  int authCalls = 0;

  @override
  Future<bool> canAuthenticate() async => can;

  @override
  Future<bool> hasEnrolledBiometrics() async => enrolled;

  @override
  Future<bool> authenticate(String reason) async {
    authCalls++;
    return authResult;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = AppStore.instance;
  late FakeBiometrics fake;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'lang': 'en'});
    await store.reload();
    store.lang = AppLang.en;
    store.appLockEnabled = false;
    fake = FakeBiometrics();
    biometricService = fake;
  });

  tearDown(() {
    store.appLockEnabled = false;
    store.lang = AppLang.ku;
  });

  test('app-lock choice persists across reload', () async {
    store.setAppLockEnabled(true);
    await store.flush();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('appLockEnabled'), isTrue);
    await store.reload();
    expect(store.appLockEnabled, isTrue);
  });

  test('deleting the local account turns the lock off', () async {
    store.setAppLockEnabled(true);
    await store.flush();
    await store.deleteLocalAccount();
    expect(store.appLockEnabled, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('appLockEnabled'), isNull);
  });

  testWidgets('gate is open when the lock is off', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: AppLockGate(child: Text('game'))),
    );
    await tester.pump();
    expect(find.text('game'), findsOneWidget);
    expect(fake.authCalls, 0);
  });

  testWidgets('gate locks at start and opens after a good check', (
    tester,
  ) async {
    store.appLockEnabled = true;
    fake.authResult = false;
    await tester.pumpWidget(
      const MaterialApp(home: AppLockGate(child: Text('game'))),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Kurd Journey is locked'), findsOneWidget);
    expect(find.text('game'), findsNothing);
    expect(fake.authCalls, 1);

    fake.authResult = true;
    await tester.tap(find.text('Unlock'));
    await tester.pump();
    await tester.pump();
    expect(find.text('game'), findsOneWidget);
  });

  testWidgets('tile enables only after a successful check', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: AppLockTile())),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Fingerprint / face lock'), findsOneWidget);

    fake.authResult = false;
    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tester.pump();
    expect(store.appLockEnabled, isFalse);

    fake.authResult = true;
    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tester.pump();
    expect(store.appLockEnabled, isTrue);
  });


  testWidgets('tile is honest and disabled when device cannot check', (
    tester,
  ) async {
    fake.can = false;
    fake.enrolled = false;
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: AppLockTile())),
    );
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('cannot work here'), findsOneWidget);
    final tile = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
    expect(tile.onChanged, isNull);
  });

}
