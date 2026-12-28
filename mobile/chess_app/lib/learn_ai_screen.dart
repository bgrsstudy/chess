import 'dart:async';
import 'package:chess/chess.dart' as ch;
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'ai.dart';
import 'match_board.dart';
import 'position_coach.dart';

class LessonStep {
  final String fen;
  final int ply;
  final bool isWhite;
  final String san;
  final String title;
  final String explanation;
  final String from;
  final String to;

  const LessonStep({
    required this.fen,
    required this.ply,
    required this.isWhite,
    required this.san,
    required this.title,
    required this.explanation,
    required this.from,
    required this.to,
  });

  String get moveLabel {
    final moveNum = (ply + 1) ~/ 2;
    return isWhite ? '$moveNum. $san' : '$moveNum... $san';
  }
}

class _LessonExplainer {
  static final _pieceNames = {
    ch.PieceType.PAWN: 'Pawn',
    ch.PieceType.KNIGHT: 'Knight',
    ch.PieceType.BISHOP: 'Bishop',
    ch.PieceType.ROOK: 'Rook',
    ch.PieceType.QUEEN: 'Queen',
    ch.PieceType.KING: 'King',
  };

  static final _pieceValues = {
    ch.PieceType.PAWN: 1,
    ch.PieceType.KNIGHT: 3,
    ch.PieceType.BISHOP: 3,
    ch.PieceType.ROOK: 5,
    ch.PieceType.QUEEN: 9,
    ch.PieceType.KING: 0,
  };

  static const _centerSquares = {'e4', 'd4', 'e5', 'd5'};
  static const _nearCenter = {
    'c3',
    'd3',
    'e3',
    'f3',
    'c4',
    'f4',
    'c5',
    'f5',
    'c6',
    'd6',
    'e6',
    'f6',
  };

