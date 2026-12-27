import 'package:chess/chess.dart';
import 'package:chess_app/ai.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Replies from the frontend computer worker at its deterministic one-ply level.
  const positions = {
    'e4': 'Nc6',
    'd4': 'Nc6',
    'e4 e5 Nf3': 'Nc6',
    'e4 e5 Nf3 Nc6 Bc4': 'Bd6',
    'f3 e5 g4': 'Qh4#',
  };
  for (final entry in positions.entries) {
    test('Medium agrees with the web opponent after ${entry.key}', () {
      final board = Chess();
      for (final san in entry.key.split(' ')) {
        expect(board.move(san), isTrue);
      }
      expect(chooseReply((board.fen, AiLevel.medium)), entry.value);
    });
  }
}
