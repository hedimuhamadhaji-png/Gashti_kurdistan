import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'account.dart';
import 'app_state.dart';
import 'audio.dart';
import 'data.dart';
import 'extra.dart';
import 'jigsaw.dart';
import 'games.dart';
import 'online.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppStore.instance.load();
  AppStore.onSync = SyncQueue.instance.enqueue;
  await SyncQueue.instance.load();
  SyncQueue.instance.flush(); // no-op while offline; sends when backend live
  runApp(const GeshtiApp());
}

const kBg = Color(0xFF0B1F17);
const kCard = Color(0xFF143527);
const kGreen = Color(0xFF1E7A46);
const kGold = Color(0xFFF2C23A);
const kCream = Color(0xFFF7F0DC);

class GeshtiApp extends StatelessWidget {
  const GeshtiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppStore.instance,
      builder: (context, _) => _app(),
    );
  }

  Widget _app() {
    final lang = AppStore.instance.lang;
    return MaterialApp(
      title: 'Kurd Journey',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: kBg,
        fontFamily: 'NotoSansArabic',
        colorScheme: ColorScheme.fromSeed(
          seedColor: kGreen,
          brightness: Brightness.dark,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: kBg,
          foregroundColor: kCream,
          elevation: 0,
        ),
      ),
      home: Directionality(
        textDirection: lang.isRtl ? TextDirection.rtl : TextDirection.ltr,
        child: const HomeShell(),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      HomePage(onOpen: (i) => setState(() => _index = i)),
      const LevelsPage(),
      const QuizPage(),
      const AlbumPage(),
      const HistoryPage(),
    ];
    return Scaffold(
      body: SafeArea(child: pages[_index]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        backgroundColor: const Color(0xFF0E2A1E),
        indicatorColor: kGold,
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home),
            label: S(AppStore.instance.lang).home,
          ),
          NavigationDestination(
            icon: const Icon(Icons.extension),
            label: S(AppStore.instance.lang).levels,
          ),
          NavigationDestination(
            icon: const Icon(Icons.quiz),
            label: S(AppStore.instance.lang).quiz,
          ),
          NavigationDestination(
            icon: const Icon(Icons.photo_library),
            label: S(AppStore.instance.lang).album,
          ),
          NavigationDestination(
            icon: const Icon(Icons.menu_book),
            label: S(AppStore.instance.lang).history,
          ),
        ],
      ),
    );
  }
}

