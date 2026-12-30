import 'package:chess/chess.dart';
import 'package:chess_app/stockfish_coach.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('explains a central reply and the legal continuation', () {
    final game = Chess()..move('e4');
    final lesson = explainLine(game.fen, 'e7e5', 'g1f3');
    expect(lesson.san, 'e5');
    expect(lesson.explanation, contains('e7 to e5'));
    expect(lesson.explanation, contains('center'));
    expect(lesson.response, contains('Nf3'));
    expect(lesson.response, contains('knight'));
    expect(lesson.response, contains('e5'));
  });

  test('does not display an illegal continuation', () {
    final game = Chess()..move('e4');
    expect(explainLine(game.fen, 'c7c5', 'e2e4').response, isNull);
    expect(() => explainLine(game.fen, 'e7e3', null), throwsStateError);
  });

  test('explains checkmate without suggesting another move', () {
    final game = Chess()
      ..move('f3')
      ..move('e5')
      ..move('g4');
    final lesson = explainLine(game.fen, 'd8h4', 'g1f3');
    expect(lesson.san, 'Qh4#');
    expect(lesson.explanation, contains('Checkmate'));
    expect(lesson.response, isNull);
  });

  test('identifies en passant and castling', () {
    final game = Chess()
      ..move('e4')
      ..move('a6')
      ..move('e5')
      ..move('d5');
    expect(
      explainLine(game.fen, 'e5d6', null).explanation,
      contains('en passant'),
    );
    expect(
      explainLine('4k2r/8/8/8/8/8/8/4K3 b k - 0 1', 'e8g8', null).explanation,
      contains('Castle kingside'),
    );
  });

  test('preserves underpromotion choice', () {
    final lesson = explainLine('4k3/8/8/8/8/8/p7/4K3 b - - 0 1', 'a2a1n', null);
    expect(lesson.explanation, contains('knight'));
  });
}
