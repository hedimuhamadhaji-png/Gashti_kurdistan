import 'dart:async';
import 'dart:math';

import 'app_state.dart';
import 'extra.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data.dart';
import 'main.dart' show LevelsPage, QuizPage, kBg, kCard, kCream, kGold, kGreen;

/// App-wide sound setting, persisted in AppStore.
class SoundSettings {
  static bool get enabled => AppStore.instance.sound;
  static set enabled(bool v) => AppStore.instance.setSound(v);
  static void click() {
    if (enabled) SystemSound.play(SystemSoundType.click);
  }
}

/// Kurdish/Turkish dama logic: 8x8, 16 pieces each on rows 2-3 / 6-7
/// (1-indexed), move forward/sideways, capture by jump in any orthogonal
/// direction, king flies. Pure and unit-tested.
enum Piece { none, gold, green, goldKing, greenKing }

bool isGold(Piece p) => p == Piece.gold || p == Piece.goldKing;
bool isKing(Piece p) => p == Piece.goldKing || p == Piece.greenKing;

class DamaMove {
  const DamaMove(this.from, this.to, [this.captured]);
  final int from;
  final int to;
  final int? captured;
  bool get isCapture => captured != null;
}

class DamaBoard {
  DamaBoard(this.cells, {this.goldTurn = true});
  factory DamaBoard.initial() {
    final cells = List<Piece>.filled(64, Piece.none);
    for (var r = 1; r <= 2; r++) {
      for (var c = 0; c < 8; c++) {
        cells[r * 8 + c] = Piece.green;
      }
    }
    for (var r = 5; r <= 6; r++) {
      for (var c = 0; c < 8; c++) {
        cells[r * 8 + c] = Piece.gold;
      }
    }
    return DamaBoard(cells);
  }
  final List<Piece> cells;
  final bool goldTurn;

  int count(bool gold) =>
      cells.where((p) => p != Piece.none && isGold(p) == gold).length;

  List<DamaMove> moves({bool? gold}) {
    final turn = gold ?? goldTurn;
    final captures = <DamaMove>[];
    final quiet = <DamaMove>[];
    const dirs = [(-1, 0), (1, 0), (0, -1), (0, 1)];
    for (var i = 0; i < 64; i++) {
      final p = cells[i];
      if (p == Piece.none || isGold(p) != turn) continue;
      final r = i ~/ 8, c = i % 8;
      for (final (dr, dc) in dirs) {
        if (isKing(p)) {
          var step = 1;
          int? enemy;
          while (true) {
            final nr = r + dr * step, nc = c + dc * step;
            if (nr < 0 || nr > 7 || nc < 0 || nc > 7) break;
            final j = nr * 8 + nc;
            if (cells[j] == Piece.none) {
              (enemy == null ? quiet : captures).add(DamaMove(i, j, enemy));
            } else if (isGold(cells[j]) != turn && enemy == null) {
              enemy = j;
            } else {
              break;
            }
            step++;
          }
        } else {
          final nr = r + dr, nc = c + dc;
          if (nr < 0 || nr > 7 || nc < 0 || nc > 7) continue;
          final j = nr * 8 + nc;
          final forward = turn ? dr == -1 : dr == 1;
          if (cells[j] == Piece.none && (forward || dr == 0)) {
            quiet.add(DamaMove(i, j));
          }
          final jr = r + dr * 2, jc = c + dc * 2;
          if (jr >= 0 &&
              jr <= 7 &&
              jc >= 0 &&
              jc <= 7 &&
              cells[j] != Piece.none &&
              isGold(cells[j]) != turn &&
              cells[jr * 8 + jc] == Piece.none) {
            captures.add(DamaMove(i, jr * 8 + jc, j));
          }
        }
      }
    }
    return captures.isNotEmpty ? captures : quiet;
  }

