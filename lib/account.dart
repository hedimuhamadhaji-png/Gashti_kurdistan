import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_lock.dart';
import 'cloud_account.dart';
import 'cloud_sync.dart';
import 'app_state.dart';
import 'validation.dart';

const kGold2 = Color(0xFFF2C23A);

/// Decorative journey banner (no advertising).
class JourneyBanner extends StatelessWidget {
  const JourneyBanner({super.key});
  @override
  Widget build(BuildContext context) => Container(
    height: 56,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: const Color(0xFF123524),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Colors.white12),
    ),
    child: const Text(
      'گەشتی کوردستان ☀️',
      style: TextStyle(color: Colors.white54),
    ),
  );
}

/// Account page: local profile (always, offline) plus the optional
/// online account card (Supabase sync when configured).
class AccountPage extends StatefulWidget {
  const AccountPage({super.key, this.cloudController});

  /// Injectable for widget tests.
  final CloudSyncController? cloudController;
  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  late final _name = TextEditingController(text: AppStore.instance.playerName);
  late final _city = TextEditingController(text: AppStore.instance.playerCity);

  @override
  Widget build(BuildContext context) {
    final s = AppStore.instance;
    return Scaffold(
      appBar: AppBar(title: Text(tr('هەژمار', 'الحساب', 'Account'))),
      body: ListenableBuilder(
        listenable: s,
        builder:
            (context, _) => ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Icon(Icons.account_circle, size: 72, color: kGold2),
                const SizedBox(height: 8),
                Text(
                  s.playerName.isEmpty
                      ? tr('میوان', 'ضيف', 'Guest')
                      : s.playerName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                if (s.playerCity.isNotEmpty)
                  Text(
                    s.playerCity,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70),
                  ),
                const SizedBox(height: 16),
                TextField(
                  controller: _name,
                  maxLength: kMaxPlayerNameLength,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.name],
                  decoration: InputDecoration(
                    labelText: tr('ناو', 'الاسم', 'Name'),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _city,
                  maxLength: kMaxPlayerCityLength,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => s.setProfile(_name.text, _city.text),
                  decoration: InputDecoration(
                    labelText: tr('شار', 'المدينة', 'City'),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () {
                    s.setProfile(_name.text, _city.text);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          tr('پاشەکەوت کرا ✓', 'تم الحفظ ✓', 'Saved ✓'),
                        ),
                      ),
                    );
                  },
                  child: Text(tr('پاشەکەوت بکە', 'احفظ', 'Save')),
                ),
                const SizedBox(height: 24),
                Text(
                  tr('🏆 پێشەنگەکان', '🏆 المتصدرون', '🏆 Leaders'),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: kGold2,
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  color: const Color(0xFF123524),
                  child: ListTile(
                    leading: Text('🥇', style: TextStyle(fontSize: 24)),
                    title: Text(
                      s.playerName.isEmpty
                          ? tr('تۆ (میوان)', 'أنت (ضيف)', 'You (guest)')
                          : s.playerName,
                      style: const TextStyle(color: Colors.white),
                    ),
                    subtitle: Text(
                      tr(
                        'ئاست ${locNum(s.completedLevels.length, s.lang)} • پرسیار ${locNum(s.quizBest, s.lang)}',
                        'المستوى ${locNum(s.completedLevels.length, s.lang)} • الأسئلة ${locNum(s.quizBest, s.lang)}',
                        'Level ${s.completedLevels.length} • Quiz ${s.quizBest}',
                      ),
                      style: const TextStyle(color: Colors.white70),
                    ),
                    trailing: Text(
                      '${s.score}',
                      style: const TextStyle(
                        color: kGold2,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                  ),
                ),
                Text(
                  tr(
                    'پێشەنگی ئۆنلاین لەگەڵ هاوڕێکان بەم زووانە دێت.',
                    'المتصدرون عبر الإنترنت مع الأصدقاء قادمون قريباً.',
                    'Online leaders with friends coming soon.',
                  ),
                  style: TextStyle(color: Colors.white54),
                ),
                const SizedBox(height: 16),
                Card(
                  color: const Color(0xFF123524),
                  child: ListTile(
                    onTap: () async {
                      await Clipboard.setData(
                        ClipboardData(text: s.referralCode),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              tr(
                                'کۆدەکە کۆپی کرا ✓',
                                'تم نسخ الرمز ✓',
                                'Code copied ✓',
                              ),
                            ),
                          ),
                        );
                      }
                    },
                    leading: const Icon(Icons.card_giftcard, color: kGold2),
                    title: Text(
                      tr(
                        'کۆدی بانگهێشتەکەت',
                        'رمز الدعوة الخاص بك',
                        'Your invite code',
                      ),
                      style: TextStyle(color: Colors.white),
                    ),
                    subtitle: Text(
                      s.referralCode,
                      style: const TextStyle(color: kGold2, fontSize: 18),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                CloudAccountCard(controller: widget.cloudController),
                const SizedBox(height: 24),
                const JourneyBanner(),
                const SizedBox(height: 24),
                // Honest security state: offline play needs no account;
                // the optional online account (card above, when the
                // build is configured) syncs progress only. No card
                // payment ever. Full local deletion is below.
                Card(
                  color: const Color(0xFF123524),
                  child: ListTile(
                    leading: const Icon(Icons.lock, color: kGold2),
                    title: Text(
                      tr('ئاسایشی هەژمار', 'أمان الحساب', 'Account security'),
                      style: const TextStyle(color: Colors.white),
                    ),
                    subtitle: Text(
                      tr(
                        'بێ هەژماری ئۆنلاینیش دەتوانیت یاری بکەیت و پێشکەوتنەکەت لەم ئامێرەدا دەپارێزرێت. ئەگەر هەژماری ئۆنلاین دروست بکەیت، تەنیا ئیمەیڵەکەت و پێشکەوتنەکەت هاوکات دەبن. هیچ کارتی بانکی و پارەدانێک نییە. لێرە دەتوانیت هەموو داتاکانی ئەم ئامێرە بسڕیتەوە.',
                        'يمكنك اللعب دون حساب عبر الإنترنت ويُحفظ تقدمك على هذا الجهاز. إن أنشأت حساباً عبر الإنترنت، يُزامن بريدك وتقدمك فقط. لا توجد بطاقة بنكية ولا دفع. وهنا يمكنك حذف كل بيانات هذا الجهاز.',
                        'You can play without an online account and your progress stays on this device. If you create an online account, only your email and progress sync. There is no bank card or payment. Here you can delete all data on this device.',
                      ),
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const AppLockTile(),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder:
                          (c) => AlertDialog(
                            title: Text(
                              tr(
                                'هەژمارەکەت دەسڕیتەوە؟',
                                'حذف الحساب؟',
                                'Delete account?',
                              ),
                            ),
                            content: Text(
                              tr(
                                'هەموو داتاکانت — پێشکەوتن، ڕێکخستنەکان، ناو و شار — لەم ئامێرە دەسڕێنەوە.',
                                'ستُحذف كل بياناتك — التقدم والإعدادات والاسم والمدينة — من هذا الجهاز.',
                                'All your data — progress, settings, name and city — will be deleted from this device.',
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(c, false),
                                child: Text(tr('نا', 'لا', 'No')),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(c, true),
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
                      await s.deleteLocalAccount();
                      _name.clear();
                      _city.clear();
                      setState(() {});
                    }
                  },
                  child: Text(
                    tr('سڕینەوەی هەژمار', 'حذف الحساب', 'Delete account'),
                  ),
                ),
              ],
            ),
      ),
    );
  }
}

/// Leaders tab: local standing (online leaderboard comes with the
/// backend). Distinct from the account tab — shows score, streak,
/// goal and the missed-item review queue.
class LeadersPage extends StatelessWidget {
  const LeadersPage({super.key, this.onReviewMistakes});

