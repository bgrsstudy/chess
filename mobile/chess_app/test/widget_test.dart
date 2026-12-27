import 'package:chess_app/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('CHESS app renders login screen', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ChessApp());
    await tester.pumpAndSettle();
    expect(find.text('♔ CHESS'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
  });
}
