// Run with flutter run --release -t tool/stockfish_smoke.dart on a test device.
import 'package:chess/chess.dart';
import 'package:chess_app/stockfish_coach.dart';
import 'package:flutter/material.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final coach = StockfishCoach();
  try {
    final first = Chess()..move('e4');
    final reply = await coach.play(first.fen, ['e4']);
    if (reply == null || !first.move(reply.san)) {
      throw StateError('No legal response');
    }
    final mate = Chess()
      ..move('f3')
      ..move('e5')
      ..move('g4');
    final result = await coach.play(mate.fen, ['f3', 'e5', 'g4']);
    if (result?.san != 'Qh4#') throw StateError('Missed mate in one');
    debugPrint('ENGINE_PASS ${reply.san} ${result!.explanation}');
  } catch (error) {
    debugPrint('ENGINE_FAIL $error');
  } finally {
    coach.dispose();
  }
}
