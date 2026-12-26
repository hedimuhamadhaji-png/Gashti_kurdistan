import 'dart:async';
import 'dart:math';

import 'app_state.dart';
import 'audio.dart';
import 'extra.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data.dart';
import 'stage_bar.dart';
import 'word_data.dart';
import 'main.dart'
    show PuzzlePlayPage, QuizPage, kBg, kCard, kCream, kGold, kGreen;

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

  /// Computer move; [level] 1..10 is the dama stage. Level 1 plays
  /// almost randomly, higher levels score captures/kings/material and
  /// avoid handing the player a capture, with less randomness.
  DamaMove? computerMove(
    Random rng, {
    int level = 5,
    String difficulty = 'medium',
  }) {
    final options = moves();
    if (options.isEmpty) return null;
    // Player-chosen difficulty on top of the stage level: easy often
    // plays a random move, hard plays its best move with no noise.
    if (difficulty == 'easy' && rng.nextDouble() < 0.45) {
      return options[rng.nextInt(options.length)];
    }
    if (level <= 1 && difficulty != 'hard' && rng.nextDouble() < 0.7) {
      return options[rng.nextInt(options.length)];
    }
    double score(DamaMove m) {
      var v =
          difficulty == 'hard' ? 0.0 : rng.nextDouble() * (11 - level) * 0.6;
      if (m.isCapture) v += 10;
      final after = apply(m);
      if (isKing(after.cells[m.to]) && !isKing(cells[m.from])) v += 6;
      v += (after.count(false) - after.count(true)) * 2;
      // Penalise moves that let gold capture next (stronger stages).
      if ((level >= 4 || difficulty == 'hard') && after.goldTurn) {
        final replies = after.moves().where((x) => x.isCapture).length;
        v -= replies * (level >= 8 || difficulty == 'hard' ? 9 : 5);
      }
      return v;
    }

    options.sort((a, b) => score(b).compareTo(score(a)));
    return options.first;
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

/// Review questions for previously missed album cards (`album:<id>`
/// keys from the mini-quiz), most-missed first as queued. Cards that
/// no longer exist or have no photo are skipped.
List<AlbumQuizQuestion> buildAlbumReview(
  List<AlbumCard> album,
  List<String> missedKeys,
  Random rng,
) {
  final byId = {for (final c in album) c.id: c};
  final pool = album.where((c) => c.photoAsset != null).toList();
  if (pool.length < 4) return const [];
  return [
    for (final key in missedKeys)
      if (byId[key.split(':').last] case final card?
          when card.photoAsset != null)
        AlbumQuizQuestion(card, () {
          final others =
              pool.where((c) => c.id != card.id).toList()..shuffle(rng);
          return [card, ...others.take(3)]..shuffle(rng);
        }()),
  ];
}

/// Review-mistakes hub: quiz misses and album misses each open their
/// own review, so every counted mistake is actually reviewable.
class ReviewMistakesPage extends StatelessWidget {
  const ReviewMistakesPage({super.key});
  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    return _shell(
      tr('دووبارەکردنەوەی هەڵەکان', 'مراجعة الأخطاء', 'Review Mistakes'),
      ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final quizCount = store.missedKeys('quiz').length;
          final albumCount = store.missedKeys('album').length;
          Widget card({
            required IconData icon,
            required String title,
            required int count,
            required Widget page,
          }) => Card(
            color: kCard,
            child: ListTile(
              leading: Icon(icon, color: kGold),
              title: Text(
                title,
                style: const TextStyle(color: kCream, fontSize: 18),
              ),
              subtitle: Text(
                count == 0
                    ? tr(
                      'هیچ هەڵەیەک نییە — ئافەرین! 🎉',
                      'لا أخطاء — أحسنت! 🎉',
                      'No mistakes — well done! 🎉',
                    )
                    : tr(
                      '${locNum(count, store.lang)} پرسیار چاوەڕێن',
                      '${locNum(count, store.lang)} أسئلة بانتظارك',
                      '$count questions waiting',
                    ),
                style: const TextStyle(color: Colors.white70),
              ),
              trailing: Icon(
                store.lang.isRtl ? Icons.chevron_left : Icons.chevron_right,
                color: kGold,
              ),
              onTap:
                  count == 0
                      ? null
                      : () => Navigator.of(
                        context,
                      ).push(MaterialPageRoute(builder: (_) => page)),
            ),
          );
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              card(
                icon: Icons.quiz,
                title: tr('هەڵەکانی پرسیار', 'أخطاء الأسئلة', 'Quiz mistakes'),
                count: quizCount,
                page: const QuizPage(reviewOnly: true),
              ),
              const SizedBox(height: 14),
              card(
                icon: Icons.photo_library,
                title: tr(
                  'هەڵەکانی ئەلبووم',
                  'أخطاء الألبوم',
                  'Album mistakes',
                ),
                count: albumCount,
                page: const AlbumMiniQuizPage(reviewOnly: true),
              ),
            ],
          );
        },
      ),
    );
  }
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
  textDirection:
      AppStore.instance.lang.isRtl ? TextDirection.rtl : TextDirection.ltr,
  child: Scaffold(appBar: AppBar(title: Text(title)), body: body),
);

