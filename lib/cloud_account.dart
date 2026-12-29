import 'package:flutter/services.dart';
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
  final _mfaCode = TextEditingController();
  bool _createMode = false;
  bool _busy = false;
  String? _message;

  CloudSyncController get _c =>
      widget.controller ?? CloudSyncController.instance;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _mfaCode.dispose();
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
    CloudErrorKind.rateLimited => tr(
      '${e.wrongPasswordFirst ? 'ئیمەیڵ یان وشەی نهێنی هەڵەیە. ' : ''}هەوڵی زۆر درا. بۆ پاراستنی هەژمارەکەت ${(((e.retryAfterSeconds ?? int.tryParse(e.message) ?? 300)) / 60).ceil()} خولەک چاوەڕێ بکە، ئینجا دووبارە هەوڵ بدەرەوە.',
      '${e.wrongPasswordFirst ? 'البريد الإلكتروني أو كلمة المرور غير صحيحة. ' : ''}محاولات كثيرة. لحماية حسابك انتظر ${(((e.retryAfterSeconds ?? int.tryParse(e.message) ?? 300)) / 60).ceil()} دقائق ثم حاول مجدداً.',
      '${e.wrongPasswordFirst ? 'Email or password is wrong. ' : ''}Too many attempts. To protect your account, wait ${(((e.retryAfterSeconds ?? int.tryParse(e.message) ?? 300)) / 60).ceil()} minutes, then try again.',
    ),
    CloudErrorKind.wrongMfaCode => tr(
      'کۆدەکە هەڵەیە. کۆدی ٦ ژمارەیی نوێی ئەپڵیکەیشنی پشتڕاستکردنەوەکەت بنووسە.',
      'الرمز غير صحيح. أدخل الرمز الجديد المكوّن من ٦ أرقام من تطبيق المصادقة.',
      'That code is wrong. Enter the current 6-digit code from your authenticator app.',
    ),
    CloudErrorKind.sessionExpired => tr(
      'دانیشتنەکەت بەسەرچووە و چوویتە دەرەوە. دووبارە بچۆ ژوورەوە؛ پێشکەوتنەکەت لەم ئامێرەدا پارێزراوە.',
      'انتهت جلستك وتم تسجيل خروجك. سجّل الدخول مجدداً؛ تقدمك محفوظ على هذا الجهاز.',
      'Your session expired and you were signed out. Sign in again; your progress is safe on this device.',
    ),
    CloudErrorKind.mfaRequired => tr(
      'بۆ ئەم کارە سەرەتا کۆدی دوو هەنگاوەکەت پشتڕاست بکە، ئینجا دووبارە هەوڵ بدەرەوە.',
      'لهذا الإجراء أكّد أولاً رمز التحقق بخطوتين، ثم حاول مجدداً.',
      'For this action, first verify your two-step code, then try again.',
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

  Future<void> _twoFactor(CloudSyncController c) async {
    await c.refreshMfaState();
    if (!mounted) return;
    if (c.mfaEnabled) {
      final ok = await showDialog<bool>(
        context: context,
        builder:
            (d) => AlertDialog(
              title: Text(
                tr(
                  'دوو هەنگاو بکوژێنیتەوە؟',
                  'إيقاف التحقق بخطوتين؟',
                  'Turn off two-step?',
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(d, false),
                  child: Text(tr('نا', 'لا', 'No')),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(d, true),
                  child: Text(tr('بەڵێ', 'نعم', 'Yes')),
                ),
              ],
            ),
      );
      if (ok == true) await _run(c.disableMfa);
      return;
    }
    MfaFactor? factor;
    await _run(() async => factor = await c.startMfaEnrolment());
    if (!mounted || factor == null) return;
    final code = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (d) => AlertDialog(
            title: Text(
              tr('دوو هەنگاو (MFA)', 'التحقق بخطوتين (MFA)', 'Two-step (MFA)'),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  tr(
                    'ئەم کلییە نهێنییە لە ئەپڵیکەیشنی پشتڕاستکردنەوە (وەک Google Authenticator) بنووسە، ئینجا کۆدی ٦ ژمارەیی لێرە بنووسە:',
                    'أدخل هذا المفتاح السري في تطبيق المصادقة (مثل Google Authenticator)، ثم أدخل الرمز المكوّن من ٦ أرقام هنا:',
                    'Enter this secret key in an authenticator app (like Google Authenticator), then enter the 6-digit code here:',
                  ),
                ),
                const SizedBox(height: 8),
                SelectableText(
                  factor!.secret ?? '',
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: code,
                  keyboardType: TextInputType.number,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: tr('کۆد', 'الرمز', 'Code'),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: Text(tr('نا', 'لا', 'No')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(d, true),
                child: Text(tr('چالاک بکە', 'تفعيل', 'Turn on')),
              ),
            ],
          ),
    );
    if (ok == true) {
      await _run(() => c.confirmMfaEnrolment(factor!.id, code.text));
    } else {
      // Cancelled: remove the unverified factor from the server.
      await c.cancelMfaEnrolment(factor!.id);
    }
    code.dispose();
  }

  Future<void> _exportBackup(CloudSyncController c) async {
    await Clipboard.setData(ClipboardData(text: c.exportBackupJson()));
    if (mounted) {
      setState(
        () =>
            _message = tr(
              'باکئەپەکە کۆپی کرا ✓ لە شوێنێکی پارێزراو دایبنێ.',
              'تم نسخ النسخة الاحتياطية ✓ احفظها في مكان آمن.',
              'Backup copied ✓ Keep it somewhere safe.',
            ),
      );
    }
  }

  Future<void> _importBackup(CloudSyncController c) async {
    final text = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (d) => AlertDialog(
            title: Text(
              tr('باکئەپ بگەڕێنەوە', 'استعادة نسخة', 'Restore backup'),
            ),
            content: TextField(
              controller: text,
              maxLines: 5,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: tr(
                  'باکئەپەکە لێرە دابنێ',
                  'الصق النسخة هنا',
                  'Paste backup here',
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: Text(tr('نا', 'لا', 'No')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(d, true),
                child: Text(tr('بگەڕێنەوە', 'استعادة', 'Restore')),
              ),
            ],
          ),
    );
    if (ok == true) {
      try {
        c.importBackupJson(text.text);
        if (mounted) {
          setState(
            () =>
                _message = tr(
                  'باکئەپەکە گەڕایەوە ✓',
                  'تمت الاستعادة ✓',
                  'Backup restored ✓',
                ),
          );
        }
      } catch (_) {
        if (mounted) {
          setState(
            () =>
                _message = tr(
                  'ئەم باکئەپە دروست نییە.',
                  'هذه النسخة غير صالحة.',
                  'This backup is not valid.',
                ),
          );
        }
      }
    }
    text.dispose();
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
                  if (c.sessionExpired) ...[
                    Text(
                      tr(
                        'دانیشتنەکەت بەسەرچووە و چوویتە دەرەوە. دووبارە بچۆ ژوورەوە؛ پێشکەوتنەکەت لەم ئامێرەدا پارێزراوە.',
                        'انتهت جلستك وتم تسجيل خروجك. سجّل الدخول مجدداً؛ تقدمك محفوظ على هذا الجهاز.',
                        'Your session expired and you were signed out. Sign in again; your progress is safe on this device.',
                      ),
                      style: const TextStyle(color: Color(0xFFFFB4A2)),
                    ),
                    const SizedBox(height: 10),
                  ],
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
                  if (c.mfaPending) ...[
                    const SizedBox(height: 12),
                    Text(
                      tr(
                        'کۆدی ٦ ژمارەیی ئەپڵیکەیشنی پشتڕاستکردنەوەکەت بنووسە (دوو هەنگاو).',
                        'أدخل الرمز المكوّن من ٦ أرقام من تطبيق المصادقة (خطوتان).',
                        'Enter the 6-digit code from your authenticator app (two-step).',
                      ),
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _mfaCode,
                      keyboardType: TextInputType.number,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: tr('کۆد', 'الرمز', 'Code'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed:
                          _busy
                              ? null
                              : () => _run(() => c.verifyMfa(_mfaCode.text)),
                      child: Text(tr('پشتڕاست بکە', 'تأكيد', 'Verify')),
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

                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _twoFactor(c),
                    icon: const Icon(Icons.verified_user),
                    label: Text(
                      c.mfaEnabled
                          ? tr(
                            'دوو هەنگاو چالاکە ✓ — کوژاندنەوە',
                            'التحقق بخطوتين مفعّل ✓ — إيقاف',
                            'Two-step is on ✓ — turn off',
                          )
                          : tr(
                            'دوو هەنگاو چالاک بکە (MFA)',
                            'تفعيل التحقق بخطوتين (MFA)',
                            'Turn on two-step (MFA)',
                          ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _busy ? null : () => _exportBackup(c),
                          icon: const Icon(Icons.backup),
                          label: Text(
                            tr('باکئەپ هەڵبگرە', 'حفظ نسخة', 'Save backup'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _busy ? null : () => _importBackup(c),
                          icon: const Icon(Icons.restore),
                          label: Text(
                            tr(
                              'باکئەپ بگەڕێنەوە',
                              'استعادة نسخة',
                              'Restore backup',
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  TextButton(
                    onPressed:
                        _busy
                            ? null
                            : () async {
                              var alsoLocal = true;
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
                                      content: StatefulBuilder(
                                        builder:
                                            (context, setLocal) => Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  tr(
                                                    'هەژمارەکەت و پێشکەوتنی سەر سێرڤەر دەسڕێنەوە و دەچیتە دەرەوە.',
                                                    'سيُحذف حسابك والتقدم على الخادم وسيتم تسجيل خروجك.',
                                                    'Your account and server progress will be deleted and you will be signed out.',
                                                  ),
                                                ),
                                                CheckboxListTile(
                                                  value: alsoLocal,
                                                  onChanged:
                                                      (v) => setLocal(
                                                        () =>
                                                            alsoLocal =
                                                                v ?? true,
                                                      ),
                                                  title: Text(
                                                    tr(
                                                      'پێشکەوتن و داتای ئەم ئامێرەش بسڕەوە',
                                                      'احذف أيضاً تقدم وبيانات هذا الجهاز',
                                                      'Also delete progress and data on this device',
                                                    ),
                                                  ),
                                                ),
                                              ],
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
                                await _run(() async {
                                  await c.deleteOnlineAccount();
                                  if (alsoLocal) {
                                    await AppStore.instance
                                        .deleteLocalAccount();
                                  }
                                });
                              }
                            },
                    child: Text(
                      tr(
                        'سڕینەوەی هەژمار و داتا',
                        'حذف الحساب والبيانات',
                        'Delete account and data',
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