  DamaBoard apply(DamaMove m) {
    final next = [...cells];
    var p = next[m.from];
    next[m.from] = Piece.none;
    if (m.captured != null) next[m.captured!] = Piece.none;
    final row = m.to ~/ 8;
    if (p == Piece.gold && row == 0) p = Piece.goldKing;
    if (p == Piece.green && row == 7) p = Piece.greenKing;
    next[m.to] = p;
    // Chain capture: same player continues if the moved piece can capture.
    var turn = !goldTurn;
    if (m.isCapture) {
      final probe = DamaBoard(next, goldTurn: goldTurn);
      if (probe.moves().any((x) => x.isCapture && x.from == m.to)) {
        turn = goldTurn;
      }
    }
    return DamaBoard(next, goldTurn: turn);
  }

  /// Simple computer: best capture, then promotion, then random.
  DamaMove? computerMove(Random rng) {
    final options = moves();
    if (options.isEmpty) return null;
    final captures = options.where((m) => m.isCapture).toList();
    if (captures.isNotEmpty) return captures[rng.nextInt(captures.length)];
    return options[rng.nextInt(options.length)];
  }
}

/// Daily puzzle: same level for everyone on a date.
int dailyLevel(DateTime date) =>
    (date.year * 372 + date.month * 31 + date.day) % 1000 + 1;

/// Check-in streak ending today/yesterday, with one grace day:
/// a single missed day is bridged, two in a row break the streak.
int checkinStreak(
  Set<DateTime> days,
  DateTime today, {
  Set<DateTime> grace = const {},
}) {
  DateTime d(DateTime x) => DateTime(x.year, x.month, x.day);
  final set = days.map(d).toSet();
  final graceSet = grace.map(d).toSet();
  var cursor = d(today);
  if (!set.contains(cursor)) cursor = cursor.subtract(const Duration(days: 1));
  var streak = 0;
  var missed = 0;
  while (true) {
    if (set.contains(cursor)) {
      streak++;
      missed = 0;
    } else if (graceSet.contains(cursor) || (missed == 0 && streak > 0)) {
      missed++;
      if (missed > 1) break;
    } else {
      break;
    }
    cursor = cursor.subtract(const Duration(days: 1));
    if (streak > 3660) break;
  }
  return streak;
}

/// One album mini-quiz question: picture card + 4 name options.
class AlbumQuizQuestion {
  AlbumQuizQuestion(this.card, this.options);
  final AlbumCard card;
  final List<AlbumCard> options; // includes card, shuffled
  bool isCorrect(AlbumCard pick) => pick.id == card.id;
}

/// Build [count] deterministic-ish questions from album cards that have
/// a photo. Options are distinct cards; correct answer included once.
List<AlbumQuizQuestion> buildAlbumQuiz(
  List<AlbumCard> album,
  Random rng, {
  int count = 5,
}) {
  final pool = album.where((c) => c.photoAsset != null).toList();
  if (pool.length < 4) return const [];
  final picks = [...pool]..shuffle(rng);
  return [
    for (final card in picks.take(count))
      AlbumQuizQuestion(card, () {
        final others =
            pool.where((c) => c.id != card.id).toList()..shuffle(rng);
        return [card, ...others.take(3)]..shuffle(rng);
      }()),
  ];
}

/// (word, emoji, matching picture asset) — every image matches its word,
/// no duplicate emoji/pictures (memory game relies on uniqueness).
const wordPool = <(String, String, String)>[
  ('چا', '🍵', 'assets/pictures/tea.webp'),
  ('قەڵا', '🏰', 'assets/pictures/erbil-citadel.webp'),
  ('ئاڵا', '☀️', 'assets/pictures/flag.webp'),
  ('نەورۆز', '🔥', 'assets/pictures/newroz.webp'),
  ('هەورامان', '⛰️', 'assets/pictures/hawraman.webp'),
  ('لالش', '🛕', 'assets/pictures/lalish.webp'),
  ('ڕەواندز', '🏞️', 'assets/pictures/rawandiz.webp'),
  ('کڵیم', '🧶', 'assets/pictures/kilim.webp'),
  ('دەف', '🥁', 'assets/pictures/daf.webp'),
  ('هەڵەبجە', '🌆', 'assets/pictures/halabja.webp'),
  ('ئامێدی', '🏔️', 'assets/pictures/amadiya.webp'),
  ('زاگرۆس', '🗻', 'assets/pictures/zagros.webp'),
];

