import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';

const _gold = Color(0xFFF2C23A);
const _card = Color(0xFF143527);

String _t(String ku, String ar, String en) => switch (AppStore.instance.lang) {
  AppLang.ku => ku,
  AppLang.ar => ar,
  AppLang.en => en,
};

/// One queued mutation waiting for the online backend.
class SyncOp {
  SyncOp({
    required this.id,
    required this.type,
    required this.payload,
    required this.at,
  });
  final String id;
  final String type; // progress | quiz | checkin | feedback | profile | duel
  final Map<String, dynamic> payload;
  final DateTime at;
  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'payload': payload,
    'at': at.toIso8601String(),
  };
  factory SyncOp.fromJson(Map<String, dynamic> j) => SyncOp(
    id: j['id'] as String,
    type: j['type'] as String,
    payload: Map<String, dynamic>.from(j['payload'] as Map),
    at: DateTime.parse(j['at'] as String),
  );
}

/// Transport the real backend will implement (REST/Firebase/Supabase).
/// Returning false keeps ops queued — nothing is ever lost offline.
abstract class SyncTransport {
  Future<bool> send(List<SyncOp> ops);
}

/// Default until a backend URL/account is configured: always offline,
/// ops stay safely queued on device.
class OfflineTransport implements SyncTransport {
  const OfflineTransport();
  @override
  Future<bool> send(List<SyncOp> ops) async => false;
}

/// Persistent offline queue: every progress-changing action enqueues an
/// op; [flush] sends and clears only on backend acknowledgement.
class SyncQueue extends ChangeNotifier {
  SyncQueue._();
  static final SyncQueue instance = SyncQueue._();
  SyncTransport transport = const OfflineTransport();
  final List<SyncOp> _ops = [];
  Future<void>? _loading;
  bool _loaded = false;
  int _generation = 0;
  Future<void> _pendingPersist = Future<void>.value();
  int get pending => _ops.length;
  List<SyncOp> get ops => List.unmodifiable(_ops);

  /// Safe to start after runApp and to call repeatedly: concurrent
  /// callers share one load, and ops enqueued while it is in flight
  /// are kept (appended after the persisted ones) instead of being
  /// cleared by it. A [clearAll] during the load wins over disk.
  Future<void> load() =>
      _loaded ? Future<void>.value() : (_loading ??= _load());

  Future<void> _load() async {
    final generation = _generation;
    try {
      final p = await SharedPreferences.getInstance();
      final persisted = <SyncOp>[];
      for (final raw in p.getStringList('syncQueue') ?? const <String>[]) {
        try {
          persisted.add(
            SyncOp.fromJson(jsonDecode(raw) as Map<String, dynamic>),
          );
        } catch (_) {}
      }
      if (generation == _generation) {
        final persistedIds = persisted.map((o) => o.id).toSet();
        final queuedWhileLoading =
            _ops.where((o) => !persistedIds.contains(o.id)).toList();
        _ops
          ..clear()
          ..addAll(persisted)
          ..addAll(queuedWhileLoading);
      }
      _loaded = true;
      notifyListeners();
    } catch (_) {
      _loading = null; // allow a later retry
      rethrow;
    }
  }

  Future<void> _persist() {
    _pendingPersist = _pendingPersist.then((_) async {
      // Never overwrite the persisted queue before it has been read.
      try {
        await _loading;
      } catch (_) {}
      final p = await SharedPreferences.getInstance();
      await p.setStringList(
        'syncQueue',
        _ops.map((o) => jsonEncode(o.toJson())).toList(),
      );
    });
    return _pendingPersist;
  }

  /// Delete every queued op, in memory and on disk (account deletion).
  Future<void> clearAll() async {
    _generation++;
    _ops.clear();
    notifyListeners();
    await _pendingPersist;
    final p = await SharedPreferences.getInstance();
    await p.remove('syncQueue');
  }

  void enqueue(String type, Map<String, dynamic> payload) {
    _ops.add(
      SyncOp(
        id: '${DateTime.now().microsecondsSinceEpoch}-${_ops.length}',
        type: type,
        payload: payload,
        at: DateTime.now(),
      ),
    );
    notifyListeners();
    unawaited(load());
    _persist();
  }