  /// Opens the review-mistakes hub (wired by HomeShell, which owns
  /// navigation to the games pages). Null only in isolated tests.
  final VoidCallback? onReviewMistakes;
  @override
  Widget build(BuildContext context) {
    final s = AppStore.instance;
    return Scaffold(
      appBar: AppBar(title: Text(tr('پێشەنگەکان', 'المتصدرون', 'Leaders'))),
      body: ListenableBuilder(
        listenable: s,
        builder:
            (context, _) => ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  tr('🏆 پێشەنگەکان', '🏆 المتصدرون', '🏆 Leaders'),
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  color: const Color(0xFF123524),
                  child: ListTile(
                    leading: Text('🥇', style: TextStyle(fontSize: 28)),
                    title: Text(
                      s.playerName.isEmpty
                          ? tr('تۆ (میوان)', 'أنت (ضيف)', 'You (guest)')
                          : s.playerName,
                      style: const TextStyle(color: Colors.white, fontSize: 18),
                    ),
                    subtitle: Text(
                      tr(
                        'ئاست ${locNum(s.completedLevels.length, s.lang)} • باشترین پرسیار ${locNum(s.quizBest, s.lang)} • زنجیرە ${locNum(s.streak(DateTime.now()), s.lang)} ڕۆژ',
                        'المستوى ${locNum(s.completedLevels.length, s.lang)} • أفضل نتيجة ${locNum(s.quizBest, s.lang)} • السلسلة ${locNum(s.streak(DateTime.now()), s.lang)} يوم',
                        'Level ${s.completedLevels.length} • Best quiz ${s.quizBest} • Streak ${s.streak(DateTime.now())} days',
                      ),
                      style: const TextStyle(color: Colors.white70),
                    ),
                    trailing: Text(
                      '${s.score}',
                      style: const TextStyle(
                        color: kGold2,
                        fontWeight: FontWeight.bold,
                        fontSize: 20,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  color: const Color(0xFF123524),
                  child: ListTile(
                    leading: const Icon(Icons.replay, color: kGold2),
                    title: Text(
                      tr(
                        'دووبارەکردنەوەی هەڵەکان',
                        'مراجعة الأخطاء',
                        'Review Mistakes',
                      ),
                      style: TextStyle(color: Colors.white),
                    ),
                    subtitle: Text(
                      s.missedCount == 0
                          ? tr(
                            'هیچ هەڵەیەک نییە — ئافەرین! 🎉',
                            'لا أخطاء — أحسنت! 🎉',
                            'No mistakes — well done! 🎉',
                          )
                          : tr(
                            '${locNum(s.missedCount, s.lang)} پرسیار چاوەڕێی دووبارەکردنەوەن',
                            '${locNum(s.missedCount, s.lang)} أسئلة بانتظار المراجعة',
                            '${s.missedCount} questions waiting for review',
                          ),
                      style: const TextStyle(color: Colors.white70),
                    ),
                    trailing:
                        s.missedCount == 0
                            ? null
                            : Icon(
                              s.lang.isRtl
                                  ? Icons.chevron_left
                                  : Icons.chevron_right,
                              color: kGold2,
                            ),
                    onTap: s.missedCount == 0 ? null : onReviewMistakes,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  tr(
                    'پێشەنگی ئۆنلاین لەگەڵ هاوڕێکان بەم زووانە دێت.',
                    'المتصدرون عبر الإنترنت مع الأصدقاء قادمون قريباً.',
                    'Online leaders with friends coming soon.',
                  ),
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
      ),
    );
  }
}
