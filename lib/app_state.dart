import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'validation.dart';

/// App language: Kurdish (default), Arabic, English.
enum AppLang { ku, ar, en }

extension AppLangX on AppLang {
  String get code => name;

  /// BCP 47 language tag: Central Kurdish (Sorani) is `ckb`.
  String get languageTag => switch (this) {
    AppLang.ku => 'ckb',
    AppLang.ar => 'ar',
    AppLang.en => 'en',
  };
  bool get isRtl => this != AppLang.en;
  String get label => switch (this) {
    AppLang.ku => 'کوردی',
    AppLang.ar => 'عربي',
    AppLang.en => 'EN',
  };
}

/// Local persistence: progress, coins, language, sound, check-ins.
/// Stored on-device with SharedPreferences (works Android/iOS/web).
class AppStore extends ChangeNotifier {
  AppStore._();
  static final AppStore instance = AppStore._();

  SharedPreferences? _prefs;
  bool loaded = false;
  AppLang lang = AppLang.ku;
  bool sound = true;
  String difficulty = 'medium'; // easy | medium | hard (global default)

  /// Per-game difficulty the player chose inside each game
  /// (puzzle, quiz, word, memory, dama, jigsaw, daily). A game with
  /// no entry yet follows the global [difficulty] default.
  final Map<String, String> gameDifficulties = {};

  static const difficultyGames = [
    'puzzle',
    'quiz',
    'word',
    'memory',
    'dama',
    'jigsaw',
    'daily',
  ];
  static const difficultyValues = ['easy', 'medium', 'hard'];

  /// Difficulty for [game]: the player's in-game choice, else global.
  String difficultyFor(String game) {
    final v = gameDifficulties[game];
    return difficultyValues.contains(v) ? v! : difficulty;
  }

  String music = 'none'; // none | blwer | shamshal | santur
  int coins = 100;
  int quizBest = 0;
  final Set<int> completedLevels = {};
  final Set<String> checkinDays = {}; // yyyy-mm-dd
  String playerName = '';
  String playerCity = '';
  int hints = 3;
  int wordIndex = 0;
  int wordScore = 0;

  /// Word game: current level / word-in-level (0-based). Migrated from
  /// the old flat [wordIndex] (12 words, no levels) on first load.
  int wordLevel = 0;
  int wordPos = 0;

  /// Per-game stage progression: game -> highest unlocked stage and
  /// highest completed stage (both 0-based). Games: word, quiz,
  /// memory, dama, jigsaw.
  final Map<String, int> stageUnlocked = {};
  final Map<String, int> stageDone = {};

  /// History articles read (article ids) for read progress.
  final Set<String> historyRead = {};
  final List<String> feedback = []; // saved on device until online backend
  final Set<String> graceDays = {}; // missed days bridged by grace
  final Set<String> goalRewardDays = {};
  final Map<String, int> activityLog = {}; // yyyy-mm-dd -> activities
  int dailyGoal = 3; // activities per day (1..10)
  bool reminderOptIn = false; // in-app reminder only, no notifications
  int reminderHour = 18;
  int albumQuizBest = 0;
  bool onboardingSeen = false;

  /// Fingerprint/face app-lock for this device (see app_lock.dart).
  /// The biometric check itself is done by the phone system; only
  /// this on/off choice is stored, never any biometric data.
  bool appLockEnabled = false;

  /// Missed-item review queue (SRS-lite): key -> miss count.
  /// Keys are `quiz:<index>` and `album:<cardId>`. A correct replay
  /// decrements the count; at zero the item leaves the queue.
  final Map<String, int> missedItems = {};

  /// Wired in main() to the offline sync queue (avoids import cycle).
  static void Function(String type, Map<String, dynamic> payload)? onSync;

  /// Wired in main() to clear the in-memory sync queue and duel store
  /// (avoids import cycle) when the local account is deleted, so queued
  /// copies of profile/feedback/progress cannot be re-persisted later.
  static Future<void> Function()? onDeleteLocalData;

