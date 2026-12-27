import 'package:chess_app/main.dart';
import 'package:chess_app/match_board.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> play(WidgetTester tester, List<String> squares) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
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
        sound: false,
      ),
    ),
  );
  for (final square in squares) {
    await tester.tap(find.byKey(ValueKey(square)));
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('King then rook castles and moves both pieces', (tester) async {
    await play(tester, 'e2 e4 e7 e5 g1 f3 b8 c6 f1 c4 f8 c5 e1'.split(' '));
    expect(find.text('O-O'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('h1')));
    await tester.pump();
    final board = tester.widget<MatchBoard>(find.byType(MatchBoard));
    expect(board.slides, {'g1': 'e1', 'f1': 'h1'});
    expect(board.game.get('g1')?.type.name, 'k');
    expect(board.game.get('f1')?.type.name, 'r');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(board.game.get('h1')?.type.name, 'r');
  });

  testWidgets('Promotion presents four choices and accepts a knight', (
    tester,
  ) async {
    await play(
      tester,
      'a2 a4 h7 h5 a4 a5 h5 h4 a5 a6 h4 h3 a6 b7 h3 g2 b7 a8'.split(' '),
    );
    for (final name in ['Queen', 'Rook', 'Bishop', 'Knight']) {
      expect(find.byTooltip(name), findsOneWidget);
    }
    await tester.tap(find.byTooltip('Knight'));
    await tester.pumpAndSettle();
    final board = tester.widget<MatchBoard>(find.byType(MatchBoard));
    expect(board.game.get('a8')?.type.name, 'n');
    expect(find.textContaining('bxa8=N'), findsOneWidget);
  });
}
