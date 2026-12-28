import 'package:chess_app/main.dart';
import 'package:chess_app/ai.dart';
import 'package:chess/chess.dart' show Chess;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Back allows cancellation and awards Black on resignation', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => GameScreen(
                  mode: 'local',
                  sound: false,
                  token: '',
                  onLogout: () {},
                  user: const AuthUser(
                    id: '1',
                    email: '',
                    displayName: 'Player',
                    isOwner: false,
                  ),
                ),
              ),
            ),
            child: const Text('Play'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    expect(find.text('White to move'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    expect(find.text('Black wins by resignation.'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Play'), findsOneWidget);
  });

  test('Easy avoids an early mate and queen sortie', () {
    final game = Chess()
      ..move('f3')
      ..move('e5')
      ..move('g4');
    for (var i = 0; i < 20; i++) {
      final san = chooseReply((game.fen, AiLevel.easy))!;
      expect(game.moves(), contains(san));
      expect(san, isNot(matches(RegExp(r'Q|x|[+#]'))));
    }
  });
  for (final level in AiLevel.values) {
    test('Legal reply at $level', () {
      final game = Chess()..move('e4');
      expect(game.moves(), contains(chooseReply((game.fen, level))));
    });
    if (level != AiLevel.easy) {
      test('Finds mate in one at $level', () {
        final game = Chess()
          ..move('f3')
          ..move('e5')
          ..move('g4');
        expect(chooseReply((game.fen, level)), 'Qh4#');
      });
    }
  }
  testWidgets('Checkmate shows the winning side again after undo', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GameScreen(
          user: const AuthUser(
            id: '1',
            email: '',
            displayName: 'Player',
            isOwner: false,
          ),
          token: '',
          onLogout: () {},
          mode: 'local',
          sound: false,
        ),
      ),
    );
    final squares = find.descendant(
      of: find.byType(GridView),
      matching: find.byType(GestureDetector),
    );
    expect(squares, findsNWidgets(64));
    for (final index in [53, 45, 12, 28, 54, 38, 3, 39]) {
      await tester.tap(squares.at(index));
      await tester.pumpAndSettle();
    }
    for (var attempt = 0; attempt < 2; attempt++) {
      expect(find.widgetWithText(AlertDialog, 'Checkmate!'), findsOneWidget);
      expect(find.widgetWithText(AlertDialog, 'Black'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      if (attempt == 0) {
        await tester.tap(find.byTooltip('Undo'));
        await tester.pumpAndSettle();
        for (final index in [3, 39]) {
          await tester.tap(squares.at(index));
          await tester.pumpAndSettle();
        }
      }
    }
  });
  for (final mode in ['local', 'computer']) {
    testWidgets('Move e4 and undo in $mode', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: GameScreen(
            user: const AuthUser(
              id: '1',
              email: '',
              displayName: 'Player',
              isOwner: false,
            ),
            token: '',
            onLogout: () {},
            mode: mode,
            sound: false,
          ),
        ),
      );
      final squares = find.descendant(
        of: find.byType(GridView),
        matching: find.byType(GestureDetector),
      );
      expect(squares, findsNWidgets(64));
      await tester.tap(squares.at(52));
      await tester.pump();
      await tester.tap(squares.at(36));
      await tester.pump();
      expect(find.text('Black to move'), findsOneWidget);
      // Advance fake time through the one-second move and computer delay.
      await tester.pump(const Duration(milliseconds: 1500));
      if (mode == 'computer') {
        expect(find.text('Vs AI - Easy'), findsOneWidget);
        for (
          var i = 0;
          i < 50 && find.text('Black to move').evaluate().isNotEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump();
        }
        expect(find.text('White to move'), findsOneWidget);
      }
      await tester.tap(find.byTooltip('Undo'));
      await tester.pump();
      expect(find.text('White to move'), findsOneWidget);
    });
  }
}
