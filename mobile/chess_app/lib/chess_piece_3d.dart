import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

class ChessPiece3D extends StatelessWidget {
  final bool isWhite;
  final String type;
  const ChessPiece3D({super.key, required this.isWhite, required this.type});

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/pieces/${isWhite ? "w" : "b"}$type.svg',
    fit: BoxFit.contain,
    semanticsLabel:
        '${isWhite ? "White" : "Black"} ${const {"k": "king", "q": "queen", "r": "rook", "n": "knight", "b": "bishop", "p": "pawn"}[type]}',
  );
}