  static LessonStep explain({
    required ch.Chess before,
    required ch.Chess after,
    required ch.Move move,
    required String san,
    required int ply,
  }) {
    final isWhite = move.color == ch.Color.WHITE;
    final side = isWhite ? 'White' : 'Black';
    final pieceName = _pieceNames[move.piece] ?? 'Piece';
    final from = move.fromAlgebraic;
    final to = move.toAlgebraic;

    final reasons = <String>[];
    String title;

    if (after.in_checkmate) {
      title = 'Checkmate! Game Over';
      reasons.add(
        '$side moved the $pieceName from $from to $to, delivering checkmate.',
      );
      reasons.add(
        'The opponent\'s King is in check and has no legal square to escape, no piece to block, and cannot capture the attacker.',
      );
    } else if (after.in_stalemate) {
      title = 'Stalemate (Draw)';
      reasons.add(
        '$side moved the $pieceName to $to, leaving the opponent with no legal moves while not in check.',
      );
    } else if (san == 'O-O' || san == 'O-O-O') {
      final castleSide = san == 'O-O' ? 'kingside' : 'queenside';
      title = 'Castling for King Safety';
      reasons.add(
        '$side castled $castleSide to tuck the King away from the center.',
      );
      reasons.add(
        'Castling also activates the Rook toward the middle files in a single move.',
      );
    } else if (move.promotion != null) {
      final promotedTo = _pieceNames[move.promotion!] ?? 'Queen';
      title = 'Pawn Promotion!';
      reasons.add(
        '$side pushed the Pawn to $to and promoted it to a $promotedTo, gaining a massive material advantage.',
      );
    } else if (move.captured != null) {
      final capturedName = _pieceNames[move.captured!] ?? 'piece';
      final gained = _pieceValues[move.captured!] ?? 0;
      title = 'Captures $capturedName';
      reasons.add(
        '$side captured the opponent\'s $capturedName on $to with the $pieceName from $from (worth $gained point${gained == 1 ? '' : 's'}).',
      );
      if (move.flags == ch.Chess.BITS_EP_CAPTURE) {
        reasons.add('This was a special en passant pawn capture.');
      }
      if (after.in_check) {
        reasons.add(
          'It also puts the opponent\'s King in check, forcing a response.',
        );
      }
    } else if (after.in_check) {
      title = 'Delivers Check!';
      reasons.add(
        '$side moved the $pieceName from $from to $to to attack the enemy King.',
      );
      reasons.add(
        'The opponent must immediately escape, block, or capture the checking piece.',
      );
    } else if (_centerSquares.contains(to)) {
      title = 'Controls the Center';
      reasons.add(
        '$side moved the $pieceName from $from to the key center square $to.',
      );
      reasons.add(
        'Controlling e4, d4, e5, and d5 gives your pieces more space and easier access to both sides of the board.',
      );
    } else if ((move.piece == ch.PieceType.KNIGHT ||
            move.piece == ch.PieceType.BISHOP) &&
        ((isWhite && from[1] == '1') || (!isWhite && from[1] == '8'))) {
      title = 'Develops the $pieceName';
      reasons.add(
        '$side brought the $pieceName out from its starting square $from to $to.',
      );
      reasons.add(
        'In the opening, developing minor pieces early prepares for castling and attacking.',
      );
    } else if (move.piece == ch.PieceType.PAWN) {
      if ((isWhite && to[1] == '7') || (!isWhite && to[1] == '2')) {
        title = 'Dangerous Passed Pawn';
        reasons.add(
          '$side pushed the Pawn to $to, only one square away from promotion.',
        );
      } else if (_nearCenter.contains(to)) {
        title = 'Strengthens Space';
        reasons.add(
          '$side advanced the Pawn from $from to $to to support the center and open lines for the Bishops and Queen.',
        );
      } else {
        title = 'Pawn Advance';
        reasons.add(
          '$side pushed the Pawn from $from to $to to gain space and restrict the opponent\'s pieces.',
        );
      }
    } else if (move.piece == ch.PieceType.ROOK) {
      title = 'Activates the Rook';
      reasons.add(
        '$side slid the Rook from $from to $to to control open files and apply long-range pressure.',
      );
    } else if (move.piece == ch.PieceType.QUEEN) {
      title = 'Repositions the Queen';
      reasons.add(
        '$side moved the Queen from $from to $to to target weak squares and coordinate an attack.',
      );
    } else {
      title = 'Repositions the $pieceName';
      reasons.add(
        '$side moved the $pieceName from $from to $to to improve piece coordination and safety.',
      );
    }

    // Add quick context about piece activity / threats.
    if (!after.game_over) {
      if (_centerSquares.contains(to) && !title.contains('Center')) {
        reasons.add('Landing on $to also strengthens control of the center.');
      }
    }

    return LessonStep(
      fen: after.fen,
      ply: ply,
      isWhite: isWhite,
      san: san,
      title: title,
      explanation: reasons.join(' '),
      from: from,
      to: to,
    );
  }
}

class LearnAiScreen extends StatefulWidget {
  final String token;
  const LearnAiScreen({super.key, required this.token});

  @override
  State<LearnAiScreen> createState() => _LearnAiScreenState();
}

class _LearnAiScreenState extends State<LearnAiScreen> {
  ch.Chess _game = ch.Chess();
  final List<LessonStep> _steps = [];
  MoveHint? _hint;
  Map<String, String> _slides = {};
  int _sequence = 0;

  bool _playing = true;
  bool _thinking = false;
  AiLevel _level = AiLevel.medium;
  // Default to slow (4 seconds) so every step is easy to follow.
  int _delaySeconds = 4;
  Timer? _timer;
  int? _selectedStepIndex;

