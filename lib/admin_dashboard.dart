import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'cloud_sync.dart';

const _gold = Color(0xFFF2C23A);
const _card = Color(0xFF123524);

/// Owner Admin Dashboard (in-app).
///
/// Security is enforced on the server, not here: the Supabase RPCs
/// (is_admin / claim_admin / admin_stats / admin_users /
/// admin_delete_progress) check the admins table for every call, and
/// the tables themselves have RLS on with no player policies. This
/// page only shows what the server returns. The one-time claim code
/// works only while no admin exists yet, so after HeDi claims it,
/// nobody else can become admin from the app.
///
/// Honest limits: revenue is 0 pounds (ads are test-mode, nothing earned
/// yet); the dashboard can delete a player's saved progress row but
/// not their auth account (players delete their own account in-app;
/// full removal is a Supabase dashboard job).
class AdminStats {
  const AdminStats({
    required this.totalUsers,
    required this.progressRows,
    required this.admins,
  });

  final int totalUsers;
  final int progressRows;
  final int admins;

  static AdminStats? parse(dynamic json) {
    if (json is! Map) return null;
    int v(String k) => (json[k] as num?)?.toInt() ?? 0;
    return AdminStats(
      totalUsers: v('total_users'),
      progressRows: v('progress_rows'),
      admins: v('admins'),
    );
  }
}

class AdminUserRow {
  const AdminUserRow({
    required this.userId,
    required this.email,
    required this.createdAt,
    required this.lastSignInAt,
    required this.hasProgress,
  });

  final String userId;
  final String email;
  final DateTime? createdAt;
  final DateTime? lastSignInAt;
  final bool hasProgress;

  static List<AdminUserRow> parseList(dynamic json) {
    if (json is! List) return const [];
    return [
      for (final row in json)
        if (row is Map)
          AdminUserRow(
            userId: '${row['user_id'] ?? ''}',
            email: '${row['email'] ?? ''}',
            createdAt: DateTime.tryParse('${row['created_at'] ?? ''}'),
            lastSignInAt: DateTime.tryParse('${row['last_sign_in_at'] ?? ''}'),
            hasProgress: row['has_progress'] == true,
          ),
    ];
  }
}

String _date(DateTime? d) {
  if (d == null) return '—';
  final l = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${l.year}-${two(l.month)}-${two(l.day)}';
}

class AdminDashboardPage extends StatefulWidget {
  const AdminDashboardPage({super.key, this.controller});

  /// Injectable for widget tests; defaults to the app singleton.
  final CloudSyncController? controller;

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

enum _Phase { loading, claim, dashboard, error }

class _AdminDashboardPageState extends State<AdminDashboardPage> {
  final _code = TextEditingController();
  _Phase _phase = _Phase.loading;
  bool _busy = false;
  String? _message;
  AdminStats? _stats;
  List<AdminUserRow> _users = const [];

