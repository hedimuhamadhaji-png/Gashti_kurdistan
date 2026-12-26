import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

/// One album card's narration (per-card MP3 in assets/audio/cards/),
/// recorded in Google AI Studio (Iapetus), same as the web game.
/// The old 14 batch MP3s were removed from the bundle (unused).
class CardAudio {
  CardAudio.fromJson(Map<String, dynamic> j)
    : code = j['code'] as String,
      name = j['name'] as String,
      batch = j['batch'] as int,
      start = (j['start'] as num).toDouble(),
      end = (j['end'] as num).toDouble();
  final String code;
  final String name;
  final int batch;
  final double start;
  final double end;
  int order = 0;
  String get asset => 'audio/cards/card${order.toString().padLeft(3, '0')}.mp3';
}

/// Plays a single card segment: seek to start, stop at end.
class CardAudioPlayer {
  CardAudioPlayer._();
  static final CardAudioPlayer instance = CardAudioPlayer._();

  final AudioPlayer _player = AudioPlayer();
  Timer? _stopTimer;
  String? playingCode;
  final _changes = StreamController<String?>.broadcast();
  Stream<String?> get changes => _changes.stream;

  static Future<List<CardAudio>>? _manifest;
  static final Map<int, Future<CardAudio?>> _byOrder = {};

  /// Cached future: concurrent/repeat callers share one load+parse,
  /// and [FutureBuilder]s get an identical future on every rebuild.
  static Future<List<CardAudio>> manifest() =>
      _manifest ??= () async {
        final raw = await rootBundle.loadString('assets/data/card_audio.json');
        final list = (jsonDecode(raw) as List)
            .map((e) => CardAudio.fromJson(e as Map<String, dynamic>))
            .toList();
        for (var i = 0; i < list.length; i++) {
          list[i].order = i + 1;
        }
        return list;
      }();

  /// Album order is 1-based and matches manifest order.
  static Future<CardAudio?> forAlbumOrder(int order) =>
      _byOrder.putIfAbsent(order, () async {
        final all = await manifest();
        if (order < 1 || order > all.length) return null;
        return all[order - 1];
      });

  Future<void> play(CardAudio card) async {
    await stop();
    playingCode = card.code;
    _changes.add(playingCode);
    // Whole per-card file: no seek/timer, so narration never truncates.
    await _player.play(AssetSource(card.asset));
    _player.onPlayerComplete.first.then((_) {
      if (playingCode == card.code) stop();
    });
  }

  Future<void> stop() async {
    _stopTimer?.cancel();
    _stopTimer = null;
    if (playingCode != null) {
      playingCode = null;
      _changes.add(null);
    }
    await _player.stop();
  }
}

/// History narration: 19 recorded articles bundled as MP3
/// (assets/audio/history/), traditional-games not recorded yet.
class HistoryAudio {
  static Future<Map<String, String?>>? _manifest;
  static final Map<String, Future<String?>> _byArticle = {};

  /// Cached future: concurrent/repeat callers share one load+parse,
  /// and [FutureBuilder]s get an identical future on every rebuild.
  static Future<Map<String, String?>> manifest() =>
      _manifest ??= () async {
        try {
          final raw = await rootBundle.loadString(
            'assets/data/history_audio.json',
          );
          return (jsonDecode(raw) as Map).map(
            (k, v) => MapEntry(k as String, v as String?),
          );
        } catch (_) {
          return <String, String?>{};
        }
      }();

  static Future<String?> assetFor(String articleId) => _byArticle.putIfAbsent(
    articleId,
    () async => (await manifest())[articleId],
  );
}

class HistoryAudioPlayer {
  HistoryAudioPlayer._();
  static final instance = HistoryAudioPlayer._();
  final AudioPlayer _player = AudioPlayer();
  String? playingId;
  final _changes = StreamController<String?>.broadcast();
  Stream<String?> get changes => _changes.stream;
  Future<void> toggle(String id, String asset) async {
    if (playingId == id) {
      await stop();
      return;
    }
    await CardAudioPlayer.instance.stop();
    await _player.stop();
    playingId = id;
    _changes.add(id);
    await _player.play(AssetSource(asset));
    _player.onPlayerComplete.first.then((_) {
      if (playingId == id) {
        playingId = null;
        _changes.add(null);
      }
    });
  }

  Future<void> stop() async {
    playingId = null;
    _changes.add(null);
    await _player.stop();
  }
}

/// Background music loops (synthesized, original): blwer/shamshal/santur.
class MusicPlayer {
  MusicPlayer._();
  static final instance = MusicPlayer._();
  final AudioPlayer _player = AudioPlayer();
  String? playing;
  Future<void> play(String name) async {
    if (name == 'none') {
      await stop();
      return;
    }
    if (playing == name) return;
    playing = name;
    await _player.setReleaseMode(ReleaseMode.loop);
    await _player.setVolume(0.5);
    await _player.play(AssetSource('audio/music/$name.mp3'));
  }

  Future<void> stop() async {
    playing = null;
    await _player.stop();
  }
}