  @override
  void initState() {
    super.initState();
    _scheduleNextStep(const Duration(seconds: 2));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _pauseForReview() {
    _timer?.cancel();
    if (_playing) setState(() => _playing = false);
  }

  void _scheduleNextStep(Duration delay) {
    _timer?.cancel();
    if (!_playing || _game.game_over || !mounted) return;
    _timer = Timer(delay, _performStep);
  }

  Future<void> _performStep() async {
    if (_thinking || _game.game_over || !mounted) return;
    setState(() => _thinking = true);

    final fenBefore = _game.fen;
    final replySan = await compute(chooseReply, (fenBefore, _level));

    if (!mounted) return;
    if (replySan == null) {
      setState(() {
        _thinking = false;
        _playing = false;
      });
      return;
    }

    final before = ch.Chess.fromFEN(fenBefore);
    final moved = _game.move(replySan);
    if (!moved) {
      setState(() {
        _thinking = false;
        _playing = false;
      });
      return;
    }

    final lastMove = _game.history.last.move;
    final slides = <String, String>{
      lastMove.toAlgebraic: lastMove.fromAlgebraic,
    };
    // Also slide the rook when castling.
    if (replySan == 'O-O') {
      final rank = lastMove.color == ch.Color.WHITE ? '1' : '8';
      slides['f$rank'] = 'h$rank';
    } else if (replySan == 'O-O-O') {
      final rank = lastMove.color == ch.Color.WHITE ? '1' : '8';
      slides['d$rank'] = 'a$rank';
    }

    final step = _LessonExplainer.explain(
      before: before,
      after: _game,
      move: lastMove,
      san: replySan,
      ply: _steps.length + 1,
    );

    setState(() {
      _steps.add(step);
      _selectedStepIndex = _steps.length - 1;
      _slides = slides;
      _sequence++;
      _thinking = false;
    });

    if (_game.game_over) {
      setState(() => _playing = false);
      return;
    }

    if (_playing) {
      _scheduleNextStep(Duration(seconds: _delaySeconds));
    }
  }

  void _togglePlayPause() {
    if (_game.game_over) {
      _resetLesson();
      return;
    }
    setState(() => _playing = !_playing);
    if (_playing) {
      _scheduleNextStep(const Duration(milliseconds: 600));
    } else {
      _timer?.cancel();
    }
  }

  void _resetLesson() {
    _timer?.cancel();
    setState(() {
      _game = ch.Chess();
      _steps.clear();
      _slides = {};
      _sequence++;
      _selectedStepIndex = null;
      _thinking = false;
      _playing = true;
    });
    _scheduleNextStep(const Duration(seconds: 2));
  }

  @override
  Widget build(BuildContext context) {
    final activeStep =
        (_selectedStepIndex != null && _selectedStepIndex! < _steps.length)
        ? _steps[_selectedStepIndex!]
        : null;
    final reviewing = activeStep != null && activeStep != _steps.last;
    final board = reviewing ? ch.Chess.fromFEN(activeStep.fen) : _game;
    final turnLabel = board.turn == ch.Color.WHITE ? 'White' : 'Black';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Learn from AI'),
        actions: [
          IconButton(
            tooltip: 'Restart lesson',
            icon: const Icon(Icons.refresh),
            onPressed: _resetLesson,
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Status bar
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF13224F),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0x663B82F6)),
                ),
                child: Row(
                  children: [
                    Icon(
                      _game.game_over
                          ? Icons.flag
                          : _thinking
                          ? Icons.psychology
                          : _playing
                          ? Icons.play_circle_fill
                          : Icons.pause_circle_filled,
                      color: const Color(0xFFFFB82E),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _game.game_over
                            ? 'Game finished (${_steps.length} steps)'
                            : _thinking
                            ? 'AI is thinking for $turnLabel...'
                            : _playing
                            ? 'Auto-playing slowly · $turnLabel\'s turn'
                            : 'Paused · $turnLabel\'s turn',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    Text(
                      'Step ${_steps.length}',
                      style: const TextStyle(
                        color: Color(0xFFFFB82E),
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Chess board
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: MatchBoard(
                        game: board,
                        hint: _hint,
                        flipped: false,
                        selected: null,
                        targets: const {},
                        onTap: (_) {},
                        slides: reviewing ? const {} : _slides,
                        sequence: _sequence,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Controls: Play/Pause, Next Step, Reset
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _togglePlayPause,
                      icon: Icon(
                        _game.game_over
                            ? Icons.replay
                            : _playing
                            ? Icons.pause
                            : Icons.play_arrow,
                      ),
                      label: Text(
                        _game.game_over
                            ? 'New Game'
                            : _playing
                            ? 'Pause'
                            : 'Auto Play',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Color(0xFF3B82F6)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: (_thinking || _game.game_over)
                          ? null
                          : _performStep,
                      icon: const Icon(Icons.skip_next),
                      label: const Text('Next Step'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Speed & AI Level selectors
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text(
                    'Pace:',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  for (final option in const [
                    (6, 'Very Slow (6s)'),
                    (4, 'Slow (4s)'),
                    (2, 'Normal (2s)'),
                  ])
                    ChoiceChip(
                      label: Text(
                        option.$2,
                        style: const TextStyle(fontSize: 11),
                      ),
                      selected: _delaySeconds == option.$1,
                      selectedColor: const Color(0xFFFFB82E),
                      labelStyle: TextStyle(
                        color: _delaySeconds == option.$1
                            ? const Color(0xFF0A1128)
                            : Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected: (_) {
                        setState(() => _delaySeconds = option.$1);
                        if (_playing && !_thinking) {
                          _scheduleNextStep(Duration(seconds: _delaySeconds));
                        }
                      },
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text(
                    'AI Level:',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  for (final level in AiLevel.values)
                    ChoiceChip(
                      label: Text(
                        level.label,
                        style: const TextStyle(fontSize: 11),
                      ),
                      selected: _level == level,
                      selectedColor: const Color(0xFF06B6D4),
                      labelStyle: TextStyle(
                        color: _level == level
                            ? const Color(0xFF0A1128)
                            : Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected: (_) => setState(() => _level = level),
                    ),
                ],
              ),
              const SizedBox(height: 12),

              // Explanation card ("Why this happened")
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF172B66), Color(0xFF101D45)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFFFFB82E).withValues(alpha: 0.7),
                    width: 1.4,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.school,
                          color: Color(0xFFFFB82E),
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          activeStep == null
                              ? 'Getting Ready...'
                              : '${activeStep.moveLabel} — ${activeStep.title}',
                          style: const TextStyle(
                            color: Color(0xFFFFDF8A),
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      activeStep == null
                          ? 'The AI will automatically play both sides slowly and explain every move right here so you can learn step by step.'
                          : activeStep.explanation,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        height: 1.45,
                      ),
                    ),
                    if (activeStep != null && !_thinking)
                      PositionCoach(
                        token: widget.token,
                        fen: activeStep.fen,
                        move: activeStep.moveLabel,
                        onInteract: _pauseForReview,
                        onHint: (hint) => setState(() => _hint = hint),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Step-by-step history
              if (_steps.isNotEmpty) ...[
                const Text(
                  'Step-by-Step History (tap any move to review)',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  constraints: const BoxConstraints(maxHeight: 220),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0E1838),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0x443B82F6)),
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _steps.length,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, color: Color(0x22FFFFFF)),
                    itemBuilder: (context, index) {
                      final reversedIndex = _steps.length - 1 - index;
                      final step = _steps[reversedIndex];
                      final selected = _selectedStepIndex == reversedIndex;
                      return ListTile(
                        dense: true,
                        selected: selected,
                        selectedTileColor: const Color(
                          0xFFFFB82E,
                        ).withValues(alpha: 0.14),
                        onTap: () {
                          if (_thinking) return;
                          _pauseForReview();
                          setState(() => _selectedStepIndex = reversedIndex);
                        },
                        leading: CircleAvatar(
                          radius: 12,
                          backgroundColor: step.isWhite
                              ? Colors.white
                              : const Color(0xFF334155),
                          child: Text(
                            '${step.ply}',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: step.isWhite ? Colors.black : Colors.white,
                            ),
                          ),
                        ),
                        title: Text(
                          '${step.moveLabel} · ${step.title}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        subtitle: Text(
                          step.explanation,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
