import 'dart:async';
import 'package:chess/chess.dart' as ch;
import 'package:stockfish_chess_engine/stockfish_chess_engine.dart';

class MoveLesson {
  final String san;
  final String explanation;
  final String? response;
  const MoveLesson(this.san, this.explanation, this.response);
}

String _piece(ch.PieceType type) =>
    const ['pawn', 'knight', 'bishop', 'rook', 'queen', 'king'][type.shift];

String _uci(ch.Move m) =>
    '${m.fromAlgebraic}${m.toAlgebraic}${m.promotion?.name ?? ''}';

String _describe(ch.Chess game, ch.Move m, String san) {
  final from = m.fromAlgebraic;
  final to = m.toAlgebraic;
  final piece = _piece(m.piece);
  final details = <String>['Move the $piece from $from to $to.'];
  if (san.startsWith('O-O')) {
    return 'Castle ${san.startsWith("O-O-O") ? "queenside" : "kingside"}. The king moves to $to and the rook comes toward the center.';
  }
  if (m.captured != null) {
    details.add(
      'This captures the ${_piece(m.captured!)}${m.flags & ch.Chess.BITS_EP_CAPTURE != 0 ? " en passant" : ""}.',
    );
  }
  if (m.promotion != null) {
    details.add('Promote the pawn to a ${_piece(m.promotion!)}.');
  }
  if (san.endsWith('#')) {
    details.add('Checkmate. The king has no legal escape.');
  } else if (san.endsWith('+')) {
    details.add('This gives check, so the king must be protected immediately.');
  } else if (game.in_check) {
    details.add('This gets the king out of check.');
  } else {
    final after = ch.Chess.fromFEN(game.fen)..move(san);
    // Compare actual attacks to avoid claiming a tactic based on notation alone.
    final targets = <String>[];
    final center = <String>[];
    for (var i = 0; i < 128; i++) {
      if ((i & 0x88) != 0) continue;
      final square = ch.Chess.algebraic(i);
      final occupant = after.board[i];
      if (occupant != null && occupant.color == m.color) continue;
      if (!after.attacked(m.color, i) || game.attacked(m.color, i)) continue;
      if (occupant != null) {
        targets.add('the ${_piece(occupant.type)} on $square');
      }
      if (const ['d4', 'e4', 'd5', 'e5'].contains(square)) center.add(square);
    }
    if (targets.isNotEmpty) {
      details.add('This creates pressure on ${targets.take(2).join(" and ")}.');
    } else if (center.isNotEmpty) {
      details.add(
        'This adds control of ${center.join(" and ")} in the center.',
      );
    } else if (const ['d4', 'e4', 'd5', 'e5'].contains(to)) {
      details.add('This occupies a central square.');
    } else if ((piece == 'bishop' || piece == 'knight') &&
        from[1] == (m.color == ch.Color.BLACK ? '8' : '1') &&
        from[1] != to[1]) {
      details.add('This develops a piece off the back rank.');
    } else if (details.length == 1) {
      details.add(
        after.attacked(after.turn, m.to)
            ? 'The destination is attacked. Check whether a capture is safe.'
            : 'The destination is outside the opposing pieces’ current attacks.',
      );
    }
  }
  return details.join(' ');
}

MoveLesson explainLine(String fen, String best, String? reply) {
  final game = ch.Chess.fromFEN(fen);
  final move = game.generate_moves().firstWhere((m) => _uci(m) == best);
  final san = game.move_to_san(move);
  final explanation = _describe(game, move, san);
  game.move(san);
  final next = game.generate_moves().where((m) => _uci(m) == reply).firstOrNull;
  if (next == null || game.game_over) return MoveLesson(san, explanation, null);
  final answer = game.move_to_san(next);
  return MoveLesson(
    san,
    explanation,
    '$answer · ${_describe(game, next, answer)}',
  );
}

// A native Stockfish instance has one UCI stream. Drain a stopped search
// before starting another so an old bestmove never belongs to a new turn.
class StockfishCoach {
  Stockfish? _engine;
  StreamIterator<String>? _lines;
  Future<void> _tail = Future.value();
  bool _searching = false;
  int _generation = 0;

  Future<String> _until(String prefix) async {
    final lines = _lines!;
    while (await lines.moveNext()) {
      final line = lines.current.trim();
      if (line.startsWith(prefix)) return line;
    }
    throw StateError('Stockfish stopped');
  }

  Future<void> _open() async {
    if (_engine != null) return;
    final engine = await stockfishAsync().timeout(const Duration(seconds: 20));
    _engine = engine;
    _lines = StreamIterator(engine.stdout);
    final handshake = _until('uciok');
    engine.stdin = 'uci';
    await handshake.timeout(const Duration(seconds: 15));
    engine.stdin = 'setoption name Skill Level value 20';
    engine.stdin = 'setoption name UCI_LimitStrength value false';
    engine.stdin = 'setoption name Threads value 2';
    engine.stdin = 'setoption name Hash value 32';
    engine.stdin = 'ucinewgame';
    engine.stdin = 'isready';
    await _until('readyok').timeout(const Duration(seconds: 15));
  }

  Future<MoveLesson?> play(String fen, List<String> history) {
    final id = ++_generation;
    final game = ch.Chess();
    final moves = <String>[];
    for (final san in history) {
      if (!game.move(san)) throw StateError('Invalid history');
      moves.add(_uci(game.history.last.move));
    }
    if (game.fen != fen || game.game_over) throw StateError('Invalid position');
    final result = _tail.then<MoveLesson?>((_) async {
      if (id != _generation) return null;
      try {
        await _open();
        if (id != _generation) return null;
        _engine!.stdin = 'position startpos moves ${moves.join(" ")}';
        _searching = true;
        _engine!.stdin = 'go movetime 4000';
        final line = await _until(
          'bestmove ',
        ).timeout(const Duration(seconds: 15));
        if (id != _generation) return null;
        final parts = line.split(RegExp(r'\s+'));
        return explainLine(
          fen,
          parts[1],
          parts.length >= 4 && parts[2] == 'ponder' ? parts[3] : null,
        );
      } catch (_) {
        await _close();
        rethrow;
      } finally {
        _searching = false;
      }
    });
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  void cancel() {
    _generation++;
    if (_searching) _engine?.stdin = 'stop';
  }

  Future<void> _close() async {
    await _lines?.cancel();
    _lines = null;
    _engine?.dispose();
    _engine = null;
  }

  void dispose() {
    cancel();
    _tail = _tail.then((_) => _close());
  }
}