/// Loads the imported game data, showing a spinner meanwhile.
class DataBuilder extends StatelessWidget {
  const DataBuilder({super.key, required this.builder});
  final Widget Function(GameData data) builder;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<GameData>(
      future: GameData.load(),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text('هەڵە: ${snap.error}'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator(color: kGold));
        }
        return builder(snap.data!);
      },
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.onOpen});
  final ValueChanged<int> onOpen;

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final t = S(store.lang);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            Chip(
              avatar: const Icon(Icons.monetization_on, color: kGold),
              label: Text('${locNum(store.coins, store.lang)} ${t.coins}'),
            ),
            SegmentedButton<AppLang>(
              segments: [
                for (final l in AppLang.values)
                  ButtonSegment(value: l, label: Text(l.label)),
              ],
              selected: {store.lang},
              onSelectionChanged: (v) => store.setLang(v.first),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: Image.asset('assets/icon.png', width: 120, height: 120),
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'گەشتی کوردستان',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'NotoKufiArabic',
            fontSize: 34,
            fontWeight: FontWeight.bold,
            color: kCream,
          ),
        ),
        const Text(
          'Kurd Journey',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, color: kGold),
        ),
        const SizedBox(height: 8),
        Text(
          t.tagline,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, color: Colors.white70),
        ),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            Chip(label: Text('${locNum(1000, store.lang)} ${t.levels}')),
            Chip(label: Text('${locNum(597, store.lang)} ${t.quiz}')),
            Chip(
              label: Text(
                '${locNum(store.completedLevels.length, store.lang)} ${t.completed}',
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _MenuCard(
          icon: Icons.extension,
          title: 'ئاستەکان',
          subtitle: '١٠٠٠ ئاست • ١٠ بەش',
          onTap: () => onOpen(1),
        ),
        _MenuCard(
          icon: Icons.quiz,
          title: 'پرسیار و وەڵام',
          subtitle: '٥٩٧ پرسیاری کلتوور و مێژووی کوردی',
          onTap: () => onOpen(2),
        ),
        _MenuCard(
          icon: Icons.photo_library,
          title: 'ئەلبوومی کوردستان',
          subtitle: '٢٦٦ کارت • شار و قەزا و ناحیەکان',
          onTap: () => onOpen(3),
        ),
        _MenuCard(
          icon: Icons.extension,
          title: 'پەزڵی جیگسۆ 🧩',
          subtitle: '١٢ / ٢٤ / ٤٨ پارچە • وێنەی کوردستان',
          onTap: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const JigsawPage())),
        ),
        _MenuCard(
          icon: Icons.grid_on,
          title: 'دامەی کوردی',
          subtitle: 'بەرامبەر کۆمپیوتەر',
          onTap: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const DamaPage())),
        ),
        _MenuCard(
          icon: Icons.psychology,
          title: 'بیرەوەری و وشە',
          subtitle: 'یاری بیرەوەری • یاری وشە',
          onTap: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const MemoryPage())),
        ),
        _MenuCard(
          icon: Icons.spellcheck,
          title: 'یاری وشە',
          subtitle: 'پیتەکان ڕێک بخە',
          onTap: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const WordPage())),
        ),
        _MenuCard(
          icon: Icons.calendar_today,
          title: 'پەزڵی ڕۆژانە و چێک-ئین',
          subtitle: 'هەر ڕۆژێک پەزڵێک و خەڵات',
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const DailyCheckinPage())),
        ),
        _MenuCard(
          icon: Icons.settings,
          title: 'ڕێکخستنەکان',
          subtitle: 'دەنگ چالاکە / بێدەنگە',
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const SettingsPage())),
        ),
        _MenuCard(
          icon: Icons.menu_book,
          title: 'مێژووی کوردی',
          subtitle: '٢٠ بابەت • بخوێنەرەوە',
          onTap: () => onOpen(4),
        ),
        _MenuCard(
          icon: Icons.account_circle,
          title: 'هەژمار و پێشەنگەکان',
          subtitle: 'ناو، شار و خاڵەکانت',
          onTap: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const AccountPage())),
        ),
        if (seasonalEvent(DateTime.now()) case final ev?) ...[
          Card(
            color: kCard,
            child: ListTile(
              leading: Text(ev.emoji, style: const TextStyle(fontSize: 28)),
              title: Text(
                ev.title,
                style: const TextStyle(color: kGold, fontSize: 19),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        _MenuCard(
          icon: Icons.map,
          title: 'نەخشەی کوردستان',
          subtitle: '٢٤٢ شار و قەزا و ناحیە بە وێنەوە',
          onTap: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const MapPage())),
        ),
        _MenuCard(
          icon: Icons.lightbulb,
          title: 'فرۆشگای هینت',
          subtitle: 'هینت بە دراو بکڕە',
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const HintShopPage())),
        ),
        _MenuCard(
          icon: Icons.sports_esports,
          title: 'دوئێلی هاوڕێ',
          subtitle: 'کۆد بنێرە، هەمان پەزڵ، کەمتر جووڵە براوەیە',
          onTap: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const DuelPage())),
        ),
        _MenuCard(
          icon: Icons.shopping_bag,
          title: 'فرۆشگا',
          subtitle: 'دراو، هینت و پاکێجی تایبەت',
          onTap: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const ShopPage())),
        ),
        const AdsPlaceholder(),
        const SizedBox(height: 18),
        const Text(
          'دروستکراوە لەلایەن هێدی حاجی • Hedi Haji',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white54),
        ),
      ],
    );
  }
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: kCard,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 10,
        ),
        leading: CircleAvatar(
          backgroundColor: kGold,
          child: Icon(icon, color: kBg),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.bold,
            color: kCream,
          ),
        ),
        subtitle: Text(subtitle, style: const TextStyle(color: Colors.white70)),
        trailing: const Icon(Icons.chevron_left, color: kGold),
        onTap: onTap,
      ),
    );
  }
}

