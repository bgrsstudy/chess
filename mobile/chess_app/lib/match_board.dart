import 'club_style.dart';
import 'package:chess/chess.dart' as ch;
import 'package:flutter/material.dart';
import 'chess_piece_3d.dart';

class MoveHint {
  final String fen;
  final String from;
  final String to;
  const MoveHint._(this.fen, this.from, this.to);

  static MoveHint? parse(String fen, String uci) {
    final move = uci.trim().toLowerCase();
    if (!RegExp(r'^[a-h][1-8][a-h][1-8][qrbn]?$').hasMatch(move)) return null;
    final from = move.substring(0, 2);
    final to = move.substring(2, 4);
    final board = ch.Chess.fromFEN(fen);
    final legal = board
        .generate_moves({'square': from})
        .any(
          (m) =>
              m.toAlgebraic == to &&
              (m.promotion?.name ?? '') == move.substring(4),
        );
    return legal ? MoveHint._(fen, from, to) : null;
  }
}

class MatchBoard extends StatelessWidget {
  const MatchBoard({
    super.key,
    required this.game,
    this.boardStyle = 0,
    this.pieceStyle = 0,
    required this.flipped,
    required this.selected,
    this.hint,
    required this.targets,
    required this.onTap,
    required this.slides,
    required this.sequence,
    this.moveDuration = const Duration(milliseconds: 700),
  });
  final ch.Chess game;
  final int boardStyle, pieceStyle;
  final bool flipped;
  final String? selected;
  final MoveHint? hint;
  final Set<String> targets;
  final ValueChanged<String> onTap;
  // Destination -> source, including the second piece when castling.
  final Map<String, String> slides;
  final int sequence;
  final Duration moveDuration;

  static int indexOf(String square) =>
      (8 - int.parse(square[1])) * 8 + square.codeUnitAt(0) - 97;
  int displayIndex(String square) =>
      flipped ? 63 - indexOf(square) : indexOf(square);
  static String squareAt(int index) =>
      '${"abcdefgh"[index % 8]}${8 - index ~/ 8}';

  Set<int> _path() {
    final path = <int>{};
    if (slides.isEmpty) return path;
    final start = indexOf(slides.values.first);
    final end = indexOf(slides.keys.first);
    final dx = end % 8 - start % 8;
    final dy = end ~/ 8 - start ~/ 8;
    if (dx == 0 || dy == 0 || dx.abs() == dy.abs()) {
      for (var n = 1; n < dx.abs() || n < dy.abs(); n++) {
        path.add(start + n * (dx.sign + 8 * dy.sign));
      }
    }
    return path;
  }