  /// Serializes preference writes so a save started before deletion
  /// cannot land afterwards and resurrect deleted keys.
  Future<void> _pendingSave = Future<void>.value();
  int get score => completedLevels.length * 100 + quizBest * 10 + coins;

  Future<void> load() async {
    if (loaded) return;
    _prefs = await SharedPreferences.getInstance();
    final p = _prefs!;
    lang = AppLang.values.firstWhere(
      (l) => l.code == p.getString('lang'),
      orElse: () => AppLang.ku,
    );
    sound = p.getBool('sound') ?? true;
    difficulty = p.getString('difficulty') ?? 'medium';
    if (!difficultyValues.contains(difficulty)) difficulty = 'medium';
    gameDifficulties
      ..clear()
      ..addAll(decodeStrings(p.getString('gameDifficulties')));
    music = p.getString('music') ?? 'none';
    coins = p.getInt('coins') ?? 100;
    quizBest = p.getInt('quizBest') ?? 0;
    completedLevels
      ..clear()
      ..addAll(decodeInts(p.getString('completedLevels')));
    checkinDays
      ..clear()
      ..addAll(p.getStringList('checkinDays') ?? const []);
    playerName = p.getString('playerName') ?? '';
    playerCity = p.getString('playerCity') ?? '';
    hints = p.getInt('hints') ?? 3;
    wordIndex = p.getInt('wordIndex') ?? 0;
    wordScore = p.getInt('wordScore') ?? 0;
    // Migrate old flat word progress: position within level 1.
    wordLevel = p.getInt('wordLevel') ?? 0;
    wordPos = p.getInt('wordPos') ?? (wordIndex % 10);
    stageUnlocked
      ..clear()
      ..addAll(decodeActivity(p.getString('stageUnlocked')));
    stageDone
      ..clear()
      ..addAll(decodeActivity(p.getString('stageDone')));
    historyRead
      ..clear()
      ..addAll(p.getStringList('historyRead') ?? const []);
    feedback
      ..clear()
      ..addAll(p.getStringList('feedback') ?? const []);
    graceDays
      ..clear()
      ..addAll(p.getStringList('graceDays') ?? const []);
    goalRewardDays
      ..clear()
      ..addAll(p.getStringList('goalRewardDays') ?? const []);
    activityLog
      ..clear()
      ..addAll(decodeActivity(p.getString('activityLog')));
    dailyGoal = (p.getInt('dailyGoal') ?? 3).clamp(1, 10);
    reminderOptIn = p.getBool('reminderOptIn') ?? false;
    reminderHour = (p.getInt('reminderHour') ?? 18).clamp(0, 23);
    albumQuizBest = p.getInt('albumQuizBest') ?? 0;
    onboardingSeen = p.getBool('onboardingSeen') ?? false;
    appLockEnabled = p.getBool('appLockEnabled') ?? false;
    missedItems
      ..clear()
      ..addAll(decodeActivity(p.getString('missedItems')));
    loaded = true;
    notifyListeners();
  }

  Future<void> _save() {
    _pendingSave = _pendingSave.then((_) => _writeAll());
    return _pendingSave;
  }

  /// Wait until every queued save has hit disk (persistence proof).
  Future<void> flush() => _pendingSave;

  /// Force a fresh read from disk (e.g. after relaunch in tests).
  Future<void> reload() async {
    loaded = false;
    await load();
  }

