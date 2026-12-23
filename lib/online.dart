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
  bool _loaded = false;
  int get pending => _ops.length;
  List<SyncOp> get ops => List.unmodifiable(_ops);

  Future<void> load() async {
    if (_loaded) return;
    final p = await SharedPreferences.getInstance();
    _ops.clear();
    for (final raw in p.getStringList('syncQueue') ?? const <String>[]) {
      try {
        _ops.add(SyncOp.fromJson(jsonDecode(raw) as Map<String, dynamic>));
      } catch (_) {}
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> _persist() async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(
      'syncQueue',
      _ops.map((o) => jsonEncode(o.toJson())).toList(),
    );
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
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    final p = await SharedPreferences.getInstance();
    challenges.clear();
    for (final raw in p.getStringList('duels') ?? const <String>[]) {
      try {
        challenges.add(
          DuelChallenge.fromJson(jsonDecode(raw) as Map<String, dynamic>),
        );
      } catch (_) {}
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> _persist() async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(
      'duels',
      challenges.map((c) => jsonEncode(c.toJson())).toList(),
    );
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
    _persist();
    return c;
  }
}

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
          builder: (context, _) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                _t(
                  'کۆدێک دروست بکە و بۆ هاوڕێکەت بنێرە؛ هەمان پەزڵ یاری دەکات، کەمتر جووڵە براوەیە.',
                  'أنشئ رمزاً وأرسله لصديقك؛ يلعب نفس الأحجية، والأقل حركات يفوز.',
                  'Create a code and send it to a friend; same puzzle, fewer moves wins.',
                ),
                style: const TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () {
                  final c = DuelStore.instance.create(moves: 0, seconds: 0);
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
                controller: _code,
                decoration: InputDecoration(
                  labelText: _t('کۆدی هاوڕێکەت', 'رمز صديقك', "Friend's code"),
                  hintText: 'GK-XXXXXX',
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () {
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
                    title: Text(c.code, style: const TextStyle(color: _gold)),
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

// ---------------------------------------------------------- monetisation

/// Ads/IAP seams for the store build. Placeholder implementations show
/// no fake ads and charge nothing; swap for AdMob / Play Billing with
/// HeDi's own ad-unit and product IDs at store setup time.
abstract class AdsService {
  bool get enabled;
  Future<bool> showRewarded(); // true = reward earned
}

class PlaceholderAds implements AdsService {
  const PlaceholderAds();
  @override
  bool get enabled => false;
  @override
  Future<bool> showRewarded() async => false;
}

class ShopProduct {
  const ShopProduct(this.id, this.ku, this.ar, this.en, this.priceLabel);
  final String id, ku, ar, en, priceLabel;
  String name(AppLang l) => switch (l) {
    AppLang.ku => ku,
    AppLang.ar => ar,
    AppLang.en => en,
  };
}

const shopProducts = <ShopProduct>[
  ShopProduct('coins_500', '٥٠٠ دراو', '٥٠٠ عملة', '500 coins', '£0.99'),
  ShopProduct('hints_10', '١٠ ئاماژە', '١٠ تلميحات', '10 hints', '£0.99'),
  ShopProduct(
    'remove_ads',
    'ڕێکلام لاببە',
    'إزالة الإعلانات',
    'Remove ads',
    '£2.99',
  ),
  ShopProduct(
    'premium_pack',
    'پاکێجی تایبەت',
    'الحزمة الخاصة',
    'Premium pack',
    '£3.99',
  ),
];

abstract class IapService {
  Future<bool> buy(ShopProduct product);
}

class PlaceholderIap implements IapService {
  const PlaceholderIap();
  @override
  Future<bool> buy(ShopProduct product) async => false; // store not live yet
}

class ShopPage extends StatelessWidget {
  const ShopPage({
    super.key,
    this.ads = const PlaceholderAds(),
    this.iap = const PlaceholderIap(),
  });
  final AdsService ads;
  final IapService iap;

  @override
  Widget build(BuildContext context) {
    final lang = AppStore.instance.lang;
    return Directionality(
      textDirection: lang.isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(title: Text(_t('فرۆشگا', 'المتجر', 'Shop'))),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: _card,
              child: ListTile(
                leading: const Icon(Icons.ondemand_video, color: _gold),
                title: Text(
                  _t(
                    'ڕێکلام ببینە، دراو وەربگرە',
                    'شاهد إعلاناً واربح عملات',
                    'Watch an ad, earn coins',
                  ),
                  style: const TextStyle(color: Colors.white),
                ),
                subtitle: Text(
                  ads.enabled
                      ? ''
                      : _t(
                          'بەم زووانە لە وەشانی فرۆشگادا',
                          'قريباً في نسخة المتجر',
                          'Coming with the store release',
                        ),
                  style: const TextStyle(color: Colors.white70),
                ),
                trailing: FilledButton(
                  onPressed: ads.enabled
                      ? () async {
                          if (await ads.showRewarded()) {
                            AppStore.instance.addCoins(30);
                          }
                        }
                      : null,
                  child: const Text('+٣٠ 🪙'),
                ),
              ),
            ),
            const SizedBox(height: 12),
            for (final p in shopProducts)
              Card(
                color: _card,
                child: ListTile(
                  leading: const Icon(Icons.shopping_bag, color: _gold),
                  title: Text(
                    p.name(lang),
                    style: const TextStyle(color: Colors.white),
                  ),
                  trailing: FilledButton(
                    onPressed: () async {
                      final ok = await iap.buy(p);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? _t('سوپاس! ✓', 'شكراً! ✓', 'Thank you! ✓')
                                : _t(
                                    'کڕین بەم زووانە لە Google Play دەکرێتەوە.',
                                    'الشراء يفتح قريباً في Google Play.',
                                    'Purchases open soon on Google Play.',
                                  ),
                          ),
                        ),
                      );
                    },
                    child: Text(p.priceLabel),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
