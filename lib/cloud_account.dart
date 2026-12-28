import 'package:material_ui/material_ui.dart';

import 'admin_dashboard.dart';
import 'app_state.dart';
import 'cloud_sync.dart';

const _gold = Color(0xFFF2C23A);
const _card = Color(0xFF123524);

/// Online account card on the Account page.
///
/// Three honest states:
/// - unconfigured build (no Supabase keys): "coming soon", no buttons;
/// - configured, signed out: email + password create/sign-in;
/// - signed in: email, sync status, manual sync, sign out, delete
///   online account.
/// Offline play never depends on this card.
class CloudAccountCard extends StatefulWidget {
  const CloudAccountCard({super.key, this.controller});

  /// Injectable for widget tests; defaults to the app singleton.
  final CloudSyncController? controller;

  @override
  State<CloudAccountCard> createState() => _CloudAccountCardState();
}

class _CloudAccountCardState extends State<CloudAccountCard> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _createMode = false;
  bool _busy = false;
  String? _message;

  CloudSyncController get _c =>
      widget.controller ?? CloudSyncController.instance;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  String _errorText(CloudException e) => switch (e.kind) {
    CloudErrorKind.network => tr(
      'ئینتەرنێت نییە. پێشکەوتنەکەت لە ئامێرەکەتدا پارێزراوە و دواتر هاوکات دەبێت.',
      'لا يوجد إنترنت. تقدمك محفوظ على جهازك وسيُزامن لاحقاً.',
      'No internet. Your progress is safe on this device and will sync later.',
    ),
    CloudErrorKind.badCredentials => tr(
      'ئیمەیڵ یان وشەی نهێنی هەڵەیە.',
      'البريد الإلكتروني أو كلمة المرور غير صحيحة.',
      'Email or password is wrong.',
    ),
    CloudErrorKind.emailTaken => tr(
      'ئەم ئیمەیڵە پێشتر هەژماری هەیە؛ بچۆ ژوورەوە.',
      'هذا البريد لديه حساب بالفعل؛ سجّل الدخول.',
      'This email already has an account; sign in instead.',
    ),
    CloudErrorKind.weakPassword => tr(
      'وشەی نهێنییەکە کورتە؛ لانیکەم ٨ پیت بێت.',
      'كلمة المرور قصيرة؛ ٨ أحرف على الأقل.',
      'Password is too short; use at least 8 characters.',
    ),
    CloudErrorKind.needsEmailConfirmation => tr(
      'هەژمارەکەت دروست کرا. ئیمەیڵەکەت بکەرەوە و بەستەری پشتڕاستکردنەوەکە دابگرە، ئینجا بچۆ ژوورەوە.',
      'تم إنشاء حسابك. افتح بريدك واضغط رابط التأكيد، ثم سجّل الدخول.',
      'Account created. Open your email, tap the confirmation link, then sign in.',
    ),
    _ => tr(
      'هەڵەیەک ڕوویدا. دووبارە هەوڵ بدەرەوە.',
      'حدث خطأ. حاول مرة أخرى.',
      'Something went wrong. Please try again.',
    ),
  };

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } on CloudException catch (e) {
      if (mounted) setState(() => _message = _errorText(e));
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _message = _errorText(
                const CloudException(CloudErrorKind.unknown),
              ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _statusText(CloudSyncController c) {
    if (c.status == CloudSyncStatus.syncing) {
      return tr('هاوکات دەکرێت…', 'جارٍ المزامنة…', 'Syncing…');
    }
    if (c.status == CloudSyncStatus.offline || c.hasPendingChanges) {
      return tr(
        'ئۆفلاینە — گۆڕانکارییەکان چاوەڕێن و کاتێک ئینتەرنێت گەڕایەوە هاوکات دەبن.',
        'غير متصل — التغييرات بانتظار المزامنة عند عودة الإنترنت.',
        'Offline — changes are waiting and will sync when internet returns.',
      );
    }
    if (c.status == CloudSyncStatus.error) {
      return tr(
        'هاوکاتکردن سەرکەوتوو نەبوو؛ دووبارە هەوڵ دەدرێتەوە.',
        'لم تنجح المزامنة؛ ستُعاد المحاولة.',
        'Sync did not succeed; it will retry.',
      );
    }
    return tr(
      'هاوکات کراوە ✓ پێشکەوتنەکەت لە هەژمارەکەتدا پارێزراوە.',
      'تمت المزامنة ✓ تقدمك محفوظ في حسابك.',
      'Synced ✓ Your progress is saved to your account.',
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        final c = _c;
        return Card(
          color: _card,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      c.isSignedIn ? Icons.cloud_done : Icons.cloud_outlined,
                      color: _gold,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tr(
                          'هەژماری ئۆنلاین',
                          'الحساب عبر الإنترنت',
                          'Online account',
                        ),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (!c.isConfigured) ...[
                  Text(
                    tr(
                      'هەژماری ئۆنلاین بەم زووانە دێت. ئێستا ئەپەکە ئۆفلاین کار دەکات و پێشکەوتنەکەت لەم ئامێرەدا دەپارێزرێت.',
                      'الحساب عبر الإنترنت قادم قريباً. الآن يعمل التطبيق دون اتصال ويُحفظ تقدمك على هذا الجهاز.',
                      'Online accounts are coming soon. For now the app works offline and your progress is saved on this device.',
                    ),
                    style: const TextStyle(color: Colors.white70),
                  ),
                ] else if (!c.isSignedIn) ...[
                  Text(
                    tr(
                      'بە ئیمەیڵ هەژمار دروست بکە بۆ ئەوەی پێشکەوتنەکەت لە هەموو ئامێرەکانتدا بمێنێتەوە. بێ هەژماریش دەتوانیت ئۆفلاین یاری بکەیت.',
                      'أنشئ حساباً بالبريد الإلكتروني ليبقى تقدمك على كل أجهزتك. ويمكنك اللعب دون اتصال وبدون حساب أيضاً.',
                      'Create an account with your email so your progress follows you on every device. You can also play offline without an account.',
                    ),
                    style: const TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: tr('ئیمەیڵ', 'البريد الإلكتروني', 'Email'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _password,
                    obscureText: true,
                    autofillHints: const [AutofillHints.password],
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: tr('وشەی نهێنی', 'كلمة المرور', 'Password'),
                    ),
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _message!,
                      style: const TextStyle(color: Color(0xFFFFB4A2)),
                    ),
                  ],
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed:
                        _busy
                            ? null
                            : () => _run(
                              () =>
                                  _createMode
                                      ? c.signUp(_email.text, _password.text)
                                      : c.signIn(_email.text, _password.text),
                            ),
                    child: Text(
                      _createMode
                          ? tr(
                            'هەژمار دروست بکە',
                            'إنشاء حساب',
                            'Create account',
                          )
                          : tr('بچۆ ژوورەوە', 'تسجيل الدخول', 'Sign in'),
                    ),
                  ),
                  TextButton(
                    onPressed:
                        _busy
                            ? null
                            : () => setState(() => _createMode = !_createMode),
                    child: Text(
                      _createMode
                          ? tr(
                            'هەژمارت هەیە؟ بچۆ ژوورەوە',
                            'لديك حساب؟ سجّل الدخول',
                            'Already have an account? Sign in',
                          )
                          : tr(
                            'هەژمارت نییە؟ دروست بکە',
                            'ليس لديك حساب؟ أنشئ واحداً',
                            'No account yet? Create one',
                          ),
                    ),
                  ),
                ] else ...[
                  Text(
                    c.session!.email,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _statusText(c),
                    style: const TextStyle(color: Colors.white70),
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _message!,
                      style: const TextStyle(color: Color(0xFFFFB4A2)),
                    ),
                  ],
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed:
                        _busy || c.status == CloudSyncStatus.syncing
                            ? null
                            : () => _run(() async {
                              final ok = await c.syncNow();
                              if (!ok && mounted) {
                                setState(
                                  () =>
                                      _message = tr(
                                        'هاوکات نەکرا؛ ئینتەرنێتەکەت بپشکنە.',
                                        'لم تتم المزامنة؛ تحقق من الإنترنت.',
                                        'Could not sync; check your internet.',
                                      ),
                                );
                              }
                            }),
                    icon: const Icon(Icons.sync),
                    label: Text(
                      tr('ئێستا هاوکات بکە', 'زامن الآن', 'Sync now'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed:
                        _busy
                            ? null
                            : () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder:
                                    (_) => AdminDashboardPage(controller: c),
                              ),
                            ),
                    icon: const Icon(Icons.admin_panel_settings),
                    label: Text(
                      tr(
                        'داشبۆردی بەڕێوەبەر',
                        'لوحة المشرف',
                        'Admin Dashboard',
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _busy ? null : () => _run(c.signOut),
                    child: Text(tr('بچۆ دەرەوە', 'تسجيل الخروج', 'Sign out')),
                  ),
                  TextButton(
                    onPressed:
                        _busy
                            ? null
                            : () async {
                              final ok = await showDialog<bool>(
                                context: context,
                                builder:
                                    (dialogContext) => AlertDialog(
                                      title: Text(
                                        tr(
                                          'هەژمارە ئۆنلاینەکە بسڕیتەوە؟',
                                          'حذف الحساب عبر الإنترنت؟',
                                          'Delete online account?',
                                        ),
                                      ),
                                      content: Text(
                                        tr(
                                          'هەژمارەکەت و پێشکەوتنی سەر سێرڤەر دەسڕێنەوە. پێشکەوتنی ئەم ئامێرە دەمێنێتەوە.',
                                          'سيُحذف حسابك والتقدم المحفوظ على الخادم. يبقى تقدم هذا الجهاز.',
                                          'Your account and the progress saved on the server will be deleted. Progress on this device stays.',
                                        ),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed:
                                              () => Navigator.pop(
                                                dialogContext,
                                                false,
                                              ),
                                          child: Text(tr('نا', 'لا', 'No')),
                                        ),
                                        FilledButton(
                                          onPressed:
                                              () => Navigator.pop(
                                                dialogContext,
                                                true,
                                              ),
                                          child: Text(
                                            tr(
                                              'بەڵێ، بسڕەوە',
                                              'نعم، احذف',
                                              'Yes, delete',
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                              );
                              if (ok == true) {
                                await _run(c.deleteOnlineAccount);
                              }
                            },
                    child: Text(
                      tr(
                        'سڕینەوەی هەژماری ئۆنلاین',
                        'حذف الحساب عبر الإنترنت',
                        'Delete online account',
                      ),
                      style: const TextStyle(color: Color(0xFFFFB4A2)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
