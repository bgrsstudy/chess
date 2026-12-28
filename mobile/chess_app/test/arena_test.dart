import 'package:chess_app/arena.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('Classic server verifies profile and opens only the free queue', (
    tester,
  ) async {
    final paths = <String>[];
    final client = MockClient((request) async {
      expect(request.headers['Authorization'], 'Bearer session');
      paths.add(request.url.path);
      return request.url.path == '/api/arena'
          ? http.Response('', 404)
          : http.Response('{"coins":1500}', 200);
    });
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              selected = await Navigator.push<String>(
                context,
                MaterialPageRoute(
                  builder: (_) => ArenaLobby('session', client: client),
                ),
              );
            },
            child: const Text('Classic Chess'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Classic Chess'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 15));
    expect(paths, ['/api/arena', '/api/profile']);
    expect(find.text('1500 coins'), findsOneWidget);
    await tester.tap(find.text('FREE · Classic Chess'));
    await tester.pumpAndSettle();
    expect(selected, 'classic-free');
  });

  testWidgets('Expired session does not enable play or loop', (tester) async {
    int calls = 0;
    final client = MockClient((request) async {
      calls++;
      return http.Response('', 401);
    });
    await tester.pumpWidget(
      MaterialApp(home: ArenaLobby('session', client: client)),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 15));
    expect(calls, 1);
    expect(find.textContaining('Sign in again'), findsOneWidget);
    expect(find.byType(ListTile), findsNothing);
  });

  testWidgets('Retry recovers timed categories without switching queues', (
    tester,
  ) async {
    int calls = 0;
    final client = MockClient((request) async {
      expect(request.url.path, '/api/arena');
      if (++calls == 1) return http.Response('', 503);
      return http.Response(
        '{"coins":200,"grace":60,"categories":[{"stake":100,"enabled":true,"prize":200,"waiting":1,"playing":2}]}',
        200,
      );
    });
    await tester.pumpWidget(
      MaterialApp(home: ArenaLobby('session', client: client)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('503'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('100 coins'), findsOneWidget);
    expect(find.textContaining('Blitz'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
