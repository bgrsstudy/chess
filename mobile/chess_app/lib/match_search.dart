import 'package:signalr_netcore/signalr_client.dart';

const searchingOpponent = 'Searching for an opponent...';
const maxArenaPingMs = 800;
const slowArenaConnection = 'Connection too slow. Check your network and retry.';

// The first Sync can include server startup. Only repeat the lookup, never Search.
Future<(String?, int)> syncArena(
  Future<(String?, int)> Function() measure,
) async {
  final first = await measure();
  if (first.$1 != null || first.$2 <= maxArenaPingMs) return first;
  return measure();
}

Future<void> findFreeMatch(
  Future<Object?> Function(String, {List<Object>? args}) invoke,
) async {
  try {
    await invoke('FindRandomMatch');
  } catch (error) {
    // Older servers require a single zero stake. Never resubmit an accepted search.
    final message = error.toString().toLowerCase();
    if (!message.contains('binding arguments') &&
        !message.contains('provides 0 argument')) {
      rethrow;
    }
    await invoke('FindRandomMatch', args: [0]);
  }
}

String searchFailure(HubConnectionState? state, Object? error) {
  if (state == HubConnectionState.Reconnecting) return 'Reconnecting...';
  if (state != HubConnectionState.Connected) return 'Offline';
  final message = error.toString();
  if (message.contains('Already playing or queued.')) return searchingOpponent;
  for (final reason in const [
    'Insufficient coins.',
    'Category unavailable.',
    'Please wait before searching again.',
    'Unsupported clock or high latency.',
    'Active account required.',
    'Reconnect expired.',
  ]) {
    if (message.contains(reason)) return reason;
  }
  return 'Could not find a match. Please try again.';
}