  Future<void> _writeAll() async {
    // A mutation before load() must not be silently dropped.
    final p = _prefs ??= await SharedPreferences.getInstance();
    await Future.wait([
      p.setString('lang', lang.code),
      p.setBool('sound', sound),
      p.setString('difficulty', difficulty),
      p.setString('gameDifficulties', jsonEncode(gameDifficulties)),
      p.setString('music', music),
      p.setInt('coins', coins),
      p.setInt('quizBest', quizBest),
      p.setString('completedLevels', encodeInts(completedLevels)),
      p.setStringList('checkinDays', checkinDays.toList()..sort()),
      p.setString('playerName', playerName),
      p.setString('playerCity', playerCity),
      p.setInt('hints', hints),
      p.setInt('wordIndex', wordIndex),
      p.setInt('wordScore', wordScore),
      p.setInt('wordLevel', wordLevel),
      p.setInt('wordPos', wordPos),
      p.setString('stageUnlocked', jsonEncode(stageUnlocked)),
      p.setString('stageDone', jsonEncode(stageDone)),
      p.setStringList('historyRead', historyRead.toList()..sort()),
      p.setStringList('feedback', feedback),
      p.setStringList('graceDays', graceDays.toList()..sort()),
      p.setStringList('goalRewardDays', goalRewardDays.toList()..sort()),
      p.setString('activityLog', jsonEncode(activityLog)),
      p.setInt('dailyGoal', dailyGoal),
      p.setBool('reminderOptIn', reminderOptIn),
      p.setInt('reminderHour', reminderHour),
      p.setInt('albumQuizBest', albumQuizBest),
      p.setBool('onboardingSeen', onboardingSeen),
      p.setBool('appLockEnabled', appLockEnabled),
      p.setString('missedItems', jsonEncode(missedItems)),
    ]);
  }

  /// Profile + progress snapshot for online sync (cloud_sync.dart).
  /// Device settings (language, sound, difficulty, music, app-lock)
  /// stay local on purpose; feedback text stays local too.
  Map<String, dynamic> exportSyncData() => {
    'version': 1,
    'playerName': playerName,
    'playerCity': playerCity,
    'coins': coins,
    'hints': hints,
    'quizBest': quizBest,
    'albumQuizBest': albumQuizBest,
    'completedLevels': completedLevels.toList()..sort(),
    'checkinDays': checkinDays.toList()..sort(),
    'graceDays': graceDays.toList()..sort(),
    'goalRewardDays': goalRewardDays.toList()..sort(),
    'historyRead': historyRead.toList()..sort(),
    'wordLevel': wordLevel,
    'wordPos': wordPos,
    'wordScore': wordScore,
    'stageUnlocked': Map<String, int>.of(stageUnlocked),
    'stageDone': Map<String, int>.of(stageDone),
    'activityLog': Map<String, int>.of(activityLog),
    'missedItems': Map<String, int>.of(missedItems),
    'dailyGoal': dailyGoal,
  };

  /// Apply a merged sync snapshot (see mergeProgress rules). Values
  /// are clamped/cleaned the same way as local input.
  void applySyncData(Map<String, dynamic> data) {
    int intOf(String k, int fallback) => (data[k] as num?)?.toInt() ?? fallback;
    Set<int> intsOf(String k) =>
        ((data[k] as List?) ?? const []).map((e) => (e as num).toInt()).toSet();
    Set<String> stringsOf(String k) =>
        ((data[k] as List?) ?? const []).map((e) => '$e').toSet();
    Map<String, int> mapOf(String k) {
      final raw = data[k];
      if (raw is! Map) return {};
      return raw.map((key, v) => MapEntry('$key', (v as num?)?.toInt() ?? 0));
    }

    playerName = cleanPlayerName((data['playerName'] as String?) ?? '');
    playerCity = cleanPlayerCity((data['playerCity'] as String?) ?? '');
    coins = intOf('coins', coins).clamp(0, 1 << 30);
    hints = intOf('hints', hints).clamp(0, 1 << 20);
    quizBest = intOf('quizBest', quizBest).clamp(0, 1 << 20);
    albumQuizBest = intOf('albumQuizBest', albumQuizBest).clamp(0, 1 << 20);
    completedLevels
      ..clear()
      ..addAll(intsOf('completedLevels'));
    checkinDays
      ..clear()
      ..addAll(stringsOf('checkinDays'));
    graceDays
      ..clear()
      ..addAll(stringsOf('graceDays'));
    goalRewardDays
      ..clear()
      ..addAll(stringsOf('goalRewardDays'));
    historyRead
      ..clear()
      ..addAll(stringsOf('historyRead'));
    wordLevel = intOf('wordLevel', wordLevel).clamp(0, 10000);
    wordPos = intOf('wordPos', wordPos).clamp(0, 10000);
    wordIndex = wordPos;
    wordScore = intOf('wordScore', wordScore).clamp(0, 1 << 30);
    stageUnlocked
      ..clear()
      ..addAll(mapOf('stageUnlocked'));
    stageDone
      ..clear()
      ..addAll(mapOf('stageDone'));
    activityLog
      ..clear()
      ..addAll(mapOf('activityLog'));
    missedItems
      ..clear()
      ..addAll(mapOf('missedItems'));
    dailyGoal = intOf('dailyGoal', dailyGoal).clamp(1, 10);
    notifyListeners();
    _save();
  }