  /// Returns how many ops were acknowledged (0 while offline).
  Future<int> flush() async {
    await load();
    if (_ops.isEmpty) return 0;
    final batch = List<SyncOp>.of(_ops);
    final ok = await transport.send(batch);
    if (!ok) return 0;
    _ops.removeWhere(batch.contains);
    notifyListeners();
    await _persist();
    return batch.length;
  }
}

// ---------------------------------------------------------------- duel

/// Async duel: create a challenge code from a puzzle seed; a friend
/// enters the code, plays the same seed, fewer moves / faster wins.
/// Local-first: results queue through [SyncQueue] for the backend.
class DuelChallenge {
  DuelChallenge({
    required this.code,
    required this.seed,
    required this.moves,
    required this.seconds,
    this.opponentMoves,
    this.opponentSeconds,
  });
  final String code;
  final int seed;
  final int moves;
  final int seconds;
  final int? opponentMoves;
  final int? opponentSeconds;
  bool get finished => opponentMoves != null;
  bool get won =>
      finished &&
      (moves < opponentMoves! ||
          (moves == opponentMoves && seconds <= opponentSeconds!));
  Map<String, dynamic> toJson() => {
    'code': code,
    'seed': seed,
    'moves': moves,
    'seconds': seconds,
    'opponentMoves': opponentMoves,
    'opponentSeconds': opponentSeconds,
  };
  factory DuelChallenge.fromJson(Map<String, dynamic> j) => DuelChallenge(
    code: j['code'] as String,
    seed: j['seed'] as int,
    moves: j['moves'] as int,
    seconds: j['seconds'] as int,
    opponentMoves: j['opponentMoves'] as int?,
    opponentSeconds: j['opponentSeconds'] as int?,
  );
}

String duelCode(int seed) =>
    'GK-${seed.toRadixString(36).toUpperCase().padLeft(6, '0')}';

class DuelStore extends ChangeNotifier {
  DuelStore._();
  static final DuelStore instance = DuelStore._();
  final List<DuelChallenge> challenges = [];
  Future<void>? _loading;
  bool _loaded = false;
  int _generation = 0;
  Future<void> _pendingPersist = Future<void>.value();

  /// Safe to start after runApp and to call repeatedly: concurrent
  /// callers share one load, and challenges created while it is in
  /// flight are kept (newest first, ahead of the persisted ones)
  /// instead of being cleared by it. A [clearAll] during the load
  /// wins over disk.
  Future<void> load() =>
      _loaded ? Future<void>.value() : (_loading ??= _load());

  Future<void> _load() async {
    final generation = _generation;
    try {
      final p = await SharedPreferences.getInstance();
      final persisted = <DuelChallenge>[];
      for (final raw in p.getStringList('duels') ?? const <String>[]) {
        try {
          persisted.add(
            DuelChallenge.fromJson(jsonDecode(raw) as Map<String, dynamic>),
          );
        } catch (_) {}
      }
      if (generation == _generation) {
        final createdWhileLoading = List<DuelChallenge>.of(challenges);
        challenges
          ..clear()
          ..addAll(createdWhileLoading)
          ..addAll(persisted);
      }
      _loaded = true;
      notifyListeners();
    } catch (_) {
      _loading = null; // allow a later retry
      rethrow;
    }
  }

  Future<void> _persist() {
    _pendingPersist = _pendingPersist.then((_) async {
      // Never overwrite the persisted challenges before reading them.
      try {
        await _loading;
      } catch (_) {}
      final p = await SharedPreferences.getInstance();
      await p.setStringList(
        'duels',
        challenges.map((c) => jsonEncode(c.toJson())).toList(),
      );
    });
    return _pendingPersist;
  }

  /// Delete every duel challenge, in memory and on disk.
  Future<void> clearAll() async {
    _generation++;
    challenges.clear();
    notifyListeners();
    await _pendingPersist;
    final p = await SharedPreferences.getInstance();
    await p.remove('duels');
  }