/// Computer strength for dama [stage] (0..9) at [difficulty]:
/// easy plays 3 stages weaker, hard 3 stages stronger.
int damaEffectiveLevel(int stage, String difficulty) => switch (difficulty) {
  'easy' => (stage + 1 - 3).clamp(1, 10),
  'hard' => (stage + 1 + 3).clamp(1, 10),
  _ => stage + 1,
};

class DamaPage extends StatefulWidget {
  const DamaPage({super.key});
  @override
  State<DamaPage> createState() => _DamaPageState();
}

class _DamaPageState extends State<DamaPage> {
  DamaBoard _board = DamaBoard.initial();
  int? _selected;
  final _rng = Random();
  int _level = 0; // stage 0..9
  bool _countedWin = false;

  /// Bumped on every restart/dispose. A pending computer move from
  /// an older game (new game / stage / difficulty change while the
  /// computer was "thinking") sees a stale generation and drops its
  /// move instead of applying it to the fresh board — where it
  /// would otherwise move the player's gold pieces and steal the turn.
  int _gen = 0;

  /// True while the computer move loop for the current game runs;
  /// blocks player taps (double-tap moves) during the AI turn.
  bool _aiThinking = false;

  @override
  void initState() {
    super.initState();
    _level = AppStore.instance.unlockedStage('dama').clamp(0, 9);
  }

  @override
  void dispose() {
    _gen++;
    super.dispose();
  }

  void _restart(int level) {
    _gen++; // invalidate any pending computer move
    _aiThinking = false;
    setState(() {
      _level = level;
      _board = DamaBoard.initial();
      _selected = null;
      _countedWin = false;
    });
  }

  void _tap(int i) {
    if (!_board.goldTurn || _aiThinking) return;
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
    final gen = _gen;
    final level = _level;
    final difficulty = AppStore.instance.difficultyFor('dama');
    if (_board.goldTurn || _aiThinking) return;
    _aiThinking = true;
    try {
      while (!_board.goldTurn && _board.moves().isNotEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 450));
        // Stale after restart/dispose/difficulty change, or no
        // longer the computer's turn: drop the move entirely.
        if (!mounted || gen != _gen || _board.goldTurn) return;
        final move = _board.computerMove(
          _rng,
          level: damaEffectiveLevel(level, difficulty),
          difficulty: difficulty,
        );
        if (move == null) break;
        if (!mounted || gen != _gen || _board.goldTurn) return;
        setState(() => _board = _board.apply(move));
      }
    } finally {
      // Only the current game's loop clears the flag; a stale loop
      // must not unlock taps during the new game's AI turn.
      if (gen == _gen) _aiThinking = false;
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
    if (over && !_board.goldTurn && !_countedWin) {
      _countedWin = true;
      final gen = _gen;
      final level = _level;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && gen == _gen) {
          AppStore.instance.completeStage('dama', level, 10);
        }
      });
    }
    return _shell(
      tr('دامەی کوردی', 'الداما الكردية', 'Kurdish Dama'),
      ListView(
        padding: const EdgeInsets.all(20),
        children: [
          StageBar(
            total: 10,
            current: _level,
            unlocked: AppStore.instance.unlockedStage('dama'),
            done: AppStore.instance.doneStage('dama'),
            onTap: _restart,
          ),
          const SizedBox(height: 10),
          DifficultyBar(
            game: 'dama',
            description: tr(
              'ئاسان: کۆمپیوتەر لاوازترە • سەخت: کۆمپیوتەر بەهێزترە و هەڵە ناکات',
              'سهل: الكمبيوتر أضعف • صعب: الكمبيوتر أقوى ولا يخطئ',
              'Easy: weaker computer • Hard: stronger computer, no mistakes',
            ),
            onChanged: (_) => _restart(_level),
          ),
          const SizedBox(height: 6),
          Text(
            tr(
              'کۆمپیوتەر لە ئاستی ${locNum(_level + 1, AppStore.instance.lang)} بەهێزترە • بیبەرەوە بۆ کردنەوەی ئاستی داهاتوو',
              'الكمبيوتر أقوى في المستوى ${locNum(_level + 1, AppStore.instance.lang)} • افتح المستوى التالي بالفوز',
              'The computer is stronger at level ${_level + 1} • win to unlock the next',
            ),
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 14),
          Text(
            over
                ? (_board.goldTurn
                    ? tr('کۆمپیوتەر بردییەوە', 'فاز الكمبيوتر', 'Computer won')
                    : tr('🎉 تۆ بردتەوە!', '🎉 فزت!', '🎉 You won!'))
                : _board.goldTurn
                ? tr(
                  'نۆرەی تۆیە • زێڕین ${locNum(_board.count(true), AppStore.instance.lang)} • سەوز ${locNum(_board.count(false), AppStore.instance.lang)}',
                  'دورك • الذهبي ${locNum(_board.count(true), AppStore.instance.lang)} • الأخضر ${locNum(_board.count(false), AppStore.instance.lang)}',
                  'Your turn • Gold ${_board.count(true)} • Green ${_board.count(false)}',
                )
                : tr(
                  'کۆمپیوتەر بیر دەکاتەوە…',
                  'الكمبيوتر يفكر…',
                  'Computer is thinking…',
                ),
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
            onPressed: () => _restart(_level),
            child: Text(tr('یاریی نوێ', 'لعبة جديدة', 'New game')),
          ),
          if (over && !_board.goldTurn && _level < 9) ...[
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () => _restart(_level + 1),
              child: Text(tr('ئاستی داهاتوو', 'المستوى التالي', 'Next level')),
            ),
          ],
        ],
      ),
    );
  }
}

