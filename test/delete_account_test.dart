import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/app_state.dart';
import 'package:geshti_kurdistan/extra.dart';
import 'package:geshti_kurdistan/online.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// QA: account deletion must remove EVERY stored key — profile,
/// progress, word game, settings, feedback, sync queue and duels —
/// and Android backup must stay disabled to match the privacy text.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('deleteLocalAccount clears all prefs keys incl queue/duels', () async {
    SharedPreferences.setMockInitialValues({
      'lang': 'en',
      'sound': false,
      'difficulty': 'hard',
      'music': 'blwer',
      'coins': 999,
      'quizBest': 42,
      'completedLevels': '[1,2,3]',
      'checkinDays': ['2026-12-23'],
      'playerName': 'Test',
      'playerCity': 'Erbil',
      'hints': 9,
      'wordIndex': 7,
      'wordScore': 55,
      'feedback': ['a bug'],
      'syncQueue': [
        jsonEncode({
          'id': '1',
          'type': 'profile',
          'payload': {'name': 'Test', 'city': 'Erbil'},
          'at': '2026-12-23T00:00:00.000',
        }),
      ],
      'duels': [
        jsonEncode({
          'code': 'GK-000001',
          'seed': 1,
          'moves': 10,
          'seconds': 30,
          'opponentMoves': null,
          'opponentSeconds': null,
        }),
      ],
      'someFutureKey': 'must also go',
    });

    final store = AppStore.instance;
    await store.load();
    AppStore.onSync = SyncQueue.instance.enqueue;
    AppStore.onDeleteLocalData = () async {
      await SyncQueue.instance.clearAll();
      await DuelStore.instance.clearAll();
    };
    await SyncQueue.instance.load();
    await DuelStore.instance.load();
    expect(SyncQueue.instance.pending, 1);
    expect(DuelStore.instance.challenges, hasLength(1));
    expect(store.playerName, 'Test');

    // A mutation right before deletion queues a save + sync op; neither
    // may resurrect keys after the delete.
    store.addFeedback('last words');
    await store.deleteLocalAccount();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isEmpty, reason: 'no key may survive deletion');
    expect(SyncQueue.instance.pending, 0);
    expect(DuelStore.instance.challenges, isEmpty);
    // In-memory state back to first-run defaults, settings included.
    expect(store.lang, AppLang.ku);
    expect(store.sound, isTrue);
    expect(store.difficulty, 'medium');
    expect(store.music, 'none');
    expect(store.playerName, isEmpty);
    expect(store.playerCity, isEmpty);
    expect(store.coins, 100);
    expect(store.hints, 3);
    expect(store.quizBest, 0);
    expect(store.wordIndex, 0);
    expect(store.wordScore, 0);
    expect(store.completedLevels, isEmpty);
    expect(store.checkinDays, isEmpty);
    expect(store.feedback, isEmpty);

    // Deleting again is a harmless no-op.
    await store.deleteLocalAccount();
    expect(prefs.getKeys(), isEmpty);
  });

  test('Android backup is disabled in manifest and rules', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:allowBackup="false"'));
    expect(manifest, contains('@xml/data_extraction_rules'));
    expect(manifest, contains('@xml/backup_rules'));
    final rules =
        File(
          'android/app/src/main/res/xml/data_extraction_rules.xml',
        ).readAsStringSync();
    expect(rules, contains('<cloud-backup>'));
    expect(rules, contains('<device-transfer>'));
    expect(rules, contains('domain="sharedpref"'));
  });

  test('font OFL licence files are bundled assets', () async {
    for (final asset in [
      'assets/fonts/OFL-Vazirmatn.txt',
      'assets/fonts/OFL-NotoKufiArabic.txt',
      'assets/fonts/OFL-NotoSansArabic.txt',
    ]) {
      final text = await rootBundle.loadString(asset);
      expect(text, contains('SIL OPEN FONT LICENSE'), reason: asset);
      expect(text, contains('Copyright'), reason: asset);
    }
    expect(
      await rootBundle.loadString('assets/fonts/OFL-NotoKufiArabic.txt'),
      contains('Copyright 2019 Google LLC'),
    );
    expect(
      await rootBundle.loadString('assets/fonts/OFL-NotoSansArabic.txt'),
      contains('Copyright 2015-2020 Google LLC'),
    );
  });

  testWidgets('privacy page covers backup/feedback/duel/photo in en+ar', (
    tester,
  ) async {
    final store = AppStore.instance;
    store.lang = AppLang.en;
    await tester.pumpWidget(const MaterialApp(home: PrivacyPage()));
    expect(
      find.textContaining('Android automatic backup is disabled'),
      findsOneWidget,
    );
    expect(find.textContaining('feedback text'), findsOneWidget);
    expect(find.textContaining('duel challenge'), findsOneWidget);
    expect(find.textContaining('custom jigsaw'), findsOneWidget);
    expect(find.textContaining('no in-app purchases'), findsOneWidget);

    store.lang = AppLang.ar;
    await tester.pumpWidget(const MaterialApp(home: PrivacyPage()));
    // Arabic previously omitted the photo line; it must be present.
    expect(find.textContaining('صورتك الخاصة'), findsOneWidget);
    expect(find.textContaining('النسخ الاحتياطي'), findsOneWidget);
    store.lang = AppLang.ku;
  });

  testWidgets('open-source licences page lists all three fonts', (
    tester,
  ) async {
    AppStore.instance.lang = AppLang.en;
    await tester.pumpWidget(const MaterialApp(home: OpenSourceLicencesPage()));
    expect(find.text('Vazirmatn'), findsOneWidget);
    expect(find.text('Noto Kufi Arabic'), findsOneWidget);
    expect(find.text('Noto Sans Arabic'), findsOneWidget);
    expect(find.textContaining('Flutter & package licences'), findsOneWidget);
    AppStore.instance.lang = AppLang.ku;
  });
}
