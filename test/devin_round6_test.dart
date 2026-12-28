import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/app_state.dart';
import 'package:geshti_kurdistan/data.dart';
import 'package:geshti_kurdistan/jigsaw.dart';
import 'package:geshti_kurdistan/main.dart';
import 'package:geshti_kurdistan/stage_bar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Devin round-6 fixes (28 December 2026): changing jigsaw category,
/// stage or difficulty clears a custom photo so the board matches the
/// bundled picture the UI names, and quiz review (reviewOnly) neither
/// clamps/rewrites the saved difficulty nor counts options by the
/// current stage instead of each question's own difficulty.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final s = AppStore.instance;
  late GameData data;
  setUpAll(() async => data = await GameData.load());

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    s.lang = AppLang.en;
    s.difficulty = 'medium';
    s.gameDifficulties.clear();
    s.stageUnlocked.clear();
    s.stageDone.clear();
    s.missedItems.clear();
    s.coins = 0;
  });
  tearDown(() => s.lang = AppLang.ku);

  void tallView(WidgetTester tester) {
    tester.view.physicalSize = const Size(412, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<void> settle(WidgetTester tester) async {
    // Several real-async/pump cycles: data load and photo file reads
    // complete in the real zone, setState flushes on pump.
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }
  }

  testWidgets('quiz review: saved hard difficulty is not rewritten, '
      'hard question keeps 3 options', (tester) async {
    tallView(tester);
    s.setGameDifficulty('quiz', 'hard');
    expect(s.unlockedStage('quiz'), 0);
    final hardIdx = data.quiz.indexWhere((q) => q.difficulty == 3);
    expect(hardIdx, greaterThanOrEqualTo(0));
    s.missedItems['quiz:$hardIdx'] = 1;
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: QuizPage(reviewOnly: true))),
    );
    await settle(tester);
    expect(s.difficultyFor('quiz'), 'hard');
    expect(find.byType(FilledButton), findsNWidgets(3));
  });

  testWidgets('quiz review: easy question gets 2 options whatever '
      'the saved difficulty', (tester) async {
    tallView(tester);
    s.setGameDifficulty('quiz', 'hard');
    final easyIdx = data.quiz.indexWhere((q) => q.difficulty == 1);
    expect(easyIdx, greaterThanOrEqualTo(0));
    s.missedItems['quiz:$easyIdx'] = 1;
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: QuizPage(reviewOnly: true))),
    );
    await settle(tester);
    expect(s.difficultyFor('quiz'), 'hard');
    expect(find.byType(FilledButton), findsNWidgets(2));
  });

  testWidgets('jigsaw: category/stage/difficulty change clears the '
      'custom photo', (tester) async {
    tallView(tester);
    s.setGameDifficulty('jigsaw', 'easy');
    final dir = Directory.current.createTempSync('jigsaw-test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final photo = File('${dir.path}/photo.png')
      ..writeAsBytesSync(
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8Xw8AAwMCAO+ip1sAAAAASUVORK5CYII=',
        ),
      );
    const channel = MethodChannel('plugins.flutter.io/image_picker');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (call) async => call.method == 'pickImage' ? photo.path : null,
        );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    bool boardShowsCustomPhoto() => tester
        .widgetList<Image>(find.byType(Image))
        .any(
          (w) =>
              w.image is ResizeImage &&
              (w.image as ResizeImage).imageProvider is MemoryImage,
        );

    Future<void> pickPhoto() async {
      await tester.ensureVisible(find.byIcon(Icons.add_a_photo));
      await tester.tap(find.byIcon(Icons.add_a_photo));
      await settle(tester);
      expect(boardShowsCustomPhoto(), isTrue, reason: 'photo not on board');
    }

    await tester.pumpWidget(const MaterialApp(home: JigsawPage()));
    await settle(tester);
    expect(boardShowsCustomPhoto(), isFalse);

    await pickPhoto();
    await tester.ensureVisible(find.text('Cities'));
    await tester.tap(find.text('Cities'));
    await tester.pump();
    expect(boardShowsCustomPhoto(), isFalse, reason: 'category kept photo');

    await pickPhoto();
    await tester.ensureVisible(find.text('Medium'));
    await tester.tap(find.text('Medium'));
    await tester.pump();
    expect(boardShowsCustomPhoto(), isFalse, reason: 'difficulty kept photo');

    await pickPhoto();
    // Stage chips sit in a horizontal list; scroll Level 3 into view.
    await tester.scrollUntilVisible(
      find.textContaining('Level 3'),
      120,
      scrollable: find.descendant(
        of: find.byType(StageBar),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pump();
    await tester.tap(
      find.ancestor(
        of: find.textContaining('Level 3'),
        matching: find.byType(ChoiceChip),
      ),
    );
    await tester.pump();
    expect(boardShowsCustomPhoto(), isFalse, reason: 'stage kept photo');

    await pickPhoto();
    await tester.ensureVisible(find.text('Start again'));
    await tester.tap(find.text('Start again'));
    await tester.pump();
    expect(boardShowsCustomPhoto(), isTrue, reason: 'restart lost photo');
  });
}