/// Memory pairs for [stage] (0..9) at [difficulty].
int memoryPairs(int stage, String difficulty) => switch (difficulty) {
  'easy' => (stage + 3 - 2).clamp(3, 12),
  'hard' => (stage + 3 + 2).clamp(3, 12),
  _ => stage + 3,
};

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
  int _level = 0; // stage 0..9, pairs = level + 3 (3..12)
  bool _countedWin = false;

  /// Flip-back timer for a mismatched pair, plus a generation token
  /// bumped on every (re)start/dispose. Resetting (Again / stage /
  /// difficulty) during the flip-back window cancels the timer and
  /// invalidates its callback, so it can never clear cards the
  /// player has opened in the new game. [_flipping] locks taps
  /// while two mismatched cards are showing.
  Timer? _flipTimer;
  int _gen = 0;
  bool _flipping = false;

  /// Pairs for this stage at the chosen difficulty: easy 2 fewer,
  /// hard 2 more (the 12 unique emoji cap the board at 12 pairs).
  int get _pairs =>
      memoryPairs(_level, AppStore.instance.difficultyFor('memory'));

  /// How long wrong cards stay face-up before flipping back.
  Duration get _flipBack => switch (AppStore.instance.difficultyFor('memory')) {
    'easy' => const Duration(milliseconds: 1400),
    'hard' => const Duration(milliseconds: 400),
    _ => const Duration(milliseconds: 700),
  };

  void _start() {
    _gen++;
    _flipTimer?.cancel();
    _flipTimer = null;
    _flipping = false;
    _countedWin = false;
    final seen = <String>{};
    final unique = [
      for (final w in wordPool)
        if (seen.add(w.$2)) w,
    ]..shuffle(Random());
    final picks = unique.take(_pairs).toList();
    _cards = [...picks.map((w) => w.$2), ...picks.map((w) => w.$2)]
      ..shuffle(Random());
    _open.clear();
    _matched.clear();
    _moves = 0;
  }

  @override
  void initState() {
    super.initState();
    _level = AppStore.instance.unlockedStage('memory').clamp(0, 9);
    _start();
  }

  @override
  void dispose() {
    _gen++;
    _flipTimer?.cancel();
    super.dispose();
  }

  void _tap(int i) {
    if (_flipping ||
        _open.contains(i) ||
        _matched.contains(i) ||
        _open.length == 2) {
      return;
    }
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
        _flipping = true;
        final gen = _gen;
        final shown = List<int>.of(_open);
        _flipTimer?.cancel();
        _flipTimer = Timer(_flipBack, () {
          if (!mounted || gen != _gen) return; // stale: new game
          setState(() {
            // Clear only the pair this timer was started for.
            if (_open.length == shown.length && _open.every(shown.contains)) {
              _open.clear();
            }
            _flipping = false;
          });
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_matched.length == _cards.length && !_countedWin) {
      _countedWin = true;
      final gen = _gen;
      final level = _level;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && gen == _gen) {
          AppStore.instance.completeStage('memory', level, 10);
        }
      });
    }
    return _shell(
      tr('یاریی بیرەوەری', 'لعبة الذاكرة', 'Memory Game'),
      ListView(
        padding: const EdgeInsets.all(20),
        children: [
          StageBar(
            total: 10,
            current: _level,
            unlocked: AppStore.instance.unlockedStage('memory'),
            done: AppStore.instance.doneStage('memory'),
            onTap:
                (i) => setState(() {
                  _level = i;
                  _start();
                }),
          ),
          const SizedBox(height: 10),
          DifficultyBar(
            game: 'memory',
            description: tr(
              'ئاسان: جووتی کەمتر و کاتی زیاتر بۆ بینین • سەخت: جووتی زیاتر و کارتەکان خێراتر دەگەڕێنەوە',
              'سهل: أزواج أقل ووقت أطول للنظر • صعب: أزواج أكثر والبطاقات تعود أسرع',
              'Easy: fewer pairs, longer to look • Hard: more pairs, cards flip back faster',
            ),
            onChanged: (_) => setState(_start),
          ),
          const SizedBox(height: 6),
          Text(
            tr(
              '${locNum(_pairs, AppStore.instance.lang)} جووت لە ئاستی ${locNum(_level + 1, AppStore.instance.lang)}',
              '${locNum(_pairs, AppStore.instance.lang)} أزواج في المستوى ${locNum(_level + 1, AppStore.instance.lang)}',
              '$_pairs pairs at level ${_level + 1}',
            ),
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 14),
          Text(
            _matched.length == _cards.length
                ? tr(
                  '🎉 تەواو بوو بە ${locNum(_moves, AppStore.instance.lang)} جووڵە',
                  '🎉 اكتمل في ${locNum(_moves, AppStore.instance.lang)} حركة',
                  '🎉 Finished in $_moves moves',
                )
                : tr(
                  'جووڵەکان: ${locNum(_moves, AppStore.instance.lang)}',
                  'الحركات: ${locNum(_moves, AppStore.instance.lang)}',
                  'Moves: $_moves',
                ),
            style: const TextStyle(fontSize: 18, color: kGold),
          ),
          const SizedBox(height: 14),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: _pairs <= 6 ? 3 : 4,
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
            child: Text(tr('دووبارە', 'مرة أخرى', 'Again')),
          ),
          if (_matched.length == _cards.length && _level < 9) ...[
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed:
                  () => setState(() {
                    _level++;
                    _start();
                  }),
              child: Text(tr('ئاستی داهاتوو', 'المستوى التالي', 'Next level')),
            ),
          ],
        ],
      ),
    );
  }
}

