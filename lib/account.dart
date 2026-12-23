import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_state.dart';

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

/// Local account placeholder: profile saved on device only.
/// Online accounts/friends come with a future online backend.
class AccountPage extends StatefulWidget {
  const AccountPage({super.key});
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
      appBar: AppBar(title: const Text('هەژمار')),
      body: ListenableBuilder(
        listenable: s,
        builder:
            (context, _) => ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Icon(Icons.account_circle, size: 72, color: kGold2),
                const SizedBox(height: 8),
                Text(
                  s.playerName.isEmpty ? 'میوان' : s.playerName,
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
                  decoration: const InputDecoration(labelText: 'ناو'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _city,
                  decoration: const InputDecoration(labelText: 'شار'),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () {
                    s.setProfile(_name.text, _city.text);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('پاشەکەوت کرا ✓')),
                    );
                  },
                  child: const Text('پاشەکەوت بکە'),
                ),
                const SizedBox(height: 24),
                const Text(
                  '🏆 پێشەنگەکان',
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
                    leading: const Text('🥇', style: TextStyle(fontSize: 24)),
                    title: Text(
                      s.playerName.isEmpty ? 'تۆ (میوان)' : s.playerName,
                      style: const TextStyle(color: Colors.white),
                    ),
                    subtitle: Text(
                      'ئاست ${s.completedLevels.length} • پرسیار ${s.quizBest}',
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
                const Text(
                  'پێشەنگی ئۆنلاین لەگەڵ هاوڕێکان بەم زووانە دێت.',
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
                          const SnackBar(content: Text('کۆدەکە کۆپی کرا ✓')),
                        );
                      }
                    },
                    leading: const Icon(Icons.card_giftcard, color: kGold2),
                    title: const Text(
                      'کۆدی بانگهێشتەکەت',
                      style: TextStyle(color: Colors.white),
                    ),
                    subtitle: Text(
                      s.referralCode,
                      style: const TextStyle(color: kGold2, fontSize: 18),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                const JourneyBanner(),
                const SizedBox(height: 24),
                OutlinedButton(
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder:
                          (c) => AlertDialog(
                            title: const Text('هەژمار بسڕەوە؟'),
                            content: const Text(
                              'هەموو داتاکانت — پێشکەوتن، ڕێکخستنەکان، ناو و شار — لەم ئامێرە دەسڕێنەوە.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(c, false),
                                child: const Text('نا'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(c, true),
                                child: const Text('بەڵێ، بسڕەوە'),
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
                  child: const Text('سڕینەوەی هەژمار'),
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
  const LeadersPage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppStore.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('پێشەنگەکان')),
      body: ListenableBuilder(
        listenable: s,
        builder:
            (context, _) => ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Text(
                  '🏆 پێشەنگەکان',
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
                    leading: const Text('🥇', style: TextStyle(fontSize: 28)),
                    title: Text(
                      s.playerName.isEmpty ? 'تۆ (میوان)' : s.playerName,
                      style: const TextStyle(color: Colors.white, fontSize: 18),
                    ),
                    subtitle: Text(
                      'ئاست ${s.completedLevels.length} • باشترین پرسیار ${s.quizBest} • زنجیرە ${s.streak(DateTime.now())} ڕۆژ',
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
                    title: const Text(
                      'دووبارەکردنەوەی هەڵەکان',
                      style: TextStyle(color: Colors.white),
                    ),
                    subtitle: Text(
                      s.missedCount == 0
                          ? 'هیچ هەڵەیەک نییە — ئافەرین! 🎉'
                          : '${s.missedCount} پرسیار چاوەڕێی دووبارەکردنەوەن',
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'پێشەنگی ئۆنلاین لەگەڵ هاوڕێکان بەم زووانە دێت.',
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
      ),
    );
  }
}
