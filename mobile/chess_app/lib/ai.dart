import 'dart:math';
import 'package:chess/chess.dart';

enum AiLevel {
  easy('Easy', 'Beginner friendly, with a gentle opening', 0, 0),
  medium('Medium', 'Looks for captures and checkmate', 1, 420),
  hard('High', 'Plans ahead and anticipates replies', 3, 950),
  insane('Insane', 'Searches deeper for tactics', 5, 1800),
  unbeatable(
    'Unbeatable',
    'Stockfish at maximum skill with a lesson after every reply',
    7,
    4000,
  );

  const AiLevel(this.label, this.description, this.depth, this.milliseconds);
  final String label;
  final String description;
  final int depth;
  final int milliseconds;
}

const _values = [100, 320, 330, 500, 900, 20000];

int _evaluate(Chess game) {
  var total = 0;
  for (var i = 0; i < 128; i++) {
    final piece = game.board[i];
    if (piece == null) continue;
    // Keep the web worker's piece-square bonuses in the same units.
    final row = i ~/ 16;
    final center = (3.5 - row).abs() + (3.5 - i % 16).abs();
    var value = _values[piece.type.shift];
    if (piece.type.shift < 3) value += ((4 - center) * 8).round();
    if (piece.type == PieceType.KING &&
        row != (piece.color == Color.WHITE ? 7 : 0)) {
      value -= 25;
    }
    total += piece.color == game.turn ? value : -value;
  }
  return total;
}

int _priority(Move m) => (m.captured == null ? 0 : _values[m.captured!.shift]);

class _TimeLimit implements Exception {}

// Only publish a completed depth. The search owns its board and can discard
// a partially explored line when time runs out.
String? chooseReply((String, AiLevel) request) {
  final (fen, level) = request;
  final game = Chess.fromFEN(fen);
  final moves = game.generate_moves();
  if (moves.isEmpty || game.game_over) return null;
  if (level == AiLevel.easy) {
    moves.shuffle();
    // Give beginners time to develop, but always allow a forced response.
    if (game.move_number <= 10 || Random().nextInt(4) != 0) {
      for (final move in moves) {
        if (move.captured != null ||
            move.promotion != null ||
            move.piece == PieceType.QUEEN) {
          continue;
        }
        final san = game.move_to_san(move);
        if (!san.endsWith('+') && !san.endsWith('#')) return san;
      }
    }
    return game.move_to_san(moves.first);
  }
  moves.sort((a, b) => _priority(b).compareTo(_priority(a)));
  final clock = Stopwatch()..start();
  int search(int depth, int alpha, int beta, int extensions) {
    if (clock.elapsedMilliseconds >= level.milliseconds) throw _TimeLimit();
    final replies = game.generate_moves();
    if (replies.isEmpty) return game.in_check ? -99999 : 0;
    if (game.half_moves >= 100 || game.insufficient_material) return 0;
    if (depth == 0 && extensions > 0 && game.in_check) {
      depth++;
      extensions--;
    }
    if (depth == 0) return _evaluate(game);
    replies.sort((a, b) => _priority(b).compareTo(_priority(a)));
    for (final reply in replies) {
      game.make_move(reply);
      final score = -search(depth - 1, -beta, -alpha, extensions);
      game.undo_move();
      alpha = max(alpha, score);
      if (alpha >= beta) break;
    }
    return alpha;
  }

  var best = game.move_to_san(moves.first);
  for (var depth = 1; depth <= level.depth; depth++) {
    var high = -200000;
    var candidate = moves.first;
    try {
      for (final move in moves) {
        game.make_move(move);
        final score = -search(
          depth - 1,
          -200000,
          -high,
          level == AiLevel.unbeatable ? 2 : 0,
        );
        game.undo_move();
        if (score > high) {
          high = score;
          candidate = move;
        }
      }
    } on _TimeLimit {
      break;
    }
    best = game.move_to_san(candidate);
    if (best.endsWith('#')) break;
  }
  return best;
}