class WordPage extends StatefulWidget {
  const WordPage({super.key});
  @override
  State<WordPage> createState() => _WordPageState();
}

class _WordPageState extends State<WordPage> {
  late int _level; // 0..19
  late int _pos; // word in level 0..9
  late int _score;
  late List<String> _letters;
  final _picked = <int>[];
  Timer? _advance;
  bool _levelDone = false;

  /// Generation of the word on screen, bumped whenever a word is
  /// loaded or left. The auto-advance timer captures it: tapping
  /// Next word / a stage / difficulty during the 1.1s "correct"
  /// pause cancels/invalidates the timer, so it cannot advance a
  /// second time and skip a word. [_answered] locks the solved word
  /// (letters + Clear) so it cannot be re-solved for extra score.
  int _gen = 0;
  bool _answered = false;

  (String, String) get _word => wordLevels[_level].words[_pos];
  String get _target => _word.$1;

  void _load(int level, int pos) {
    _gen++;
    _advance?.cancel();
    _advance = null;
    _answered = false;
    _level = level.clamp(0, wordLevels.length - 1);
    _pos = pos.clamp(0, wordLevels[_level].words.length - 1);
    _levelDone = false;
    const pool = 'ئابپتجچحخدرڕزژسشعغفڤقکگلڵمنوۆهەیێ';
    final rng = Random();
    final distractors = <String>[];
    while (distractors.length <
        wordDistractorsFor(_level, AppStore.instance.difficultyFor('word'))) {
      final c = pool[rng.nextInt(pool.length)];
      if (!_target.contains(c) && !distractors.contains(c)) {
        distractors.add(c);
      }
    }
    _letters = [..._target.split(''), ...distractors]..shuffle(rng);
    if (_letters.join() == _target && _letters.length > 1) {
      final t = _letters[0];
      _letters[0] = _letters[1];
      _letters[1] = t;
    }
    _picked.clear();
  }

  void _save() => AppStore.instance.saveWordLevelProgress(
    level: _level,
    pos: _pos,
    score: _score,
  );

  void _next() {
    // Manual advance (or the timer) leaves this word exactly once:
    // cancel any pending auto-advance first so it cannot fire on
    // the next word and skip it.
    _gen++;
    _advance?.cancel();
    _advance = null;
    if (_levelDone) return;
    if (_pos + 1 < wordLevels[_level].words.length) {
      setState(() => _load(_level, _pos + 1));
    } else {
      AppStore.instance.completeStage('word', _level, wordLevels.length);
      setState(() => _levelDone = true);
    }
    _save();
  }

  @override
  void initState() {
    super.initState();
    final store = AppStore.instance;
    _score = store.wordScore;
    _load(
      store.wordLevel.clamp(0, wordLevels.length - 1),
      store.wordPos.clamp(0, 9),
    );
  }

