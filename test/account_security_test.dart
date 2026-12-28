import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/account.dart';
import 'package:geshti_kurdistan/app_state.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Offline play needs no account; the optional online account card
/// must be honest in an unconfigured build (coming soon, no fake
/// sign-in), the security card must say so, and local deletion stays.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('account page shows honest security card and delete', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'lang': 'en'});
    final store = AppStore.instance;
    await store.reload();
    store.lang = AppLang.en;

    await tester.pumpWidget(const MaterialApp(home: AccountPage()));
    await tester.pump();

    // The security card is below the fold in the ListView; scroll to it.
    await tester.scrollUntilVisible(
      find.text('Account security'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Account security'), findsOneWidget);
    expect(
      find.textContaining('play without an online account'),
      findsOneWidget,
    );
    expect(find.textContaining('no bank card or payment'), findsOneWidget);
    expect(
      find.textContaining('only your email and progress sync'),
      findsOneWidget,
    );
    // No fake controls for features this offline app does not have.
    expect(find.text('Change password'), findsNothing);
    expect(find.text('Sign out other devices'), findsNothing);
    expect(find.text('Forgot your password?'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Delete account'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Delete account'), findsOneWidget);
    store.lang = AppLang.ku;
  });
}