Widget _shell(String title, Widget body) => Directionality(
  textDirection: AppStore.instance.lang.isRtl ? TextDirection.rtl : TextDirection.ltr,
  child: Scaffold(appBar: AppBar(title: Text(title)), body: body),
);

class DamaPage extends StatefulWidget {
  const DamaPage({super.key});
  @override
  State<DamaPage> createState() => _DamaPageState();
}

class _DamaPageState extends State<DamaPage> {
  DamaBoard _board = DamaBoard.initial();
  int? _selected;
  final _rng = Random();

  void _tap(int i) {
    if (!_board.goldTurn) return;
    final options = _board.moves();
    if (_selected != null) {
      final move = options.where((m) => m.from == _selected && m.to == i);
      if (move.isNotEmpty) {
        SoundSettings.click();
        setState(() {
          _board = _board.apply(move.first);
          _selected = null;
        });
        _computer();
        return;
      }
    }
    if (options.any((m) => m.from == i)) setState(() => _selected = i);
  }

  Future<void> _computer() async {
    while (!_board.goldTurn && _board.moves().isNotEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 450));
      if (!mounted) return;
      final move = _board.computerMove(_rng);
      if (move == null) break;
      setState(() => _board = _board.apply(move));
    }
  }

  @override
  Widget build(BuildContext context) {
    final targets =
        _selected == null
            ? const <int>{}
            : _board
                .moves()
                .where((m) => m.from == _selected)
                .map((m) => m.to)
                .toSet();
    final over = _board.moves().isEmpty;
    return _shell(
      tr('دامەی کوردی','الداما الكردية','Kurdish Dama'),
      ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            over
                ? (_board.goldTurn ? 'کۆمپیوتەر بردییەوە' : '🎉 تۆ بردتەوە!')
                : _board.goldTurn
                ? 'نۆرەی تۆیە • زێڕین ${kuNum(_board.count(true))} • سەوز ${kuNum(_board.count(false))}'
                : 'کۆمپیوتەر بیر دەکاتەوە…',
            style: const TextStyle(fontSize: 18, color: kGold),
          ),
          const SizedBox(height: 14),
          AspectRatio(
            aspectRatio: 1,
            child: GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 8,
              ),
              itemCount: 64,
              itemBuilder: (_, i) {
                final p = _board.cells[i];
                final dark = (i ~/ 8 + i % 8).isEven;
                return InkWell(
                  onTap: () => _tap(i),
                  child: Container(
                    color:
                        _selected == i
                            ? kGold
                            : dark
                            ? const Color(0xFF7A4A21)
                            : const Color(0xFFE8D3A8),
                    child: Center(
                      child:
                          p == Piece.none
                              ? (targets.contains(i)
                                  ? const Icon(
                                    Icons.circle,
                                    size: 12,
                                    color: kGreen,
                                  )
                                  : null)
                              : Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isGold(p) ? kGold : kGreen,
                                  border: Border.all(color: kBg, width: 2),
                                ),
                                child:
                                    isKing(p)
                                        ? const Icon(
                                          Icons.star,
                                          size: 18,
                                          color: kBg,
                                        )
                                        : null,
                              ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed:
                () => setState(() {
                  _board = DamaBoard.initial();
                  _selected = null;
                }),
            child: Text(tr('یاریی نوێ','لعبة جديدة','New game')),
          ),
        ],
      ),
    );
  }
}

class MemoryPage extends StatefulWidget {
  const MemoryPage({super.key});
  @override
  State<MemoryPage> createState() => _MemoryPageState();
}

