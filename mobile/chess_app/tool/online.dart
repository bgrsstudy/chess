import 'package:flutter_test/flutter_test.dart';
import 'dart:async';
import 'dart:io';
import 'package:chess/chess.dart';
import 'package:signalr_netcore/signalr_client.dart';

void main() {
  test('Mobile peer', () async {
    final env = Platform.environment;
    final client = HubConnectionBuilder()
        .withUrl(
          '${env['TEST_API']}/hubs/game',
          options: HttpConnectionOptions(
            accessTokenFactory: () async => env['TEST_TOKEN']!,
          ),
        )
        .build();
    final room = Completer<String>();
    final first = Completer<Map>();
    final end = Completer<Map>();
    client.on('MatchFound', (args) => room.complete(args!.first as String));
    client.on('GameState', (args) {
      final state = args!.first as Map;
      if (state['version'] == 2) first.complete(state);
      if (state['version'] == 4) end.complete(state);
    });
    try {
      await client.start();
      await client.invoke('FindRandomMatch');
      final code = await room.future;
      final join = await client.invoke('EnterGame', args: [code, 'w']) as Map;
      if (join['assignedColor'] != 'b') throw StateError('Wrong color');
      stdout.writeln('MOBILE_READY');
      final state = await first.future;
      final game = Chess.fromFEN(state['boardFen']);
      final move = game
          .moves({'square': 'e7', 'verbose': true})
          .firstWhere((m) => m['to'] == 'e5');
      await client.invoke('Play', args: [code, 'b', move['san'] as String, 2]);
      if ((await end.future)['gameStatus'] != 'Black wins') {
        throw StateError('Wrong result');
      }
    } finally {
      await client.stop();
    }
  });
}
