import 'dart:async';
import 'dart:math';

import 'package:cupertino_ui/cupertino_ui.dart' as cup;
import 'package:flutter_localizations/flutter_localizations.dart' as fl;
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
  // Only the app store blocks the first frame: language, progress and
  // the music choice are needed to render/play correctly.
  await AppStore.instance.load();
  AppStore.onSync = SyncQueue.instance.enqueue;
  AppStore.onDeleteLocalData = () async {
    await SyncQueue.instance.clearAll();
    await DuelStore.instance.clearAll();
  };
  runApp(const GeshtiApp());
  // Deferred until after runApp so none of these delay the first
  // frame. Each runs independently: a slow/failed one cannot block
  // the others. SyncQueue/DuelStore loads are race-safe against
  // enqueues/creates that happen while they are still loading.
  unawaited(
    SyncQueue.instance.load().then(
      (_) => SyncQueue.instance.flush(),
    ), // flush is a no-op while offline; sends when backend live
  );
  unawaited(DuelStore.instance.load());
  if (AppStore.instance.music != 'none') {
    unawaited(MusicPlayer.instance.play(AppStore.instance.music));
  }
}

const kBg = Color(0xFF0C100C);
const kCard = Color(0xFF171E17);
const kGreen = Color(0xFF1F9D55);
const kGold = Color(0xFFF2B705);
const kCream = Color(0xFFF5EFDD);

/// Flutter has no built-in `ckb` Material/Cupertino strings yet, so
/// Central Kurdish reuses the Arabic (RTL) system strings while all
/// app UI text stays Sorani.
class _CkbMaterialDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const _CkbMaterialDelegate();
  @override
  bool isSupported(Locale locale) =>
      ['ckb', 'ar', 'en'].contains(locale.languageCode);
  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      GlobalMaterialLocalizations.delegate.load(
        locale.languageCode == 'ckb' ? const Locale('ar') : locale,
      );
  @override
  bool shouldReload(_CkbMaterialDelegate old) => false;
}

class _CkbCupertinoDelegate
    extends LocalizationsDelegate<cup.CupertinoLocalizations> {
  const _CkbCupertinoDelegate();
  @override
  bool isSupported(Locale locale) =>
      ['ckb', 'ar', 'en'].contains(locale.languageCode);
  @override
  Future<cup.CupertinoLocalizations> load(Locale locale) => cup
      .GlobalCupertinoLocalizations
      .delegate
      .load(locale.languageCode == 'ckb' ? const Locale('ar') : locale);
  @override
  bool shouldReload(_CkbCupertinoDelegate old) => false;
}

/// Rebuilds [MaterialApp] only when the language actually changes.
/// Other [AppStore] notifications (coins, difficulty, progress, ...)
/// are handled by scoped listeners in the pages that display them,
/// so they no longer rebuild the whole app/navigator.
class GeshtiApp extends StatefulWidget {
  const GeshtiApp({super.key});

  @override
  State<GeshtiApp> createState() => _GeshtiAppState();
}

class _GeshtiAppState extends State<GeshtiApp> {
  AppLang _lang = AppStore.instance.lang;

  static final _theme = ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: kBg,
    // Vazirmatn primary (bundled, OFL), Noto Sans Arabic fallback.
    fontFamily: 'Vazirmatn',
    fontFamilyFallback: const ['NotoSansArabic'],
    colorScheme: ColorScheme.fromSeed(
      seedColor: kGreen,
      brightness: Brightness.dark,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: kBg,
      foregroundColor: kCream,
      elevation: 0,
    ),
  );

  @override
  void initState() {
    super.initState();
    AppStore.instance.addListener(_onStoreChanged);
  }

  @override
  void dispose() {
    AppStore.instance.removeListener(_onStoreChanged);
    super.dispose();
  }

  void _onStoreChanged() {
    final lang = AppStore.instance.lang;
    if (lang != _lang) setState(() => _lang = lang);
  }

  @override
  Widget build(BuildContext context) {
    // Pick up a language set directly on the store (no notification)
    // whenever this widget rebuilds for another reason.
    final lang = _lang = AppStore.instance.lang;
    return MaterialApp(
      title: 'Kurd Journey',
      debugShowCheckedModeBanner: false,
      // Central Kurdish (Sorani) default: lang=ckb, RTL root below.
      locale: Locale(lang.languageTag),
      supportedLocales: const [Locale('ckb'), Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        _CkbMaterialDelegate(),
        _CkbCupertinoDelegate(),
        fl.GlobalWidgetsLocalizations.delegate,
      ],
      builder:
          (context, child) => Directionality(
            textDirection: lang.isRtl ? TextDirection.rtl : TextDirection.ltr,
            child: MediaQuery.withClampedTextScaling(
              minScaleFactor: 0.85,
              maxScaleFactor: 1.3,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
      theme: _theme,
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
    // Listen to the store: bottom-nav labels must refresh when the
    // language changes in Settings (the shell itself is const, so a
    // MaterialApp rebuild alone never rebuilds this page).
    return ListenableBuilder(
      listenable: AppStore.instance,
      builder: (context, _) {
        final pages = <Widget>[
          HomePage(onOpen: (i) => setState(() => _index = i)),
          const LevelsPage(),
          const RewardsPage(),
          LeadersPage(
            onReviewMistakes:
                () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder:
                        (_) => Directionality(
                          textDirection:
                              AppStore.instance.lang.isRtl
                                  ? TextDirection.rtl
                                  : TextDirection.ltr,
                          child: const ReviewMistakesPage(),
                        ),
                  ),
                ),
          ),
          const AccountPage(),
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
                icon: const Icon(Icons.card_giftcard),
                label: S(AppStore.instance.lang).rewards,
              ),
              NavigationDestination(
                icon: const Icon(Icons.emoji_events),
                label: S(AppStore.instance.lang).leaders,
              ),
              NavigationDestination(
                icon: const Icon(Icons.person),
                label: S(AppStore.instance.lang).account,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Loads the imported game data, showing a spinner meanwhile.
/// The future is created once in [State.initState] (and [GameData]
/// caches it globally), so rebuilds never restart or resubscribe
/// to the load.
class DataBuilder extends StatefulWidget {
  const DataBuilder({super.key, required this.builder});
  final Widget Function(GameData data) builder;

  @override
  State<DataBuilder> createState() => _DataBuilderState();
}

class _DataBuilderState extends State<DataBuilder> {
  late final Future<GameData> _future = GameData.load();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<GameData>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: Text('${tr('هەڵە', 'خطأ', 'Error')}: ${snap.error}'),
          );
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator(color: kGold));
        }
        return widget.builder(snap.data!);
      },
    );
  }
}