class _MemoryPageState extends State<MemoryPage> {
  late List<String> _cards;
  final _open = <int>[];
  final _matched = <int>{};
  int _moves = 0;

  void _start() {
    final seen = <String>{};
    final unique = [
      for (final w in wordPool)
        if (seen.add(w.$2)) w,
    ]..shuffle(Random());
    final picks = unique.take(6).toList();
    _cards = [...picks.map((w) => w.$2), ...picks.map((w) => w.$2)]
      ..shuffle(Random());
    _open.clear();
    _matched.clear();
    _moves = 0;
  }

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _tap(int i) {
    if (_open.contains(i) || _matched.contains(i) || _open.length == 2) return;
    SoundSettings.click();
    setState(() => _open.add(i));
    if (_open.length == 2) {
      _moves++;
      if (_cards[_open[0]] == _cards[_open[1]]) {
        setState(() {
          _matched.addAll(_open);
          _open.clear();
        });
      } else {
        Future<void>.delayed(const Duration(milliseconds: 700), () {
          if (mounted) setState(_open.clear);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => _shell(
    tr('یاریی بیرەوەری','لعبة الذاكرة','Memory Game'),
    ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          _matched.length == _cards.length
              ? '🎉 تەواو بوو بە ${kuNum(_moves)} جووڵە'
              : 'جووڵەکان: ${kuNum(_moves)}',
          style: const TextStyle(fontSize: 18, color: kGold),
        ),
        const SizedBox(height: 14),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
          ),
          itemCount: _cards.length,
          itemBuilder: (_, i) {
            final shown = _open.contains(i) || _matched.contains(i);
            return RepaintBoundary(
              child: InkWell(
                onTap: () => _tap(i),
                child: Card(
                  color: shown ? kCream : kCard,
                  child: Center(
                    child: Text(
                      shown ? _cards[i] : '؟',
                      style: TextStyle(
                        fontSize: 36,
                        color: shown ? kBg : kGold,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => setState(_start),
          child: Text(tr('دووبارە','مرة أخرى','Again')),
        ),
      ],
    ),
  );
}

class WordPage extends StatefulWidget {
  const WordPage({super.key});
  @override
  State<WordPage> createState() => _WordPageState();
}

class _WordPageState extends State<WordPage> {
  late (String, String, String) _word;
  late List<String> _letters;
  final _picked = <int>[];
  late int _index;
  late int _score;
  Timer? _advance;

  void _load(int index) {
    _index = index % wordPool.length;
    _word = wordPool[_index];
    _letters = _word.$1.split('')..shuffle(Random());
    if (_letters.join() == _word.$1 && _letters.length > 1) {
      final t = _letters[0];
      _letters[0] = _letters[1];
      _letters[1] = t;
    }
    _picked.clear();
  }

  void _next() {
    _load(_index + 1);
    AppStore.instance.saveWordProgress(_index, _score);
  }

  @override
  void initState() {
    super.initState();
    _score = AppStore.instance.wordScore;
    _load(AppStore.instance.wordIndex);
  }

  @override
  void dispose() {
    _advance?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final built = _picked.map((i) => _letters[i]).join();
    final done = built == _word.$1;
    return _shell(
      tr('یاریی وشە','لعبة الكلمات','Word Game'),
      ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'خاڵ: ${kuNum(_score)} • وشە ${kuNum(_index + 1)} / ${kuNum(wordPool.length)}',
            style: const TextStyle(color: kGold, fontSize: 18),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: RepaintBoundary(
              child: Image.asset(
                _word.$3,
                height: 210,
                width: double.infinity,
                fit: BoxFit.cover,
                cacheWidth: 800,
              ),
            ),
          ),
          Text(
            _word.$2,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 40),
          ),
          Text(
            done
                ? '🎉 ڕاستە: ${_word.$1}'
                : built.isEmpty
                ? tr('پیتەکان ڕێک بخە','رتّب الحروف','Arrange the letters')
                : built,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 28, color: kCream),
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            children: [
              for (var i = 0; i < _letters.length; i++)
                FilledButton(
                  onPressed:
                      _picked.contains(i) || done
                          ? null
                          : () {
                            SoundSettings.click();
                            setState(() {
                              _picked.add(i);
                              if (_picked.map((j) => _letters[j]).join() ==
                                  _word.$1) {
                                _score++;
                                AppStore.instance.saveWordProgress(
                                  _index + 1,
                                  _score,
                                );
                                _advance?.cancel();
                                _advance = Timer(
                                  const Duration(milliseconds: 1200),
                                  () {
                                    if (mounted) setState(_next);
                                  },
                                );
                              }
                            });
                          },
                  child: Text(
                    _letters[i],
                    style: const TextStyle(fontSize: 22),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => setState(_picked.clear),
                  child: Text(tr('پاککردنەوە','مسح','Clear')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: () => setState(_next),
                  child: Text(tr('وشەی داهاتوو','الكلمة التالية','Next word')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class DailyCheckinPage extends StatefulWidget {
  const DailyCheckinPage({super.key});
  @override
  State<DailyCheckinPage> createState() => _DailyCheckinPageState();
}

class _DailyCheckinPageState extends State<DailyCheckinPage> {
  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final checked = store.checkedIn(today);
    final streak = store.streak(now);
    return _shell(
      tr('پەزڵی ڕۆژانە و تۆمارکردنی ڕۆژانە','الأحجية اليومية والتسجيل اليومي','Daily Puzzle & Check-in'),
      ListenableBuilder(
        listenable: store,
        builder:
            (context, _) => ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Card(
                  color: kCard,
                  child: ListTile(
                    onTap:
                        () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const LevelsPage()),
                        ),
                    leading: const Icon(Icons.calendar_today, color: kGold),
                    title: Text(
                      tr('پەزڵی ئەمڕۆ: ئاستی ${kuNum(dailyLevel(now))}','أحجية اليوم: المستوى ${kuNum(dailyLevel(now))}',"Today's puzzle: Level ${dailyLevel(now)}"),
                      style: const TextStyle(color: kCream, fontSize: 18),
                    ),
                    subtitle: Text(
                      tr('هەمان پەزڵ بۆ هەمووان ئەمڕۆ','نفس الأحجية للجميع اليوم','Same puzzle for everyone today'),
                      style: TextStyle(color: Colors.white70),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  color: kCard,
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('🔥 زنجیرە: ${kuNum(streak)} ڕۆژ','🔥 السلسلة: ${kuNum(streak)} يوم','🔥 Streak: $streak days'),
                          style: const TextStyle(
                            color: kCream,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          tr('ڕۆژێک لەبیر بکەیت زنجیرەکە ناشکێت — ڕۆژی بەخشین هەیە','تفويت يوم لا يكسر السلسلة — هناك يوم سماح','Missing a day does not break your streak — there is a grace day'),
                          style: TextStyle(color: Colors.white70),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            for (var i = 6; i >= 0; i--)
                              Builder(
                                builder: (_) {
                                  final day = today.subtract(Duration(days: i));
                                  final done = store.checkedIn(day);
                                  final grace = store.graceUsedOn(day);
                                  return Column(
                                    children: [
                                      CircleAvatar(
                                        radius: 16,
                                        backgroundColor:
                                            done
                                                ? kGold
                                                : grace
                                                ? kGreen
                                                : kBg,
                                        child: Icon(
                                          done
                                              ? Icons.check
                                              : grace
                                              ? Icons.favorite
                                              : Icons.circle_outlined,
                                          size: 16,
                                          color: done ? kBg : Colors.white54,
                                        ),
                                      ),
                                      Text(
                                        kuNum(day.day),
                                        style: const TextStyle(
                                          color: Colors.white70,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed:
                              checked
                                  ? null
                                  : () {
                                    SoundSettings.click();
                                    store.checkIn(today);
                                  },
                          child: Text(
                            checked
                                ? tr('ئەمڕۆ تۆمارکردنی ڕۆژانە کرا ✓','تم التسجيل اليومي اليوم ✓','Checked in today ✓')
                                : tr('تۆمارکردنی ڕۆژانە بکە +٥٠ دراو','سجّل يومياً +٥٠ عملة','Daily check-in +50 coins'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  color: kCard,
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('🎯 ئامانجی ئەمڕۆ: ${kuNum(store.activitiesOn(now))} / ${kuNum(store.dailyGoal)} چالاکی','🎯 هدف اليوم: ${kuNum(store.activitiesOn(now))} / ${kuNum(store.dailyGoal)} نشاط',"🎯 Today's goal: ${store.activitiesOn(now)} / ${store.dailyGoal} activities"),
                          style: const TextStyle(
                            color: kCream,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: store.goalProgress(now),
                          color: kGold,
                          backgroundColor: Colors.white12,
                          minHeight: 10,
                        ),
                        Text(
                          store.goalMet(now)
                              ? tr('ئامانجەکە تەواو بوو 🎉 +٣٠ دراو','اكتمل الهدف 🎉 +٣٠ عملة','Goal complete 🎉 +30 coins')
                              : tr('ئاست، پرسیار یان تۆمارکردن تەواو بکە بۆ ئامانجەکە','أكمل مستوى أو سؤالاً أو تسجيلاً للهدف','Complete a level, question or check-in for the goal'),
                          style: const TextStyle(color: Colors.white70),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final g in [1, 2, 3, 5, 10])
                              ChoiceChip(
                                label: Text(kuNum(g)),
                                selected: store.dailyGoal == g,
                                selectedColor: kGold,
                                onSelected: (_) => store.setDailyGoal(g),
                              ),
                          ],
                        ),
                        const Divider(height: 28),
                        Text(
                          'پێشکەوتنی گشتی: ${kuNum(store.completedLevels.length)} / ١٠٠٠ ئاست',
                          style: const TextStyle(color: kGold),
                        ),
                        LinearProgressIndicator(
                          value: store.completedLevels.length / 1000,
                          color: kGold,
                          backgroundColor: Colors.white12,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  color: kCard,
                  child: Column(
                    children: [
                      SwitchListTile(
                        title: Text(
                          tr('🔔 بیرخستنەوەی ڕۆژانە','🔔 التذكير اليومي','🔔 Daily reminder'),
                          style: TextStyle(color: kCream, fontSize: 18),
                        ),
                        subtitle: Text(
                          tr('تەنها لەناو ئەپەکەدا دەردەکەوێت، هیچ ئاگادارکردنەوەیەک نانێردرێت','يظهر داخل التطبيق فقط، لا تُرسل إشعارات','Shown in-app only, no notifications are sent'),
                          style: TextStyle(color: Colors.white70),
                        ),
                        value: store.reminderOptIn,
                        activeThumbColor: kGold,
                        onChanged: (v) => store.setReminder(optIn: v),
                      ),
                      if (store.reminderOptIn)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
                          child: Wrap(
                            spacing: 8,
                            children: [
                              for (final h in [9, 12, 18, 20])
                                ChoiceChip(
                                  label: Text('${kuNum(h)}:٠٠'),
                                  selected: store.reminderHour == h,
                                  selectedColor: kGold,
                                  onSelected:
                                      (_) => store.setReminder(
                                        optIn: true,
                                        hour: h,
                                      ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  color: kCard,
                  child: ListTile(
                    leading: const Icon(Icons.quiz, color: kGold),
                    title: Text(
                      tr('پرسیاری خێرای ئەلبووم','اختبار الألبوم السريع','Album Quick Quiz'),
                      style: TextStyle(color: kCream, fontSize: 18),
                    ),
                    subtitle: Text(
                      '٥ وێنە، ناوەکەیان هەڵبژێرە • باشترین: ${kuNum(store.albumQuizBest)} / ٥',
                      style: const TextStyle(color: Colors.white70),
                    ),
                    trailing: const Icon(Icons.chevron_left, color: kGold),
                    onTap:
                        () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const AlbumMiniQuizPage(),
                          ),
                        ),
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  color: kCard,
                  child: ListTile(
                    leading: const Icon(Icons.replay, color: kGold),
                    title: Text(
                      tr('دووبارەکردنەوەی هەڵەکان','مراجعة الأخطاء','Review Mistakes'),
                      style: TextStyle(color: kCream, fontSize: 18),
                    ),
                    subtitle: Text(
                      store.missedCount == 0
                          ? tr('هیچ هەڵەیەک نییە — ئافەرین! 🎉','لا أخطاء — أحسنت! 🎉','No mistakes — well done! 🎉')
                          : '${kuNum(store.missedCount)} پرسیار چاوەڕێی دووبارەکردنەوەن',
                      style: const TextStyle(color: Colors.white70),
                    ),
                    trailing: const Icon(Icons.chevron_left, color: kGold),
                    onTap:
                        () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const QuizPage(reviewOnly: true),
                          ),
                        ),
                  ),
                ),
              ],
            ),
      ),
    );
  }
}

/// Album mini-quiz: 5 picture cards, pick the right name from 4.
class AlbumMiniQuizPage extends StatefulWidget {
  const AlbumMiniQuizPage({super.key});
  @override
  State<AlbumMiniQuizPage> createState() => _AlbumMiniQuizPageState();
}

class _AlbumMiniQuizPageState extends State<AlbumMiniQuizPage> {
  List<AlbumQuizQuestion>? _questions;
  var _index = 0;
  var _score = 0;
  AlbumCard? _picked;
  var _finished = false;

  void _start(List<AlbumCard> album) {
    _questions = buildAlbumQuiz(album, Random());
    _index = 0;
    _score = 0;
    _picked = null;
    _finished = false;
  }

  @override
  Widget build(BuildContext context) {
    return _shell(
      tr('پرسیاری خێرای ئەلبووم','اختبار الألبوم السريع','Album Quick Quiz'),
      FutureBuilder<GameData>(
        future: GameData.load(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          _questions ??= buildAlbumQuiz(snap.data!.album, Random());
          final questions = _questions!;
          if (_finished) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '🎉 ${kuNum(_score)} / ${kuNum(questions.length)}',
                    style: const TextStyle(
                      color: kCream,
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'باشترین: ${kuNum(AppStore.instance.albumQuizBest)} / ٥ • +${kuNum(_score * 10)} دراو',
                    style: const TextStyle(color: kGold, fontSize: 18),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => setState(() => _start(snap.data!.album)),
                    child: Text(tr('دووبارە یاری بکە','العب مرة أخرى','Play again')),
                  ),
                ],
              ),
            );
          }
          final q = questions[_index];
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                'پرسیار ${kuNum(_index + 1)} / ${kuNum(questions.length)} • خاڵ: ${kuNum(_score)}',
                style: const TextStyle(color: kGold, fontSize: 18),
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: _index / questions.length,
                color: kGold,
                backgroundColor: Colors.white12,
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Image.asset(
                  q.card.photoAsset!,
                  height: 240,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  cacheWidth: 640,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                tr('ئەم شوێنە ناوی چییە؟','ما اسم هذا المكان؟','What is this place called?'),
                style: TextStyle(color: kCream, fontSize: 20),
              ),
              const SizedBox(height: 10),
              for (final option in q.options)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor:
                          _picked == null
                              ? kCard
                              : q.isCorrect(option)
                              ? kGreen
                              : option.id == _picked!.id
                              ? Colors.red.shade700
                              : kCard,
                    ),
                    onPressed:
                        _picked != null
                            ? null
                            : () {
                              SoundSettings.click();
                              setState(() {
                                _picked = option;
                                if (q.isCorrect(option)) {
                                  _score++;
                                  AppStore.instance.recordCorrect(
                                    'album:${q.card.id}',
                                  );
                                } else {
                                  AppStore.instance.recordMissed(
                                    'album:${q.card.id}',
                                  );
                                }
                              });
                              Future.delayed(
                                const Duration(milliseconds: 1100),
                                () {
                                  if (!mounted) return;
                                  setState(() {
                                    _picked = null;
                                    if (_index + 1 >= questions.length) {
                                      _finished = true;
                                      AppStore.instance.recordAlbumQuiz(_score);
                                    } else {
                                      _index++;
                                    }
                                  });
                                },
                              );
                            },
                    child: Text(option.name),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  @override
  Widget build(BuildContext context) => _shell(
    tr('ڕێکخستنەکان','الإعدادات','Settings'),
    ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          color: kCard,
          child: SwitchListTile(
            title: Text(
              SoundSettings.enabled ? tr('دەنگ چالاکە','الصوت يعمل','Sound on') : tr('دەنگ ناچالاکە','الصوت صامت','Sound off'),
              style: const TextStyle(color: kCream, fontSize: 18),
            ),
            subtitle: Text(
              tr('دەنگی دوگمەکان و یارییەکان','أصوات الأزرار والألعاب','Button and game sounds'),
              style: TextStyle(color: Colors.white70),
            ),
            value: SoundSettings.enabled,
            activeThumbColor: kGold,
            onChanged: (v) => setState(() => SoundSettings.enabled = v),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          color: kCard,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  S(AppStore.instance.lang).language,
                  style: const TextStyle(color: kCream, fontSize: 18),
                ),
                const SizedBox(height: 12),
                SegmentedButton<AppLang>(
                  segments: [
                    for (final l in AppLang.values)
                      ButtonSegment(value: l, label: Text(l.label)),
                  ],
                  selected: {AppStore.instance.lang},
                  onSelectionChanged:
                      (v) => setState(() => AppStore.instance.setLang(v.first)),
                ),
                const SizedBox(height: 12),
                Text(
                  '${locNum(AppStore.instance.coins, AppStore.instance.lang)} ${S(AppStore.instance.lang).coins} • ${locNum(AppStore.instance.completedLevels.length, AppStore.instance.lang)} ${S(AppStore.instance.lang).completed}',
                  style: const TextStyle(color: kGold, fontSize: 16),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          color: kCard,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.privacy_tip, color: kGold),
                title: Text(
                  tr('سیاسەتی تایبەتمەندی','سياسة الخصوصية','Privacy Policy'),
                  style: TextStyle(color: kCream),
                ),
                onTap:
                    () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const PrivacyPage()),
                    ),
              ),
              ListTile(
                leading: const Icon(Icons.description, color: kGold),
                title: Text(
                  tr('مەرجەکانی بەکارهێنان','شروط الاستخدام','Terms of Use'),
                  style: TextStyle(color: kCream),
                ),
                onTap:
                    () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const TermsPage()),
                    ),
              ),
              ListTile(
                leading: const Icon(Icons.code, color: kGold),
                title: Text(
                  tr('مۆڵەتە کراوەکان','التراخيص المفتوحة','Open Licences'),
                  style: TextStyle(color: kCream),
                ),
                onTap:
                    () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const OpenSourceLicencesPage(),
                      ),
                    ),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library, color: kGold),
                title: Text(
                  tr('سەرچاوەی وێنەکان','مصادر الصور','Image Sources'),
                  style: TextStyle(color: kCream),
                ),
                onTap:
                    () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const ImageCreditsPage(),
                      ),
                    ),
              ),
              ListTile(
                leading: const Icon(Icons.bug_report, color: kGold),
                title: Text(
                  tr('هەڵە ڕاپۆرت بکە','الإبلاغ عن خطأ','Report a Problem'),
                  style: TextStyle(color: kCream),
                ),
                onTap:
                    () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const FeedbackPage()),
                    ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
