import 'match_board.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart' show SystemSound, SystemSoundType;
import 'ai.dart';
import 'package:flutter/foundation.dart' show compute;
import 'config.dart';
import 'dart:math';
import 'package:signalr_netcore/signalr_client.dart';
import 'dart:convert';
import 'package:chess/chess.dart' as ch;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'chess_lobby_screen.dart';
import 'chess_piece_3d.dart';

void main() {
  runApp(const ChessApp());
}

class AuthUser {
  final String id;
  final String email;
  final String displayName;
  final bool isOwner;

  const AuthUser({
    required this.id,
    required this.email,
    required this.displayName,
    required this.isOwner,
  });

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    final role = json['role'];
    final isOwner = role == 1 || role == 'Owner';
    return AuthUser(
      id: json['id']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      displayName: json['displayName']?.toString() ?? 'Player',
      isOwner: isOwner,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'displayName': displayName,
    'role': isOwner ? 'Owner' : 'Player',
  };
}

class ChessApp extends StatelessWidget {
  const ChessApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Chess Master',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF0B1437),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFFFB82E),
          onPrimary: Color(0xFF0A1128),
          secondary: Color(0xFF3B82F6),
          surface: Color(0xFF13224F),
          onSurface: Color(0xFFF8FAFC),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0F1B44),
          foregroundColor: Color(0xFFF8FAFC),
          elevation: 2,
          centerTitle: true,
        ),
        cardTheme: CardThemeData(
          color: const Color(0xFF13224F),
          elevation: 6,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0x663B82F6), width: 1.2),
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFFFB82E),
            foregroundColor: const Color(0xFF0A1128),
            elevation: 4,
            textStyle: const TextStyle(fontWeight: FontWeight.w800),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF0E1838),
          labelStyle: const TextStyle(color: Color(0xFFCBD5E1)),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0x663B82F6)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0x443B82F6)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFFFB82E), width: 1.6),
          ),
        ),
      ),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  static const _tokenKey = 'chess_access_token';
  static const _userKey = 'chess_auth_user';

  AuthUser? _user;
  String? _token;
  bool _restoring = true;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString(_tokenKey);
      final userJson = prefs.getString(_userKey);
      if (token != null && userJson != null) {
        final user = AuthUser.fromJson(
          jsonDecode(userJson) as Map<String, dynamic>,
        );
        if (mounted) {
          setState(() {
            _token = token;
            _user = user;
          });
        }
      }
    } catch (_) {
      // ignore storage errors
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<void> _onAuthenticated(AuthUser user, String token) async {
    setState(() {
      _user = user;
      _token = token;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
    await prefs.setString(_userKey, jsonEncode(user.toJson()));
  }

  Future<void> _onLogout() async {
    setState(() {
      _user = null;
      _token = null;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_userKey);
  }

  @override
  Widget build(BuildContext context) {
    if (_restoring) {
      return const Scaffold(
        backgroundColor: Color(0xFF121212),
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFFD4AF37)),
        ),
      );
    }
    if (_user == null || _token == null) {
      return LoginScreen(onAuthenticated: _onAuthenticated);
    }
    final player = _user!;
    final token = _token!;
    return ChessLobbyScreen(
      displayName: player.displayName,
      token: token,
      isOwner: player.isOwner,
      onLogout: _onLogout,
      onPlay:
          (mode, {required difficulty, required sound, required tilted}) async {
            await Navigator.of(context).push(
              MaterialPageRoute(
                builder: (gameContext) => GameScreen(
                  mode: mode,
                  difficulty: difficulty,
                  sound: sound,
                  tilted: tilted,
                  user: player,
                  token: token,
                  onLogout: () {
                    Navigator.of(
                      gameContext,
                    ).popUntil((route) => route.isFirst);
                    _onLogout();
                  },
                ),
              ),
            );
          },
    );
  }
}

class LoginScreen extends StatefulWidget {
  final void Function(AuthUser user, String token) onAuthenticated;

  const LoginScreen({super.key, required this.onAuthenticated});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  bool _isRegister = false;
  bool _loading = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final path = _isRegister ? '/api/auth/register' : '/api/auth/login';
      final body = _isRegister
          ? {
              'email': _emailCtrl.text.trim(),
              'password': _passCtrl.text,
              'displayName': _nameCtrl.text.trim(),
            }
          : {'email': _emailCtrl.text.trim(), 'password': _passCtrl.text};