  CloudSyncController get _c =>
      widget.controller ?? CloudSyncController.instance;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _phase = _Phase.loading;
      _message = null;
    });
    try {
      final admin = await _c.rpc('is_admin');
      if (admin == true) {
        await _loadDashboard();
      } else if (mounted) {
        // Not admin (yet). The claim form is shown; the server only
        // accepts the one-time code while no admin exists, so this
        // is harmless for ordinary players.
        setState(() => _phase = _Phase.claim);
      }
    } on CloudException catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.error;
        _message =
            e.kind == CloudErrorKind.mfaRequired
                ? tr(
                  'بۆ داشبۆردەکە سەرەتا کۆدی دوو هەنگاوەکەت پشتڕاست بکە (لە بەشی هەژمار)، ئینجا دووبارە هەوڵ بدەرەوە.',
                  'للوحة أكّد أولاً رمز التحقق بخطوتين (في قسم الحساب)، ثم حاول مجدداً.',
                  'For the dashboard, first verify your two-step code (in the Account section), then try again.',
                )
                : e.kind == CloudErrorKind.sessionExpired
                ? tr(
                  'دانیشتنەکەت بەسەرچووە و چوویتە دەرەوە. دووبارە بچۆ ژوورەوە.',
                  'انتهت جلستك وتم تسجيل خروجك. سجّل الدخول مجدداً.',
                  'Your session expired and you were signed out. Sign in again.',
                )
                : null;
      });
    } catch (_) {
      if (mounted) setState(() => _phase = _Phase.error);
    }
  }

  Future<void> _loadDashboard() async {
    final stats = AdminStats.parse(await _c.rpc('admin_stats'));
    final users = AdminUserRow.parseList(await _c.rpc('admin_users'));
    if (!mounted) return;
    setState(() {
      _stats = stats;
      _users = users;
      _phase = _Phase.dashboard;
    });
  }

  Future<void> _claim() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final ok = await _c.rpc('claim_admin', {'p_code': _code.text.trim()});
      if (ok == true) {
        _code.clear();
        await _loadDashboard();
      } else if (mounted) {
        setState(
          () =>
              _message = tr(
                'کۆدەکە هەڵەیە، یان بەڕێوەبەر پێشتر هەیە.',
                'الرمز غير صحيح، أو يوجد مشرف بالفعل.',
                'The code is wrong, or an admin already exists.',
              ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _message = tr(
                'هەڵەیەک ڕوویدا؛ ئینتەرنێتەکەت بپشکنە و دووبارە هەوڵ بدەرەوە.',
                'حدث خطأ؛ تحقق من الإنترنت وحاول مرة أخرى.',
                'Something went wrong; check your internet and try again.',
              ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteProgress(AdminUserRow user) async {
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: Text(
              tr(
                'پێشکەوتنی ئەم یاریزانە بسڕیتەوە؟',
                'حذف تقدم هذا اللاعب؟',
                "Delete this player's progress?",
              ),
            ),
            content: Text(
              tr(
                '${user.email}\nپێشکەوتنی سەر سێرڤەر دەسڕێتەوە؛ هەژمارەکەی دەمێنێتەوە.',
                '${user.email}\nسيُحذف التقدم المحفوظ على الخادم؛ يبقى الحساب.',
                '${user.email}\nTheir saved progress on the server will be deleted; their account stays.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(tr('نا', 'لا', 'No')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(tr('بەڵێ، بسڕەوە', 'نعم، احذف', 'Yes, delete')),
              ),
            ],
          ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await _c.rpc('admin_delete_progress', {'p_user': user.userId});
      await _loadDashboard();
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _message = tr(
                'نەسڕایەوە؛ دووبارە هەوڵ بدەرەوە.',
                'لم يُحذف؛ حاول مرة أخرى.',
                'Could not delete; try again.',
              ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _statCard(String label, String value, IconData icon) {
    return Expanded(
      child: Card(
        color: _card,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Icon(icon, color: _gold),
              const SizedBox(height: 6),
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('داشبۆردی بەڕێوەبەر', 'لوحة المشرف', 'Admin Dashboard')),
        actions: [
          if (_phase == _Phase.dashboard)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: tr('نوێ بکەرەوە', 'تحديث', 'Refresh'),
              onPressed: _busy ? null : _load,
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: switch (_phase) {
          _Phase.loading => const Center(child: CircularProgressIndicator()),
          _Phase.error => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _message ??
                      tr(
                        'نەتوانرا داشبۆردەکە بار بکرێت؛ ئینتەرنێتەکەت بپشکنە.',
                        'تعذر تحميل اللوحة؛ تحقق من الإنترنت.',
                        'Could not load the dashboard; check your internet.',
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _load,
                  child: Text(tr('دووبارە هەوڵ بدە', 'حاول مجدداً', 'Retry')),
                ),
              ],
            ),
          ),
          _Phase.claim => ListView(
            children: [
              const Icon(Icons.admin_panel_settings, color: _gold, size: 44),
              const SizedBox(height: 12),
              Text(
                tr(
                  'ئەم بەشە تەنیا بۆ خاوەنی ئەپەکەیە. ئەگەر تۆ خاوەنەکەیت، کۆدی یەکجارەی بەڕێوەبەر بنووسە بۆ ئەوەی ببیتە بەڕێوەبەر. کۆدەکە تەنیا یەک جار کاردەکات.',
                  'هذا القسم لمالك التطبيق فقط. إن كنت المالك، أدخل رمز المشرف لمرة واحدة لتصبح المشرف. يعمل الرمز مرة واحدة فقط.',
                  'This section is for the app owner only. If you are the owner, enter the one-time admin code to become admin. The code works only once.',
                ),
                style: const TextStyle(fontSize: 15),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _code,
                textDirection: TextDirection.ltr,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: tr('کۆدی بەڕێوەبەر', 'رمز المشرف', 'Admin code'),
                  border: const OutlineInputBorder(),
                ),
              ),
              if (_message != null) ...[
                const SizedBox(height: 10),
                Text(
                  _message!,
                  style: const TextStyle(color: Color(0xFFFFB4A2)),
                ),
              ],
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _busy ? null : _claim,
                child: Text(tr('ببە بەڕێوەبەر', 'أصبح المشرف', 'Become admin')),
              ),
            ],
          ),
          _Phase.dashboard => ListView(
            children: [
              Row(
                children: [
                  _statCard(
                    tr('هەژمارەکان', 'الحسابات', 'Accounts'),
                    '${_stats?.totalUsers ?? 0}',
                    Icons.people,
                  ),
                  _statCard(
                    tr(
                      'پێشکەوتنە پارێزراوەکان',
                      'التقدم المحفوظ',
                      'Saved progress',
                    ),
                    '${_stats?.progressRows ?? 0}',
                    Icons.save,
                  ),
                  _statCard(
                    tr('داهات', 'الدخل', 'Revenue'),
                    '\u00A30', // pounds, escaped: lib guard bans the literal sign
                    Icons.payments_outlined,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                tr(
                  'داهات ئێستا سفرە؛ ڕێکلامەکان هێشتا لە دۆخی تاقیکردنەوەدان و هیچ پارەیەک نەهاتووە.',
                  'الدخل الآن صفر؛ الإعلانات ما زالت في وضع الاختبار ولم يصل أي مال.',
                  'Revenue is 0 pounds for now; ads are still in test mode and no money has come in.',
                ),
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              if (_message != null) ...[
                const SizedBox(height: 10),
                Text(
                  _message!,
                  style: const TextStyle(color: Color(0xFFFFB4A2)),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                tr('یاریزانەکان', 'اللاعبون', 'Players'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              if (_users.isEmpty)
                Text(tr('هێشتا کەس نییە.', 'لا أحد بعد.', 'Nobody yet.')),
              for (final user in _users)
                Card(
                  color: _card,
                  child: ListTile(
                    leading: Icon(
                      user.hasProgress ? Icons.cloud_done : Icons.cloud_off,
                      color: _gold,
                    ),
                    title: Text(
                      user.email.isEmpty ? user.userId : user.email,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(color: Colors.white),
                    ),
                    subtitle: Text(
                      '${tr('هاتووە', 'انضم', 'Joined')} ${_date(user.createdAt)}'
                      ' • ${tr('دوایین چوونەژوورەوە', 'آخر دخول', 'Last sign-in')} ${_date(user.lastSignInAt)}'
                      ' • ${user.hasProgress ? tr('پێشکەوتنی هەیە', 'لديه تقدم', 'has progress') : tr('پێشکەوتنی نییە', 'لا تقدم', 'no progress')}',
                      style: const TextStyle(color: Colors.white70),
                    ),
                    trailing:
                        user.hasProgress
                            ? IconButton(
                              icon: const Icon(
                                Icons.delete_outline,
                                color: Color(0xFFFFB4A2),
                              ),
                              tooltip: tr(
                                'پێشکەوتنەکە بسڕەوە',
                                'حذف التقدم',
                                'Delete progress',
                              ),
                              onPressed:
                                  _busy ? null : () => _deleteProgress(user),
                            )
                            : null,
                  ),
                ),
            ],
          ),
        },
      ),
    );
  }
}
