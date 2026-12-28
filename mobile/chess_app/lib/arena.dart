import 'club_style.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'config.dart';
import 'arena_admin.dart';

class ArenaLobby extends StatefulWidget {
  final String token;
  final http.Client? client;
  final int initialMinutes;
  const ArenaLobby(
    this.token, {
    super.key,
    this.client,
    this.initialMinutes = 5,
  });
  @override
  State<ArenaLobby> createState() => _ArenaLobbyState();
}

class _ArenaLobbyState extends State<ArenaLobby> {
  Map? data;
  Timer? timer;
  late int minutes = widget.initialMinutes;
  final _pager = PageController(viewportFraction: .84);
  String? error;
  bool legacy = false;
  bool loading = false;
  bool saving = false;
  int revision = 0;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void dispose() {
    timer?.cancel();
    _pager.dispose();
    super.dispose();
  }

  Future<void> save(Map<String, dynamic> input) async {
    if (saving || !mounted) return;
    if (data?['monitor'] == null) return;
    timer?.cancel();
    revision++;
    setState(() {
      saving = true;
      loading = false;
    });
    var message = 'Unable to save. Check your connection.';
    try {
      final response = await (widget.client?.put ?? http.put)(
        Uri.parse('$apiBase/api/arena'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${widget.token}',
        },
        body: jsonEncode(input),
      ).timeout(const Duration(seconds: 30));
      message = switch (response.statusCode) {
        200 => 'Category saved.',
        401 => 'Sign in again.',
        403 => 'Owner access required.',
        _ => 'Category could not be saved (HTTP ${response.statusCode}).',
      };
    } catch (_) {
      message = 'Save could not be confirmed. Check the refreshed list.';
    }
    if (!mounted) return;
    setState(() => saving = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
    await refresh();
  }

  Future<void> refresh() async {
    if (loading || saving || !mounted) return;
    final request = ++revision;
    timer?.cancel();
    setState(() {
      loading = true;
      error = null;
    });
    Future<http.Response> get(String path) => (widget.client?.get ?? http.get)(
      Uri.parse('$apiBase/api/$path'),
      headers: {'Authorization': 'Bearer ${widget.token}'},
    ).timeout(const Duration(seconds: 30));

    try {
      var response = await get('arena');
      if (!mounted || revision != request) return;
      final classic = response.statusCode == 404;
      // Older deployments expose the profile and free SignalR queue only.
      if (classic) response = await get('profile');
      if (!mounted || revision != request) return;
      switch (response.statusCode) {
        case 200:
          final next = jsonDecode(response.body);
          if (next is! Map ||
              next['coins'] is! int ||
              (!classic && next['categories'] is! List)) {
            throw const FormatException();
          }
          data = next;
          legacy = classic;
          if (!classic) {
            timer = Timer(const Duration(seconds: 5), refresh);
          }
        case 401:
          error = 'Your session expired. Sign in again to play.';
        case 403:
          error = 'This account cannot access multiplayer.';
        default:
          error = 'Chess server unavailable (HTTP ${response.statusCode}).';
      }
    } on TimeoutException {
      if (revision != request) return;
      error = 'The chess server took too long to respond.';
    } on FormatException {
      if (revision != request) return;
      error = 'The chess server returned an unexpected response.';
    } catch (_) {
      if (revision != request) return;
      error = 'Could not reach the chess server. Check your connection.';
    } finally {
      if (mounted && revision == request) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lobby = data;
    return Scaffold(
      appBar: AppBar(title: const Text('Live chess')),
      body: Wood(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              if (error != null) ...[
                Text(error!),
                OutlinedButton(onPressed: refresh, child: const Text('Retry')),
              ],
              if (loading && lobby == null) const LinearProgressIndicator(),
              if (legacy && lobby != null && error == null) ...[
                Text(
                  '${lobby["coins"]} coins',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 20),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.people_alt_outlined),
                    title: const Text('FREE · Classic Chess'),
                    subtitle: const Text('Human opponent · No entry fee'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: loading
                        ? null
                        : () => Navigator.pop(context, 'classic-free'),
                  ),
                ),
                const Text(
                  'Coin games and timed matches require a server update.',
                ),
                TextButton(
                  onPressed: loading ? null : refresh,
                  child: const Text('Refresh lobby'),
                ),
              ],
              if (!legacy && lobby != null && error == null) ...[
                Text(
                  '${lobby["coins"]} coins',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                if (saving) const LinearProgressIndicator(),
                if (lobby['monitor'] is Map)
                  AbsorbPointer(
                    absorbing: saving,
                    child: ArenaAdmin(
                      monitor: lobby['monitor'],
                      categories: lobby['categories'],
                      save: save,
                    ),
                  ),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final e in const {
                      1: 'Bullet',
                      5: 'Blitz',
                      10: 'Classic',
                      15: 'Rapid',
                      30: 'Classical',
                    }.entries)
                      ChoiceChip(
                        label: Text('${e.value} · ${e.key}m'),
                        selected: minutes == e.key,
                        onSelected: (_) => setState(() => minutes = e.key),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                _arenas(lobby),
                Text(
                  'Entry reserved on search. Draws and cancellations refund entry. Clocks keep running. Disconnects for ${lobby["grace"]}s forfeit the game.',
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _arenas(Map lobby) {
    final rooms = (lobby['categories'] as List)
        .where((c) => c['enabled'] == true)
        .toList();
    if (rooms.isEmpty) return const Text('No arenas open');
    return SizedBox(
      height: 410,
      child: PageView.builder(
        controller: _pager,
        itemCount: rooms.length,
        itemBuilder: (context, i) {
          final c = rooms[i];
          final fee = c['stake'] as int;
          final canPlay = fee <= lobby['coins'];
          return Container(
            margin: const EdgeInsets.fromLTRB(6, 8, 6, 18),
            padding: const EdgeInsets.all(12),
            decoration: enamel(
              [
                maple,
                const Color(0xff274682),
                const Color(0xffa44919),
                const Color(0xff6b3183),
                const Color(0xff126158),
              ][i % 5],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                const ArenaCrest(height: 86),
                FittedBox(
                  child: titleGold(arenaTitle(fee), size: 31, color: gold),
                ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: enamel(ink),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: titleGold('Prize  ${c["prize"]}  🪙', size: 23),
                  ),
                ),
                FittedBox(
                  child: titleGold(
                    '${c["waiting"]} waiting   •   ${c["playing"]} playing',
                    size: 14,
                  ),
                ),
                titleGold('$minutes min', size: 14, color: gold),
                plaque(
                  canPlay
                      ? fee == 0
                            ? 'Play free'
                            : '$fee coins'
                      : 'Need $fee coins',
                  canPlay
                      ? () => Navigator.pop(context, 'random:$fee:$minutes')
                      : null,
                ),
                FittedBox(child: Text('‹    ${i + 1} / ${rooms.length}    ›')),
              ],
            ),
          );
        },
      ),
    );
  }
}
