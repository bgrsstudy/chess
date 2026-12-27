import 'package:chess_app/main.dart';
import 'package:chess_app/ai.dart';
import 'package:chess/chess.dart' show Chess;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
      await tester.pump(const Duration(milliseconds: 400));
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