  void setProfile(String name, String city) {
    // Same cleaning as the web server: no control/bidi-override
    // chars, bounded length, single line.
    playerName = cleanPlayerName(name);
    playerCity = cleanPlayerCity(city);
    onSync?.call('profile', {'name': playerName, 'city': playerCity});
    notifyListeners();
    _save();
  }

  void setAppLockEnabled(bool value) {
    appLockEnabled = value;
    notifyListeners();
    _save();
  }

  /// Delete ALL locally stored data: profile, progress, word game,
  /// settings (language/sound/difficulty/music), feedback, the offline
  /// sync queue and duel challenges. Every SharedPreferences key is
  /// removed (not rewritten with defaults), so nothing is left behind.
  Future<void> deleteLocalAccount() async {
    lang = AppLang.ku;
    sound = true;
    difficulty = 'medium';
    gameDifficulties.clear();
    music = 'none';
    playerName = '';
    playerCity = '';
    coins = 100;
    hints = 3;
    quizBest = 0;
    wordIndex = 0;
    wordScore = 0;
    wordLevel = 0;
    wordPos = 0;
    stageUnlocked.clear();
    stageDone.clear();
    historyRead.clear();
    completedLevels.clear();
    checkinDays.clear();
    feedback.clear();
    graceDays.clear();
    goalRewardDays.clear();
    activityLog.clear();
    dailyGoal = 3;
    reminderOptIn = false;
    reminderHour = 18;
    albumQuizBest = 0;
    onboardingSeen = false;
    appLockEnabled = false;
    missedItems.clear();
    notifyListeners();
    // Let any save already in flight finish first, then clear the
    // in-memory queue/duels, then wipe every stored key.
    await _pendingSave;
    await onDeleteLocalData?.call();
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.clear();
  }

  /// Exchange coins earned in the game for hints.
  /// Returns false if not enough coins. No real money is involved.
  bool exchangeCoinsForHints(int count, int cost) {
    if (coins < cost) return false;
    coins -= cost;
    hints += count;
    notifyListeners();
    _save();
    return true;
  }

  bool useHint() {
    if (hints <= 0) return false;
    hints--;
    notifyListeners();
    _save();
    return true;
  }

  void addFeedback(String text) {
    final cleaned = cleanFeedback(text);
    if (cleaned.isEmpty) return;
    feedback.add(cleaned);
    onSync?.call('feedback', {'text': cleaned});
    notifyListeners();
    _save();
  }

  /// Offline referral code shown on the account page.
  String get referralCode {
    final base =
        playerName.trim().isEmpty
            ? 'GESHTI'
            : playerName.trim().toUpperCase().replaceAll(
              RegExp(r'[^A-Z0-9]'),
              '',
            );
    return '${base.isEmpty ? 'GESHTI' : base}-1000';
  }

  void setLang(AppLang value) {
    lang = value;
    notifyListeners();
    _save();
  }

  void setMusic(String value) {
    music = value;
    notifyListeners();
    _save();
  }

  void saveWordProgress(int index, int score) {
    wordIndex = index;
    wordScore = score;
    notifyListeners();
    _save();
  }

  /// Highest unlocked stage of [game] (0-based). [fallback] lets a
  /// game stay fully open for compatibility (jigsaw pieces).
  int unlockedStage(String game, {int fallback = 0}) =>
      stageUnlocked[game] ?? fallback;

  /// Highest completed stage of [game] (0-based), -1 for none.
  int doneStage(String game) => stageDone[game] ?? -1;