  DuelChallenge create({
    required int moves,
    required int seconds,
    Random? rng,
  }) {
    final seed = (rng ?? Random()).nextInt(1 << 30);
    final c = DuelChallenge(
      code: duelCode(seed),
      seed: seed,
      moves: moves,
      seconds: seconds,
    );
    challenges.insert(0, c);
    SyncQueue.instance.enqueue('duel', c.toJson());
    notifyListeners();
    unawaited(load());
    _persist();
    return c;
  }

  /// Accept a friend's code with your result; opponent result is the
  /// challenger's, delivered by backend later — locally recorded now.
  DuelChallenge accept(
    String code, {
    required int moves,
    required int seconds,
    required int challengerMoves,
    required int challengerSeconds,
  }) {
    final seed = int.tryParse(code.replaceAll('GK-', ''), radix: 36) ?? 0;
    final c = DuelChallenge(
      code: code.trim().toUpperCase(),
      seed: seed,
      moves: moves,
      seconds: seconds,
      opponentMoves: challengerMoves,
      opponentSeconds: challengerSeconds,
    );
    challenges.insert(0, c);
    if (c.won) AppStore.instance.addCoins(40);
    SyncQueue.instance.enqueue('duel', c.toJson());
    notifyListeners();
    unawaited(load());
    _persist();
    return c;
  }
}

/// The async duel needs the online backend, which is not live yet.
/// Until then the page is shown as "coming soon" and its actions are
/// disabled; [DuelStore] code is kept ready for the backend launch.
const bool kOnlineDuelEnabled = false;

class DuelPage extends StatefulWidget {
  const DuelPage({super.key});
  @override
  State<DuelPage> createState() => _DuelPageState();
}

class _DuelPageState extends State<DuelPage> {
  final _code = TextEditingController();
  @override
  void initState() {
    super.initState();
    DuelStore.instance.load();
    SyncQueue.instance.load();
  }

