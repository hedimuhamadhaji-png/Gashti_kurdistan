import 'package:flutter_test/flutter_test.dart';
import 'package:geshti_kurdistan/main.dart';

void main() {
  testWidgets('home shows Kurdish title', (tester) async {
    await tester.pumpWidget(const GeshtiApp());
    expect(find.text('Kurd Journey'), findsOneWidget);
    expect(find.text('گەشتی کوردستان'), findsOneWidget);
  });
}