/// Scoped store listener: coins/difficulty/music/completed/lang shown
/// here stay current without rebuilding the whole MaterialApp.
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.onOpen});
  final ValueChanged<int> onOpen;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  @override
  void initState() {
    super.initState();
    AppStore.instance.addListener(_onStoreChanged);
  }

  @override
  void dispose() {
    AppStore.instance.removeListener(_onStoreChanged);
    super.dispose();
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final t = S(store.lang);
    final screenWidth = MediaQuery.sizeOf(context).width;
    void go(Widget w) => Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            (_) => Directionality(
              textDirection:
                  store.lang.isRtl ? TextDirection.rtl : TextDirection.ltr,
              child: w,
            ),
      ),
    );

    // The player's real current level: the first level not yet
    // completed (premium levels start at 1001 and are not counted).
    var currentLevel = 1000;
    for (var i = 1; i <= 1000; i++) {
      if (!store.completedLevels.contains(i)) {
        currentLevel = i;
        break;
      }
    }
    Future<void> openCurrentLevel() async {
      final data = await GameData.load();
      if (!mounted) return;
      final level = data.levels.firstWhere((l) => l.level == currentLevel);
      go(PuzzlePlayPage(data: data, level: level));
    }

    final gameCards = <_HomeCardData>[
      _HomeCardData(
        title: tr('ئاستەکان', 'المستويات', 'Levels'),
        subtitle: tr(
          '١٠٠٠ ئاست - ١٠ بەش',
          '١٠٠٠ مستوى - ١٠ فصول',
          '1000 levels - 10 chapters',
        ),
        image: 'assets/pictures/levels.webp',
        alignment: const Alignment(0, -0.3),
        onTap: () => widget.onOpen(1),
      ),
      _HomeCardData(
        title: tr('پرسیار و وەڵام', 'الأسئلة والأجوبة', 'Questions & Answers'),
        subtitle: tr('٥٩٧ پرسیار', '٥٩٧ سؤالاً', '597 questions'),
        image: 'assets/pictures/quiz.webp',
        alignment: const Alignment(0, -0.3),
        onTap: () => go(const QuizPage()),
      ),
      _HomeCardData(
        title: tr('پەزڵی پارچەکان', 'أحجية القطع', 'Jigsaw Puzzle'),
        subtitle: tr(
          '١٢ / ٢٤ / ٤٨ پارچە',
          '١٢ / ٢٤ / ٤٨ قطعة',
          '12 / 24 / 48 pieces',
        ),
        image: 'assets/pictures/jigsaw.webp',
        alignment: const Alignment(0, -0.3),
        onTap: () => go(const JigsawPage()),
      ),
      _HomeCardData(
        title: tr('دامەی کوردی', 'الداما الكردية', 'Kurdish Dama'),
        subtitle: tr(
          'بەرامبەر کۆمپیوتەر',
          'ضد الكمبيوتر',
          'Against the computer',
        ),
        image: 'assets/pictures/dama.webp',
        alignment: const Alignment(0, -0.2),
        onTap: () => go(const DamaPage()),
      ),
      _HomeCardData(
        title: tr('بیرەوەری', 'الذاكرة', 'Memory'),
        subtitle: tr(
          'وێنەکان بدۆزەرەوە',
          'اعثر على الصور',
          'Find the pictures',
        ),
        image: 'assets/pictures/memory.webp',
        alignment: const Alignment(0, -0.3),
        onTap: () => go(const MemoryPage()),
      ),
      _HomeCardData(
        title: tr('یاریی وشە', 'لعبة الكلمات', 'Word Game'),
        subtitle: tr('پیتەکان ڕێک بخە', 'رتّب الحروف', 'Arrange the letters'),
        image: 'assets/pictures/word.webp',
        alignment: const Alignment(0, -0.1),
        onTap: () => go(const WordPage()),
      ),
    ];

    final discoverCards = <_HomeCardData>[
      _HomeCardData(
        title: tr('ئەلبووم', 'الألبوم', 'Album'),
        subtitle: tr('٢٦٦ کارت', '٢٦٦ بطاقة', '266 cards'),
        image: 'assets/pictures/album.webp',
        alignment: const Alignment(0, -0.4),
        onTap: () => go(const AlbumPage()),
      ),
      _HomeCardData(
        title: tr('مێژوو', 'التاريخ', 'History'),
        subtitle: tr('٢٠ بابەت', '٢٠ موضوعاً', '20 topics'),
        image: 'assets/pictures/history.webp',
        alignment: const Alignment(0, -0.2),
        onTap: () => go(const HistoryPage()),
      ),
      _HomeCardData(
        title: tr('نەخشە', 'الخريطة', 'Map'),
        subtitle: tr('٢٤٢ شوێن', '٢٤٢ مكاناً', '242 places'),
        image: 'assets/pictures/map.webp',
        alignment: const Alignment(0, -0.25),
        onTap: () => go(const MapPage()),
      ),
    ];

    // About 160dp wide, but narrow enough that the next card peeks
    // in from the edge even at 360dp.
    final discoverWidth = (screenWidth * 0.42).clamp(148.0, 160.0);

    return ListView(
      scrollCacheExtent: ScrollCacheExtent.pixels(800),
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        // Top bar: app name, coins, settings gear.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.asset(
                  'assets/icon.png',
                  width: 44,
                  height: 44,
                  cacheWidth: 132,
                  cacheHeight: 132,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'گەشتی کوردستان',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Vazirmatn',
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: kCream,
                      ),
                    ),
                    const Text(
                      'Kurd Journey',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: Colors.white70),
                    ),
                  ],
                ),
              ),
              Chip(
                avatar: const Icon(Icons.monetization_on, color: kGold),
                label: Text(
                  '${locNum(store.coins, store.lang)} ${t.coins}',
                  style: const TextStyle(color: kCream),
                ),
              ),
              IconButton(
                tooltip: tr('ڕێکخستنەکان', 'الإعدادات', 'Settings'),
                icon: const Icon(Icons.settings, color: kCream),
                onPressed: () => go(const SettingsPage()),
              ),
            ],
          ),
        ),
        if (!store.onboardingSeen)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Card(
              color: kCard,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(
                        '👋 بەخێربێیت بۆ گەشتی کوردستان!',
                        '👋 مرحباً بك في رحلة كردستان!',
                        '👋 Welcome to Kurd Journey!',
                      ),
                      style: const TextStyle(
                        color: kCream,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      tr(
                        '١. ئاستێک هەڵبژێرە و پەزڵەکە تەواو بکە.\n٢. هەموو ڕۆژێک بگەڕێوە بۆ زنجیرە و ئامانجی ڕۆژانە.\n٣. هەڵەکانت لە «دووبارەکردنەوەی هەڵەکان» دووبارە بکەرەوە.',
                        '١. اختر مستوى وأكمل الأحجية.\n٢. عد كل يوم للسلسلة والهدف اليومي.\n٣. راجع أخطاءك في «مراجعة الأخطاء».',
                        '1. Pick a level and complete the puzzle.\n2. Come back daily for your streak and daily goal.\n3. Review your mistakes in Review Mistakes.',
                      ),
                      style: const TextStyle(
                        color: Colors.white70,
                        height: 1.6,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        FilledButton(
                          onPressed: () {
                            store.markOnboardingSeen();
                            widget.onOpen(1);
                          },
                          child: Text(tr('دەست پێ بکە', 'ابدأ', 'Start')),
                        ),
                        const SizedBox(width: 10),
                        TextButton(
                          onPressed: store.markOnboardingSeen,
                          child: Text(tr('دوایی', 'لاحقاً', 'Later')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),

        // 1. Hero: continue at the player's real current level.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: _HomePhotoCard(
            height: 220,
            image: 'assets/pictures/continue.webp',
            alignment: const Alignment(0, -0.2),
            title: tr('بەردەوام بە', 'تابع', 'Continue'),
            subtitle: tr(
              'ئاستی ${locNum(currentLevel, store.lang)}',
              'المستوى ${locNum(currentLevel, store.lang)}',
              'Level ${locNum(currentLevel, store.lang)}',
            ),
            titleSize: 28,
            onTap: openCurrentLevel,
            action: FilledButton(
              onPressed: openCurrentLevel,
              style: FilledButton.styleFrom(
                backgroundColor: kGold,
                foregroundColor: Colors.black,
                minimumSize: const Size(140, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              child: Text(
                tr('دەست پێ بکە', 'ابدأ', 'Start'),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        ),

        // 2. Daily puzzle.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: _HomePhotoCard(
            height: 120,
            image: 'assets/pictures/daily.webp',
            alignment: const Alignment(0, -0.35),
            title: tr('پەزڵی ڕۆژانە', 'الأحجية اليومية', 'Daily Puzzle'),
            subtitle: tr(
              'هەر ڕۆژێک خەڵات',
              'مكافأة كل يوم',
              'A reward every day',
            ),
            onTap: () => go(const DailyCheckinPage()),
          ),
        ),

        // Streak / daily goal, kept as a slim row.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Card(
            color: kCard,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: () => go(const DailyCheckinPage()),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            tr(
                              '🔥 زنجیرە: ${kuNum(store.streak(DateTime.now()))} ڕۆژ',
                              '🔥 السلسلة: ${kuNum(store.streak(DateTime.now()))} يوم',
                              '🔥 Streak: ${store.streak(DateTime.now())} days',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: kCream,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Text(
                          '🎯 ${locNum(store.activitiesOn(DateTime.now()), store.lang)} / ${locNum(store.dailyGoal, store.lang)}',
                          style: const TextStyle(
                            color: kGold,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: store.goalProgress(DateTime.now()),
                      color: kGold,
                      backgroundColor: Colors.white12,
                      minHeight: 10,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      store.reminderDue(DateTime.now())
                          ? tr(
                            '🔔 ئامانجی ئەمڕۆت هێشتا تەواو نەبووە — یارییەک بکە!',
                            '🔔 هدف اليوم لم يكتمل بعد — العب لعبة!',
                            '🔔 Today goal not complete yet — play a game!',
                          )
                          : store.goalMet(DateTime.now())
                          ? tr(
                            'ئامانجی ئەمڕۆ تەواو بوو 🎉',
                            'اكتمل هدف اليوم 🎉',
                            'Today goal complete 🎉',
                          )
                          : tr(
                            'ئامانجی ڕۆژانە و زنجیرەکەت لێرە دەبینیت',
                            'هدفك اليومي وسلسلتك هنا',
                            'Your daily goal and streak are here',
                          ),
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (seasonalEvent(DateTime.now()) case final ev?)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Card(
              color: kCard,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              child: ListTile(
                minTileHeight: 56,
                onTap: () => go(const DailyCheckinPage()),
                leading: Text(ev.emoji, style: const TextStyle(fontSize: 28)),
                title: Text(
                  ev.title,
                  style: const TextStyle(color: kGold, fontSize: 19),
                ),
              ),
            ),
          ),

        // 3. Games: 2-column grid of 6 equal cards.
        _HomeSectionTitle(tr('یارییەکان', 'الألعاب', 'Games')),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.02,
          ),
          itemCount: gameCards.length,
          itemBuilder: (context, i) => _HomeCardTile(data: gameCards[i]),
        ),

        // 4. Discover Kurdistan: horizontal scroll, next card peeking.
        _HomeSectionTitle(
          tr('کوردستان بناسە', 'اكتشف كردستان', 'Discover Kurdistan'),
        ),
        SizedBox(
          height: 196,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: discoverCards.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder:
                (context, i) => SizedBox(
                  width: discoverWidth,
                  child: _HomeCardTile(data: discoverCards[i]),
                ),
          ),
        ),

        // 5. My mistakes: slim row, hidden when nothing is waiting.
        if (store.missedCount > 0) ...[
          const SizedBox(height: 28),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Card(
              color: kCard,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              child: ListTile(
                minTileHeight: 64,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.asset(
                    'assets/pictures/mistakes.webp',
                    width: 56,
                    height: 56,
                    fit: BoxFit.cover,
                    alignment: const Alignment(0, -0.3),
                    cacheWidth: 168,
                  ),
                ),
                title: Text(
                  tr('هەڵەکانم', 'أخطائي', 'My Mistakes'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: kCream,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  tr(
                    '${kuNum(store.missedCount)} پرسیار چاوەڕێن',
                    '${kuNum(store.missedCount)} أسئلة بانتظارك',
                    '${store.missedCount} questions waiting',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70),
                ),
                trailing: Icon(
                  store.lang.isRtl ? Icons.chevron_left : Icons.chevron_right,
                  color: kCream,
                ),
                onTap: () => go(const ReviewMistakesPage()),
              ),
            ),
          ),
        ],

        // 6. Daily check-in, kept as it was (music/progress/how-to
        // live in this card too).
        const SizedBox(height: 28),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Card(
            color: kCard,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('تۆمارکردنی ڕۆژانە', 'التسجيل اليومي', 'Daily Check-in'),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: kCream,
                    ),
                  ),
                  Text(
                    tr(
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
                        ActionChip(
                          label: Text(dailyRewardChip(d, store.lang)),
                          backgroundColor:
                              d == store.checkInRewardPosition(DateTime.now())
                                  ? kGold
                                  : null,
                          labelStyle: TextStyle(
                            color:
                                d == store.checkInRewardPosition(DateTime.now())
                                    ? Colors.black
                                    : kCream,
                          ),
                          onPressed: () => go(const DailyCheckinPage()),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: () => go(const DailyCheckinPage()),
                    child: Text(
                      tr(
                        'خەڵاتی ئەمڕۆ وەربگرە',
                        'خذ مكافأة اليوم',
                        'Claim today reward',
                      ),
                    ),
                  ),
                  const Divider(height: 28),
                  Text(
                    tr(
                      '🎵 مۆسیقای گەشتەکە',
                      '🎵 موسيقى الرحلة',
                      '🎵 Journey Music',
                    ),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: kCream,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final x in [
                        (
                          'none',
                          tr('🔇 بێ مۆسیقا', '🔇 بلا موسيقى', '🔇 No music'),
                        ),
                        ('blwer', tr('🪈 بلوێر', '🪈 بلوير', '🪈 Blwer')),
                        ('shamshal', tr('🎶 شمشاڵ', '🎶 شمشال', '🎶 Shamshal')),
                        ('santur', tr('🪕 سەنتوور', '🪕 سنتور', '🪕 Santur')),
                      ])
                        ChoiceChip(
                          label: Text(x.$2),
                          selected: store.music == x.$1,
                          selectedColor: kGold,
                          onSelected: (_) {
                            store.setMusic(x.$1);
                            MusicPlayer.instance.play(x.$1);
                          },
                        ),
                    ],
                  ),
                  const Divider(height: 28),
                  Text(
                    tr(
                      'پێشکەوتن ${locNum(store.completedLevels.length, store.lang)} / ${locNum(1000, store.lang)}',
                      'التقدم ${locNum(store.completedLevels.length, store.lang)} / ${locNum(1000, store.lang)}',
                      'Progress ${store.completedLevels.length} / 1000',
                    ),
                    style: const TextStyle(color: kGold, fontSize: 18),
                  ),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                    value: store.completedLevels.length / 1000,
                    color: kGold,
                    backgroundColor: Colors.white12,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    tr(
                      '🧩 چۆن یاری دەکەیت؟\n١. ئاستی سەختی هەڵبژێرە: ئاسان، مامناوەند، قورس.\n٢. جۆری یاری هەڵبژێرە.\n٣. وێنەکە تەواو بکە یان وەڵامی ڕاست بدەرەوە — ئەستێرە و دراو کۆبکەرەوە!',
                      '🧩 كيف تلعب؟\n١. اختر الصعوبة: سهل، متوسط، صعب.\n٢. اختر نوع اللعبة.\n٣. أكمل الصورة أو أجب إجابة صحيحة — واجمع النجوم والعملات!',
                      '🧩 How to play?\n1. Choose a difficulty: easy, medium, hard.\n2. Choose a game type.\n3. Complete the picture or answer correctly — collect stars and coins!',
                    ),
                    style: const TextStyle(color: Colors.white70, height: 1.6),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Difficulty (only reachable from Home) + Hints / Account.
        const SizedBox(height: 28),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('🎚️ ئاستی سەختی', '🎚️ مستوى الصعوبة', '🎚️ Difficulty'),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: kCream,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final x in [
                    ('easy', tr('🟢 ئاسان', '🟢 سهل', '🟢 Easy')),
                    ('medium', tr('🟡 مامناوەند', '🟡 متوسط', '🟡 Medium')),
                    ('hard', tr('🔴 قورس', '🔴 صعب', '🔴 Hard')),
                  ])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: ChoiceChip(
                          label: Text(
                            x.$2,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          selected: store.difficulty == x.$1,
                          selectedColor: kGold,
                          onSelected: (_) => store.setDifficulty(x.$1),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                store.difficulty == 'easy'
                    ? tr(
                      'پەزڵی بچووکتر • ٣ سەیرکردنی خۆڕایی • خەڵات ١٠ دراو',
                      'أحجية أصغر • ٣ نظرات مجانية • مكافأة ١٠ عملات',
                      'Smaller puzzle • 3 free peeks • 10 coin reward',
                    )
                    : store.difficulty == 'hard'
                    ? tr(
                      'پەزڵی گەورەتر • سەیرکردنی خۆڕایی نییە • خەڵات ٤٠ دراو',
                      'أحجية أكبر • بلا نظرات مجانية • مكافأة ٤٠ عملة',
                      'Bigger puzzle • no free peeks • 40 coin reward',
                    )
                    : tr(
                      'پەزڵی مامناوەند • ١ سەیرکردنی خۆڕایی • خەڵات ٢٠ دراو',
                      'أحجية متوسطة • نظرة مجانية واحدة • مكافأة ٢٠ عملة',
                      'Medium puzzle • 1 free peek • 20 coin reward',
                    ),
                style: const TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.account_circle),
                    label: Text(
                      tr(
                        'هەژمار و پێشەنگەکان',
                        'الحساب والمتصدرون',
                        'Account & Leaders',
                      ),
                    ),
                    onPressed: () => go(const AccountPage()),
                  ),
                  ActionChip(
                    avatar: const CircleAvatar(
                      backgroundImage: AssetImage('assets/pictures/hints.webp'),
                    ),
                    label: Text(tr('ئاماژەکان', 'التلميحات', 'Hints')),
                    onPressed: () => go(const HintsPage()),
                  ),
                ],
              ),
            ],
          ),
        ),

        // 7. Friend duel last, dimmed, coming-soon badge.
        const SizedBox(height: 28),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Opacity(
            opacity: 0.55,
            child: _HomePhotoCard(
              height: 120,
              image: 'assets/pictures/duel.webp',
              alignment: const Alignment(0, -0.35),
              title: tr('ڕکابەریی هاوڕێ', 'تحدي صديق', 'Friend Duel'),
              subtitle: tr(
                'یاری لەگەڵ هاوڕێ',
                'العب مع صديق',
                'Play with a friend',
              ),
              badge: tr('بەم زووانە دێت', 'قادم قريباً', 'Coming soon'),
              onTap: () => go(const DuelPage()),
            ),
          ),
        ),

        const Padding(
          padding: EdgeInsets.fromLTRB(16, 28, 16, 0),
          child: JourneyBanner(),
        ),
        const Padding(
          padding: EdgeInsets.only(top: 16),
          child: Text(
            'دروستکراوە لەلایەن هێدی حاجی - Hedi Haji',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white54),
          ),
        ),
      ],
    );
  }
}