  @override
  Widget build(BuildContext context) {
    final lang = AppStore.instance.lang;
    return Directionality(
      textDirection: lang.isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_t('ڕکابەریی هاوڕێ', 'تحدي صديق', 'Friend Duel')),
        ),
        body: ListenableBuilder(
          listenable: Listenable.merge([
            DuelStore.instance,
            SyncQueue.instance,
          ]),
          builder:
              (context, _) => ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (!kOnlineDuelEnabled)
                    Card(
                      color: _card,
                      child: ListTile(
                        leading: const Icon(Icons.hourglass_top, color: _gold),
                        title: Text(
                          _t('بەم زووانە دێت', 'قريباً', 'Coming soon'),
                          style: const TextStyle(color: Colors.white),
                        ),
                        subtitle: Text(
                          _t(
                            'ڕکابەریی ئۆنلاین هێشتا چالاک نییە؛ کاتێک ئامادە بوو لێرە دەکرێتەوە.',
                            'التحدي عبر الإنترنت غير مفعّل بعد؛ سيفتح هنا عند جاهزيته.',
                            'Online duels are not active yet; this will open here when ready.',
                          ),
                          style: const TextStyle(color: Colors.white70),
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    _t(
                      'کۆدێک دروست بکە و بۆ هاوڕێکەت بنێرە؛ ئەویش یاری بە هەمان پەزڵ دەکات و ئەوەی کەمترین جووڵەی هەبێت براوەیە.',
                      'أنشئ رمزاً وأرسله لصديقك؛ يلعب نفس الأحجية، والأقل حركات يفوز.',
                      'Create a code and send it to a friend; same puzzle, fewer moves wins.',
                    ),
                    style: const TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed:
                        !kOnlineDuelEnabled
                            ? null
                            : () {
                              final c = DuelStore.instance.create(
                                moves: 0,
                                seconds: 0,
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    '${_t('کۆدەکەت', 'رمزك', 'Your code')}: ${c.code}',
                                  ),
                                ),
                              );
                            },
                    icon: const Icon(Icons.sports_esports),
                    label: Text(
                      _t(
                        'کۆدی ڕکابەری دروست بکە',
                        'أنشئ رمز تحدي',
                        'Create duel code',
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    enabled: kOnlineDuelEnabled,
                    controller: _code,
                    decoration: InputDecoration(
                      labelText: _t(
                        'کۆدی هاوڕێکەت',
                        'رمز صديقك',
                        "Friend's code",
                      ),
                      hintText: 'GK-XXXXXX',
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed:
                        !kOnlineDuelEnabled
                            ? null
                            : () {
                              if (_code.text.trim().isEmpty) return;
                              SyncQueue.instance.enqueue('duel-accept', {
                                'code': _code.text.trim().toUpperCase(),
                              });
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    _t(
                                      'وەرگیرا؛ کاتێک ئۆنلاین بوویت دەچێت.',
                                      'تم الاستلام؛ سيُرسل عند الاتصال.',
                                      'Accepted; sends when online.',
                                    ),
                                  ),
                                ),
                              );
                            },
                    icon: const Icon(Icons.handshake),
                    label: Text(
                      _t('ڕکابەرییەکە وەربگرە', 'اقبل التحدي', 'Accept duel'),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    color: _card,
                    child: ListTile(
                      leading: const Icon(Icons.cloud_off, color: _gold),
                      title: Text(
                        '${_t('چاوەڕێی هاوکاتکردن', 'بانتظار المزامنة', 'Waiting to sync')}: ${locNum(SyncQueue.instance.pending, lang)}',
                        style: const TextStyle(color: Colors.white),
                      ),
                      subtitle: Text(
                        _t(
                          'پێشکەوتنەکەت لە ئامێرەکەتدا پارێزراوە.',
                          'تقدمك محفوظ على جهازك.',
                          'Your progress is safe on this device.',
                        ),
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ),
                  ),
                  for (final c in DuelStore.instance.challenges)
                    Card(
                      color: _card,
                      child: ListTile(
                        leading: Text(
                          c.finished ? (c.won ? '🏆' : '🤝') : '⏳',
                          style: const TextStyle(fontSize: 24),
                        ),
                        title: Text(
                          c.code,
                          style: const TextStyle(color: _gold),
                        ),
                        subtitle: Text(
                          c.finished
                              ? '${locNum(c.moves, lang)} × ${locNum(c.opponentMoves!, lang)} ${_t('جووڵە', 'حركة', 'moves')}'
                              : _t(
                                'چاوەڕێی هاوڕێکەتە',
                                'بانتظار صديقك',
                                'Waiting for your friend',
                              ),
                          style: const TextStyle(color: Colors.white70),
                        ),
                      ),
                    ),
                ],
              ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- rewards

/// Rewards earned by playing: coins from levels, quizzes and daily
/// check-ins can be exchanged for hints. Nothing here is sold, there
/// are no prices and no advertising.
class RewardsPage extends StatelessWidget {
  const RewardsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppStore.instance;
    final lang = s.lang;
    return Directionality(
      textDirection: lang.isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(title: Text(_t('خەڵاتەکان', 'المكافآت', 'Rewards'))),
        body: ListenableBuilder(
          listenable: s,
          builder:
              (context, _) => ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    color: _card,
                    child: ListTile(
                      leading: const Icon(Icons.card_giftcard, color: _gold),
                      title: Text(
                        '${_t('دراو', 'عملات', 'Coins')}: ${locNum(s.coins, lang)} • '
                        '${_t('ئاماژە', 'تلميحات', 'Hints')}: ${locNum(s.hints, lang)}',
                        style: const TextStyle(color: Colors.white),
                      ),
                      subtitle: Text(
                        _t(
                          'دراو بە یاریکردن دەست دەکەوێت و بەهای ڕاستەقینەی نییە.',
                          'العملات تُكتسب باللعب ولا قيمة حقيقية لها.',
                          'Coins are earned by playing and have no real-world value.',
                        ),
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Daily check-in calendar (moved from Home).
                  Card(
                    color: _card,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _t(
                              'تۆمارکردنی ڕۆژانە',
                              'التسجيل اليومي',
                              'Daily Check-in',
                            ),
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            _t(
                              'هەموو ڕۆژێک بێرەوە و خەڵاتەکە گەورەتر دەبێت',
                              'عد كل يوم وتكبر المكافأة',
                              'Come back daily and the reward grows',
                            ),
                            style: const TextStyle(color: Colors.white70),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (var d = 1; d <= 7; d++)
                                Chip(
                                  // Day on top, reward below.
                                  label: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(dailyRewardDayLabel(d, lang)),
                                      Text(
                                        dailyRewardAmountLabel(d, lang),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                  backgroundColor:
                                      d ==
                                              s.checkInRewardPosition(
                                                DateTime.now(),
                                              )
                                          ? _gold
                                          : null,
                                  labelStyle: TextStyle(
                                    color:
                                        d ==
                                                s.checkInRewardPosition(
                                                  DateTime.now(),
                                                )
                                            ? Colors.black
                                            : Colors.white,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          FilledButton(
                            onPressed:
                                s.checkedIn(DateTime.now())
                                    ? null
                                    : () => s.checkIn(DateTime.now()),
                            child: Text(
                              s.checkedIn(DateTime.now())
                                  ? _t(
                                    'ئەمڕۆ تۆمارکردنی ڕۆژانە کرا ✓ ${dailyRewardText(s.checkInReward(DateTime.now()), lang)}',
                                    'تم التسجيل اليومي اليوم ✓ ${dailyRewardText(s.checkInReward(DateTime.now()), lang)}',
                                    'Checked in today ✓ ${dailyRewardText(s.checkInReward(DateTime.now()), lang)}',
                                  )
                                  : _t(
                                    'خەڵاتی ئەمڕۆ وەربگرە ${dailyRewardText(s.checkInReward(DateTime.now()), lang)}',
                                    'خذ مكافأة اليوم ${dailyRewardText(s.checkInReward(DateTime.now()), lang)}',
                                    'Claim today reward ${dailyRewardText(s.checkInReward(DateTime.now()), lang)}',
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _t(
                      'دراوەکەت بگۆڕە بۆ ئاماژە',
                      'استبدل عملاتك بتلميحات',
                      'Exchange your coins for hints',
                    ),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final (count, cost) in [(1, 30), (5, 120), (10, 200)])
                    Card(
                      color: _card,
                      child: ListTile(
                        leading: const Icon(Icons.lightbulb, color: _gold),
                        title: Text(
                          '${locNum(count, lang)} ${_t('ئاماژە', 'تلميح', 'hints')}',
                          style: const TextStyle(color: Colors.white),
                        ),
                        subtitle: Text(
                          '${locNum(cost, lang)} ${_t('دراو', 'عملة', 'coins')}',
                          style: const TextStyle(color: Colors.white70),
                        ),
                        trailing: FilledButton(
                          onPressed: () {
                            final ok = s.exchangeCoinsForHints(count, cost);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  ok
                                      ? _t('کڕدرا ✓', 'تم الشراء ✓', 'Bought ✓')
                                      : _t(
                                        'دراوەکەت بەش ناکات',
                                        'عملاتك لا تكفي',
                                        'Not enough coins',
                                      ),
                                ),
                              ),
                            );
                          },
                          child: Text(_t('بیکڕە', 'اشترِ', 'Buy')),
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Card(
                    color: _card,
                    child: ListTile(
                      leading: const Icon(Icons.emoji_events, color: _gold),
                      title: Text(
                        _t(
                          'چۆن دراو دەست دەکەوێت؟',
                          'كيف تكتسب العملات؟',
                          'How do you earn coins?',
                        ),
                        style: const TextStyle(color: Colors.white),
                      ),
                      subtitle: Text(
                        _t(
                          'ئاستەکان تەواو بکە، وەڵامی پرسیارەکان بدەرەوە و هەموو ڕۆژێک بگەڕێوە بۆ خەڵاتی ڕۆژانە.',
                          'أكمل المستويات، أجب عن الأسئلة، وعد كل يوم لمكافأة يومية.',
                          'Complete levels, answer quiz questions, and come back daily for the check-in reward.',
                        ),
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ),
                  ),
                ],
              ),
        ),
      ),
    );
  }
}
