import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/main.dart';
import 'package:material_ui/material_ui.dart';

/// Regression (HeDi phone video, 2 January 2027): QuizPage was pushed
/// with no Scaffold/Material ancestor, so Flutter rendered huge
/// yellow-underlined debug text. The page must bring its own Scaffold.
void main() {
  testWidgets('quiz page has own Scaffold and AppBar, no debug text',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: QuizPage()),
    );
    await tester.pump();
    expect(find.byType(Scaffold), findsOneWidget);
    expect(find.byType(AppBar), findsOneWidget);
    // No Text may carry the yellow underline debug decoration.
    for (final e in find.byType(Text).evaluate()) {
      final w = e.widget as Text;
      expect(w.style?.decoration, isNot(TextDecoration.underline));
      expect(w.style?.decorationColor, isNot(Colors.yellow));
    }
  });
}
