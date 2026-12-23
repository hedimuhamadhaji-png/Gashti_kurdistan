import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  String difficulty = 'medium'; // easy | medium | hard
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
  final List<String> feedback = []; // saved on device until online backend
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
    feedback
      ..clear()
      ..addAll(p.getStringList('feedback') ?? const []);
    loaded = true;
    notifyListeners();
  }

  Future<void> _save() {
    _pendingSave = _pendingSave.then((_) => _writeAll());
    return _pendingSave;
  }

  Future<void> _writeAll() async {
    final p = _prefs;
    if (p == null) return;
    await p.setString('lang', lang.code);
    await p.setBool('sound', sound);
    await p.setString('difficulty', difficulty);
    await p.setString('music', music);
    await p.setInt('coins', coins);
    await p.setInt('quizBest', quizBest);
    await p.setString('completedLevels', encodeInts(completedLevels));
    await p.setStringList('checkinDays', checkinDays.toList()..sort());
    await p.setString('playerName', playerName);
    await p.setString('playerCity', playerCity);
    await p.setInt('hints', hints);
    await p.setInt('wordIndex', wordIndex);
    await p.setInt('wordScore', wordScore);
    await p.setStringList('feedback', feedback);
  }

  void setProfile(String name, String city) {
    playerName = name.trim();
    playerCity = city.trim();
    onSync?.call('profile', {'name': playerName, 'city': playerCity});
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
    music = 'none';
    playerName = '';
    playerCity = '';
    coins = 100;
    hints = 3;
    quizBest = 0;
    wordIndex = 0;
    wordScore = 0;
    completedLevels.clear();
    checkinDays.clear();
    feedback.clear();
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
    feedback.add(text.trim());
    onSync?.call('feedback', {'text': text.trim()});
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

  void setDifficulty(String value) {
    difficulty = value;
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

  /// Mark a level complete. First completion awards 20 coins.
  /// Returns true only the first time.
  bool completeLevel(int level) {
    if (!completedLevels.add(level)) return false;
    coins +=
        difficulty == 'hard'
            ? 40
            : difficulty == 'easy'
            ? 10
            : 20;
    onSync?.call('progress', {'level': level, 'coins': coins});
    notifyListeners();
    _save();
    return true;
  }

  void recordQuizScore(int score) {
    if (score > quizBest) quizBest = score;
    coins += score * 5;
    onSync?.call('quiz', {'score': score, 'best': quizBest});
    notifyListeners();
    _save();
  }

  /// Daily check-in. Returns true (and +50 coins) only once per day.
  bool checkIn(DateTime day) {
    if (!checkinDays.add(dayKey(day))) return false;
    coins += 50;
    onSync?.call('checkin', {'day': dayKey(day)});
    notifyListeners();
    _save();
    return true;
  }

  bool checkedIn(DateTime day) => checkinDays.contains(dayKey(day));

  int streak(DateTime today) {
    var count = 0;
    var day = DateTime(today.year, today.month, today.day);
    while (checkinDays.contains(dayKey(day))) {
      count++;
      day = day.subtract(const Duration(days: 1));
    }
    return count;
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
  String get soundOff => _pick('دەنگ بێدەنگە', 'الصوت صامت', 'Sound off');
  String get listen => _pick('گوێ بگرە', 'استمع', 'Listen');
  String get stop => _pick('بوەستە', 'إيقاف', 'Stop');
  String get voiceSoon => _pick(
    'دەنگی مێژوو بەم زووانە دێت',
    'صوت التاريخ قادم قريباً',
    'History voice coming soon',
  );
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
  String get won => _pick(
    '🎉 پیرۆزە! ئاستەکەت تەواو کرد',
    '🎉 أحسنت! أكملت المستوى',
    '🎉 Well done! Level complete',
  );
}

/// Localised value from a {ku, ar, en} map, falling back to Kurdish.
String loc(Map<String, dynamic>? m, AppLang lang) {
  if (m == null) return '';
  return (m[lang.code] ?? m['ku'] ?? '') as String;
}

/// Numerals: Eastern Arabic for ku/ar, Western for English.
String locNum(int n, AppLang lang) {
  if (lang == AppLang.en) return '$n';
  const digits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
  return n.toString().split('').map((c) => digits[int.parse(c)]).join();
}
