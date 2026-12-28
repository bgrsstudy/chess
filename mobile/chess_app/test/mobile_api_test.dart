import 'dart:convert';
import 'dart:async';
import 'package:chess_app/arena.dart';
import 'package:chess_app/position_coach.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('Automatic analysis ignores rebuilds and late replies', (
    tester,
  ) async {
    final first = Completer<http.Response>();
    final positions = <String>[];
    final client = MockClient((request) async {
      positions.add(jsonDecode(request.body)['fen'] as String);
      return positions.length == 1 ? first.future : http.Response('', 403);
    });
    Future<void> show(String fen) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PositionCoach(
            token: 'owner',
            fen: fen,
            roomCode: 'room',
            client: client,
            autoAnalyze: true,
          ),
        ),
      ),
    );
    await show('start');
    await show('start');
    await show('next');
    await tester.pumpAndSettle();
    expect(positions, ['start', 'next']);
    first.complete(http.Response('', 401));
    await tester.pumpAndSettle();
    expect(find.textContaining('verified owner'), findsOneWidget);
    expect(find.textContaining('Sign in again'), findsNothing);
  });

  testWidgets('Coach sends the selected lesson and question with the session', (
    tester,
  ) async {
    late http.Request sent;
    final client = MockClient((request) async {
      sent = request;
      return http.Response(
        '{"fen":"board","explanation":"Develop a knight."}',
        200,
      );
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PositionCoach(
            token: 'test',
            fen: 'board',
            move: '1. e4',
            client: client,
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'What next?');
    await tester.tap(find.text('Ask coach'));
    await tester.pumpAndSettle();
    expect(sent.url.path, '/api/games/practice/ai/explain');
    expect(sent.headers['Authorization'], 'Bearer test');
    expect(jsonDecode(sent.body), {
      'mode': 2,
      'fen': 'board',
      'question': 'This is the position after 1. e4. What next?',
    });
    expect(find.text('Develop a knight.'), findsOneWidget);
  });

  testWidgets('Computer analysis respects owner-only denial', (tester) async {
    late http.Request sent;
    final client = MockClient((request) async {
      sent = request;
      return http.Response('', 403);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PositionCoach(
            token: 'test',
            fen: 'board',
            computer: true,
            client: client,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Analyze Position (Stockfish)'));
    await tester.pumpAndSettle();
    expect(sent.url.path, '/api/games/computer/ai/analyze');
    expect(jsonDecode(sent.body)['mode'], 1);
    expect(find.textContaining('AI assistance is restricted'), findsOneWidget);
  });

  testWidgets('Online coach uses the actual human game and mode', (
    tester,
  ) async {
    late http.Request sent;
    final client = MockClient((request) async {
      sent = request;
      return http.Response(
        '{"fen":"board","explanation":"Develop a knight."}',
        200,
      );
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PositionCoach(
            token: 'test',
            fen: 'board',
            roomCode: 'ABCD1234',
            client: client,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ask coach'));
    await tester.pumpAndSettle();
    expect(sent.url.path, '/api/games/ABCD1234/ai/explain');
    expect(jsonDecode(sent.body)['mode'], 0);
    expect(find.text('Develop a knight.'), findsOneWidget);
  });

  testWidgets('Changing positions discards pending answers', (tester) async {
    final response = Completer<http.Response>();
    final client = MockClient((_) => response.future);
    Widget coach(String fen) => MaterialApp(
      home: Scaffold(
        body: PositionCoach(token: 'test', fen: fen, client: client),
      ),
    );
    await tester.pumpWidget(coach('before'));
    await tester.tap(find.text('Ask coach'));
    await tester.pump();
    await tester.pumpWidget(coach('after'));
    response.complete(
      http.Response('{"fen":"before","explanation":"Old answer"}', 200),
    );
    await tester.pumpAndSettle();
    expect(find.text('Old answer'), findsNothing);
  });

  testWidgets('Owner adds an entry via API and refreshes counts', (
    tester,
  ) async {
    http.Request? saved;
    final client = MockClient((request) async {
      if (request.method == 'PUT') {
        saved = request;
        return http.Response('', 200);
      }
      return http.Response(
        jsonEncode({
          'coins': 200,
          'grace': 60,
          'categories': [
            if (saved != null)
              {
                'stake': 50,
                'prize': 90,
                'waiting': 1,
                'playing': 0,
                'enabled': true,
              },
          ],
          'monitor': {
            'online': 1,
            'active': 0,
            'disconnected': 0,
            'completed': 2,
            'successPercent': 75,
            'latencyMs': 22,
            'events': [],
          },
        }),
        200,
      );
    });
    await tester.pumpWidget(
      MaterialApp(home: ArenaLobby('owner', client: client)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manage coin games'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add category'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '50');
    await tester.enterText(find.byType(TextFormField).last, '101');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(saved, isNull);
    await tester.enterText(find.byType(TextFormField).last, '90');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(saved!.url.path, '/api/arena');
    expect(saved!.headers['Authorization'], 'Bearer owner');
    expect(jsonDecode(saved!.body), {
      'stake': 50,
      'prize': 90,
      'enabled': true,
    });
    expect(find.text('Entry 50'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