  @override
  void dispose() {
    _gen++;
    _advance?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = AppStore.instance.lang;
    final built = _picked.map((i) => _letters[i]).join();
    final done = built == _target;
    final level = wordLevels[_level];
    return _shell(
      tr('یاریی وشە', 'لعبة الكلمات', 'Word Game'),
      ListView(
        padding: const EdgeInsets.all(20),
        children: [
          StageBar(
            total: wordLevels.length,
            current: _level,
            unlocked: AppStore.instance.unlockedStage('word'),
            done: AppStore.instance.doneStage('word'),
            onTap:
                (i) => setState(() {
                  _load(i, 0);
                  _save();
                }),
          ),
          const SizedBox(height: 10),
          DifficultyBar(
            game: 'word',
            description: tr(
              'ئاسان: تەنیا پیتەکانی وشەکە • سەخت: پیتی زیادەی زیاتر',
              'سهل: حروف الكلمة فقط • صعب: حروف إضافية أكثر',
              "Easy: only the word's letters • Hard: more extra letters",
            ),
            // Reloading a just-solved word would let it be solved
            // again for extra score; advance instead (the new
            // difficulty is already saved, so the next word uses it).
            onChanged:
                (_) =>
                    _answered ? _next() : setState(() => _load(_level, _pos)),
          ),
          const SizedBox(height: 10),
          Text(
            tr(
              'ئاستی ${locNum(_level + 1, lang)}: ${level.ku} • وشە ${locNum(_pos + 1, lang)} / ${locNum(level.words.length, lang)} • خاڵ: ${locNum(_score, lang)}',
              'المستوى ${locNum(_level + 1, lang)}: ${level.ar} • كلمة ${locNum(_pos + 1, lang)} / ${locNum(level.words.length, lang)} • النقاط: ${locNum(_score, lang)}',
              'Level ${_level + 1}: ${level.en} • Word ${_pos + 1} / ${level.words.length} • Score: $_score',
            ),
            style: const TextStyle(color: kGold, fontSize: 17),
          ),
          const SizedBox(height: 8),
          StageProgress(
            label: tr(
              '${locNum(wordGameTotalWords, lang)} وشە لە ${locNum(wordLevels.length, lang)} ئاستدا',
              '${locNum(wordGameTotalWords, lang)} كلمة في ${locNum(wordLevels.length, lang)} مستوى',
              '$wordGameTotalWords words in ${wordLevels.length} levels',
            ),
            fraction: (_level * 10 + _pos) / wordGameTotalWords,
          ),
          const SizedBox(height: 16),
          if (_levelDone) ...[
            const Text(
              '🎉',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 56),
            ),
            Text(
              tr(
                'ئاستی ${locNum(_level + 1, lang)} تەواو بوو!',
                'اكتمل المستوى ${locNum(_level + 1, lang)}!',
                'Level ${_level + 1} complete!',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 24, color: kCream),
            ),
            const SizedBox(height: 16),
            if (_level + 1 < wordLevels.length)
              FilledButton(
                onPressed:
                    () => setState(() {
                      _load(_level + 1, 0);
                      _save();
                    }),
                child: Text(
                  tr('ئاستی داهاتوو', 'المستوى التالي', 'Next level'),
                ),
              ),
          ] else ...[
            Text(
              _word.$2,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 64),
            ),
            Text(
              done
                  ? tr(
                    '🎉 ڕاستە: $_target',
                    '🎉 صحيح: $_target',
                    '🎉 Correct: $_target',
                  )
                  : built.isEmpty
                  ? tr(
                    'پیتەکان ڕێک بخە (${locNum(_target.length, lang)} پیت)',
                    'رتّب الحروف (${locNum(_target.length, lang)} حروف)',
                    'Arrange the letters (${_target.length} letters)',
                  )
                  : built,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 28, color: kCream),
            ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                for (var i = 0; i < _letters.length; i++)
                  FilledButton(
                    onPressed:
                        _picked.contains(i) || done || _answered
                            ? null
                            : () {
                              SoundSettings.click();
                              setState(() {
                                _picked.add(i);
                                if (!_answered &&
                                    _picked.map((j) => _letters[j]).join() ==
                                        _target) {
                                  _answered = true;
                                  _score++;
                                  _save();
                                  final gen = _gen;
                                  _advance?.cancel();
                                  _advance = Timer(
                                    const Duration(milliseconds: 1100),
                                    () {
                                      // Only advance the word this
                                      // timer was started for.
                                      if (mounted && gen == _gen) _next();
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
                    onPressed: _answered ? null : () => setState(_picked.clear),
                    child: Text(tr('پاککردنەوە', 'مسح', 'Clear')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed:
                        () => ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              tr(
                                'یەکەم پیت: ${_target[0]}',
                                'الحرف الأول: ${_target[0]}',
                                'First letter: ${_target[0]}',
                              ),
                            ),
                          ),
                        ),
                    child: Text(tr('ئاماژە', 'تلميح', 'Hint')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _next,
                    child: Text(
                      tr('وشەی داهاتوو', 'الكلمة التالية', 'Next word'),
                    ),
                  ),
                ),
              ],
            ),
          ],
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
      tr(
        'پەزڵی ڕۆژانە و تۆمارکردنی ڕۆژانە',
        'الأحجية اليومية والتسجيل اليومي',
        'Daily Puzzle & Check-in',
      ),
      ListenableBuilder(
        listenable: store,
        builder:
            (context, _) => ListView(
              padding: const EdgeInsets.all(20),
              children: [
                StageBar(
                  total: 7,
                  current: store.checkInRewardPosition(today) - 1,
                  unlocked: 6,
                  done: store.checkInRewardPosition(today) - 2,
                  labels: [
                    for (var d = 1; d <= 7; d++)
                      tr(
                        'ڕۆژی ${locNum(d, store.lang)}',
                        'يوم ${locNum(d, store.lang)}',
                        'Day $d',
                      ),
                  ],
                  onTap: (_) {},
                ),
                const SizedBox(height: 6),
                Text(
                  tr(
                    'ئاستی ڕۆژانە: ڕۆژی ${locNum(store.checkInRewardPosition(today), store.lang)} لە ٧ • زنجیرە ${locNum(streak, store.lang)} ڕۆژ',
                    'المستوى اليومي: يوم ${locNum(store.checkInRewardPosition(today), store.lang)} من ٧ • السلسلة ${locNum(streak, store.lang)} يوم',
                    'Daily stage: day ${store.checkInRewardPosition(today)} of 7 • streak $streak days',
                  ),
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 14),
                DifficultyBar(
                  game: 'daily',
                  description: tr(
                    'سەختیی پەزڵی ئەمڕۆ هەڵبژێرە: ئاسان بچووکترە، سەخت گەورەترە و خەڵاتی زیاترە',
                    'اختر صعوبة أحجية اليوم: السهل أصغر والصعب أكبر ومكافأته أكبر',
                    "Choose today's puzzle difficulty: easy is smaller, hard is bigger with a bigger reward",
                  ),
                  onChanged: (_) {},
                ),
                const SizedBox(height: 14),
                Card(
                  color: kCard,
                  child: ListTile(
                    onTap: () async {
                      final data = await GameData.load();
                      if (!context.mounted) return;
                      final level = data.levels.firstWhere(
                        (l) => l.level == dailyLevel(now),
                        orElse: () => data.levels.first,
                      );
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder:
                              (_) => PuzzlePlayPage(
                                data: data,
                                level: level,
                                difficultyGame: 'daily',
                              ),
                        ),
                      );
                    },
                    leading: const Icon(Icons.calendar_today, color: kGold),
                    title: Text(
                      tr(
                        'پەزڵی ئەمڕۆ: ئاستی ${kuNum(dailyLevel(now))}',
                        'أحجية اليوم: المستوى ${kuNum(dailyLevel(now))}',
                        "Today's puzzle: Level ${dailyLevel(now)}",
                      ),
                      style: const TextStyle(color: kCream, fontSize: 18),
                    ),
                    subtitle: Text(
                      tr(
                        'هەمان پەزڵ بۆ هەمووان ئەمڕۆ',
                        'نفس الأحجية للجميع اليوم',
                        'Same puzzle for everyone today',
                      ),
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
                          tr(
                            '🔥 زنجیرە: ${kuNum(streak)} ڕۆژ',
                            '🔥 السلسلة: ${kuNum(streak)} يوم',
                            '🔥 Streak: $streak days',
                          ),
                          style: const TextStyle(
                            color: kCream,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          tr(
                            'ڕۆژێک لەبیر بکەیت زنجیرەکە ناشکێت — ڕۆژی بەخشین هەیە',
                            'تفويت يوم لا يكسر السلسلة — هناك يوم سماح',
                            'Missing a day does not break your streak — there is a grace day',
                          ),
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
                                        locNum(day.day, store.lang),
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
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (var d = 1; d <= 7; d++)
                              Chip(
                                // Day on top, reward below: never mixed.
                                label: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(dailyRewardDayLabel(d, store.lang)),
                                    Text(
                                      dailyRewardAmountLabel(d, store.lang),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                                backgroundColor:
                                    d == store.checkInRewardPosition(today)
                                        ? kGold
                                        : null,
                                labelStyle: TextStyle(
                                  color:
                                      d == store.checkInRewardPosition(today)
                                          ? Colors.black
                                          : kCream,
                                  fontWeight:
                                      d == store.checkInRewardPosition(today)
                                          ? FontWeight.bold
                                          : null,
                                ),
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
                                ? tr(
                                  'ئەمڕۆ تۆمارکردنی ڕۆژانە کرا ✓ ${dailyRewardText(store.checkInReward(today), store.lang)}',
                                  'تم التسجيل اليومي اليوم ✓ ${dailyRewardText(store.checkInReward(today), store.lang)}',
                                  'Checked in today ✓ ${dailyRewardText(store.checkInReward(today), store.lang)}',
                                )
                                : tr(
                                  'تۆمارکردنی ڕۆژانە بکە ${dailyRewardText(store.checkInReward(today), store.lang)}',
                                  'سجّل يومياً ${dailyRewardText(store.checkInReward(today), store.lang)}',
                                  'Daily check-in ${dailyRewardText(store.checkInReward(today), store.lang)}',
                                ),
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
                          tr(
                            '🎯 ئامانجی ئەمڕۆ: ${kuNum(store.activitiesOn(now))} / ${kuNum(store.dailyGoal)} چالاکی',
                            '🎯 هدف اليوم: ${kuNum(store.activitiesOn(now))} / ${kuNum(store.dailyGoal)} نشاط',
                            "🎯 Today's goal: ${store.activitiesOn(now)} / ${store.dailyGoal} activities",
                          ),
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
                              ? tr(
                                'ئامانجەکە تەواو بوو 🎉 +٣٠ دراو',
                                'اكتمل الهدف 🎉 +٣٠ عملة',
                                'Goal complete 🎉 +30 coins',
                              )
                              : tr(
                                'ئاست، پرسیار یان تۆمارکردن تەواو بکە بۆ ئامانجەکە',
                                'أكمل مستوى أو سؤالاً أو تسجيلاً للهدف',
                                'Complete a level, question or check-in for the goal',
                              ),
                          style: const TextStyle(color: Colors.white70),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final g in [1, 2, 3, 5, 10])
                              ChoiceChip(
                                label: Text(locNum(g, store.lang)),
                                selected: store.dailyGoal == g,
                                selectedColor: kGold,
                                labelStyle: TextStyle(
                                  color:
                                      store.dailyGoal == g
                                          ? Colors.black
                                          : kCream,
                                  fontWeight:
                                      store.dailyGoal == g
                                          ? FontWeight.bold
                                          : null,
                                ),
                                onSelected: (_) => store.setDailyGoal(g),
                              ),
                          ],
                        ),
                        const Divider(height: 28),
                        Text(
                          tr(
                            'پێشکەوتنی گشتی: ${locNum(store.completedLevels.length, store.lang)} / ${locNum(1000, store.lang)} ئاست',
                            'التقدم الكلي: ${locNum(store.completedLevels.length, store.lang)} / ${locNum(1000, store.lang)} مستوى',
                            'Overall progress: ${store.completedLevels.length} / 1000 levels',
                          ),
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
                          tr(
                            '🔔 بیرخستنەوەی ڕۆژانە',
                            '🔔 التذكير اليومي',
                            '🔔 Daily reminder',
                          ),
                          style: TextStyle(color: kCream, fontSize: 18),
                        ),
                        subtitle: Text(
                          tr(
                            'تەنها لەناو ئەپەکەدا دەردەکەوێت، هیچ ئاگادارکردنەوەیەک نانێردرێت',
                            'يظهر داخل التطبيق فقط، لا تُرسل إشعارات',
                            'Shown in-app only, no notifications are sent',
                          ),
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
                                  label: Text(
                                    '${locNum(h, store.lang)}:${locNum(0, store.lang).padLeft(2, locNum(0, store.lang))}',
                                  ),
                                  selected: store.reminderHour == h,
                                  selectedColor: kGold,
                                  labelStyle: TextStyle(
                                    color:
                                        store.reminderHour == h
                                            ? Colors.black
                                            : kCream,
                                    fontWeight:
                                        store.reminderHour == h
                                            ? FontWeight.bold
                                            : null,
                                  ),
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
                      tr(
                        'پرسیاری خێرای ئەلبووم',
                        'اختبار الألبوم السريع',
                        'Album Quick Quiz',
                      ),
                      style: TextStyle(color: kCream, fontSize: 18),
                    ),
                    subtitle: Text(
                      tr(
                        '٥ وێنە، ناوەکەیان هەڵبژێرە • باشترین: ${locNum(store.albumQuizBest, store.lang)} / ٥',
                        '٥ صور، اختر اسمها • الأفضل: ${locNum(store.albumQuizBest, store.lang)} / ٥',
                        '5 pictures, pick their name • Best: ${store.albumQuizBest} / 5',
                      ),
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
                      tr(
                        'دووبارەکردنەوەی هەڵەکان',
                        'مراجعة الأخطاء',
                        'Review Mistakes',
                      ),
                      style: TextStyle(color: kCream, fontSize: 18),
                    ),
                    subtitle: Text(
                      store.missedCount == 0
                          ? tr(
                            'هیچ هەڵەیەک نییە — ئافەرین! 🎉',
                            'لا أخطاء — أحسنت! 🎉',
                            'No mistakes — well done! 🎉',
                          )
                          : tr(
                            '${locNum(store.missedCount, store.lang)} پرسیار چاوەڕێی دووبارەکردنەوەن',
                            '${locNum(store.missedCount, store.lang)} أسئلة بانتظار المراجعة',
                            '${store.missedCount} questions waiting for review',
                          ),
                      style: const TextStyle(color: Colors.white70),
                    ),
                    trailing: Icon(
                      store.lang.isRtl
                          ? Icons.chevron_left
                          : Icons.chevron_right,
                      color: kGold,
                    ),
                    onTap:
                        () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const ReviewMistakesPage(),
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
/// With [reviewOnly], replays only previously missed album cards
/// (no coins/best-score farming from review).
class AlbumMiniQuizPage extends StatefulWidget {
  const AlbumMiniQuizPage({super.key, this.reviewOnly = false});
  final bool reviewOnly;
  @override
  State<AlbumMiniQuizPage> createState() => _AlbumMiniQuizPageState();
}

class _AlbumMiniQuizPageState extends State<AlbumMiniQuizPage> {
  List<AlbumQuizQuestion>? _questions;
  var _index = 0;
  var _score = 0;
  AlbumCard? _picked;
  var _finished = false;

  List<AlbumQuizQuestion> _build(List<AlbumCard> album) =>
      widget.reviewOnly
          ? buildAlbumReview(
            album,
            AppStore.instance.missedKeys('album'),
            Random(),
          )
          : buildAlbumQuiz(album, Random());

  void _start(List<AlbumCard> album) {
    _questions = _build(album);
    _index = 0;
    _score = 0;
    _picked = null;
    _finished = false;
  }

  @override
  Widget build(BuildContext context) {
    return _shell(
      widget.reviewOnly
          ? tr('هەڵەکانی ئەلبووم', 'أخطاء الألبوم', 'Album Mistakes')
          : tr(
            'پرسیاری خێرای ئەلبووم',
            'اختبار الألبوم السريع',
            'Album Quick Quiz',
          ),
      FutureBuilder<GameData>(
        future: GameData.load(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          _questions ??= _build(snap.data!.album);
          final questions = _questions!;
          if (questions.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('🎉', style: TextStyle(fontSize: 56)),
                    Text(
                      tr(
                        'هیچ هەڵەیەکی ئەلبووم نییە بۆ دووبارەکردنەوە — ئافەرین!',
                        'لا أخطاء ألبوم للمراجعة — أحسنت!',
                        'No album mistakes to review — well done!',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 22, color: kCream),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: Text(tr('گەڕانەوە', 'عودة', 'Back')),
                    ),
                  ],
                ),
              ),
            );
          }
          if (_finished) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '🎉 ${locNum(_score, AppStore.instance.lang)} / ${locNum(questions.length, AppStore.instance.lang)}',
                    style: const TextStyle(
                      color: kCream,
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    widget.reviewOnly
                        ? tr(
                          'دووبارەکردنەوە تەواو بوو ✓',
                          'اكتملت المراجعة ✓',
                          'Review complete ✓',
                        )
                        : tr(
                          'باشترین: ${locNum(AppStore.instance.albumQuizBest, AppStore.instance.lang)} / ٥ • +${locNum(_score * 10, AppStore.instance.lang)} دراو',
                          'الأفضل: ${locNum(AppStore.instance.albumQuizBest, AppStore.instance.lang)} / ٥ • +${locNum(_score * 10, AppStore.instance.lang)} عملة',
                          'Best: ${AppStore.instance.albumQuizBest} / 5 • +${_score * 10} coins',
                        ),
                    style: const TextStyle(color: kGold, fontSize: 18),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => setState(() => _start(snap.data!.album)),
                    child: Text(
                      tr('دووبارە یاری بکە', 'العب مرة أخرى', 'Play again'),
                    ),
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
                tr(
                  'پرسیار ${locNum(_index + 1, AppStore.instance.lang)} / ${locNum(questions.length, AppStore.instance.lang)} • خاڵ: ${locNum(_score, AppStore.instance.lang)}',
                  'سؤال ${locNum(_index + 1, AppStore.instance.lang)} / ${locNum(questions.length, AppStore.instance.lang)} • النقاط: ${locNum(_score, AppStore.instance.lang)}',
                  'Question ${_index + 1} / ${questions.length} • Score: $_score',
                ),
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
                tr(
                  'ئەم شوێنە ناوی چییە؟',
                  'ما اسم هذا المكان؟',
                  'What is this place called?',
                ),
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
                                      if (!widget.reviewOnly) {
                                        AppStore.instance.recordAlbumQuiz(
                                          _score,
                                        );
                                      }
                                    } else {
                                      _index++;
                                    }
                                  });
                                },
                              );
                            },
                    child: Text(option.nameFor(AppStore.instance.lang.code)),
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
    tr('ڕێکخستنەکان', 'الإعدادات', 'Settings'),
    ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          color: kCard,
          child: SwitchListTile(
            title: Text(
              SoundSettings.enabled
                  ? tr('دەنگ چالاکە', 'الصوت يعمل', 'Sound on')
                  : tr('دەنگ ناچالاکە', 'الصوت صامت', 'Sound off'),
              style: const TextStyle(color: kCream, fontSize: 18),
            ),
            subtitle: Text(
              tr(
                'دەنگی دوگمەکان و یارییەکان',
                'أصوات الأزرار والألعاب',
                'Button and game sounds',
              ),
              style: TextStyle(color: Colors.white70),
            ),
            value: SoundSettings.enabled,
            activeThumbColor: kGold,
            onChanged: (v) => setState(() => SoundSettings.enabled = v),
          ),
        ),
        const SizedBox(height: 14),
        // Journey music (moved from Home).
        Card(
          color: kCard,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                        selected: AppStore.instance.music == x.$1,
                        selectedColor: kGold,
                        // Black on the yellow selected chip, like the
                        // «دەست پێ بکە» button; cream otherwise.
                        labelStyle: TextStyle(
                          color:
                              AppStore.instance.music == x.$1
                                  ? Colors.black
                                  : kCream,
                          fontWeight:
                              AppStore.instance.music == x.$1
                                  ? FontWeight.bold
                                  : null,
                        ),
                        onSelected:
                            (_) => setState(() {
                              AppStore.instance.setMusic(x.$1);
                              MusicPlayer.instance.play(x.$1);
                            }),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        // Difficulty (moved from Home).
        Card(
          color: kCard,
          child: Padding(
            padding: const EdgeInsets.all(18),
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
                      ('hard', tr('🔴 سەخت', '🔴 صعب', '🔴 Hard')),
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
                            selected: AppStore.instance.difficulty == x.$1,
                            selectedColor: kGold,
                            labelStyle: TextStyle(
                              color:
                                  AppStore.instance.difficulty == x.$1
                                      ? Colors.black
                                      : kCream,
                              fontWeight:
                                  AppStore.instance.difficulty == x.$1
                                      ? FontWeight.bold
                                      : null,
                            ),
                            onSelected:
                                (_) => setState(
                                  () => AppStore.instance.setDifficulty(x.$1),
                                ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  tr(
                    'بۆ هەموو یارییەکانە؛ لەناو هەر یارییەکیش دەتوانیت بیگۆڕیت.',
                    'لجميع الألعاب؛ ويمكنك تغييرها داخل كل لعبة أيضاً.',
                    'Applies to all games; you can also change it inside each game.',
                  ),
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 6),
                Text(
                  AppStore.instance.difficulty == 'easy'
                      ? tr(
                        'پەزڵی بچووکتر • ٣ سەیرکردنی خۆڕایی • خەڵات ١٠ دراو',
                        'أحجية أصغر • ٣ نظرات مجانية • مكافأة ١٠ عملات',
                        'Smaller puzzle • 3 free peeks • 10 coin reward',
                      )
                      : AppStore.instance.difficulty == 'hard'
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
                  tr('سیاسەتی تایبەتمەندی', 'سياسة الخصوصية', 'Privacy Policy'),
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
                  tr('مەرجەکانی بەکارهێنان', 'شروط الاستخدام', 'Terms of Use'),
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
                  tr('مۆڵەتە کراوەکان', 'التراخيص المفتوحة', 'Open Licences'),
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
                  tr('سەرچاوەی وێنەکان', 'مصادر الصور', 'Image Sources'),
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
                  tr('هەڵە ڕاپۆرت بکە', 'الإبلاغ عن خطأ', 'Report a Problem'),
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
