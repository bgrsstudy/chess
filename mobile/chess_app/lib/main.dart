import 'club_style.dart';
import 'dart:async';
import 'match_board.dart';
import 'match_search.dart';
import 'position_coach.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart'
    show HapticFeedback, SystemSound, SystemSoundType;
import 'ai.dart';
import 'stockfish_coach.dart';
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
import 'auto_update_service.dart';
import 'war_splash_screen.dart';

void main() {
  runApp(const ChessApp());
}

class AuthUser {
  final String id;
  final String email;
  final String displayName;
  final bool isOwner;
  final bool canUseAssistant;

  const AuthUser({
    required this.id,
    required this.email,
    required this.displayName,
    required this.isOwner,
    this.canUseAssistant = false,
  });

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    final role = json['role'];
    final isOwner = role == 1 || role == 'Owner';
    return AuthUser(
      id: json['id']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      displayName: json['displayName']?.toString() ?? 'Player',
      isOwner: isOwner,
      canUseAssistant: isOwner && json['canUseAssistant'] == true,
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
        scaffoldBackgroundColor: const Color(0xFF29100B),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFFFB82E),
          onPrimary: Color(0xFF0A1128),
          secondary: Color(0xFF3B82F6),
          surface: Color(0xFF482116),
          onSurface: Color(0xFFF8FAFC),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF35150E),
          foregroundColor: Color(0xFFF8FAFC),
          elevation: 2,
          centerTitle: true,
        ),
        cardTheme: CardThemeData(
          color: const Color(0xFF482116),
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
      home: const WarSplashScreen(next: AuthGate()),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> with WidgetsBindingObserver {
  static const _tokenKey = 'chess_access_token';
  static const _userKey = 'chess_auth_user';

  final AutoUpdateService _updater = AutoUpdateService();
  AuthUser? _user;
  String? _token;
  bool _restoring = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restoreSession();
    unawaited(_updater.loadCachedConfig().then((_) => _updater.checkAndSync(authToken: _token)));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _updater.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_updater.checkAndSync(authToken: _token));
    }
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
          unawaited(_verifySession(token));
        }
      }
    } catch (_) {
      // ignore storage errors
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<void> _verifySession(String token) async {
    try {
      final response = await http
          .get(
            Uri.parse('$apiBase/api/auth/me'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 15));
      if (!mounted || _token != token) return;
      if (response.statusCode == 200) {
        final fresh = AuthUser.fromJson(
          jsonDecode(utf8.decode(response.bodyBytes)),
        );
        if (fresh.id.isEmpty || fresh.id != _user?.id) return;
        setState(() => _user = fresh);
        final prefs = await SharedPreferences.getInstance();
        if (mounted && _token == token) {
          await prefs.setString(_userKey, jsonEncode(fresh.toJson()));
        }
      }
      // Never auto-logout on 401/403 or temporary server errors; only explicit
      // user logout in Settings clears the saved session.
    } catch (_) {
      // A network outage should not remove the saved offline profile.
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
      canUseAssistant: player.canUseAssistant,
      onLogout: _onLogout,
      onPlay:
          (mode, {required difficulty, required sound, required tilted}) async {
            _updater.setActiveMatch(true);
            try {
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
            } finally {
              _updater.setActiveMatch(false);
              unawaited(_updater.checkAndSync(authToken: token));
            }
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
  bool _showPassword = false;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  void _socialNotice(String provider) {
    setState(() {
      _error =
          '$provider sign-in requires OAuth setup. Please use Email & Password for now.';
    });
  }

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

  InputDecoration _fieldDecoration({
    required String label,
    String? helper,
    Widget? suffix,
  }) => InputDecoration(
    labelText: label,
    helperText: helper,
    suffixIcon: suffix,
    filled: true,
    fillColor: const Color(0xFF101012),
    labelStyle: const TextStyle(color: Colors.white60),
    helperStyle: const TextStyle(color: Colors.white38, fontSize: 11),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0xFF323236)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0xFFD4AF37), width: 1.5),
    ),
  );

  Widget _socialButton({
    required String badge,
    required Color badgeBg,
    required Color badgeFg,
    required String label,
    required VoidCallback onTap,
  }) => SizedBox(
    width: double.infinity,
    child: OutlinedButton(
      onPressed: _loading ? null : onTap,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
        backgroundColor: const Color(0xFF1F1F23),
        side: const BorderSide(color: Color(0xFF3A3A40)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              badge,
              style: TextStyle(
                color: badgeFg,
                fontWeight: FontWeight.w900,
                fontSize: 14,
                height: 1,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFFF5F5F0),
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFD4AF37);
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1D1712), Color(0xFF121212), Color(0xFF0D0D0F)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: const Color(0xFF18181B),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: gold.withValues(alpha: 0.35)),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black54,
                        blurRadius: 28,
                        offset: Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.asset(
                          'assets/chess_academy_logo.png',
                          width: 68,
                          height: 68,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const Text(
                            '♔',
                            style: TextStyle(fontSize: 48, color: gold),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'CHESS ACADEMY',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: gold,
                          letterSpacing: 2.2,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _isRegister
                            ? 'Create your account and start playing'
                            : 'Welcome back! Sign in to continue',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Colors.white60,
                        ),
                      ),
                      const SizedBox(height: 20),
                      // Sign In / Sign Up segmented toggle
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF101012),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF2D2D32)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setState(() {
                                  _isRegister = false;
                                  _error = null;
                                }),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: !_isRegister
                                        ? gold
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    'Sign In',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: !_isRegister
                                          ? const Color(0xFF121212)
                                          : Colors.white70,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setState(() {
                                  _isRegister = true;
                                  _error = null;
                                }),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _isRegister
                                        ? gold
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    'Sign Up',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: _isRegister
                                          ? const Color(0xFF121212)
                                          : Colors.white70,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      if (_isRegister) ...[
                        TextField(
                          controller: _nameCtrl,
                          textInputAction: TextInputAction.next,
                          decoration: _fieldDecoration(label: 'Display Name'),
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        decoration: _fieldDecoration(label: 'Email Address'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _passCtrl,
                        obscureText: !_showPassword,
                        onSubmitted: (_) {
                          if (!_loading) _submit();
                        },
                        decoration: _fieldDecoration(
                          label: 'Password',
                          helper: _isRegister
                              ? 'Use 15 to 256 characters'
                              : null,
                          suffix: TextButton(
                            onPressed: () =>
                                setState(() => _showPassword = !_showPassword),
                            child: Text(
                              _showPassword ? 'Hide' : 'Show',
                              style: const TextStyle(color: gold, fontSize: 12),
                            ),
                          ),
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF3A1A1D),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: Colors.redAccent.withValues(alpha: 0.5),
                            ),
                          ),
                          child: Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFFFCA5A5),
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: gold,
                            foregroundColor: const Color(0xFF121212),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _loading ? null : _submit,
                          child: Text(
                            _loading
                                ? 'Please wait...'
                                : (_isRegister ? 'Create Account' : 'Sign In'),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Row(
                        children: [
                          Expanded(child: Divider(color: Color(0xFF323236))),
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: 12),
                            child: Text(
                              'OR CONTINUE WITH',
                              style: TextStyle(
                                color: Colors.white38,
                                fontSize: 10,
                                letterSpacing: 1.2,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Expanded(child: Divider(color: Color(0xFF323236))),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _socialButton(
                        badge: 'G',
                        badgeBg: Colors.white,
                        badgeFg: const Color(0xFFEA4335),
                        label: 'Continue with Google',
                        onTap: () => _socialNotice('Google'),
                      ),
                      const SizedBox(height: 10),
                      _socialButton(
                        badge: 'f',
                        badgeBg: const Color(0xFF1877F2),
                        badgeFg: Colors.white,
                        label: 'Continue with Facebook',
                        onTap: () => _socialNotice('Facebook'),
                      ),
                    ],
                  ),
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

  MoveHint? _hint;
  HubConnection? _hub;
  bool get _computer => widget.mode == 'computer';
  bool get _online => !_computer && widget.mode != 'local';
  String _code = '';
  String _status = 'Connecting...';
  String _color = 'w';
  int _version = -1;
  static const _moveDuration = Duration(milliseconds: 900);
  bool _busy = false;
  int? _previewVersion;
  bool _ready = false;
  bool get _classicFree => widget.mode == 'classic-free';
  bool get _arena => widget.mode.startsWith('random');
  Timer? _pulse;
  int? _replay;
  Map? _snapshot, _rival;
  Widget _replayBar() {
    final moves = (_snapshot!['moveHistory'] as String)
        .split(',')
        .where((s) => s.isNotEmpty)
        .toList();
    return Slider(
      min: 0,
      max: moves.length.toDouble(),
      value: (_replay ?? moves.length).toDouble(),
      divisions: moves.isEmpty ? null : moves.length,
      onChanged: moves.isEmpty
          ? null
          : (value) => setState(() {
              _replay = value.round();
              _game.reset();
              for (final move in moves.take(_replay!)) {
                _game.move(move);
              }
            }),
    );
  }

  final _elapsed = Stopwatch();
  static const _searchEnded = 'Search ended. Try again?';
  bool _searched = false;
  int get _delta {
    final s = _snapshot;
    if (s == null || s['tick'] == null) return 0;
    return DateTime.parse(
          s['serverTime'],
        ).difference(DateTime.parse(s['tick'])).inMilliseconds +
        _elapsed.elapsedMilliseconds;
  }

  String _banner() {
    final last = (_snapshot!['moveHistory'] as String).split(',').last;
    if (_status.endsWith('wins')) {
      return last.contains('#') ? 'Checkmate · $_status' : _status;
    }
    if (last.contains('=')) return 'Promotion';
    if (last.contains('+')) return 'Check';
    if (last.contains('x')) return 'Capture';
    return last.isEmpty ? 'Match found' : '';
  }

  String _clock(String side) {
    final s = _snapshot!;
    final left = s[side == 'w' ? 'whiteMs' : 'blackMs'] as int;
    final seconds =
        (max(
                  0,
                  left -
                      (_ready && s['currentTurn'] == side ? max(0, _delta) : 0),
                ) /
                1000)
            .ceil();
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, "0")}';
  }

  void _showSearchStatus(HubConnection hub, Object? error) {
    final status = searchFailure(hub.state, error);
    // The next heartbeat confirms the queue or opens the assigned room.
    if (_arena && status == searchingOpponent) _searched = true;
    _message(status);
  }

  Future<void> _heartbeat() async {
    final wasSearching = _searched;
    final hub = _hub;
    if (hub == null || hub.state != HubConnectionState.Connected) return;
    try {
      final room = await hub.invoke('Sync') as String?;
      if (!mounted || hub != _hub) return;
      if (room != null && room.isNotEmpty && _code.isEmpty) {
        _code = room;
        await _enter(hub);
      } else if (room == '' && _code.isEmpty) {
        _searched = true;
        if (_status != searchingOpponent) _message(searchingOpponent);
      } else if (room == null && wasSearching && _searched && _code.isEmpty) {
        _message(_searchEnded);
      }
    } catch (_) {
      // A single missed heartbeat doesn't mean the transport disconnected.
      // SignalR's reconnect and close callbacks own connection state.
    }
  }

  Future<void> _action(String action) async {
    final hub = _hub;
    if (hub == null) return;
    try {
      if (action == 'CancelSearch') {
        final room = await hub.invoke(action);
        if (mounted && room == null) Navigator.maybePop(context);
      } else if (action == 'Report') {
        await hub.invoke(action, args: [_code]);
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Report received')));
        }
      } else {
        final prior = _code;
        final s = _snapshot!;
        setState(() {
          _code = '';
          _version = -1;
          _snapshot = null;
          _review = false;
          _rival = null;
          _checkmateDialogShown = false;
          _game.reset();
          _moves.clear();
          _replay = null;
          _status = searchingOpponent;
        });
        await hub.invoke(
          'Search',
          args: [s['stake'] as int, s['minutes'] as int, 0, prior],
        );
      }
    } catch (error) {
      if (!mounted || hub != _hub) return;
      if (_code.isEmpty) {
        _showSearchStatus(hub, error);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Action failed. Please try again.')),
        );
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _loadEquipment();
    if (!_online) return;
    _code = (_arena || _classicFree) ? '' : widget.mode;
    if (_arena) {
      _pulse = Timer.periodic(const Duration(seconds: 6), (_) => _heartbeat());
    }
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
    _coach.dispose();
    _audio?.dispose();
    _pulse?.cancel();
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
      if ((!_arena && !_classicFree) || _code.isNotEmpty) return;
      _code = args!.first as String;
      _enter(hub);
    });
    hub.on('MatchFailed', (args) {
      if (current() && _code.isEmpty) {
        final error = args?.firstOrNull;
        _showSearchStatus(hub, error);
      }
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
      if (_classicFree && _code.isEmpty) {
        _message(searchingOpponent);
        await findFreeMatch(hub.invoke);
        return;
      }
      if (_arena) {
        final (existing, pingMs) = await syncArena(() async {
          final watch = Stopwatch()..start();
          final room = await hub.invoke('Sync') as String?;
          return (room, watch.elapsedMilliseconds);
        });

        if (!mounted || hub != _hub) return;
        if (existing != null && existing.isNotEmpty) _code = existing;
        if (_code.isEmpty) {
          _message(searchingOpponent);
          if (existing == '') {
            _searched = true;
          } else if (_searched) {
            _message(_searchEnded);
          } else {
            if (pingMs > maxArenaPingMs) {
              _message(slowArenaConnection);
              return;
            }
            final parts = widget.mode.split(':');
            await hub.invoke(
              'Search',
              args: [
                parts.length > 1 ? int.parse(parts[1]) : 0,
                parts.length > 2 ? int.parse(parts[2]) : 5,
                pingMs,
                '',
              ],
            );
            _searched = true;
          }
          return;
        }
      }
      final result =
          await hub.invoke('EnterGame', args: [_code, _color]) as Map;
      if (!mounted || hub != _hub) return;
      _rival = result['opponent'] as Map?;
      setState(() => _color = result['assignedColor'] as String);
      _apply(result['state'] as Map);
    } catch (error) {
      if (!mounted || hub != _hub) return;
      if ((_arena || _classicFree) && _code.isEmpty) {
        _showSearchStatus(hub, error);
      } else if (_snapshot == null || !_ready) {
        _message('Offline');
      }
    }
  }

  void _apply(Map data) {
    if (!mounted || data['roomCode'] != _code || data['version'] < _version) {
      return;
    }
    // A same-version heartbeat must not undo an unconfirmed move.
    if (data['version'] == _previewVersion) return;
    setState(() {
      _previewVersion = null;
      _version = data['version'] as int;
      _replay = null;
      _snapshot = data;
      _elapsed
        ..reset()
        ..start();
      _status = data['gameStatus'] as String;
      if (_arena && widget.sound) HapticFeedback.selectionClick();
      _ready = _status == 'InProgress';
      _restore(data);
      _selected = null;
      _legalTargets = {};
    });
  }

  Future<void> _submit(String san, {bool allowFinished = false}) async {
    final hub = _hub;
    final special = san == 'resign' || san == 'undo' || san == 'restart';
    if ((_delta < 0 && !special) || (!allowFinished && !_ready) || _busy || hub == null) {
      return;
    }
    final confirmed = _snapshot;
    final version = _version;
    setState(() {
      _busy = true;
      if (!special && confirmed != null && _game.move(san)) {
        _previewVersion = version;
        _moves.add(san);
        final move = _game.history.last.move;
        _animate(move);
        _sound(move);
        _selected = null;
        _legalTargets = {};
      }
    });
    try {
      final state = await hub.invoke(
        'Play',
        args: [_code, _color, san, _version],
      );
      if (hub == _hub) {
        _previewVersion = null;
        _apply(state as Map);
      }
    } catch (_) {
      if (mounted && hub == _hub) {
        if (_previewVersion == version && confirmed != null) {
          _previewVersion = null;
          setState(() => _restore(confirmed));
        }
        await _enter(hub);
      }
    } finally {
      if (mounted) {
        setState(() {
          if (_previewVersion == version && confirmed != null) {
            _previewVersion = null;
            _restore(confirmed);
          }
          _busy = false;
        });
      }
    }
  }

  final _moves = <String>[];
  Map<String, String> _slides = {};
  int _sequence = 0;
  AudioPlayer? _audio;
  bool _checkmateDialogShown = false;

  String _winnerName(ch.Color winner) {
    if (_online && _snapshot != null) {
      final key = winner == ch.Color.WHITE
          ? 'whitePlayerName'
          : 'blackPlayerName';
      final mine = (winner == ch.Color.WHITE) == (_color == 'w');
      final name =
          _snapshot![key] ??
          (mine ? widget.user.displayName : _rival?['displayName']);
      if (name is String && name.trim().isNotEmpty) return name.trim();
    }
    if (_computer) {
      return winner == ch.Color.WHITE
          ? widget.user.displayName
          : 'AI (${widget.difficulty.label})';
    }
    return winner == ch.Color.WHITE ? 'White' : 'Black';
  }

  void _maybeShowCheckmateDialog() {
    if (_arena || !_game.in_checkmate || _checkmateDialogShown || !mounted) {
      return;
    }
    _checkmateDialogShown = true;
    final winner = _game.turn == ch.Color.WHITE
        ? ch.Color.BLACK
        : ch.Color.WHITE;
    final winnerName = _winnerName(winner);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: const Color(0xFF181818),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: const Color(0xFFD4AF37).withValues(alpha: 0.6),
            ),
          ),
          scrollable: true,
          title: const Column(
            children: [
              Icon(Icons.emoji_events, size: 48, color: Color(0xFFD4AF37)),
              SizedBox(height: 10),
              Text(
                'Checkmate!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFFD4AF37),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Winner', style: TextStyle(color: Colors.white70)),
              const SizedBox(height: 4),
              Text(
                winnerName,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('OK'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFD4AF37),
                foregroundColor: const Color(0xFF121212),
              ),
              onPressed: () {
                Navigator.of(context).pop();
                _playAgain();
              },
              child: const Text('Play Again'),
            ),
          ],
        ),
      );
    });
  }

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
      final mate = _game.in_checkmate;
      final capture = move.captured != null;
      if (mate) {
        HapticFeedback.heavyImpact();
      } else if (capture) {
        HapticFeedback.mediumImpact();
      }
      final clip = mate
          ? 'checkmate.wav'
          : capture
          ? 'capture.wav'
          : 'move.mp3';
      await player.stop();
      if (!mounted) return;
      await player.play(AssetSource(clip), volume: mate || capture ? 1 : .7);
      if (mounted) {
        await player.setPlaybackRate(
          mate || capture
              ? 1
              : move.color == ch.Color.WHITE
              ? 1.45
              : .72,
        );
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
    _maybeShowCheckmateDialog();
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
      _checkmateDialogShown = false;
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
    _maybeShowCheckmateDialog();
  }

  int _searchId = 0;
  final _coach = StockfishCoach();
  bool get _unbeatable => _computer && widget.difficulty == AiLevel.unbeatable;
  MoveLesson? _lesson;
  bool _engineError = false;

  void _cancelReply() {
    _searchId++;
    _coach.cancel();
    _lesson = null;
    _engineError = false;
  }

  Future<void> _reply() async {
    if (_game.game_over) {
      await _savePractice();
      return;
    }
    final id = ++_searchId;
    final fen = _game.fen;
    if (_unbeatable) {
      setState(() {
        _engineError = false;
        _lesson = null;
      });
      try {
        final lesson = await _coach.play(fen, _moves);
        if (!mounted || id != _searchId || _game.fen != fen || lesson == null) {
          return;
        }
        _lesson = lesson;
        _commit(lesson.san);
      } catch (error) {
        debugPrint('Stockfish search failed: $error');
        if (mounted && id == _searchId) setState(() => _engineError = true);
      }
      return;
    }
    await Future<void>.delayed(
      _moveDuration + const Duration(milliseconds: 500),
    );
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
    if (_busy ||
        _game.game_over ||
        (_computer && _game.turn == ch.Color.BLACK)) {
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
      if (!mounted ||
          choice == null ||
          _game.fen != fen ||
          _selected != start) {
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

  bool _confirming = false;
  bool _resigned = false;

  bool get _playing => _online
      ? (_snapshot?['gameStatus'] == 'InProgress')
      : !_resigned && !_game.game_over;

  Future<void> _confirmResignation() async {
    if (_confirming || !_playing) return;
    _confirming = true;
    try {
      final room = _code;
      final white = _online
          ? _color == 'w'
          : _computer || _game.turn == ch.Color.WHITE;
      final winner = _winnerName(white ? ch.Color.BLACK : ch.Color.WHITE);
      final yes = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Do you want to resign?'),
          content: Text('$winner will win the game.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('No'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Yes'),
            ),
          ],
        ),
      );
      if (!mounted || yes != true || !_playing || room != _code) return;
      if (_online) {
        await _submit('resign');
        if (!mounted || room != _code) return;
        if (_playing) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Resignation not confirmed. Please try again.'),
            ),
          );
          return;
        }
        if (_status != (white ? 'Black wins' : 'White wins') ||
            _game.game_over) {
          return;
        }
      } else {
        _cancelReply();
        setState(() => _resigned = true);
      }
      await showDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Game over'),
          content: Text('$winner wins by resignation.'),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      if (mounted && !_playing && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    } finally {
      _confirming = false;
    }
  }

  bool get _friendly => _online && !_arena && !_classicFree;

  void _playAgain() {
    if (_arena) {
      _action('Rematch');
      return;
    }
    if (_friendly) {
      _checkmateDialogShown = false;
      _resigned = false;
      _submit('restart', allowFinished: true);
      return;
    }
    setState(() {
      _cancelReply();
      _resigned = false;
      _checkmateDialogShown = false;
      _lesson = null;
      _game.reset();
      _slides = {};
      _moves.clear();
      _selected = null;
      _legalTargets = {};
    });
  }

  Future<void> _friendAction(String action) async {
    final s = _snapshot;
    if (s == null || widget.token.isEmpty) return;
    final whiteId = s['whitePlayerId']?.toString();
    final blackId = s['blackPlayerId']?.toString();
    final peer = whiteId == widget.user.id ? blackId : whiteId;
    if (peer == null || peer.isEmpty || peer == widget.user.id) return;
    try {
      final res = await http
          .post(
            Uri.parse('$apiBase/api/club'),
            headers: {
              'Authorization': 'Bearer ${widget.token}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'action': action, 'peer': peer}),
          )
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      final body = res.body.isEmpty ? <String, dynamic>{} : jsonDecode(res.body);
      final okMsg = action == 'remove'
          ? 'Removed from friends.'
          : 'Friend request sent!';
      final msg = res.statusCode == 200
          ? okMsg
          : (body is Map ? body['error']?.toString() : null) ??
                'Could not update friend status.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update friend status.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: _friendly || !_playing,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop && _playing && !_friendly) _confirmResignation();
    },
    child: _buildGame(context),
  );

  int _pieceStyle = 0, _boardStyle = 0;
  bool _review = false;
  bool get _finished =>
      _arena &&
      _snapshot != null &&
      const ['White wins', 'Black wins', 'Draw', 'Cancelled'].contains(_status);

  Future<void> _loadEquipment() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    int choice(int slot) {
      final value = prefs.getInt('style_${widget.user.id}_$slot') ?? 0;
      return value >= 0 && value < tiers.length ? value : 0;
    }

    setState(() {
      _pieceStyle = choice(0);
      _boardStyle = choice(1);
    });
  }

  Widget _playerTile(bool mine, {bool winner = false}) {
    final avatar = mine ? null : _rival?['avatarKey'];
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          titleGold(winner ? 'Winner' : ' ', size: 18, color: gold),
          Container(
            width: 94,
            height: 94,
            margin: const EdgeInsets.symmetric(vertical: 10),
            decoration: enamel(mine ? sky : maple, active: winner),
            child:
                avatar is String && RegExp(r'^[wb][kqnbrp]$').hasMatch(avatar)
                ? ChessPiece3D(isWhite: avatar[0] == 'w', type: avatar[1])
                : Icon(
                    mine ? Icons.person : Icons.person_outline,
                    size: 65,
                    color: Colors.white,
                  ),
          ),
          titleGold(
            mine
                ? widget.user.displayName
                : _rival?['displayName'] ?? 'Opponent',
            size: 16,
          ),
        ],
      ),
    );
  }

  Widget _versus(bool ended) {
    final mine = _status == (_color == 'w' ? 'White wins' : 'Black wins');
    final theirs = _status == (_color == 'w' ? 'Black wins' : 'White wins');
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const ArenaCrest(),
            titleGold(
              arenaTitle(_snapshot!['stake'] ?? 0),
              size: 34,
              color: gold,
            ),
            const SizedBox(height: 20),
            if (ended)
              titleGold(_game.in_checkmate ? 'Checkmate!' : _status, size: 22),
            Row(
              children: [
                _playerTile(true, winner: mine),
                titleGold('VS', size: 32, color: gold),
                _playerTile(false, winner: theirs),
              ],
            ),
            const SizedBox(height: 24),
            if (!ended) ...[
              titleGold('Entry • ${_snapshot!["stake"]} coins each', size: 16),
              const SizedBox(height: 12),
              if ((_snapshot!['stake'] ?? 0) > 0) const EntryCoins(),
              titleGold(
                _ready
                    ? 'Starting in ${(-_delta / 1000).ceil()}'
                    : 'Waiting for both players',
                size: 22,
              ),
            ] else ...[
              titleGold(
                '${_moves.length} half-moves  •  ${_snapshot!["minutes"]} min',
                size: 15,
              ),
              const SizedBox(height: 20),
              plaque('Rematch', () {
                setState(() => _review = false);
                _action('Rematch');
              }, icon: Icons.replay),
              const SizedBox(height: 12),
              plaque(
                'Match analysis',
                () => setState(() => _review = true),
                color: sky,
                icon: Icons.analytics,
              ),
              TextButton(
                onPressed: () => Navigator.maybePop(context),
                child: const Text('Home'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _seat(bool mine) {
    final white = mine ? _color == 'w' : _color != 'w';
    final side = white ? 'w' : 'b';
    final name = _online
        ? (mine
              ? widget.user.displayName
              : _rival?['displayName'] ?? (white ? 'White' : 'Black'))
        : _winnerName(white ? ch.Color.WHITE : ch.Color.BLACK);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      margin: const EdgeInsets.symmetric(vertical: 5),
      decoration: enamel(ink, radius: 12),
      child: Row(
        textDirection: mine ? TextDirection.ltr : TextDirection.rtl,
        children: [
          SizedBox(
            width: 38,
            height: 38,
            child: styledPiece(_pieceStyle, white, 'k'),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Align(
              alignment: mine ? Alignment.centerLeft : Alignment.centerRight,
              child: titleGold(name, lines: 1, size: 16),
            ),
          ),
          if (_arena && _snapshot != null)
            StreamBuilder(
              stream: Stream.periodic(
                const Duration(milliseconds: 250),
                (i) => i,
              ),
              builder: (_, snap) => titleGold(
                _clock(side),
                color: _snapshot!['currentTurn'] == side
                    ? gold
                    : Colors.white70,
                size: 21,
              ),
            ),
        ],
      ),
    );
  }

  Widget _searchPanel() {
    final fee =
        int.tryParse(widget.mode.split(':').elementAtOrNull(1) ?? '') ?? 0;
    final live = const [
      'Connecting...',
      'Reconnecting...',
      searchingOpponent,
    ].contains(_status);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            children: [
              const ArenaCrest(knights: true, height: 152),
              const SizedBox(height: 16),
              titleGold(arenaTitle(fee), size: 32, color: gold),
              const SizedBox(height: 24),
              titleGold(_status, size: 20),
              const SizedBox(height: 18),
              if (live)
                const LinearProgressIndicator(minHeight: 6, color: gold),
              if (_status == 'Offline')
                plaque('Retry connection', _connect, color: sky),
              if (_status == _searchEnded)
                plaque('Search again', () {
                  _searched = false;
                  _connect();
                }, color: sky),
              if (_status == slowArenaConnection)
                plaque('Retry search', _connect, color: sky),
              const SizedBox(height: 24),
              plaque(
                live ? 'Cancel search' : 'Back to lobby',
                _classicFree || _status == 'Offline' || _status == _searchEnded
                    ? () => Navigator.maybePop(context)
                    : () => _action('CancelSearch'),
                color: ink,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGame(BuildContext context) {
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
        backgroundColor: ink,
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
              onPressed: _confirmResignation,
            ),
          if (!_online || (_friendly && _ready && _moves.isNotEmpty))
            IconButton(
              tooltip: 'Undo',
              icon: const Icon(Icons.undo),
              onPressed: () {
                if (_friendly) {
                  _submit('undo');
                  return;
                }
                setState(() {
                  _cancelReply();
                  if (_game.history.isEmpty) return;
                  var last = _game.history.last.move;
                  _checkmateDialogShown = false;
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
                  _cancelReply();
                  _checkmateDialogShown = false;
                  _game.reset();
                  _slides = {};
                  _moves.clear();
                  _selected = null;
                  _legalTargets = {};
                });
              },
            ),
          if (_online && _snapshot != null)
            PopupMenuButton<String>(
              tooltip: 'Friend options',
              icon: const Icon(Icons.person_add),
              onSelected: _friendAction,
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'request', child: Text('Add friend')),
                PopupMenuItem(value: 'remove', child: Text('Unfriend')),
              ],
            ),
          if (_friendly && _snapshot != null)
            IconButton(
              tooltip: 'Play Again',
              icon: const Icon(Icons.replay),
              onPressed: _playAgain,
            ),
        ],
      ),
      body: Wood(
        child: SafeArea(
          child: SizedBox.expand(
            child: (_classicFree || _arena) && _code.isEmpty
                ? _searchPanel()
                : _finished && !_review
                ? _versus(true)
                : _arena &&
                      _snapshot != null &&
                      (_status == 'Ready' || (_ready && _delta < 0))
                ? _CountIn(
                    delta: () => _delta,
                    ready: _ready,
                    builder: () => _versus(false),
                    done: () {
                      if (mounted) setState(() {});
                    },
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(7, 6, 7, 24),
                    child: Column(
                      children: [
                        if (_arena && _snapshot != null) ...[
                          Wrap(
                            children: [
                              TextButton(
                                onPressed: () => _action('Report'),
                                child: const Text('Report player'),
                              ),
                              if ([
                                'White wins',
                                'Black wins',
                                'Draw',
                                'Cancelled',
                              ].contains(_status)) ...[
                                TextButton(
                                  onPressed: () => _action('Rematch'),
                                  child: const Text('Rematch'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.maybePop(context),
                                  child: const Text('Home'),
                                ),
                                TextButton(
                                  onPressed: () => showDialog(
                                    context: context,
                                    builder: (_) => AlertDialog(
                                      title: const Text('Replay PGN'),
                                      content: SingleChildScrollView(
                                        child: SelectableText(
                                          _snapshot!['pgn'],
                                        ),
                                      ),
                                    ),
                                  ),
                                  child: const Text('Replay PGN'),
                                ),
                              ],
                            ],
                          ),
                        ],
                        if (_arena &&
                            _snapshot != null &&
                            [
                              'White wins',
                              'Black wins',
                              'Draw',
                              'Cancelled',
                            ].contains(_status))
                          Column(
                            children: [
                              titleGold(
                                'Match analysis',
                                size: 19,
                                color: gold,
                              ),
                              Text(
                                '${_moves.where((m) => m.contains("x")).length} captures  •  ${_moves.where((m) => m.contains("+") || m.contains("#")).length} checks',
                              ),
                              _replayBar(),
                              Text(
                                (_replay ?? _moves.length) == 0
                                    ? 'Starting position'
                                    : 'Move ${((_replay ?? _moves.length) + 1) ~/ 2}  •  ${_moves[(_replay ?? _moves.length) - 1]}',
                              ),
                            ],
                          ),
                        if (_arena && _snapshot != null)
                          TweenAnimationBuilder<double>(
                            key: ValueKey(_version),
                            duration: const Duration(milliseconds: 450),
                            tween: Tween(begin: 0.7, end: 1),
                            builder: (_, scale, child) =>
                                Transform.scale(scale: scale, child: child),
                            child: Text(
                              _banner(),
                              style: const TextStyle(
                                color: Color(0xffe7be6e),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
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
                        if (_unbeatable && _engineError)
                          TextButton(
                            onPressed: _reply,
                            child: const Text('Retry Stockfish'),
                          ),
                        _seat(false),
                        CaptureStrip(
                          white: _color == 'b',
                          history: _game.history,
                        ),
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
                                    color: maple,
                                    border: Border.all(color: gold, width: 2),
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
                                      boardStyle: _boardStyle,
                                      pieceStyle: _pieceStyle,
                                      game: _game,
                                      flipped: _color == 'b',
                                      hint: _hint,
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
                        _seat(true),
                        CaptureStrip(
                          white: _color != 'b',
                          history: _game.history,
                        ),
                        if (_moves.isNotEmpty)
                          ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxHeight: 80,
                              maxWidth: 440,
                            ),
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
                        if (widget.user.canUseAssistant &&
                            (!_online || _snapshot != null)) ...[
                          const SizedBox(height: 16),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 440),
                            child: Card(
                              color: const Color(0xFF181818),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                                side: BorderSide(
                                  color: const Color(
                                    0xFFD4AF37,
                                  ).withValues(alpha: 0.5),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    const Text(
                                      'Developer AI Panel (OWNER Only)',
                                      style: TextStyle(
                                        color: Color(0xFFD4AF37),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    PositionCoach(
                                      token: widget.token,
                                      fen: _game.fen,
                                      autoAnalyze: !_game.game_over,
                                      computer: _computer,
                                      roomCode: _online ? _code : null,
                                      onHint: (hint) =>
                                          setState(() => _hint = hint),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _CountIn extends StatefulWidget {
  final int Function() delta;
  final bool ready;
  final Widget Function() builder;
  final VoidCallback done;
  const _CountIn({
    required this.delta,
    required this.ready,
    required this.builder,
    required this.done,
  });
  @override
  State<_CountIn> createState() => _CountInState();
}

class _CountInState extends State<_CountIn> {
  late final Timer timer;
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(milliseconds: 200), (t) {
      if (!widget.ready) return;
      if (widget.delta() >= 0) {
        t.cancel();
        widget.done();
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder();
}
