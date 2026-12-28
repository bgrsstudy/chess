import 'dart:convert';
import 'package:chess_app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Restored account opens the chess lobby and AI board', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'chess_access_token': 'test',
      'chess_auth_user': jsonEncode({
        'id': '1',
        'displayName': 'Player',
        'role': 'Player',
      }),
    });
    await tester.pumpWidget(const ChessApp());
    await tester.pumpAndSettle();
    expect(find.text('Learn from AI'), findsNothing);
    final ai = find.text('Vs AI');
    expect(ai, findsOneWidget);
    await tester.ensureVisible(ai);
    await tester.tap(ai);
    await tester.pumpAndSettle();
    expect(find.text('High'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Unbeatable'),
      100,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unbeatable'));
    await tester.pumpAndSettle();
    expect(find.text('Vs AI - Unbeatable'), findsOneWidget);
    expect(find.byType(GridView), findsOneWidget);
  });
}