class _PageTitle extends StatelessWidget {
  const _PageTitle(this.title, this.subtitle);
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontFamily: 'NotoKufiArabic',
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: kCream,
            ),
          ),
          Text(subtitle, style: const TextStyle(color: Colors.white70)),
        ],
      ),
    );
  }
}

/// 1000 levels in 10 chapters (+ 40 premium), real pictures and grids
/// imported from the web game.
class LevelsPage extends StatefulWidget {
  const LevelsPage({super.key});

  @override
  State<LevelsPage> createState() => _LevelsPageState();
}

class _LevelsPageState extends State<LevelsPage> {
  int _chapter = 0;

  @override
  Widget build(BuildContext context) {
    return DataBuilder(
      builder: (data) {
        final levels = data.levels.where((l) => l.chapter == _chapter).toList();
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const _PageTitle('ئاستەکان', '١٠٠٠ ئاست لە ١٠ بەشدا'),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: data.chapters.length + 1,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final label = i < data.chapters.length
                      ? '${locNum(i + 1, AppStore.instance.lang)}. ${loc(data.chapters[i], AppStore.instance.lang)}'
                      : 'تایبەت ⭐';
                  return ChoiceChip(
                    label: Text(label),
                    selected: _chapter == i,
                    selectedColor: kGold,
                    onSelected: (_) => setState(() => _chapter = i),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
              ),
              itemCount: levels.length,
              itemBuilder: (context, i) {
                final level = levels[i];
                final picture = data.pictures[level.picture];
                return InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => Directionality(
                        textDirection: AppStore.instance.lang.isRtl
                            ? TextDirection.rtl
                            : TextDirection.ltr,
                        child: PuzzlePlayPage(data: data, level: level),
                      ),
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(picture.asset, fit: BoxFit.cover),
                        Container(color: Colors.black38),
                        if (AppStore.instance.completedLevels.contains(
                          level.level,
                        ))
                          const Positioned(
                            top: 4,
                            right: 4,
                            child: Icon(
                              Icons.check_circle,
                              color: kGold,
                              size: 20,
                            ),
                          ),
                        Center(
                          child: Text(
                            locNum(level.level, AppStore.instance.lang),
                            style: const TextStyle(
                              fontFamily: 'NotoKufiArabic',
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: kCream,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

/// Sliding picture puzzle for one level (grid from the web game data).
class PuzzlePlayPage extends StatefulWidget {
  const PuzzlePlayPage({super.key, required this.data, required this.level});
  final GameData data;
  final LevelDef level;

  @override
  State<PuzzlePlayPage> createState() => _PuzzlePlayPageState();
}

class _PuzzlePlayPageState extends State<PuzzlePlayPage> {
  late final int _n = widget.level.grid('medium');
  late List<int> _tiles;
  int _moves = 0;
  bool _peek = false;
  String _mode = 'slide'; // slide | arrange (combined puzzle, options inside)
  int? _picked;

  Picture get _picture => widget.data.pictures[widget.level.picture];
  int get _count => _n * _n;

  bool get _won {
    if (_mode == 'arrange') {
      for (var i = 0; i < _count; i++) {
        if (_tiles[i] != i) return false;
      }
      return true;
    }
    for (var i = 0; i < _count - 1; i++) {
      if (_tiles[i] != i + 1) return false;
    }
    return _tiles[_count - 1] == 0;
  }

  void _shuffleArrange() {
    final tiles = List.generate(_count, (i) => i)..shuffle();
    if (_tiles.length == _count && tiles.every((t) => tiles[t] == t)) {
      final t = tiles[0];
      tiles[0] = tiles[1];
      tiles[1] = t;
    }
    setState(() {
      _tiles = tiles;
      _moves = 0;
      _picked = null;
      _rewarded = false;
    });
  }

  void _setMode(String mode) {
    setState(() => _mode = mode);
    if (mode == 'arrange') {
      _shuffleArrange();
    } else {
      _tiles = List.generate(_count, (i) => (i + 1) % _count);
      _rewarded = false;
      _shuffle();
    }
  }

  void _shuffle() {
    final rng = Random();
    final tiles = List.generate(_count, (i) => (i + 1) % _count);
    var blank = _count - 1;
    for (var step = 0; step < _count * 30; step++) {
      final options = <int>[];
      final r = blank ~/ _n, c = blank % _n;
      if (r > 0) options.add(blank - _n);
      if (r < _n - 1) options.add(blank + _n);
      if (c > 0) options.add(blank - 1);
      if (c < _n - 1) options.add(blank + 1);
      final pick = options[rng.nextInt(options.length)];
      tiles[blank] = tiles[pick];
      tiles[pick] = 0;
      blank = pick;
    }
    setState(() {
      _tiles = tiles;
      _moves = 0;
    });
  }

  @override
  void initState() {
    super.initState();
    _tiles = List.generate(_count, (i) => (i + 1) % _count);
    WidgetsBinding.instance.addPostFrameCallback((_) => _shuffle());
  }

  bool _rewarded = false;

  void _tap(int index) {
    if (_mode == 'arrange') {
      if (_picked == null) {
        setState(() => _picked = index);
        return;
      }
      final first = _picked!;
      setState(() {
        final tmp = _tiles[first];
        _tiles[first] = _tiles[index];
        _tiles[index] = tmp;
        _picked = null;
        _moves++;
      });
      if (_won && !_rewarded) {
        _rewarded = true;
        AppStore.instance.completeLevel(widget.level.level);
      }
      return;
    }
    final blank = _tiles.indexOf(0);
    final r = index ~/ _n, c = index % _n;
    final br = blank ~/ _n, bc = blank % _n;
    if ((r - br).abs() + (c - bc).abs() != 1) return;
    setState(() {
      _tiles[blank] = _tiles[index];
      _tiles[index] = 0;
      _moves++;
    });
    if (_won && !_rewarded) {
      _rewarded = true;
      AppStore.instance.completeLevel(widget.level.level);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'ئاستی ${kuNum(widget.level.level)} • ${ku(_picture.name)}',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'جووڵەکان: ${kuNum(_moves)} • $_n×$_n',
            style: const TextStyle(fontSize: 17, color: kGold),
          ),
          const SizedBox(height: 10),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'slide',
                label: Text('سلاید'),
                icon: Icon(Icons.swap_horiz),
              ),
              ButtonSegment(
                value: 'arrange',
                label: Text('ڕێکخستنەوە'),
                icon: Icon(Icons.grid_view),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: (v) => _setMode(v.first),
          ),
          const SizedBox(height: 14),
          AspectRatio(
            aspectRatio: 1,
            child: _peek || _won
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.asset(_picture.asset, fit: BoxFit.cover),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final tile = constraints.maxWidth / _n;
                      return GridView.builder(
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: _n,
                          mainAxisSpacing: 3,
                          crossAxisSpacing: 3,
                        ),
                        itemCount: _count,
                        itemBuilder: (context, i) {
                          final value = _tiles[i];
                          if (value == 0) {
                            return const DecoratedBox(
                              decoration: BoxDecoration(
                                color: Color(0xFF08150F),
                                borderRadius: BorderRadius.all(
                                  Radius.circular(8),
                                ),
                              ),
                            );
                          }
                          final home = _mode == 'arrange' ? value : value - 1;
                          final row = home ~/ _n, col = home % _n;
                          return InkWell(
                            onTap: () => _tap(i),
                            child: Container(
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: _picked == i
                                      ? kGold
                                      : Colors.transparent,
                                  width: 3,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Stack(
                                  children: [
                                    Positioned(
                                      // RTL: first column is on the right.
                                      right: -col * tile,
                                      top: -row * tile,
                                      width: tile * _n,
                                      height: tile * _n,
                                      child: Image.asset(
                                        _picture.asset,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
          const SizedBox(height: 16),
          if (_won) ...[
            Text(
              S(AppStore.instance.lang).won,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, color: kGold),
            ),
            const SizedBox(height: 10),
            Text(
              ku(_picture.info),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _mode == 'arrange' ? _shuffleArrange : _shuffle,
                  icon: const Icon(Icons.shuffle),
                  label: const Text('دووبارە تێکەڵ بکە'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => setState(() => _peek = !_peek),
                  icon: const Icon(Icons.visibility),
                  label: Text(_peek ? 'بگەڕێوە' : 'سەیرکردن'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () {
              if (AppStore.instance.useHint()) {
                setState(() => _peek = true);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('هینتت نەماوە — لە فرۆشگا بیکڕە'),
                  ),
                );
              }
            },
            icon: const Icon(Icons.lightbulb, color: kGold),
            label: Text('هینت بەکاربهێنە (${kuNum(AppStore.instance.hints)})'),
          ),
        ],
      ),
    );
  }
}

/// Quiz session of 10 questions drawn from the real 597 imported
/// questions (correct answer is first in the data; options are shuffled).
class QuizPage extends StatefulWidget {
  const QuizPage({super.key});

  @override
  State<QuizPage> createState() => _QuizPageState();
}

class _QuizPageState extends State<QuizPage> {
  List<QuizQuestion>? _session;
  List<String> _options = const [];
  int _q = 0;
  int _score = 0;
  String? _picked;

  void _start(GameData data) {
    final pool = [...data.quiz]..shuffle(Random());
    _session = pool.take(10).toList();
    _q = 0;
    _score = 0;
    _picked = null;
    _shuffleOptions();
  }

  List<String> _text(QuizQuestion q) =>
      q.text[AppStore.instance.lang.code] ?? q.kuText;

  void _shuffleOptions() {
    final t = _text(_session![_q]);
    _options = [t[1], t[2], t[3]]..shuffle(Random());
  }

  @override
  Widget build(BuildContext context) {
    return DataBuilder(
      builder: (data) {
        if (_session == null) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => setState(() => _start(data)),
          );
          return const Center(child: CircularProgressIndicator(color: kGold));
        }
        if (_q >= _session!.length) {
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('🎉', style: TextStyle(fontSize: 56)),
                Text(
                  'ئەنجامەکەت: ${kuNum(_score)} لە ${kuNum(_session!.length)}',
                  style: const TextStyle(fontSize: 24, color: kCream),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => setState(() => _start(data)),
                  child: Text(S(AppStore.instance.lang).again),
                ),
              ],
            ),
          );
        }
        final question = _session![_q];
        final correct = _text(question)[1];
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _PageTitle(
              'پرسیار و وەڵام',
              '${kuNum(data.quiz.length)} پرسیار • هەر جارێک ١٠ پرسیار',
            ),
            Text(
              'پرسیاری ${kuNum(_q + 1)} لە ${kuNum(_session!.length)} • خاڵ: ${kuNum(_score)}',
              style: const TextStyle(color: kGold, fontSize: 16),
            ),
            const SizedBox(height: 14),
            if (question.pic != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Image.asset(
                  data.pictures[question.pic!].asset,
                  height: 180,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(height: 12),
            ],
            Card(
              color: kCard,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  _text(question)[0],
                  style: const TextStyle(fontSize: 21, color: kCream),
                ),
              ),
            ),
            const SizedBox(height: 12),
            for (final option in _options)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _picked == null
                        ? kCard
                        : option == correct
                        ? kGreen
                        : option == _picked
                        ? Colors.red.shade800
                        : kCard,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  onPressed: _picked != null
                      ? null
                      : () => setState(() {
                          _picked = option;
                          if (option == correct) _score++;
                        }),
                  child: Text(
                    option,
                    style: const TextStyle(fontSize: 18, color: kCream),
                  ),
                ),
              ),
            if (_picked != null)
              FilledButton(
                onPressed: () => setState(() {
                  _picked = null;
                  _q++;
                  if (_q < _session!.length) {
                    _shuffleOptions();
                  } else {
                    AppStore.instance.recordQuizScore(_score);
                  }
                }),
                child: Text(S(AppStore.instance.lang).nextQuestion),
              ),
          ],
        );
      },
    );
  }
}

/// All 266 album cards (24 picture + 242 place) with search.
class AlbumPage extends StatefulWidget {
  const AlbumPage({super.key});

  @override
  State<AlbumPage> createState() => _AlbumPageState();
}

class _AlbumPageState extends State<AlbumPage> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    return DataBuilder(
      builder: (data) {
        final cards = data.album
            .where((c) => _search.isEmpty || c.name.contains(_search))
            .toList();
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _PageTitle(
              S(AppStore.instance.lang).albumTitle,
              '${kuNum(data.album.length)} کارت • وێنە و شوێنەکان',
            ),
            TextField(
              onChanged: (v) => setState(() => _search = v.trim()),
              decoration: InputDecoration(
                hintText: S(AppStore.instance.lang).searchHint,
                prefixIcon: const Icon(Icons.search, color: kGold),
                filled: true,
                fillColor: kCard,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 16),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.85,
              ),
              itemCount: cards.length,
              itemBuilder: (context, i) {
                final card = cards[i];
                final picIndex = card.kind == 'picture'
                    ? int.tryParse(card.id.substring(3))
                    : null;
                final cardAsset =
                    card.photoAsset ??
                    (picIndex != null &&
                            picIndex >= 1 &&
                            picIndex <= data.pictures.length
                        ? data.pictures[picIndex - 1].asset
                        : null);
                return InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _showCard(context, data, card),
                  child: Card(
                    color: kCard,
                    margin: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        Expanded(
                          child: cardAsset != null
                              ? Image.asset(
                                  cardAsset,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                )
                              : const Center(
                                  child: Icon(
                                    Icons.location_city,
                                    color: kGold,
                                    size: 34,
                                  ),
                                ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(6),
                          child: Text(
                            card.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14, color: kCream),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }

  void _showCard(BuildContext context, GameData data, AlbumCard card) {
    final picIndex = card.kind == 'picture'
        ? int.tryParse(card.id.substring(3))
        : null;
    final cardAsset =
        card.photoAsset ??
        (picIndex != null && picIndex >= 1 && picIndex <= data.pictures.length
            ? data.pictures[picIndex - 1].asset
            : null);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: kCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Directionality(
        textDirection: AppStore.instance.lang.isRtl
            ? TextDirection.rtl
            : TextDirection.ltr,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (cardAsset != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.asset(
                    cardAsset,
                    height: 200,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: 14),
              ],
              Text(
                card.name,
                style: const TextStyle(
                  fontFamily: 'NotoKufiArabic',
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: kCream,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                card.text,
                style: const TextStyle(fontSize: 17, color: Colors.white70),
              ),
              const SizedBox(height: 10),
              _CardListenButton(order: card.order),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }
}

/// Play/stop this card's Kurdish narration from its batch MP3.
class _CardListenButton extends StatelessWidget {
  const _CardListenButton({required this.order});
  final int order;

  @override
  Widget build(BuildContext context) {
    final t = S(AppStore.instance.lang);
    return FutureBuilder<CardAudio?>(
      future: CardAudioPlayer.forAlbumOrder(order),
      builder: (context, snap) {
        final card = snap.data;
        if (card == null) return const SizedBox.shrink();
        return StreamBuilder<String?>(
          stream: CardAudioPlayer.instance.changes,
          builder: (context, playing) {
            final isPlaying = CardAudioPlayer.instance.playingCode == card.code;
            return FilledButton.icon(
              onPressed: () => isPlaying
                  ? CardAudioPlayer.instance.stop()
                  : CardAudioPlayer.instance.play(card),
              icon: Icon(isPlaying ? Icons.stop : Icons.play_arrow),
              label: Text(isPlaying ? t.stop : t.listen),
            );
          },
        );
      },
    );
  }
}

/// All 20 history articles with full Kurdish text.
class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return DataBuilder(
      builder: (data) {
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _PageTitle(
              S(AppStore.instance.lang).historyTitle,
              '${kuNum(data.history.length)} بابەت • خوێندنەوە',
            ),
            for (final article in data.history)
              Card(
                color: kCard,
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset(
                      _articleAsset(data, article),
                      width: 56,
                      height: 56,
                      fit: BoxFit.cover,
                    ),
                  ),
                  title: Text(
                    loc(article.title, AppStore.instance.lang),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: kCream,
                    ),
                  ),
                  subtitle: Text(
                    loc(article.era, AppStore.instance.lang),
                    style: const TextStyle(color: kGold),
                  ),
                  trailing: const Icon(Icons.chevron_left, color: kGold),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => Directionality(
                        textDirection: AppStore.instance.lang.isRtl
                            ? TextDirection.rtl
                            : TextDirection.ltr,
                        child: HistoryArticlePage(data: data, article: article),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

String _articleAsset(GameData data, HistoryArticle article) {
  if (article.img != null) return 'assets/pictures/${article.img}';
  if (article.pic is int) return data.pictures[article.pic as int].asset;
  return 'assets/pictures/kurdistan-map-clean.webp';
}

class HistoryArticlePage extends StatelessWidget {
  const HistoryArticlePage({
    super.key,
    required this.data,
    required this.article,
  });
  final GameData data;
  final HistoryArticle article;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(loc(article.title, AppStore.instance.lang))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Image.asset(
              _articleAsset(data, article),
              height: 220,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            loc(article.era, AppStore.instance.lang),
            style: const TextStyle(color: kGold, fontSize: 15),
          ),
          const SizedBox(height: 6),
          Text(
            loc(article.title, AppStore.instance.lang),
            style: const TextStyle(
              fontFamily: 'NotoKufiArabic',
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: kCream,
            ),
          ),
          const SizedBox(height: 12),
          FutureBuilder<String?>(
            future: HistoryAudio.assetFor(article.id),
            builder: (context, snap) => FilledButton.icon(
              onPressed: () async {
                final asset = snap.data;
                if (asset == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(S(AppStore.instance.lang).voiceSoon),
                    ),
                  );
                } else {
                  await HistoryAudioPlayer.instance.toggle(article.id, asset);
                }
              },
              icon: const Icon(Icons.volume_up),
              label: Text(S(AppStore.instance.lang).listen),
            ),
          ),
          const SizedBox(height: 12),
          for (final paragraph
              in article.body[AppStore.instance.lang.code] ??
                  article.body['ku'] ??
                  const <String>[]) ...[
            Text(
              paragraph,
              style: const TextStyle(
                fontSize: 18,
                height: 1.7,
                color: Colors.white70,
              ),
            ),
            const SizedBox(height: 12),
          ],
          Card(
            color: kCard,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '${S(AppStore.instance.lang).didYouKnow} ${loc(article.fact, AppStore.instance.lang)}',
                style: const TextStyle(fontSize: 16, color: kGold),
              ),
            ),
          ),
          if (article.sourceName.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              '${S(AppStore.instance.lang).source}: ${article.sourceName}',
              style: const TextStyle(color: Colors.white54),
            ),
          ],
        ],
      ),
    );
  }
}
