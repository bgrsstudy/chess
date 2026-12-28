import 'package:chess_app/match_search.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signalr_netcore/signalr_client.dart';

void main() {
  test('slow startup uses a fresh measurement for the arena', () async {
    final replies = [(null, 1050), (null, 120)];
    expect(await syncArena(() async => replies.removeAt(0)), (null, 120));
  });

  test('a second slow response stays above the server limit', () async {
    final replies = [(null, 900), (null, 801)];
    expect(await syncArena(() async => replies.removeAt(0)), (null, 801));
  });

  test('accepts 800 ms and preserves queued or assigned seats', () async {
    for (final result in [(null, 800), ('', 900), ('room', 950)]) {
      final replies = [result];
      expect(await syncArena(() async => replies.removeAt(0)), result);
    }
  });

  test('free queue sends no arguments to the current hub', () async {
    await findFreeMatch((method, {args}) async {
      expect(method, 'FindRandomMatch');
      expect(args, isNull);
      return true;
    });
  });

  test('legacy free queue receives only zero after a binding error', () async {
    final calls = <List<Object>?>[];
    await findFreeMatch((method, {args}) async {
      calls.add(args);
      if (args == null) throw Exception('Failed binding arguments.');
      return true;
    });
    expect(calls, [
      null,
      [0],
    ]);
  });

  test('duplicate search keeps the waiting screen without resubmitting', () async {
    var calls = 0;
    final error = Exception('Already playing or queued.');
    await expectLater(
      findFreeMatch((method, {args}) async {
        calls++;
        throw error;
      }),
      throwsA(same(error)),
    );
    expect(calls, 1);
    expect(
      searchFailure(HubConnectionState.Connected, error),
      'Searching for an opponent...',
    );
    expect(
      searchFailure(HubConnectionState.Reconnecting, error),
      'Reconnecting...',
    );
    expect(searchFailure(HubConnectionState.Disconnected, error), 'Offline');
  });
}