      final res = await http.post(
        Uri.parse('$apiBase$path'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );
      if (res.statusCode != 200) {
        String message = 'Auth failed (${res.statusCode})';
        try {
          final errData = jsonDecode(res.body);
          if (errData is Map<String, dynamic> && errData['error'] is String) {
            message = errData['error'] as String;
          } else if (res.statusCode == 401) {
            message = 'Invalid email or password';
          }
        } catch (_) {
          if (res.statusCode == 401) {
            message = 'Invalid email or password';
          }
        }
        setState(() => _error = message);
        return;
      }
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final token = data['token'] as String;
      final user = AuthUser.fromJson(data['user'] as Map<String, dynamic>);
      widget.onAuthenticated(user, token);
    } catch (e) {
      setState(() => _error = 'Network error: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Card(
              color: const Color(0xFF181818),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: Color(0xFF2A2A2A)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      '♔ CHESS',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFD4AF37),
                        letterSpacing: 3,
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (_isRegister) ...[
                      TextField(
                        controller: _nameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Display Name',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _passCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Password',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: const TextStyle(color: Colors.redAccent),
                      ),
                    ],
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFD4AF37),
                          foregroundColor: const Color(0xFF121212),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: _loading ? null : _submit,
                        child: Text(
                          _loading
                              ? 'Please wait...'
                              : (_isRegister ? 'Create Account' : 'Sign In'),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          setState(() => _isRegister = !_isRegister),
                      child: Text(
                        _isRegister
                            ? 'Already have an account? Sign In'
                            : 'Need an account? Register',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class GameScreen extends StatefulWidget {
  final AuthUser user;
  final String token;
  final VoidCallback onLogout;

  final String mode;
  final bool sound;
  final bool tilted;
  final AiLevel difficulty;
  const GameScreen({
    this.difficulty = AiLevel.easy,
    this.mode = 'local',
    this.sound = true,
    this.tilted = true,
    super.key,
    required this.user,
    required this.token,
    required this.onLogout,
  });

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  final ch.Chess _game = ch.Chess();
  String? _selected;
  Set<String> _legalTargets = {};
  String? _aiResult;
  bool _analyzing = false;

  HubConnection? _hub;
  bool get _computer => widget.mode == 'computer';
  bool get _online => !_computer && widget.mode != 'local';
  String _code = '';
  String _status = 'Connecting...';
  String _color = 'w';
  int _version = -1;
  Duration _moveDuration = const Duration(seconds: 1);
  bool _busy = false;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    if (!_online) return;
    _code = widget.mode == 'random' ? '' : widget.mode;
    if (_code == 'create') {
      final random = Random.secure();
      _code = List.generate(
        10,
        (_) => random.nextInt(16).toRadixString(16),
      ).join().toUpperCase();
    }
    _connect();
  }

  @override
  void dispose() {
    _audio?.dispose();
    _hub?.stop();
    super.dispose();
  }

  void _message(String text) {
    if (!mounted) return;
    setState(() {
      _ready = false;
      _status = text;
    });
  }

  Future<void> _connect() async {
    _message('Connecting...');
    final previous = _hub;
    final hub = HubConnectionBuilder()
        .withUrl(
          '$apiBase/hubs/game',
          options: HttpConnectionOptions(
            accessTokenFactory: () async => widget.token,
          ),
        )
        .withAutomaticReconnect()
        .build();
    _hub = hub;
    bool current() => mounted && _hub == hub;
    hub.on('MatchFound', (args) {
      if (!current()) return;
      _code = args!.first as String;
      _enter(hub);
    });
    hub.on('MatchFailed', (_) {
      if (current()) _message('Offline');
    });
    hub.on('GameState', (args) {
      if (current()) _apply(args!.first as Map);
    });
    hub.onreconnecting(({error}) {
      if (current()) _message('Reconnecting...');
    });
    hub.onreconnected(({connectionId}) {
      if (current()) _enter(hub);
    });
    hub.onclose(({error}) {
      if (current()) _message('Offline');
    });
    try {
      await previous?.stop();
      if (!current()) return;
      await hub.start();
      if (current()) await _enter(hub);
    } catch (_) {
      if (current()) _message('Offline');
    }
  }

  Future<void> _enter(HubConnection hub) async {
    try {
      if (_code.isEmpty) {
        _message('Finding opponent...');
        await hub.invoke('FindRandomMatch');
        return;
      }
      final result =
          await hub.invoke('EnterGame', args: [_code, _color]) as Map;
      if (!mounted || hub != _hub) return;
      setState(() => _color = result['assignedColor'] as String);
      _apply(result['state'] as Map);
    } catch (_) {
      if (mounted && hub == _hub) _message('Offline');
    }
  }

  void _apply(Map data) {
    if (!mounted || data['roomCode'] != _code || data['version'] < _version) {
      return;
    }
    setState(() {
      _version = data['version'] as int;
      _moveDuration = Duration(milliseconds: data['moveDurationMs'] as int? ?? 1000);
      _status = data['gameStatus'] as String;
      _ready = _status == 'InProgress';
      _restore(data);
      _selected = null;
      _legalTargets = {};
    });
  }

  Future<void> _submit(String san) async {
    final hub = _hub;
    if (!_ready || _busy || hub == null) return;
    setState(() => _busy = true);
    try {
      final state = await hub.invoke(
        'Play',
        args: [_code, _color, san, _version],
      );
      if (hub == _hub) _apply(state as Map);
    } catch (_) {
      if (mounted && hub == _hub) await _enter(hub);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  final _moves = <String>[];
  Map<String, String> _slides = {};
  int _sequence = 0;
  AudioPlayer? _audio;

  void _animate(ch.Move move, {bool reverse = false}) {
    final from = move.fromAlgebraic;
    final to = move.toAlgebraic;
    final slides = {to: from};
    if (move.piece == ch.PieceType.KING && (move.to - move.from).abs() == 2) {
      final rank = from[1];
      if (to[0] == 'g') {
        slides['f$rank'] = 'h$rank';
      } else {
        slides['d$rank'] = 'a$rank';
      }
    }
    _sequence++;
    _slides = reverse ? slides.map((to, from) => MapEntry(from, to)) : slides;
  }

  Future<void> _sound(ch.Move move) async {
    if (!widget.sound) return;
    try {
      final player = _audio ??= AudioPlayer();
      await player.play(
        AssetSource('move.mp3'),
        volume: move.captured == null ? .7 : 1,
      );
      if (mounted) {
        await player.setPlaybackRate(move.color == ch.Color.WHITE ? 1.45 : .72);
      }
    } catch (_) {
      if (mounted) await SystemSound.play(SystemSoundType.click);
    }
  }

  void _commit(String san) {
    if (!_game.move(san)) return;
    final move = _game.history.last.move;
    setState(() {
      _moves.add(san);
      _animate(move);
      _selected = null;
      _legalTargets = {};
    });
    _sound(move);
    if (_computer && (_game.turn == ch.Color.BLACK || _game.game_over)) {
      _reply();
    }
  }

  // Replay missing plies on reconnect to restore captured pieces and notation.
  // Keep the server position authoritative if SAN dialects differ.
  void _restore(Map data) {
    final incoming = (data['moveHistory'] as String)
        .split(',')
        .where((s) => s.isNotEmpty)
        .toList();
    final fen = data['boardFen'] as String;
    final continued =
        incoming.length >= _moves.length &&
        _moves.asMap().entries.every((e) => incoming[e.key] == e.value);
    final single = continued && incoming.length == _moves.length + 1;
    if (!continued) {
      _game.reset();
      _moves.clear();
    }
    var replayed = true;
    for (final san in incoming.skip(_moves.length)) {
      if (!_game.move(san)) {
        replayed = false;
        break;
      }
    }
    if (!replayed ||
        _game.fen.split(' ').take(3).join(' ') !=
            fen.split(' ').take(3).join(' ')) {
      _game.load(fen);
      _slides = {};
    } else if (single && _game.history.isNotEmpty) {
      final move = _game.history.last.move;
      _animate(move);
      _sound(move);
    } else if (!continued || incoming.length != _moves.length) {
      _slides = {};
    }
    _moves
      ..clear()
      ..addAll(incoming);
  }

  int _searchId = 0;

  Future<void> _reply() async {
    if (_game.game_over) {
      await _savePractice();
      return;
    }
    final id = ++_searchId;
    final fen = _game.fen;
    await Future<void>.delayed(_moveDuration + const Duration(milliseconds: 500));
    if (!mounted || id != _searchId) return;
    final move = await compute(chooseReply, (fen, widget.difficulty));
    if (!mounted || id != _searchId || _game.fen != fen || move == null) return;
    _commit(move);
  }

  Future<void> _savePractice() async {
    if (widget.token.isEmpty) return;
    final random = Random.secure();
    final id = [8, 4, 4, 4, 12]
        .map(
          (n) => List.generate(
            n,
            (_) => random.nextInt(16).toRadixString(16),
          ).join(),
        )
        .join('-');
    try {
      final response = await http
          .post(
            Uri.parse('$apiBase/api/player/games/practice'),
            headers: {
              'Authorization': 'Bearer ${widget.token}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'id': id,
              'moves': _game.getHistory(),
              'difficulty': widget.difficulty.name,
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) throw Exception();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Practice result could not be saved.')),
        );
      }
    }
  }

  Future<void> _onTapSquare(String sq) async {
    if (_busy || _game.game_over || (_computer && _game.turn == ch.Color.BLACK)) {
      return;
    }
    if (_online &&
        (!_ready || (_color == 'w') != (_game.turn == ch.Color.WHITE))) {
      return;
    }
    final start = _selected;
    final piece = _game.get(sq);
    if (start == sq) {
      setState(() {
        _selected = null;
        _legalTargets = {};
      });
      return;
    }

    if (piece != null && piece.color == _game.turn) {
      if (start != null &&
          _game.get(start)?.type == ch.PieceType.KING &&
          piece.type == ch.PieceType.ROOK &&
          sq[1] == start[1] &&
          (sq[0] == 'h' || sq[0] == 'a')) {
        final target = '${sq[0] == "h" ? "g" : "c"}${start[1]}';
        if (_legalTargets.contains(target)) return _onTapSquare(target);
      }
      setState(() {
        _selected = sq;
        _legalTargets = _game
            .generate_moves({'square': sq})
            .map((m) => m.toAlgebraic)
            .toSet();
      });
      return;
    }
    if (start == null || !_legalTargets.contains(sq)) return;
    final options = _game
        .generate_moves({'square': start})
        .where((m) => m.toAlgebraic == sq);
    if (options.isEmpty) return;
    var move = options.first;
    if (move.promotion != null) {
      final fen = _game.fen;
      final choice = await showDialog<String>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Promote pawn'),
          content: Wrap(
            alignment: WrapAlignment.center,
            children: [
              for (final type in ['q', 'r', 'b', 'n'])
                IconButton(
                  tooltip: const {
                    'q': 'Queen',
                    'r': 'Rook',
                    'b': 'Bishop',
                    'n': 'Knight',
                  }[type],
                  iconSize: 44,
                  onPressed: () => Navigator.pop(dialog, type),
                  icon: SizedBox.square(
                    dimension: 44,
                    child: ChessPiece3D(
                      isWhite: move.color == ch.Color.WHITE,
                      type: type,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
      if (!mounted || choice == null || _game.fen != fen || _selected != start) {
        return;
      }
      move = options.firstWhere((m) => m.promotion?.name == choice);
    }
    final san = _game.move_to_san(move);
    if (_online) {
      await _submit(san);
    } else {
      _commit(san);
    }
  }

  Future<void> _analyze() async {
    setState(() {
      _analyzing = true;
      _aiResult = null;
    });
    try {
      final res = await http.post(
        Uri.parse('$apiBase/api/games/mobile-room/ai/analyze'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${widget.token}',
        },
        body: jsonEncode({'mode': 0, 'fen': _game.fen}),
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        setState(() {
          _aiResult =
              'Best Move: ${data['bestMove']}  |  Eval: ${data['evaluation']}\n${data['tacticalSummary']}';
        });
      } else {
        setState(() => _aiResult = 'Denied (${res.statusCode})');
      }
    } catch (e) {
      setState(() => _aiResult = 'Error: $e');
    } finally {
      if (mounted) setState(() => _analyzing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final turnLabel = _online && !_ready
        ? _status
        : _game.in_draw
        ? 'Draw'
        : _game.in_checkmate
        ? 'Checkmate!'
        : _game.in_check
        ? 'CHECK!'
        : (_game.turn == ch.Color.WHITE ? 'White to move' : 'Black to move');

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF181818),
        title: Text(
          _computer
              ? 'Vs AI - ${widget.difficulty.label}'
              : 'Chess - ${widget.user.displayName}',
          style: const TextStyle(color: Color(0xFFD4AF37), fontSize: 16),
        ),
        actions: [
          if (_online && _ready)
            IconButton(
              tooltip: 'Resign',
              icon: const Icon(Icons.flag),
              onPressed: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Resign game?'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Resign'),
                      ),
                    ],
                  ),
                );
                if (mounted && confirmed == true) _submit('resign');
              },
            ),
          if (!_online)
            IconButton(
              tooltip: 'Undo',
              icon: const Icon(Icons.undo),
              onPressed: () {
                setState(() {
                  _searchId++;
                  if (_game.history.isEmpty) return;
                  var last = _game.history.last.move;
                  _game.undo();
                  _moves.removeLast();
                  if (_computer &&
                      _game.turn == ch.Color.BLACK &&
                      _game.history.isNotEmpty) {
                    last = _game.history.last.move;
                    _game.undo();
                    _moves.removeLast();
                  }
                  _animate(last, reverse: true);
                  _selected = null;
                  _legalTargets = {};
                });
              },
            ),
          if (!_online)
            IconButton(
              tooltip: 'Reset',
              icon: const Icon(Icons.refresh),
              onPressed: () {
                setState(() {
                  _searchId++;
                  _game.reset();
                  _slides = {};
                  _moves.clear();
                  _selected = null;
                  _legalTargets = {};
                  _aiResult = null;
                });
              },
            ),
          IconButton(
            tooltip: 'Logout',
            icon: const Icon(Icons.logout),
            onPressed: widget.onLogout,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            if (_online && _code.isNotEmpty)
              SelectableText(
                'Room $_code | ${_color == "w" ? "White" : "Black"}',
              ),
            if (_online && _status == 'Offline')
              TextButton(
                onPressed: _connect,
                child: const Text('Retry connection'),
              ),
            Text(
              turnLabel,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Color(0xFFD4AF37),
              ),
            ),
            CaptureStrip(white: false, history: _game.history),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 1 / 900)
                    ..rotateX(widget.tilted ? -14 * pi / 180 : 0),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF161618),
                        border: Border.all(
                          color: const Color(0xFF3A3A3A),
                          width: 2,
                        ),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black54,
                            blurRadius: 24,
                            offset: Offset(0, 14),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: MatchBoard(
                          game: _game,
                          flipped: _color == 'b',
                          selected: _selected,
                          targets: _legalTargets,
                          onTap: _onTapSquare,
                          moveDuration: _moveDuration,
                          slides: _slides,
                          sequence: _sequence,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            CaptureStrip(white: true, history: _game.history),
            if (_moves.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 80, maxWidth: 440),
                child: SingleChildScrollView(
                  reverse: true,
                  child: Text(
                    'Moves: ${_moves.join(", ")}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xffa8a8a0),
                    ),
                  ),
                ),
              ),
            if (widget.user.isOwner && !_online) ...[
              const SizedBox(height: 16),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Card(
                  color: const Color(0xFF181818),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: const Color(0xFFD4AF37).withValues(alpha: 0.5),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Developer AI Panel (OWNER Only)',
                          style: TextStyle(
                            color: Color(0xFFD4AF37),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFD4AF37),
                            foregroundColor: const Color(0xFF121212),
                          ),
                          onPressed: _analyzing ? null : _analyze,
                          child: Text(
                            _analyzing
                                ? 'Analyzing...'
                                : 'Analyze Position (Stockfish)',
                          ),
                        ),
                        if (_aiResult != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _aiResult!,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
