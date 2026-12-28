import 'dart:convert';
import 'package:chess/chess.dart' as ch;
import 'package:chess_app/match_board.dart';
import 'package:chess_app/position_coach.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('Only legal moves for the analyzed side are marked', () {
    final game = ch.Chess();
    expect(MoveHint.parse(game.fen, 'e2e4')?.to, 'e4');
    expect(MoveHint.parse(game.fen, 'e7e5'), isNull);
    expect(MoveHint.parse(game.fen, '(none)'), isNull);
    game.move('e4');
    expect(MoveHint.parse(game.fen, 'e2e4'), isNull);
    expect(MoveHint.parse(game.fen, 'c7c5')?.from, 'c7');
  });
  testWidgets(
    'Analysis marks a flipped board without blocking taps or retaining stale hints',
    (tester) async {
      final game = ch.Chess()..move('e4');
      MoveHint? hint;
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'fen': game.fen,
            'bestMove': 'c7c5',
            'evaluation': '0.1',
            'tacticalSummary': 'Sicilian',
          }),
          200,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, update) => Column(
                children: [
                  SizedBox.square(
                    dimension: 320,
                    child: MatchBoard(
                      game: game,
                      flipped: true,
                      selected: null,
                      targets: const {},
                      onTap: (sq) {
                        if (sq == 'c5') update(() => game.move('c5'));
                      },
                      slides: const {},
                      sequence: 0,
                      hint: hint,
                    ),
                  ),
                  PositionCoach(
                    token: 'test',
                    fen: game.fen,
                    client: client,
                    onHint: (value) => update(() => hint = value),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Analyze Position (Stockfish)'));
      await tester.pumpAndSettle();
      final marker = find.bySemanticsLabel('Suggested move from c7 to c5');
      expect(marker, findsOneWidget);
      expect(
        tester.getCenter(find.byKey(const ValueKey('c7'))).dy,
        greaterThan(tester.getCenter(find.byKey(const ValueKey('c5'))).dy),
      );
      await tester.tap(find.byKey(const ValueKey('c5')));
      await tester.pumpAndSettle();
      expect(marker, findsNothing);
    },
  );
}
