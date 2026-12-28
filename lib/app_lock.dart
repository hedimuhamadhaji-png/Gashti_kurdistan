import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

import 'app_state.dart';

/// Fingerprint / face app-lock for the local profile.
///
/// The phone's own system does the check: this app never sees or
/// stores any fingerprint or face data, it only receives yes/no.
/// PIN/pattern/passcode fallback stays allowed (biometricOnly is
/// false) so the player can never be locked out of their own game
/// by a wet finger or a changed face. This locks the app on this
/// device only; the website account keeps its password + two-step
/// protection.
abstract class BiometricService {
  /// True when the device can authenticate (biometrics enrolled, or
  /// at least a device PIN/pattern/passcode to fall back to).
  Future<bool> canAuthenticate();

  /// True when fingerprint/face hardware exists AND something is
  /// enrolled, so the toggle can be described honestly.
  Future<bool> hasEnrolledBiometrics();

  Future<bool> authenticate(String reason);
}

class LocalAuthBiometricService implements BiometricService {
  final LocalAuthentication _auth = LocalAuthentication();

  @override
  Future<bool> canAuthenticate() async {
    try {
      return await _auth.canCheckBiometrics || await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> hasEnrolledBiometrics() async {
    try {
      if (!await _auth.canCheckBiometrics) return false;
      final enrolled = await _auth.getAvailableBiometrics();
      return enrolled.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }
}

/// The service the app uses; tests swap in a fake.
BiometricService biometricService = LocalAuthBiometricService();

String _lockReason() => tr(
  'بۆ کردنەوەی گەشتی کوردستان پەنجەمۆر یان ڕووخسارەکەت بەکار بهێنە',
  'استخدم بصمتك أو وجهك لفتح رحلة كردستان',
  'Use your fingerprint or face to open Kurd Journey',
);

/// Wraps the whole app: when the player turned the app-lock on, the
/// game stays behind a lock screen at start and whenever the app
/// comes back from the background, until the system check passes.
class AppLockGate extends StatefulWidget {
  const AppLockGate({super.key, required this.child});
  final Widget child;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate>
    with WidgetsBindingObserver {
  bool _locked = AppStore.instance.appLockEnabled;
  bool _authenticating = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppStore.instance.addListener(_onStoreChanged);
    if (_locked) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppStore.instance.removeListener(_onStoreChanged);
    super.dispose();
  }

  void _onStoreChanged() {
    // Turning the lock off in Account (after a successful check)
    // opens the gate at once; turning it on does not lock the
    // current session, only the next start/background return.
    if (!AppStore.instance.appLockEnabled && _locked && mounted) {
      setState(() => _locked = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused &&
        AppStore.instance.appLockEnabled &&
        !_authenticating) {
      _locked = true;
      _failed = false;
    }
    if (state == AppLifecycleState.resumed && _locked && !_authenticating) {
      _unlock();
    }
  }

  Future<void> _unlock() async {
    if (_authenticating || !mounted) return;
    _authenticating = true;
    final ok = await biometricService.authenticate(_lockReason());
    _authenticating = false;
    if (!mounted) return;
    setState(() {
      _locked = !ok;
      _failed = !ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_locked) return widget.child;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.fingerprint,
                  size: 84,
                  color: Color(0xFFF2C23A),
                ),
                const SizedBox(height: 16),
                Text(
                  tr(
                    'گەشتی کوردستان قفڵ کراوە',
                    'رحلة كردستان مقفلة',
                    'Kurd Journey is locked',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _failed
                      ? tr(
                        'نەکرایەوە. دووبارە هەوڵ بدە، یان ژمارەی نهێنی ئامێرەکەت بەکار بهێنە.',
                        'لم يُفتح. حاول مجدداً، أو استخدم رمز جهازك.',
                        'Not opened. Try again, or use your device PIN.',
                      )
                      : tr(
                        'بە پەنجەمۆر یان ڕووخسارەکەت بیکەرەوە.',
                        'افتحه ببصمتك أو وجهك.',
                        'Open it with your fingerprint or face.',
                      ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _authenticating ? null : _unlock,
                  icon: const Icon(Icons.lock_open),
                  label: Text(tr('بیکەرەوە', 'افتح', 'Unlock')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Account-page toggle for the app-lock. Enabling and disabling
/// both require a successful system check first. When the device
/// cannot authenticate at all, the tile says so honestly instead
/// of offering a switch that would do nothing.
class AppLockTile extends StatefulWidget {
  const AppLockTile({super.key});

  @override
  State<AppLockTile> createState() => _AppLockTileState();
}

class _AppLockTileState extends State<AppLockTile> {
  bool? _canAuthenticate;
  bool? _hasBiometrics;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final can = await biometricService.canAuthenticate();
    final bio = can ? await biometricService.hasEnrolledBiometrics() : false;
    if (!mounted) return;
    setState(() {
      _canAuthenticate = can;
      _hasBiometrics = bio;
    });
  }

  Future<void> _toggle(bool wantOn) async {
    setState(() => _busy = true);
    final ok = await biometricService.authenticate(_lockReason());
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'نەکرایەوە، گۆڕانکارییەکە نەکرا',
              'لم يُفتح، لم يتغير شيء',
              'Not opened, nothing was changed',
            ),
          ),
        ),
      );
      return;
    }
    AppStore.instance.setAppLockEnabled(wantOn);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          wantOn
              ? tr(
                'قفڵی پەنجەمۆر/ڕووخسار چالاک کرا ✓',
                'فُعّل قفل البصمة/الوجه ✓',
                'Fingerprint/face lock is on ✓',
              )
              : tr(
                'قفڵی پەنجەمۆر/ڕووخسار کوژایەوە',
                'أُوقف قفل البصمة/الوجه',
                'Fingerprint/face lock is off',
              ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStore.instance;
    final can = _canAuthenticate;
    return Card(
      color: const Color(0xFF123524),
      child: SwitchListTile(
        secondary: const Icon(Icons.fingerprint, color: Color(0xFFF2C23A)),
        title: Text(
          tr(
            'قفڵی پەنجەمۆر / ڕووخسار',
            'قفل البصمة / الوجه',
            'Fingerprint / face lock',
          ),
          style: const TextStyle(color: Colors.white),
        ),
        subtitle: Text(
          can == null
              ? tr('…', '…', '…')
              : !can
              ? tr(
                'ئەم ئامێرە پەنجەمۆر/ڕووخساری نییە یان هیچ قفڵێکی ئامێری نییە، بۆیە ئەم قفڵە لێرە کار ناکات.',
                'هذا الجهاز ليس فيه بصمة/وجه ولا قفل جهاز، فهذا القفل لا يعمل هنا.',
                'This device has no fingerprint/face and no device lock, so this lock cannot work here.',
              )
              : _hasBiometrics == true
              ? tr(
                'کاتێک ئەپەکە دەکەیتەوە، بە پەنجەمۆر یان ڕووخسارەکەت دەکرێتەوە. زانیاری پەنجەمۆرەکەت لە ئامێرەکەتدا دەمێنێتەوە و بۆ ئێمە نانێردرێت.',
                'عند فتح التطبيق سيُفتح ببصمتك أو وجهك. بيانات بصمتك تبقى في جهازك ولا تُرسل إلينا.',
                'When you open the app it unlocks with your fingerprint or face. Your fingerprint data stays on your device and is never sent to us.',
              )
              : tr(
                'پەنجەمۆر/ڕووخسار لەم ئامێرەدا دانەنراوە؛ قفڵەکە بە ژمارەی نهێنی ئامێرەکەت دەکرێتەوە.',
                'البصمة/الوجه غير مضبوطة في هذا الجهاز؛ سيُفتح القفل برمز جهازك.',
                'No fingerprint/face is set up on this device; the lock will open with your device PIN.',
              ),
          style: const TextStyle(color: Colors.white70),
        ),
        value: s.appLockEnabled,
        onChanged: (can == true && !_busy) ? _toggle : null,
      ),
    );
  }
}