  /// Mark [stage] of [game] complete and unlock the next stage.
  void completeStage(String game, int stage, int total) {
    if (stage > doneStage(game)) stageDone[game] = stage;
    final next = (stage + 1).clamp(0, total - 1);
    if (next > unlockedStage(game)) stageUnlocked[game] = next;
    notifyListeners();
    _save();
  }

  void saveWordLevelProgress({
    required int level,
    required int pos,
    required int score,
  }) {
    wordLevel = level;
    wordPos = pos;
    wordIndex = pos;
    wordScore = score;
    notifyListeners();
    _save();
  }

  void markHistoryRead(String id) {
    if (!historyRead.add(id)) return;
    notifyListeners();
    _save();
  }

  /// Settings difficulty: the global default, applied to every game
  /// (each game can still be changed separately inside the game).
  void setDifficulty(String value) {
    if (!difficultyValues.contains(value)) return;
    difficulty = value;
    for (final game in difficultyGames) {
      gameDifficulties[game] = value;
    }
    notifyListeners();
    _save();
  }

  /// Difficulty chosen inside one game; saved per game. Puzzle/daily
  /// also update the legacy global value that drives coin rewards.
  void setGameDifficulty(String game, String value) {
    if (!difficultyValues.contains(value)) return;
    gameDifficulties[game] = value;
    if (game == 'puzzle' || game == 'daily') difficulty = value;
    notifyListeners();
    _save();
  }

  void setSound(bool value) {
    sound = value;
    notifyListeners();
    _save();
  }

  /// Award coins; returns new balance. Negative spends are clamped at 0.
  int addCoins(int amount) {
    coins = (coins + amount).clamp(0, 1 << 30);
    notifyListeners();
    _save();
    return coins;
  }

  /// Coin reward for first completing a puzzle level at [difficulty]
  /// (the difficulty of the board actually solved).
  static int levelReward(String difficulty) =>
      difficulty == 'hard'
          ? 40
          : difficulty == 'easy'
          ? 10
          : 20;

  /// Mark a level complete. First completion awards coins for
  /// [difficulty] — callers pass the difficulty the solved board was
  /// started at, so changing the saved/global difficulty afterwards
  /// (or mid-board, which rebuilds the board) cannot inflate it.
  /// Defaults to the current global difficulty for legacy callers.
  /// Returns true only the first time.
  bool completeLevel(int level, {String? difficulty}) {
    if (!completedLevels.add(level)) return false;
    coins += levelReward(
      difficultyValues.contains(difficulty) ? difficulty! : this.difficulty,
    );
    onSync?.call('progress', {'level': level, 'coins': coins});
    recordActivity();
    notifyListeners();
    _save();
    return true;
  }

  void recordQuizScore(int score) {
    if (score > quizBest) quizBest = score;
    coins += score * 5;
    onSync?.call('quiz', {'score': score, 'best': quizBest});
    recordActivity();
    notifyListeners();
    _save();
  }

  /// Advertised 7-day check-in reward calendar (home chips, check-in
  /// page and the actual grant all read this one table):
  /// day 1: 20 coins, 2: 30 coins, 3: 1 hint, 4: 50 coins,
  /// 5: 2 hints, 6: 80 coins, 7: 150 coins + 3 hints, then it repeats.
  static const dailyRewards = <({int coins, int hints})>[
    (coins: 20, hints: 0),
    (coins: 30, hints: 0),
    (coins: 0, hints: 1),
    (coins: 50, hints: 0),
    (coins: 0, hints: 2),
    (coins: 80, hints: 0),
    (coins: 150, hints: 3),
  ];

  /// Reward for streak day [streakDay] (1-based; cycles every 7 days).
  static ({int coins, int hints}) rewardForStreakDay(int streakDay) =>
      dailyRewards[(streakDay - 1) % dailyRewards.length];