  Widget _piece(ch.Piece piece) => FractionallySizedBox(
    widthFactor: .92,
    heightFactor: .92,
    child: styledPiece(
      pieceStyle,
      piece.color == ch.Color.WHITE,
      piece.type.name,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final path = _path();
    final suggestion = hint?.fen == game.fen ? hint : null;
    final checked = game.in_check;
    final kingSelected =
        selected != null && game.get(selected!)?.type == ch.PieceType.KING;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.maxWidth / 8;
        Offset position(String sq) {
          final i = displayIndex(sq);
          return Offset((i % 8) * size, (i ~/ 8) * size);
        }

        return Stack(
          fit: StackFit.expand,
          children: [
            GridView.builder(
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 8,
              ),
              itemCount: 64,
              itemBuilder: (context, index) {
                final i = flipped ? 63 - index : index;
                final sq = squareAt(i);
                final piece = game.get(sq);
                final light = (i ~/ 8 + i % 8).isEven;
                final legal = targets.contains(sq);
                final castle =
                    legal &&
                    kingSelected &&
                    (selected!.codeUnitAt(0) - sq.codeUnitAt(0)).abs() == 2;
                final last =
                    slides.isNotEmpty &&
                    (slides.keys.first == sq || slides.values.first == sq);
                var bg = light
                    ? Color(palettes[boardStyle][0])
                    : Color(palettes[boardStyle][1]);
                Color? outline;
                if (checked &&
                    piece?.type == ch.PieceType.KING &&
                    piece?.color == game.turn) {
                  bg = const Color(0xffb02020);
                  outline = const Color(0xfffecaca);
                } else if (selected == sq) {
                  bg = const Color(0xff76632b);
                  outline = const Color(0xffd4af37);
                } else if (sq == suggestion?.from) {
                  bg = const Color(0xff0369a1);
                } else if (sq == suggestion?.to) {
                  bg = const Color(0xff047857);
                } else if (legal && piece != null) {
                  bg = const Color(0xff6d282a);
                  outline = const Color(0xfff87171);
                } else if (last) {
                  bg = const Color(0xff896a15);
                  outline = const Color(0xfffcd34d);
                } else if (path.contains(i)) {
                  bg = const Color(0xff5b5028);
                  outline = const Color(0x99fde68a);
                }
                final label = TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                  color: light && outline == null
                      ? const Color(0xff4b515c)
                      : const Color(0xffcbd5e1),
                );
                return Semantics(
                  label: sq,
                  button: true,
                  selected: selected == sq,
                  child: GestureDetector(
                    key: ValueKey(sq),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onTap(sq),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      decoration: BoxDecoration(color: bg),
                      foregroundDecoration: BoxDecoration(
                        border: Border.all(
                          color: outline ?? Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (index % 8 == 0)
                            Positioned(
                              top: 1,
                              left: 3,
                              child: Text(sq[1], style: label),
                            ),
                          if (index ~/ 8 == 7)
                            Positioned(
                              bottom: 1,
                              right: 3,
                              child: Text(sq[0], style: label),
                            ),
                          if (piece != null && !slides.containsKey(sq))
                            _piece(piece),
                          if (castle)
                            ColoredBox(
                              color: const Color(0xff0284c7),
                              child: Text(
                                sq[0] == 'g' ? 'O-O' : 'O-O-O',
                                style: const TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            )
                          else if (legal && piece == null)
                            const DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Color(0xccd4af37),
                                boxShadow: [
                                  BoxShadow(
                                    color: Color(0x99d4af37),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                              child: SizedBox.square(dimension: 10),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
            for (final entry in slides.entries)
              if (game.get(entry.key) != null)
                Positioned(
                  left: 0,
                  top: 0,
                  width: size,
                  height: size,
                  child: IgnorePointer(
                    child: RepaintBoundary(
                      child: TweenAnimationBuilder<Offset>(
                        key: ValueKey('$sequence-${entry.key}-$size'),
                        tween: Tween(
                          begin: position(entry.value),
                          end: position(entry.key),
                        ),
                        curve: Curves.easeInOut,
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : moveDuration,
                        builder: (_, offset, child) =>
                            Transform.translate(offset: offset, child: child),
                        child: RepaintBoundary(
                          child: _piece(game.get(entry.key)!),
                        ),
                      ),
                    ),
                  ),
                ),
            if (suggestion != null)
              IgnorePointer(
                child: Semantics(
                  label:
                      'Suggested move from ${suggestion.from} to ${suggestion.to}',
                  child: CustomPaint(
                    painter: _HintPainter(
                      position(suggestion.from),
                      position(suggestion.to),
                      size,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _HintPainter extends CustomPainter {
  final Offset start;
  final Offset end;
  final double side;
  const _HintPainter(this.start, this.end, this.side);

  @override
  void paint(Canvas canvas, Size size) {
    const green = Color(0xff66ffac);
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = side * .07;
    for (final square in [start, end]) {
      final rect = (square & Size.square(side)).deflate(side * .04);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(side * .09)),
        border..color = square == start ? const Color(0xff63d9ff) : green,
      );
    }
    final delta = end - start;
    final length = delta.distance / side;
    canvas.save();
    canvas.translate(start.dx + side / 2, start.dy + side / 2);
    canvas.rotate(delta.direction);
    canvas.scale(side);
    final arrow = Path()
      ..moveTo(.25, -.07)
      ..lineTo(length - .46, -.07)
      ..lineTo(length - .46, -.21)
      ..lineTo(length - .12, 0)
      ..lineTo(length - .46, .21)
      ..lineTo(length - .46, .07)
      ..lineTo(.25, .07)
      ..close();
    canvas.drawPath(arrow, Paint()..color = green);
    canvas.drawPath(
      arrow,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .03
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xff073829),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HintPainter old) =>
      start != old.start || end != old.end || side != old.side;
}

class CaptureStrip extends StatelessWidget {
  const CaptureStrip({super.key, required this.white, required this.history});
  final bool white;
  final List<ch.State> history;
  @override
  Widget build(BuildContext context) {
    final lost = history
        .map((s) => s.move)
        .where(
          (m) =>
              m.captured != null &&
              m.color == (white ? ch.Color.BLACK : ch.Color.WHITE),
        )
        .toList();
    final accent = white ? const Color(0xffcbd5e1) : const Color(0xffd4af37);
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 440, minHeight: 42),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: Color(white ? 0xff14171d : 0xff1a1812),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accent.withValues(alpha: .6)),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            '${white ? "WHITE" : "BLACK"} LOST (${lost.length})  ',
            style: TextStyle(
              color: accent,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
          for (final move in lost)
            SizedBox.square(
              dimension: 26,
              child: ChessPiece3D(isWhite: white, type: move.captured!.name),
            ),
        ],
      ),
    );
  }
}
