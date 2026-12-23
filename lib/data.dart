import 'dart:convert';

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

  static GameData? _cache;

  static Future<GameData> load() async {
    if (_cache != null) return _cache!;
    Future<dynamic> json(String name) async =>
        jsonDecode(await rootBundle.loadString('assets/data/$name'));
    final pictures = (await json('pictures.json') as List)
        .map((e) => Picture.fromJson(e as Map<String, dynamic>))
        .toList();
    final levelsJson = await json('levels.json') as Map<String, dynamic>;
    final chapters = (levelsJson['chapters'] as List)
        .map((e) => (e as Map).cast<String, dynamic>())
        .toList();
    final levels = (levelsJson['levels'] as List)
        .map((e) => LevelDef.fromJson(e as Map<String, dynamic>))
        .toList();
    final quiz = (await json('quiz.json') as List)
        .map((e) => QuizQuestion.fromJson(e as Map<String, dynamic>))
        .toList();
    final history = (await json('history.json') as List)
        .map((e) => HistoryArticle.fromJson(e as Map<String, dynamic>))
        .toList();
    final album = (await json('album.json') as List)
        .map((e) => AlbumCard.fromJson(e as Map<String, dynamic>))
        .toList();
    return _cache = GameData._(
      pictures,
      chapters,
      levels,
      quiz,
      history,
      album,
    );
  }
}

String ku(Map<String, dynamic>? m) => (m?['ku'] ?? '') as String;

class Picture {
  Picture.fromJson(Map<String, dynamic> j)
    : index = j['index'] as int,
      file = j['file'] as String,
      name = (j['name'] as Map).cast<String, dynamic>(),
      info = (j['info'] as Map).cast<String, dynamic>(),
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
      grids = (j['grids'] as Map).cast<String, dynamic>(),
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
        (k, v) => MapEntry(k as String, (v as List).cast<String>()),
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
      era = (j['era'] as Map).cast<String, dynamic>(),
      title = (j['title'] as Map).cast<String, dynamic>(),
      body = (j['body'] as Map).map(
        (k, v) => MapEntry(k as String, (v as List).cast<String>()),
      ),
      fact = (j['fact'] as Map).cast<String, dynamic>(),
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
      order = j['order'] as int,
      photo = j['photo'] as String?;
  final String id;
  final String kind; // picture | place
  final String name;
  final String text;
  final int order;
  final String? photo; // places/*.webp for place cards
  String? get photoAsset => photo == null ? null : 'assets/places/$photo';
}

/// Kurdish (Eastern Arabic) numerals.
String kuNum(int n) {
  const digits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
  return n.toString().split('').map((c) => digits[int.parse(c)]).join();
}
