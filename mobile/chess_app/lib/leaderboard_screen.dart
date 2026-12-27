import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'config.dart';

class PlayerListScreen extends StatefulWidget {
  final String? token;
  const PlayerListScreen({super.key, this.token});
  @override
  State<PlayerListScreen> createState() => _PlayerListScreenState();
}

class _PlayerListScreenState extends State<PlayerListScreen> {
  bool get history => widget.token != null;
  late Future<List<dynamic>> rows = _load();

  Future<List<dynamic>> _load() async {
    final response = await http
        .get(
          Uri.parse('$apiBase/api/${history ? "player/games" : "leaderboard"}'),
          headers: history ? {'Authorization': 'Bearer ${widget.token}'} : null,
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) throw Exception('Unavailable');
    return jsonDecode(response.body) as List;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(history ? 'Recent games' : 'World leaderboard'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() => rows = _load()),
          ),
        ],
      ),
      body: FutureBuilder<List<dynamic>>(
        future: rows,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: OutlinedButton(
                onPressed: () => setState(() => rows = _load()),
                child: const Text('Could not load. Retry'),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snapshot.data!;
          if (data.isEmpty) {
            return Center(
              child: Text(
                history
                    ? 'No games yet. Play a friend or finish an AI game.'
                    : 'No ranked players yet.',
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: data.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final row = data[index];
              if (!history) {
                return ListTile(
                  leading: CircleAvatar(child: Text('${index + 1}')),
                  title: Text(row['displayName']),
                  subtitle: Text(
                    '${row["rankTier"]}  /  ${row["gamesPlayed"]} games',
                  ),
                  trailing: Text('${row["gamesWon"]} wins'),
                );
              }
              final active =
                  row['online'] &&
                  ['Waiting', 'InProgress'].contains(row['gameStatus']);
              final status = row['gameStatus'] == 'InProgress'
                  ? '${row["turn"]} to move'
                  : row['gameStatus'];
              final name = row['online']
                  ? 'Room ${row["code"]}'
                  : 'Practice  /  ${row["code"].split("-")[1]}';
              final moves = (row['moveHistory'] as String).replaceAll(',', ' ');
              return ListTile(
                leading: Icon(
                  active ? Icons.play_circle : Icons.history,
                  color: const Color(0xFFD4AF37),
                ),
                title: Text(name),
                subtitle: Text('${row["color"]}  /  $status'),
                trailing: active
                    ? const Text('Resume')
                    : const Icon(Icons.chevron_right),
                onTap: () {
                  if (active) {
                    Navigator.pop(context, row['code']);
                  } else {
                    showDialog<void>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: Text(name),
                        content: SingleChildScrollView(
                          child: SelectableText(moves.isEmpty ? status : moves),
                        ),
                      ),
                    );
                  }
                },
              );
            },
          );
        },
      ),
    );
  }
}