  /// Position (1..7) in the reward calendar of the check-in on [day]:
  /// today's granted position if already checked in, otherwise the
  /// position checking in today would earn (grace day included).
  int checkInRewardPosition(DateTime day) {
    day = DateTime(day.year, day.month, day.day);
    final int streakDay;
    if (checkedIn(day)) {
      streakDay = streak(day);
    } else if (checkedIn(day.subtract(const Duration(days: 1)))) {
      streakDay = streak(day.subtract(const Duration(days: 1))) + 1;
    } else if (checkedIn(day.subtract(const Duration(days: 2)))) {
      // Grace: yesterday missed, day before checked in — streak lives.
      streakDay = streak(day.subtract(const Duration(days: 2))) + 1;
    } else {
      streakDay = 1;
    }
    return (streakDay - 1) % dailyRewards.length + 1;
  }

  /// Reward checking in on [day] earns (or earned, if already done).
  ({int coins, int hints}) checkInReward(DateTime day) =>
      dailyRewards[checkInRewardPosition(day) - 1];

  /// Daily check-in. Returns true only once per day, granting the
  /// advertised escalating reward for this streak day (coins and/or
  /// hints from [dailyRewards]).
  bool checkIn(DateTime day) {
    day = DateTime(day.year, day.month, day.day);
    if (!checkinDays.add(dayKey(day))) return false;
    // Grace: one missed day does not break the streak. If yesterday was
    // missed but the day before was checked in, bridge yesterday.
    final yesterday = day.subtract(const Duration(days: 1));
    final before = day.subtract(const Duration(days: 2));
    if (!checkinDays.contains(dayKey(yesterday)) &&
        checkinDays.contains(dayKey(before))) {
      graceDays.add(dayKey(yesterday));
    }
    final reward = rewardForStreakDay(streak(day));
    coins += reward.coins;
    hints += reward.hints;
    recordActivity(day);
    onSync?.call('checkin', {'day': dayKey(day)});
    notifyListeners();
    _save();
    return true;
  }

  bool checkedIn(DateTime day) => checkinDays.contains(dayKey(day));

  /// Streak of checked-in days ending today/yesterday. One missed day
  /// is bridged by grace (recorded in [graceDays] on the next check-in,
  /// or counted provisionally here) so a single missed day never
  /// resets the streak; two missed days in a row do.
  int streak(DateTime today) {
    var count = 0;
    var missed = 0;
    var day = DateTime(today.year, today.month, today.day);
    // Streak is still alive if today is not checked in yet.
    if (!checkinDays.contains(dayKey(day))) {
      day = day.subtract(const Duration(days: 1));
    }
    while (true) {
      if (checkinDays.contains(dayKey(day))) {
        count++;
        missed = 0;
      } else if (graceDays.contains(dayKey(day)) ||
          (missed == 0 && count > 0)) {
        missed++;
        if (missed > 1) break;
      } else {
        break;
      }
      day = day.subtract(const Duration(days: 1));
      if (count > 3660) break;
    }
    return count;
  }

  bool graceUsedOn(DateTime day) => graceDays.contains(dayKey(day));

  int activitiesOn(DateTime day) => activityLog[dayKey(day)] ?? 0;
  bool goalMet(DateTime day) => activitiesOn(day) >= dailyGoal;
  double goalProgress(DateTime day) =>
      dailyGoal == 0 ? 1 : (activitiesOn(day) / dailyGoal).clamp(0.0, 1.0);

  /// Count one finished activity toward today's goal. Reaching the
  /// goal awards +30 coins once per day. Returns true if goal just met.
  bool recordActivity([DateTime? day]) {
    final d = day ?? DateTime.now();
    final key = dayKey(d);
    activityLog[key] = (activityLog[key] ?? 0) + 1;
    var justMet = false;
    if (activityLog[key]! >= dailyGoal && goalRewardDays.add(key)) {
      coins += 30;
      justMet = true;
    }
    notifyListeners();
    _save();
    return justMet;
  }

  void setDailyGoal(int goal) {
    dailyGoal = goal.clamp(1, 10);
    notifyListeners();
    _save();
  }

  void setReminder({required bool optIn, int? hour}) {
    reminderOptIn = optIn;
    if (hour != null) reminderHour = hour.clamp(0, 23);
    notifyListeners();
    _save();
  }