/// One home card's content.
class _HomeCardData {
  const _HomeCardData({
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.image,
    this.alignment = Alignment.center,
  });
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? image;
  final Alignment alignment;
}

class _HomeSectionTitle extends StatelessWidget {
  const _HomeSectionTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 28, 16, 12),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontFamily: 'Vazirmatn',
        fontSize: 24,
        fontWeight: FontWeight.bold,
        color: kCream,
      ),
    ),
  );
}

/// Press feedback: scale to 0.97 for 120ms, unless the system
/// reduced-motion setting (disableAnimations) is on.
class _PressScale extends StatefulWidget {
  const _PressScale({required this.child});
  final Widget child;
  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Listener(
      onPointerDown: (_) => setState(() => _down = true),
      onPointerUp: (_) => setState(() => _down = false),
      onPointerCancel: (_) => setState(() => _down = false),
      child: AnimatedScale(
        scale: _down && !reduced ? 0.97 : 1,
        duration: reduced ? Duration.zero : const Duration(milliseconds: 120),
        child: widget.child,
      ),
    );
  }
}

/// Shared photo card: radius 24, one overlay everywhere
/// (transparent at 40% height to black at 85% opacity at the
/// bottom), bold cream 1-line title, cream-75% 1-line subtitle.
class _HomePhotoCard extends StatelessWidget {
  const _HomePhotoCard({
    required this.height,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.image,
    this.alignment = Alignment.center,
    this.titleSize = 20,
    this.badge,
    this.action,
  });
  final double height;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? image;
  final Alignment alignment;
  final double titleSize;
  final String? badge;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Semantics(
        button: true,
        label: '$title، $subtitle',
        child: _PressScale(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: SizedBox(
              height: height,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (image != null)
                    LayoutBuilder(
                      builder:
                          (context, c) => Image.asset(
                            image!,
                            fit: BoxFit.cover,
                            alignment: alignment,
                            // Decode at display size, not full source.
                            cacheWidth:
                                (c.maxWidth *
                                        MediaQuery.devicePixelRatioOf(context))
                                    .round(),
                          ),
                    )
                  else
                    Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFF14532D), Color(0xFF0E2A1E)],
                        ),
                      ),
                    ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0xD9000000)],
                        stops: [0.4, 1],
                      ),
                    ),
                  ),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(onTap: onTap),
                  ),
                  if (badge != null)
                    PositionedDirectional(
                      top: 12,
                      start: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          badge!,
                          maxLines: 1,
                          style: const TextStyle(
                            color: kCream,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  PositionedDirectional(
                    start: 16,
                    end: 16,
                    bottom: 14,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: titleSize,
                            fontWeight: FontWeight.bold,
                            color: kCream,
                          ),
                        ),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            color: kCream.withValues(alpha: 0.75),
                          ),
                        ),
                        if (action != null) ...[
                          const SizedBox(height: 10),
                          action!,
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeCardTile extends StatelessWidget {
  const _HomeCardTile({required this.data});
  final _HomeCardData data;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder:
        (context, c) => _HomePhotoCard(
          height: c.maxHeight.isFinite ? c.maxHeight : 160,
          title: data.title,
          subtitle: data.subtitle,
          image: data.image,
          alignment: data.alignment,
          onTap: data.onTap,
        ),
  );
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
              fontFamily: 'Vazirmatn',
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

/// 1000 levels in 10 chapters (+ 40 extra), real pictures and grids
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
        // Scoped listener for completed-level ticks / language, and a
        // lazy sliver grid: only visible level tiles (of ~100 per
        // chapter) are built and decoded, instead of a shrink-wrapped
        // grid building every tile up front.
        return ListenableBuilder(
          listenable: AppStore.instance,
          builder:
              (context, _) => CustomScrollView(
                scrollCacheExtent: ScrollCacheExtent.pixels(600),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        children: [
                          _PageTitle(
                            S(AppStore.instance.lang).levels,
                            tr(
                              '١٠٠٠ ئاست لە ١٠ بەشدا',
                              '١٠٠٠ مستوى في ١٠ أقسام',
                              '1000 levels in 10 chapters',
                            ),
                          ),
                          SizedBox(
                            height: 44,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              scrollCacheExtent: ScrollCacheExtent.pixels(300),
                              itemCount: data.chapters.length + 1,
                              separatorBuilder:
                                  (_, _) => const SizedBox(width: 8),
                              itemBuilder: (context, i) {
                                final label =
                                    i < data.chapters.length
                                        ? '${locNum(i + 1, AppStore.instance.lang)}. ${loc(data.chapters[i], AppStore.instance.lang)}'
                                        : tr('زیاتر ⭐', 'المزيد ⭐', 'More ⭐');
                                return ChoiceChip(
                                  label: Text(label),
                                  selected: _chapter == i,
                                  selectedColor: kGold,
                                  onSelected:
                                      (_) => setState(() => _chapter = i),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    sliver: SliverGrid.builder(
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 4,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                          ),
                      itemCount: levels.length,
                      itemBuilder: (context, i) {
                        final level = levels[i];
                        final picture = data.pictures[level.picture];
                        return RepaintBoundary(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap:
                                level.premium
                                    ? () => ScaffoldMessenger.of(
                                      context,
                                    ).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          S(
                                            AppStore.instance.lang,
                                          ).premiumLocked,
                                        ),
                                      ),
                                    )
                                    : () => Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder:
                                            (_) => Directionality(
                                              textDirection:
                                                  AppStore.instance.lang.isRtl
                                                      ? TextDirection.rtl
                                                      : TextDirection.ltr,
                                              child: PuzzlePlayPage(
                                                data: data,
                                                level: level,
                                              ),
                                            ),
                                      ),
                                    ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  // Tile is ~85dp wide: decode ~3x, not the
                                  // full 720px source.
                                  Image.asset(
                                    picture.asset,
                                    fit: BoxFit.cover,
                                    cacheWidth: 270,
                                  ),
                                  Container(color: Colors.black38),
                                  if (level.premium)
                                    const Positioned(
                                      top: 4,
                                      left: 4,
                                      child: Icon(
                                        Icons.lock,
                                        color: kGold,
                                        size: 20,
                                      ),
                                    ),
                                  if (AppStore.instance.completedLevels
                                      .contains(level.level))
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
                                      locNum(
                                        level.level,
                                        AppStore.instance.lang,
                                      ),
                                      style: const TextStyle(
                                        fontFamily: 'Vazirmatn',
                                        fontSize: 22,
                                        fontWeight: FontWeight.bold,
                                        color: kCream,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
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

/// Arrange mode: every value 0..count-1 is a real tappable piece
/// (no blank). A shuffled board is a permutation, never already
/// solved, and always solvable by swapping.
List<int> arrangeShuffle(int count, [Random? rng]) {
  final tiles = List.generate(count, (i) => i)..shuffle(rng);
  if (count > 1 && tiles.asMap().entries.every((e) => e.value == e.key)) {
    final t = tiles[0];
    tiles[0] = tiles[1];
    tiles[1] = t;
  }
  return tiles;
}

bool arrangeWon(List<int> tiles) =>
    tiles.asMap().entries.every((e) => e.value == e.key);

class _PuzzlePlayPageState extends State<PuzzlePlayPage> {
  late final String _difficulty = AppStore.instance.difficulty;
  late final int _n = widget.level.grid(_difficulty);
  int _seconds = 0;
  Timer? _timer;
  late int _freePeeks =
      _difficulty == 'easy'
          ? 3
          : _difficulty == 'medium'
          ? 1
          : 0;
  late List<int> _tiles;
  int _moves = 0;
  bool _peek = false;
  String _mode = 'slide'; // slide | arrange (combined puzzle, options inside)
  int? _picked;

  Picture get _picture => widget.data.pictures[widget.level.picture];
  int get _count => _n * _n;

  bool get _won {
    if (_mode == 'arrange') return arrangeWon(_tiles);
    for (var i = 0; i < _count - 1; i++) {
      if (_tiles[i] != i + 1) return false;
    }
    return _tiles[_count - 1] == 0;
  }

  void _shuffleArrange() {
    setState(() {
      _tiles = arrangeShuffle(_count);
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
    for (
      var step = 0;
      step <
          _count *
              (_difficulty == 'easy'
                  ? 8
                  : _difficulty == 'hard'
                  ? 60
                  : 30);
      step++
    ) {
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
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && !_won) setState(() => _seconds++);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _shuffle());
  }

  bool _rewarded = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _time =>
      '${(_seconds ~/ 60).toString().padLeft(2, '0')}:${(_seconds % 60).toString().padLeft(2, '0')}';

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
    // Defense in depth: premium levels are locked here too, not only
    // in the LevelsPage tap handler, so no navigation path bypasses it.
    if (widget.level.premium) {
      return Scaffold(
        appBar: AppBar(title: Text(S(AppStore.instance.lang).levels)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              S(AppStore.instance.lang).premiumLocked,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, color: kCream),
            ),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${tr('ئاستی ${kuNum(widget.level.level)}', 'المستوى ${kuNum(widget.level.level)}', 'Level ${widget.level.level}')} • ${loc(_picture.name, AppStore.instance.lang)}',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            '${tr('جووڵەکان', 'الحركات', 'Moves')}: ${locNum(_moves, AppStore.instance.lang)} • ${locNum(_n, AppStore.instance.lang)}×${locNum(_n, AppStore.instance.lang)} • ⏱ $_time • ${_difficulty == 'easy'
                ? tr('ئاسان', 'سهل', 'Easy')
                : _difficulty == 'hard'
                ? tr('قورس', 'صعب', 'Hard')
                : tr('مامناوەند', 'متوسط', 'Medium')}',
            style: const TextStyle(fontSize: 17, color: kGold),
          ),
          const SizedBox(height: 10),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(
                value: 'slide',
                label: Text(tr('خلیسکان', 'انزلاق', 'Slide')),
                icon: const Icon(Icons.swap_horiz),
              ),
              ButtonSegment(
                value: 'arrange',
                label: Text(tr('ڕێکخستنەوە', 'ترتيب', 'Arrange')),
                icon: const Icon(Icons.grid_view),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: (v) => _setMode(v.first),
          ),
          const SizedBox(height: 14),
          // Board paint is isolated from the 1s timer text rebuilds.
          RepaintBoundary(
            child: AspectRatio(
              aspectRatio: 1,
              child:
                  _peek || _won
                      ? ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.asset(
                          _picture.asset,
                          fit: BoxFit.cover,
                          cacheWidth: 720,
                        ),
                      )
                      : LayoutBuilder(
                        builder: (context, constraints) {
                          final tile = constraints.maxWidth / _n;
                          return GridView.builder(
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: _n,
                                  mainAxisSpacing: 3,
                                  crossAxisSpacing: 3,
                                ),
                            itemCount: _count,
                            itemBuilder: (context, i) {
                              final value = _tiles[i];
                              // Arrange mode: value 0 is a real piece
                              // (top-left), tappable/swappable like
                              // every other tile. Only slide mode has
                              // a blank slot.
                              if (value == 0 && _mode == 'slide') {
                                return const DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Color(0xFF08150F),
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(8),
                                    ),
                                  ),
                                );
                              }
                              final home =
                                  _mode == 'arrange' ? value : value - 1;
                              final row = home ~/ _n, col = home % _n;
                              return InkWell(
                                onTap: () => _tap(i),
                                child: Container(
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color:
                                          _picked == i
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
                                          // Direction-aware slice offset:
                                          // RTL first column is on the
                                          // right, LTR on the left.
                                          right:
                                              AppStore.instance.lang.isRtl
                                                  ? -col * tile
                                                  : null,
                                          left:
                                              AppStore.instance.lang.isRtl
                                                  ? null
                                                  : -col * tile,
                                          top: -row * tile,
                                          width: tile * _n,
                                          height: tile * _n,
                                          child: Image.asset(
                                            _picture.asset,
                                            fit: BoxFit.cover,
                                            // Same decode size as the peek
                                            // image, so all tiles share one
                                            // cached bitmap.
                                            cacheWidth: 720,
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
              loc(_picture.info, AppStore.instance.lang),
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
                  label: Text(
                    tr('دووبارە تێکەڵ بکە', 'اخلط مرة أخرى', 'Shuffle again'),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    if (_peek) {
                      setState(() => _peek = false);
                    } else if (_freePeeks > 0) {
                      setState(() {
                        _freePeeks--;
                        _peek = true;
                      });
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            tr(
                              'سەیرکردنی خۆڕایی نەماوە — ئاماژە بەکاربهێنە',
                              'انتهت النظرات المجانية — استخدم تلميحاً',
                              'No free peeks left — use a hint',
                            ),
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.visibility),
                  label: Text(
                    _peek
                        ? tr('بگەڕێوە', 'عودة', 'Back')
                        : tr(
                          'سەیرکردن (${kuNum(_freePeeks)})',
                          'نظرة (${kuNum(_freePeeks)})',
                          'Peek ($_freePeeks)',
                        ),
                  ),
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
                  SnackBar(
                    content: Text(
                      tr(
                        'ئاماژەت نەماوە — بە دراوی یاری لە بەشی خەڵاتەکان وەریبگرە',
                        'لا تلميحات متبقية — احصل عليها بعملات اللعبة من قسم المكافآت',
                        'No hints left — get more with game coins in Rewards',
                      ),
                    ),
                  ),
                );
              }
            },
            icon: const Icon(Icons.lightbulb, color: kGold),
            label: Text(
              tr(
                'ئاماژە بەکاربهێنە (${kuNum(AppStore.instance.hints)})',
                'استخدم تلميحاً (${kuNum(AppStore.instance.hints)})',
                'Use a hint (${AppStore.instance.hints})',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Quiz session of 10 questions drawn from the real 597 imported
/// questions (correct answer is first in the data; options are shuffled).
class QuizPage extends StatefulWidget {
  const QuizPage({super.key, this.reviewOnly = false});

  /// Replay only questions previously answered wrong (missed queue).
  final bool reviewOnly;

  @override
  State<QuizPage> createState() => _QuizPageState();
}

class _QuizPageState extends State<QuizPage> {
  List<QuizQuestion>? _session;
  List<int> _sessionIdx = const [];
  List<String> _options = const [];
  int _q = 0;
  int _score = 0;
  String? _picked;

  void _start(GameData data) {
    if (widget.reviewOnly) {
      _sessionIdx = [
        for (final k in AppStore.instance.missedKeys('quiz'))
          if (int.tryParse(k.split(':').last) case final i?
              when i >= 0 && i < data.quiz.length)
            i,
      ]..shuffle(Random());
      _session = [for (final i in _sessionIdx.take(10)) data.quiz[i]];
      _sessionIdx = _sessionIdx.take(10).toList();
    } else {
      _sessionIdx = List.generate(data.quiz.length, (i) => i)
        ..shuffle(Random());
      _sessionIdx = _sessionIdx.take(10).toList();
      _session = [for (final i in _sessionIdx) data.quiz[i]];
    }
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
        if (_session!.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('🎉', style: TextStyle(fontSize: 56)),
                Text(
                  tr(
                    'هیچ هەڵەیەک نییە بۆ دووبارەکردنەوە — ئافەرین!',
                    'لا أخطاء للمراجعة — أحسنت!',
                    'No mistakes to review — well done!',
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, color: kCream),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: Text(tr('گەڕانەوە', 'عودة', 'Back')),
                ),
              ],
            ),
          );
        }
        if (_q >= _session!.length) {
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('🎉', style: TextStyle(fontSize: 56)),
                Text(
                  tr(
                    'ئەنجامەکەت: ${locNum(_score, AppStore.instance.lang)} لە ${locNum(_session!.length, AppStore.instance.lang)}',
                    'نتيجتك: ${locNum(_score, AppStore.instance.lang)} من ${locNum(_session!.length, AppStore.instance.lang)}',
                    'Your score: $_score of ${_session!.length}',
                  ),
                  style: const TextStyle(fontSize: 24, color: kCream),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => setState(() => _start(data)),
                  child: Text(S(AppStore.instance.lang).again),
                ),
                if (AppStore.instance.missedKeys('quiz').isNotEmpty) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.replay),
                    onPressed:
                        () => Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (_) => const QuizPage(reviewOnly: true),
                          ),
                        ),
                    label: Text(
                      tr(
                        'دووبارەکردنەوەی هەڵەکان (${locNum(AppStore.instance.missedKeys('quiz').length, AppStore.instance.lang)})',
                        'مراجعة الأخطاء (${locNum(AppStore.instance.missedKeys('quiz').length, AppStore.instance.lang)})',
                        'Review mistakes (${AppStore.instance.missedKeys('quiz').length})',
                      ),
                    ),
                  ),
                ],
                if (AppStore.instance.missedKeys('album').isNotEmpty) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.photo_library),
                    onPressed:
                        () => Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder:
                                (_) =>
                                    const AlbumMiniQuizPage(reviewOnly: true),
                          ),
                        ),
                    label: Text(
                      tr(
                        'هەڵەکانی ئەلبووم (${locNum(AppStore.instance.missedKeys('album').length, AppStore.instance.lang)})',
                        'أخطاء الألبوم (${locNum(AppStore.instance.missedKeys('album').length, AppStore.instance.lang)})',
                        'Album mistakes (${AppStore.instance.missedKeys('album').length})',
                      ),
                    ),
                  ),
                ],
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
              widget.reviewOnly
                  ? tr(
                    'دووبارەکردنەوەی هەڵەکان',
                    'مراجعة الأخطاء',
                    'Review Mistakes',
                  )
                  : S(AppStore.instance.lang).quizTitle,
              tr(
                '${kuNum(data.quiz.length)} پرسیار • هەر جارێک ١٠ پرسیار',
                '${kuNum(data.quiz.length)} سؤال • ١٠ أسئلة في كل مرة',
                '${data.quiz.length} questions • 10 at a time',
              ),
            ),
            Text(
              tr(
                'پرسیاری ${kuNum(_q + 1)} لە ${kuNum(_session!.length)} • خاڵ: ${kuNum(_score)}',
                'السؤال ${kuNum(_q + 1)} من ${kuNum(_session!.length)} • النقاط: ${kuNum(_score)}',
                'Question ${_q + 1} of ${_session!.length} • Score: $_score',
              ),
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
                  cacheWidth: 800,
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
                    backgroundColor:
                        _picked == null
                            ? kCard
                            : option == correct
                            ? kGreen
                            : option == _picked
                            ? Colors.red.shade800
                            : kCard,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  onPressed:
                      _picked != null
                          ? null
                          : () => setState(() {
                            _picked = option;
                            if (option == correct) {
                              _score++;
                              AppStore.instance.recordCorrect(
                                'quiz:${_sessionIdx[_q]}',
                              );
                            } else {
                              AppStore.instance.recordMissed(
                                'quiz:${_sessionIdx[_q]}',
                              );
                            }
                          }),
                  child: Text(
                    option,
                    style: const TextStyle(fontSize: 18, color: kCream),
                  ),
                ),
              ),
            if (_picked != null)
              FilledButton(
                onPressed:
                    () => setState(() {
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
        // Search matches Kurdish, Arabic and English names.
        final cards = data.album.where((c) => c.matchesName(_search)).toList();
        // Lazy sliver grid: only visible cards (of 266) are built and
        // their photos decoded, instead of a shrink-wrapped grid
        // building and decoding every card up front.
        return CustomScrollView(
          scrollCacheExtent: ScrollCacheExtent.pixels(800),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  children: [
                    _PageTitle(
                      S(AppStore.instance.lang).albumTitle,
                      tr(
                        '${kuNum(data.album.length)} کارت • وێنە و شوێنەکان',
                        '${kuNum(data.album.length)} بطاقة • صور وأماكن',
                        '${data.album.length} cards • pictures & places',
                      ),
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
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.85,
                ),
                itemCount: cards.length,
                itemBuilder: (context, i) {
                  final card = cards[i];
                  final picIndex =
                      card.kind == 'picture'
                          ? int.tryParse(card.id.substring(3))
                          : null;
                  final cardAsset =
                      card.photoAsset ??
                      (picIndex != null &&
                              picIndex >= 1 &&
                              picIndex <= data.pictures.length
                          ? data.pictures[picIndex - 1].asset
                          : null);
                  return RepaintBoundary(
                    child: InkWell(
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
                              child:
                                  cardAsset != null
                                      ? Image.asset(
                                        cardAsset,
                                        width: double.infinity,
                                        fit: BoxFit.cover,
                                        // Card is ~115dp wide: decode
                                        // ~3x, not the full 800px photo.
                                        cacheWidth: 360,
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
                                card.nameFor(AppStore.instance.lang.code),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: kCream,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  void _showCard(BuildContext context, GameData data, AlbumCard card) {
    final picIndex =
        card.kind == 'picture' ? int.tryParse(card.id.substring(3)) : null;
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
      builder:
          (_) => Directionality(
            textDirection:
                AppStore.instance.lang.isRtl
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
                        cacheWidth: 800,
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  Text(
                    card.nameFor(AppStore.instance.lang.code),
                    style: const TextStyle(
                      fontFamily: 'Vazirmatn',
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: kCream,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    card.textFor(AppStore.instance.lang.code),
                    style: const TextStyle(fontSize: 17, color: Colors.white70),
                  ),
                  if (!card.hasLang(AppStore.instance.lang.code)) ...[
                    const SizedBox(height: 6),
                    Text(
                      tr(
                        '',
                        'الاسم والوصف بالكردية',
                        'Name & description in Kurdish',
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.white54,
                      ),
                    ),
                  ],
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

/// Narration removed for now (HeDi, 26 December 2026): voices return in a
/// later update, so show a coming-soon label instead of playback.
class _CardListenButton extends StatelessWidget {
  const _CardListenButton({required this.order});
  final int order;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: null,
      icon: const Icon(Icons.volume_up),
      label: Text(S(AppStore.instance.lang).voiceSoon),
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
          scrollCacheExtent: ScrollCacheExtent.pixels(600),
          padding: const EdgeInsets.all(20),
          children: [
            _PageTitle(
              S(AppStore.instance.lang).historyTitle,
              tr(
                '${kuNum(data.history.length)} بابەت • خوێندنەوە',
                '${kuNum(data.history.length)} موضوع • قراءة',
                '${data.history.length} articles • reading',
              ),
            ),
            for (final article in data.history)
              RepaintBoundary(
                child: Card(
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
                        cacheWidth: 168,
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
                    onTap:
                        () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder:
                                (_) => Directionality(
                                  textDirection:
                                      AppStore.instance.lang.isRtl
                                          ? TextDirection.rtl
                                          : TextDirection.ltr,
                                  child: HistoryArticlePage(
                                    data: data,
                                    article: article,
                                  ),
                                ),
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
              cacheWidth: 800,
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
              fontFamily: 'Vazirmatn',
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: kCream,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: null,
            icon: const Icon(Icons.volume_up),
            label: Text(S(AppStore.instance.lang).voiceSoon),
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
