import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'config.dart';
import 'match_board.dart';

// The server verifies the owner independently of the room and mode.
class PositionCoach extends StatefulWidget {
  final String token;
  final String fen;
  final bool autoAnalyze;
  final bool computer;
  final String? roomCode;
  final String? move;
  final VoidCallback? onInteract;
  final ValueChanged<MoveHint?>? onHint;
  final http.Client? client;

  const PositionCoach({
    super.key,
    required this.token,
    required this.fen,
    this.autoAnalyze = false,
    this.computer = false,
    this.roomCode,
    this.move,
    this.onInteract,
    this.onHint,
    this.client,
  });

  @override
  State<PositionCoach> createState() => _PositionCoachState();
}

class _PositionCoachState extends State<PositionCoach> {
  final question = TextEditingController();
  late bool autoAnalyze = widget.autoAnalyze;
  String? busy;
  String? answer;
  String? error;
  int generation = 0;

  @override
  void initState() {
    super.initState();
    scheduleAnalysis();
  }

  void scheduleAnalysis() {
    if (!autoAnalyze) return;
    final scheduled = generation;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && scheduled == generation) {
        unawaited(request('analyze', automatic: true));
      }
    });
  }

  @override
  void didUpdateWidget(PositionCoach oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.autoAnalyze != oldWidget.autoAnalyze) {
      autoAnalyze = widget.autoAnalyze;
    }
    if (widget.fen != oldWidget.fen ||
        widget.token != oldWidget.token ||
        widget.roomCode != oldWidget.roomCode ||
        widget.autoAnalyze != oldWidget.autoAnalyze ||
        widget.computer != oldWidget.computer ||
        widget.move != oldWidget.move) {
      generation++;
      busy = answer = error = null;
      question.clear();
      scheduleAnalysis();
    }
  }

  @override
  void dispose() {
    question.dispose();
    super.dispose();
  }

  Future<void> request(String action, {bool automatic = false}) async {
    if (busy != null) return;
    if (!automatic) widget.onInteract?.call();
    final id = ++generation;
    final explain = action == 'explain';
    final move = widget.move;
    final room = widget.roomCode ?? (widget.computer ? 'computer' : 'practice');
    final prompt = question.text.trim();
    setState(() {
      busy = action;
      error = answer = null;
    });
    String? result;
    MoveHint? hint;
    if (!explain) widget.onHint?.call(null);
    String? failure;
    try {
      final response = await (widget.client?.post ?? http.post)(
        Uri.parse('$apiBase/api/games/${Uri.encodeComponent(room)}/ai/$action'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${widget.token}',
        },
        body: jsonEncode({
          'fen': widget.fen,
          'mode': widget.roomCode != null
              ? 0
              : widget.computer
              ? 1
              : 2,
          if (explain)
            'question': [
              if (move != null) 'This is the position after $move.',
              prompt.isNotEmpty
                  ? prompt
                  : 'Explain the position and the best next plan for a beginner.',
            ].join(' '),
        }),
      ).timeout(const Duration(seconds: 60));
      switch (response.statusCode) {
        case 200:
          final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
          if (body['fen'] != widget.fen) throw const FormatException();
          if (explain) {
            final value = (body['explanation'] as String).trim();
            if (value.isEmpty ||
                value.startsWith('Nemotron API error') ||
                value.startsWith('Unable to reach AI API') ||
                value == 'No explanation returned.') {
              failure = 'The coach is unavailable. Try again later.';
            } else {
              result = value;
            }
          } else {
            hint = MoveHint.parse(widget.fen, body['bestMove'] as String);
            if (hint == null) {
              failure = 'No legal suggestion for this position.';
              break;
            }
            final alternatives = (body['alternativeMoves'] as List? ?? []).join(
              ', ',
            );
            result = [
              'Best move  ${body["bestMove"]}   ·   Eval  ${body["evaluation"]}',
              if (alternatives.isNotEmpty) 'Alternatives  $alternatives',
              body['tacticalSummary'] as String,
            ].join('\n');
          }
        case 401:
          failure = 'Sign in again to use the coach.';
        case 403:
          failure = 'AI assistance is restricted to the verified owner.';
        case 429:
          failure = 'Please wait before asking again.';
        default:
          failure = 'The coach is unavailable (HTTP ${response.statusCode}).';
      }
    } on TimeoutException {
      failure = 'The coach timed out. Please retry.';
    } catch (_) {
      failure = 'Could not load analysis. Please retry.';
    }
    if (!mounted || id != generation) return;
    if (hint != null && failure == null) widget.onHint?.call(hint);
    setState(() {
      busy = null;
      answer = result;
      error = failure;
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: question,
        onTap: widget.onInteract,
        maxLength: 500,
        minLines: 1,
        maxLines: 3,
        decoration: const InputDecoration(
          labelText: 'Ask about this position',
          counterText: '',
        ),
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FilledButton.icon(
            onPressed: busy == null ? () => request('explain') : null,
            icon: const Icon(Icons.auto_awesome_outlined),
            label: const Text('Ask coach'),
          ),
          OutlinedButton(
            onPressed: busy == null ? () => request('analyze') : null,
            child: const Text('Analyze Position (Stockfish)'),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Checkbox(
                value: autoAnalyze,
                activeColor: const Color(0xFFD4AF37),
                checkColor: const Color(0xFF121212),
                onChanged: (value) {
                  final enabled = value ?? false;
                  setState(() => autoAnalyze = enabled);
                  if (enabled && busy == null) {
                    unawaited(request('analyze', automatic: true));
                  }
                },
              ),
              const Text(
                'Auto-analyze after every move',
                style: TextStyle(fontSize: 12, color: Color(0xFFC8C8C0)),
              ),
            ],
          ),
        ],
      ),
      if (busy != null) const LinearProgressIndicator(),
      if (answer != null || error != null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: SelectableText(
            answer ?? error!,
            style: TextStyle(
              height: 1.45,
              color: error == null ? Colors.white : Colors.amber,
            ),
          ),
        ),
    ],
  );
}