  /// In-app reminder is due when opted in, past the chosen hour, and
  /// today's goal is not met yet. No notification permission is used.
  bool reminderDue(DateTime now) =>
      reminderOptIn && now.hour >= reminderHour && !goalMet(now);

  void recordAlbumQuiz(int score) {
    if (score > albumQuizBest) albumQuizBest = score;
    coins += score * 10;
    recordActivity();
    notifyListeners();
    _save();
  }

  void markOnboardingSeen() {
    if (onboardingSeen) return;
    onboardingSeen = true;
    notifyListeners();
    _save();
  }

  /// Record a wrong answer in the review queue.
  void recordMissed(String key) {
    missedItems[key] = (missedItems[key] ?? 0) + 1;
    notifyListeners();
    _save();
  }

  /// A correct answer counts the item down; zero removes it.
  void recordCorrect(String key) {
    final n = missedItems[key];
    if (n == null) return;
    if (n <= 1) {
      missedItems.remove(key);
    } else {
      missedItems[key] = n - 1;
    }
    notifyListeners();
    _save();
  }

  /// Queued keys for [prefix] ('quiz'/'album'), most-missed first.
  List<String> missedKeys(String prefix) {
    final keys =
        missedItems.keys.where((k) => k.startsWith('$prefix:')).toList()
          ..sort((a, b) => missedItems[b]!.compareTo(missedItems[a]!));
    return keys;
  }

  int get missedCount => missedItems.length;

  static Map<String, int> decodeActivity(String? raw) {
    if (raw == null || raw.isEmpty) return {};
    try {
      return (jsonDecode(raw) as Map).map(
        (k, v) => MapEntry(k as String, (v as num).toInt()),
      );
    } catch (_) {
      return {};
    }
  }

  static Map<String, String> decodeStrings(String? raw) {
    if (raw == null || raw.isEmpty) return {};
    try {
      return (jsonDecode(raw) as Map).map(
        (k, v) => MapEntry(k as String, v as String),
      );
    } catch (_) {
      return {};
    }
  }

  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static String encodeInts(Set<int> values) =>
      jsonEncode(values.toList()..sort());

  static Set<int> decodeInts(String? raw) {
    if (raw == null || raw.isEmpty) return {};
    try {
      return (jsonDecode(raw) as List).map((e) => e as int).toSet();
    } catch (_) {
      return {};
    }
  }
}

/// UI strings in Kurdish / Arabic / English.
class S {
  S(this.lang);
  final AppLang lang;

  String _pick(String ku, String ar, String en) => switch (lang) {
    AppLang.ku => ku,
    AppLang.ar => ar,
    AppLang.en => en,
  };

