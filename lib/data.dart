import 'dart:convert';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';

/// Real content imported from the web game (tools/import_web_data.ts):
/// 24 pictures, 1000 levels + 40 premium, 597 quiz questions,
/// 20 history articles, 266 album cards.
class GameData {
  GameData._(
    this.pictures,
    this.chapters,
    this.levels,
    this.quiz,
    this.history,
    this.album,
  );

  final List<Picture> pictures;
  final List<Map<String, dynamic>> chapters;
  final List<LevelDef> levels;
  final List<QuizQuestion> quiz;
  final List<HistoryArticle> history;
  final List<AlbumCard> album;

  static Future<GameData>? _loading;

  /// Cached future: every caller (and every rebuild) shares one load,
  /// so [FutureBuilder]s never resubscribe or restart the parse.
  /// A failed load is not cached, so a later call can retry.
  static Future<GameData> load() =>
      _loading ??= _load().catchError((Object e, StackTrace s) {
        // Clear before rethrowing so the next call retries; no other
        // load can have started meanwhile because _loading was set.
        _loading = null;
        Error.throwWithStackTrace(e, s);
      });

  static Future<GameData> _load() async {
    // Fetch all five files in parallel, then decode + build the model
    // objects in a background isolate so the first frame / spinner
    // never stalls on JSON parsing. On web, compute() falls back to
    // running after a frame pump on the main isolate.
    final raw = await Future.wait([
      for (final name in const [
        'pictures.json',
        'levels.json',
        'quiz.json',
        'history.json',
        'album.json',
      ])
        rootBundle.loadString('assets/data/$name'),
    ]);
    return compute(_parseGameData, raw, debugLabel: 'parseGameData');
  }
}

/// Top-level so it can run in a [compute] isolate. Input is the raw
/// JSON strings in the order requested by [GameData._load].
GameData _parseGameData(List<String> raw) {
  final pictures =
      (jsonDecode(raw[0]) as List)
          .map((e) => Picture.fromJson(e as Map<String, dynamic>))
          .toList();
  final levelsJson = jsonDecode(raw[1]) as Map<String, dynamic>;
  final chapters =
      (levelsJson['chapters'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
  final levels =
      (levelsJson['levels'] as List)
          .map((e) => LevelDef.fromJson(e as Map<String, dynamic>))
          .toList();
  final quiz =
      (jsonDecode(raw[2]) as List)
          .map((e) => QuizQuestion.fromJson(e as Map<String, dynamic>))
          .toList();
  final history =
      (jsonDecode(raw[3]) as List)
          .map((e) => HistoryArticle.fromJson(e as Map<String, dynamic>))
          .toList();
  final album =
      (jsonDecode(raw[4]) as List)
          .map((e) => AlbumCard.fromJson(e as Map<String, dynamic>))
          .toList();
  return GameData._(pictures, chapters, levels, quiz, history, album);
}

String ku(Map<String, dynamic>? m) => (m?['ku'] ?? '') as String;

class Picture {
  Picture.fromJson(Map<String, dynamic> j)
    : index = j['index'] as int,
      file = j['file'] as String,
      name = Map<String, dynamic>.from(j['name'] as Map),
      info = Map<String, dynamic>.from(j['info'] as Map),
      premium = j['premium'] as bool;
  final int index;
  final String file;
  final Map<String, dynamic> name;
  final Map<String, dynamic> info;
  final bool premium;
  String get asset => 'assets/pictures/$file';
}

class LevelDef {
  LevelDef.fromJson(Map<String, dynamic> j)
    : level = j['level'] as int,
      chapter = j['chapter'] as int,
      picture = j['picture'] as int,
      grids = Map<String, dynamic>.from(j['grids'] as Map),
      premium = j['premium'] as bool;
  final int level;
  final int chapter;
  final int picture;
  final Map<String, dynamic> grids;
  final bool premium;
  int grid(String difficulty) => grids[difficulty] as int;
}

class QuizQuestion {
  QuizQuestion.fromJson(Map<String, dynamic> j)
    : difficulty = j['d'] as int,
      pic = j['pic'] as int?,
      category = j['cat'] as String?,
      text = (j['text'] as Map).map(
        (k, v) => MapEntry(k as String, List<String>.from(v as List)),
      );
  final int difficulty;
  final int? pic;
  final String? category;

  /// Per language [question, correct, wrong, wrong] — correct is first,
  /// the UI shuffles before showing.
  final Map<String, List<String>> text;
  List<String> get kuText => text['ku']!;
}

class HistoryArticle {
  HistoryArticle.fromJson(Map<String, dynamic> j)
    : id = j['id'] as String,
      category = j['category'] as String,
      pic = j['pic'],
      img = j['img'] as String?,
      era = Map<String, dynamic>.from(j['era'] as Map),
      title = Map<String, dynamic>.from(j['title'] as Map),
      body = (j['body'] as Map).map(
        (k, v) => MapEntry(k as String, List<String>.from(v as List)),
      ),
      fact = Map<String, dynamic>.from(j['fact'] as Map),
      sourceName = (j['sourceName'] ?? '') as String,
      sourceUrl = (j['sourceUrl'] ?? '') as String;
  final String id;
  final String category;
  final dynamic pic; // int index into pictures, or "map"
  final String? img;
  final Map<String, dynamic> era;
  final Map<String, dynamic> title;
  final Map<String, List<String>> body;
  final Map<String, dynamic> fact;
  final String sourceName;
  final String sourceUrl;
}

class AlbumCard {
  AlbumCard.fromJson(Map<String, dynamic> j)
    : id = j['id'] as String,
      kind = j['kind'] as String,
      name = j['name'] as String,
      text = j['text'] as String,
      nameAr = j['name_ar'] as String?,
      nameEn = j['name_en'] as String?,
      textAr = j['text_ar'] as String?,
      textEn = j['text_en'] as String?,
      order = j['order'] as int,
      photo = j['photo'] as String?;
  final String id;
  final String kind; // picture | place
  final String name;
  final String text;
  // Optional Arabic/English name+description (populated where the
  // trilingual pictures data has the same place; null = Kurdish only).
  final String? nameAr;
  final String? nameEn;
  final String? textAr;
  final String? textEn;

  /// Name in language [code] ('ku'|'ar'|'en'), Kurdish fallback.
  String nameFor(String code) => switch (code) {
    'ar' => nameAr ?? name,
    'en' => nameEn ?? name,
    _ => name,
  };

  /// Description in language [code], Kurdish fallback.
  String textFor(String code) => switch (code) {
    'ar' => textAr ?? text,
    'en' => textEn ?? text,
    _ => text,
  };

  /// Search match against the Kurdish, Arabic and English names
  /// (case-insensitive), so EN/AR users can find cards by the name
  /// they see — and Kurdish names still match in every language.
  bool matchesName(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return name.toLowerCase().contains(q) ||
        (nameAr?.toLowerCase().contains(q) ?? false) ||
        (nameEn?.toLowerCase().contains(q) ?? false);
  }

  /// True when name+text exist in language [code] (or it is Kurdish).
  bool hasLang(String code) => switch (code) {
    'ar' => nameAr != null && textAr != null,
    'en' => nameEn != null && textEn != null,
    _ => true,
  };
  final int order;
  final String? photo; // places/*.webp for place cards
  String? get photoAsset => photo == null ? null : 'assets/places/$photo';
}

/// Kurdish (Eastern Arabic) numerals.
String kuNum(int n) {
  const digits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
  return n.toString().split('').map((c) => digits[int.parse(c)]).join();
}