  String get home => _pick('سەرەکی', 'الرئيسية', 'Home');
  String get levels => _pick('ئاستەکان', 'المستويات', 'Levels');
  String get quiz => _pick('پرسیار', 'الأسئلة', 'Quiz');
  String get album => _pick('ئەلبووم', 'الألبوم', 'Album');
  String get history => _pick('مێژوو', 'التاريخ', 'History');
  String get tagline => _pick(
    'پەزڵ، پرسیار و مێژووی کوردستان لە یەک ئەپدا ☀️',
    'ألغاز وأسئلة وتاريخ كردستان في تطبيق واحد ☀️',
    'Puzzles, quiz and Kurdish history in one app ☀️',
  );
  String get coins => _pick('دراو', 'عملات', 'Coins');
  String get completed => _pick('تەواو کراوە', 'مكتمل', 'Completed');
  String get settings => _pick('ڕێکخستنەکان', 'الإعدادات', 'Settings');
  String get language => _pick('زمان', 'اللغة', 'Language');
  String get soundOn => _pick('دەنگ چالاکە', 'الصوت يعمل', 'Sound on');
  String get soundOff => _pick('دەنگ ناچالاکە', 'الصوت صامت', 'Sound off');
  String get listen => _pick('گوێ بگرە', 'استمع', 'Listen');
  String get stop => _pick('بوەستە', 'إيقاف', 'Stop');
  String get voiceSoon =>
      _pick('دەنگ بەم زووانە دێت', 'الصوت قادم قريباً', 'Voice coming soon');
  String get searchHint =>
      _pick('گەڕان بە ناو…', 'ابحث بالاسم…', 'Search by name…');
  String get quizTitle =>
      _pick('پرسیار و وەڵام', 'سؤال وجواب', 'Questions & Answers');
  String get albumTitle =>
      _pick('ئەلبوومی کوردستان', 'ألبوم كردستان', 'Kurdistan Album');
  String get historyTitle =>
      _pick('مێژووی کوردی', 'التاريخ الكردي', 'Kurdish History');
  String get again => _pick('دووبارە', 'مرة أخرى', 'Again');
  String get nextQuestion =>
      _pick('پرسیاری داهاتوو', 'السؤال التالي', 'Next question');
  String get didYouKnow => _pick('ئایا دەزانیت؟', 'هل تعلم؟', 'Did you know?');
  String get source => _pick('سەرچاوە', 'المصدر', 'Source');
  String pick(String ku, String ar, String en) => _pick(ku, ar, en);
  String get rewards => _pick('خەڵاتەکان', 'المكافآت', 'Rewards');
  String get leaders => _pick('پێشەنگەکان', 'المتصدرون', 'Leaders');
  String get account => _pick('هەژمار', 'الحساب', 'Account');
  String get premiumLocked => _pick(
    'ئەم ئاستە تایبەتە ⭐ بەم زووانە بەردەست دەبێت',
    'هذا المستوى مميز ⭐ سيتوفر قريباً',
    'This is a premium level ⭐ coming soon',
  );
  String get won => _pick(
    '🎉 پیرۆزە! ئاستەکەت تەواو کرد',
    '🎉 أحسنت! أكملت المستوى',
    '🎉 Well done! Level complete',
  );
}

/// Short trilingual UI string in the currently selected language.
String tr(String ku, String ar, String en) =>
    S(AppStore.instance.lang).pick(ku, ar, en);

/// Localised value from a {ku, ar, en} map, falling back to Kurdish.
String loc(Map<String, dynamic>? m, AppLang lang) {
  if (m == null) return '';
  return (m[lang.code] ?? m['ku'] ?? '') as String;
}

/// Day line for reward-calendar day [position] (1..7), e.g. 'ڕۆژ ١'.
/// Shown on its own line above the reward so the two never mix.
String dailyRewardDayLabel(int position, AppLang lang) => S(lang).pick(
  'ڕۆژ ${locNum(position, lang)}',
  'يوم ${locNum(position, lang)}',
  'Day $position',
);

/// Reward line for reward-calendar day [position], e.g. '٢٠🪙'.
String dailyRewardAmountLabel(int position, AppLang lang) {
  final r = AppStore.dailyRewards[position - 1];
  final parts = [
    if (r.coins > 0) '${locNum(r.coins, lang)}🪙',
    if (r.hints > 0) '${locNum(r.hints, lang)}💡',
  ];
  return parts.join(' ');
}

/// One-line chip label, e.g. 'ڕۆژ ١ ٢٠🪙' (kept for compact uses).
String dailyRewardChip(int position, AppLang lang) =>
    '${dailyRewardDayLabel(position, lang)} '
    '${dailyRewardAmountLabel(position, lang)}';

/// Grant text for a check-in reward, e.g. '+٢٠ دراو', '+1 hint',
/// '+١٥٠ دراو +٣ ئاماژە'.
String dailyRewardText(({int coins, int hints}) r, AppLang lang) {
  final parts = [
    if (r.coins > 0)
      '+${locNum(r.coins, lang)} ${S(lang).pick('دراو', 'عملة', 'coins')}',
    if (r.hints > 0)
      '+${locNum(r.hints, lang)} '
          '${S(lang).pick('ئاماژە', 'تلميح', r.hints == 1 ? 'hint' : 'hints')}',
  ];
  return parts.join(' ');
}

/// Numerals: Eastern Arabic for ku/ar, Western for English.
String locNum(int n, AppLang lang) {
  if (lang == AppLang.en) return '$n';
  const digits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
  return n.toString().split('').map((c) => digits[int.parse(c)]).join();
}
