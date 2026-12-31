import 'dart:async';
import 'dart:math';
import 'package:flutter/services.dart';
import 'club_style.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'ai.dart';
import 'config.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'chess_piece_3d.dart';
import 'arena.dart';
import 'leaderboard_screen.dart';
import 'learn_ai_screen.dart';
import 'profile_screen.dart';

class ChessLobbyScreen extends StatefulWidget {
  final http.Client? client;
  final String displayName;
  final String token;
  final bool isOwner;
  final bool canUseAssistant;
  final Future<void> Function(
    String mode, {
    required AiLevel difficulty,
    required bool sound,
    required bool tilted,
  })
  onPlay;
  final VoidCallback onLogout;

  const ChessLobbyScreen({
    super.key,
    this.client,
    required this.displayName,
    required this.token,
    required this.isOwner,
    this.canUseAssistant = false,
    required this.onPlay,
    required this.onLogout,
  });

  @override
  State<ChessLobbyScreen> createState() => _ChessLobbyScreenState();
}

class _ChessLobbyScreenState extends State<ChessLobbyScreen> {
  late final http.Client _client = widget.client ?? http.Client();
  Timer? _presenceTimer;

  @override
  void dispose() {
    _presenceTimer?.cancel();
    if (widget.client == null) _client.close();
    super.dispose();
  }

  int _gems = 0;
  int _coins = 0;
  int _stars = 1;

  bool _soundOn = true;
  bool _board3d = false;
  bool _dailyClaimed = false;
  bool _loaded = false;
  bool _claiming = false;
  late String _name = widget.displayName;
  String? _avatar;

  @override
  void initState() {
    super.initState();
    _syncFromBackend();
    _loadSettings();
    _loadClub(silent: true);
    _presenceTimer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _loadClub(silent: true),
    );
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _soundOn = prefs.getBool('board_sound') ?? true;
      _board3d = prefs.getBool('board_tilt') ?? false;
    });
  }

  Future<void> _saveSetting(String name, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(name, value);
  }

  static const _profileCacheKey = 'cached_profile_v1';

  Future<void> _restoreCachedProfile() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_profileCacheKey);
      if (raw == null || raw.isEmpty) return;
      final data = jsonDecode(raw) as Map;
      if (!mounted) return;
      setState(() {
        _name = data['displayName']?.toString() ?? widget.displayName;
        _avatar = data['avatarKey']?.toString();
        _coins = (data['coins'] as num?)?.toInt() ?? _coins;
        _stars = (data['stars'] as num?)?.toInt() ?? _stars;
        _gems = (data['gems'] as num?)?.toInt() ?? _gems;
        _dailyClaimed = data['dailyClaimed'] == true;
        _loaded = true;
      });
    } catch (_) {
      // Ignore corrupt cache; fresh sync will overwrite it.
    }
  }

  Future<void> _syncFromBackend() async {
    if (!_loaded) {
      await _restoreCachedProfile();
    }
    try {
      http.Response? res;
      for (var attempt = 0; attempt < 3; attempt++) {
        try {
          res = await _client
              .get(
                Uri.parse('$apiBase/api/profile'),
                headers: {'Authorization': 'Bearer ${widget.token}'},
              )
              .timeout(const Duration(seconds: 20));
          if (res.statusCode == 200) break;
        } catch (_) {
          if (attempt == 2) rethrow;
        }
        if (attempt < 2) {
          await Future<void>.delayed(Duration(milliseconds: 500 * (attempt + 1)));
        }
      }
      if (res == null || res.statusCode != 200) {
        throw Exception('HTTP ${res?.statusCode ?? 0}');
      }
      final data = jsonDecode(res.body) as Map;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_profileCacheKey, res.body);
      if (!mounted) return;
      final previous = _stars;
      final wasLoaded = _loaded;
      setState(() {
        _name = data['displayName']?.toString() ?? widget.displayName;
        _avatar = data['avatarKey']?.toString();
        _coins = (data['coins'] as num?)?.toInt() ?? 0;
        _stars = (data['stars'] as num?)?.toInt() ?? 1;
        _gems = (data['gems'] as num?)?.toInt() ?? 0;
        _dailyClaimed = data['dailyClaimed'] == true;
        _loaded = true;
      });
      if (wasLoaded && _stars > previous) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: titleGold('Level Up!', size: 25),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    const Icon(Icons.star_rounded, size: 135, color: gold),
                    Text(
                      '$_stars',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 32,
                        color: ink,
                      ),
                    ),
                  ],
                ),
                titleGold('Reward: ${(_stars - previous) * 5} gems'),
              ],
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Continue'),
              ),
            ],
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      // Keep the last cached profile visible instead of spamming "Profile unavailable".
      if (!_loaded) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Connecting to server… Tap Retry if needed.'),
            action: SnackBarAction(label: 'Retry', onPressed: _syncFromBackend),
          ),
        );
      }
    }
  }

  Future<void> _claimDailyReward() async {
    if (_claiming) return;
    setState(() => _claiming = true);
    try {
      final response = await _client
          .post(
            Uri.parse('$apiBase/api/rewards/claim'),
            headers: {'Authorization': 'Bearer ${widget.token}'},
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) throw Exception();
      await _syncFromBackend();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Daily reward collected. Resets at midnight UTC.'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Reward unavailable. Please retry.')),
        );
      }
    } finally {
      if (mounted) setState(() => _claiming = false);
    }
  }

  Future<void> _play(String mode, {AiLevel difficulty = AiLevel.easy}) async {
    await widget.onPlay(
      mode,
      difficulty: difficulty,
      sound: _soundOn,
      tilted: _board3d,
    );
    if (mounted) {
      await _syncFromBackend();
      if (mounted && _page != 0) await _loadClub();
    }
  }

  Future<void> _openClassicSelection([int minutes = 5]) async {
    final mode = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => ArenaLobby(widget.token, initialMinutes: minutes),
      ),
    );
    if (mounted && mode != null) await _play(mode);
  }

  Future<void> _games() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => PlayerListScreen(token: widget.token)),
    );
    if (mounted && code != null) _play(code);
  }

  void _leaders() => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const PlayerListScreen()),
  );

  Future<void> _profile() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProfileScreen(
          displayName: _name,
          token: widget.token,
          isOwner: widget.isOwner,
          stars: _stars,
          coins: _coins,
        ),
      ),
    );
    if (mounted) _syncFromBackend();
  }

  Future<void> _chooseAi() async {
    final level = await showModalBottomSheet<AiLevel>(
      isScrollControlled: true,
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          children: [
            const ListTile(
              title: Text(
                'Vs AI',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              subtitle: Text('Choose your opponent. You play White.'),
            ),
            for (final level in AiLevel.values)
              ListTile(
                leading: Icon(
                  Icons.smart_toy_outlined,
                  color: [
                    Colors.green,
                    Colors.blue,
                    Colors.orange,
                    Colors.red,
                    Colors.deepPurpleAccent,
                  ][level.index],
                ),
                title: Text(level.label),
                subtitle: Text(level.description),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(context, level),
              ),
          ],
        ),
      ),
    );
    if (mounted && level != null) _play('computer', difficulty: level);
  }

  Future<void> _friendRoom() async {
    String code = '';
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Play a friend'),
        content: TextField(
          maxLength: 32,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'Room code'),
          onChanged: (value) => code = value.trim().toUpperCase(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, 'create'),
            child: const Text('New room'),
          ),
          FilledButton(
            onPressed: () {
              if (RegExp(r'^[A-Z0-9-]{4,32}$').hasMatch(code)) {
                Navigator.pop(context, code);
              }
            },
            child: const Text('Join'),
          ),
        ],
      ),
    );
    if (mounted && choice != null) _play(choice);
  }

  void _openSettings() {
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: const Color(0xFF0F1D4A),
          title: const Text(
            'Settings',
            style: TextStyle(color: Color(0xFFFFB82E)),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  5,
                  (i) => Icon(
                    i < _stars ? Icons.star : Icons.star_border,
                    color: const Color(0xFFFFD700),
                    size: 26,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Level $_stars Star Player',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const Divider(color: Colors.white24, height: 24),
              SwitchListTile(
                activeThumbColor: const Color(0xFFD4AF37),
                title: const Text(
                  'Sound Effects',
                  style: TextStyle(color: Colors.white),
                ),
                value: _soundOn,
                onChanged: (v) {
                  setModalState(() => _soundOn = v);
                  setState(() => _soundOn = v);
                  _saveSetting('board_sound', v);
                },
              ),
              SwitchListTile(
                activeThumbColor: const Color(0xFFD4AF37),
                title: const Text(
                  'Tilt board',
                  style: TextStyle(color: Colors.white),
                ),
                value: _board3d,
                onChanged: (v) {
                  setModalState(() => _board3d = v);
                  setState(() => _board3d = v);
                  _saveSetting('board_tilt', v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                widget.onLogout();
              },
              child: const Text(
                'Logout',
                style: TextStyle(color: Colors.redAccent),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD4AF37),
                foregroundColor: const Color(0xFF121212),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }

  int _page = 0, _tab = 0;
  String _filter = '';
  Map? _club;
  String? _clubError;
  bool _pending = false;
  int _revision = 0;
  final List<int> _styles = [0, 0];
  static const _pages = ['Home', 'Friends', 'Equipment', 'Events', 'Shop'];
  static const _icons = [
    Icons.home_rounded,
    Icons.people_alt_rounded,
    Icons.shield_rounded,
    Icons.emoji_events_rounded,
    Icons.shopping_cart_rounded,
  ];

  void _go(int page, {int tab = 0}) {
    if (_pending) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() {
      _page = page;
      _tab = tab;
      _filter = '';
      _clubError = null;
    });
    if (page != 0) _loadClub();
  }

  Future<void> _loadClub({bool silent = false}) async {
    final revision = ++_revision;
    try {
      final res = await _client
          .get(
            Uri.parse('$apiBase/api/club'),
            headers: {'Authorization': 'Bearer ${widget.token}'},
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) throw Exception();
      final data = jsonDecode(res.body) as Map;
      final prefs = await SharedPreferences.getInstance();
      if (!mounted || revision != _revision) return;
      setState(() {
        _club = data;
        _clubError = null;
        _loaded = true;
        _coins = data['coins'];
        _gems = data['gems'];
        _stars = data['stars'];
        for (var i = 0; i < 2; i++) {
          final index = prefs.getInt('style_${data["id"]}_$i') ?? 0;
          _styles[i] = index >= 0 && index < tiers.length && _owned(index)
              ? index
              : 0;
        }
      });
    } catch (_) {
      if (!silent && mounted && revision == _revision && _club == null) {
        setState(
          () => _clubError =
              'Club unavailable. Check your connection or update the game server.',
        );
      }
    }
  }

  bool _owned(int index) =>
      index == 0 ||
      (_club?['owned'] as List? ?? []).contains('${tiers[index]}');
  void _note(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _send(
    String action, {
    String? peer,
    int tier = 0,
    String? confirm,
  }) async {
    if (_pending) return;
    if (confirm != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Confirm'),
          content: Text(confirm),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Confirm'),
            ),
          ],
        ),
      );
      if (!mounted || ok != true || _pending) return;
    }
    setState(() => _pending = true);
    ++_revision;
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
      final res = await _client
          .post(
            Uri.parse('$apiBase/api/club'),
            headers: {
              'Authorization': 'Bearer ${widget.token}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'action': action,
              'tier': tier,
              'request': id,
              'peer': ?peer,
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      final data = res.body.isEmpty ? {} : jsonDecode(res.body) as Map;
      if (res.statusCode != 200) {
        _note(data['error'] ?? 'Could not complete that action.');
        return;
      }
      await _loadClub();
      if (!mounted) return;
      if (data['code'] != null) {
        await _play(data['code']);
      } else if (action == 'chest') {
        _note(
          '${chests[tier]} unlocked! Open Equipment to use your collection.',
        );
      } else if (action == 'exchange') {
        _note('$tier gems added');
      } else if (action == 'gift') {
        _note('Gift sent');
      } else if (action == 'request') {
        _note('Friend request sent');
      }
    } catch (_) {
      _note('Could not confirm. Refresh your balance before retrying.');
      if (mounted) await _loadClub();
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  Widget _balance(bool gem, int count) {
    return Expanded(
      child: InkWell(
        onTap: () => _go(gem ? 4 : 3),
        child: Container(
          height: 37,
          padding: const EdgeInsets.symmetric(horizontal: 5),
          decoration: enamel(ink, radius: 22),
          child: Row(
            children: [
              Icon(
                gem ? Icons.diamond_rounded : Icons.monetization_on,
                color: gem ? const Color(0xff58dfff) : gold,
                size: 20,
              ),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: titleGold(_loaded ? '$count' : '—', size: 14),
                ),
              ),
              const Icon(Icons.add_circle, color: Color(0xff99e747), size: 17),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() => Wood(
    bar: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
      child: Row(
        children: [
          if (_page == 0) ...[
            IconButton(
              tooltip: 'Profile',
              onPressed: _profile,
              icon: Badge(
                label: Text('$_stars'),
                backgroundColor: gold,
                textColor: ink,
                child: CircleAvatar(
                  radius: 17,
                  backgroundColor: ink,
                  child: RegExp(r'^[wb][kqnbrp]$').hasMatch(_avatar ?? '')
                      ? ChessPiece3D(
                          isWhite: _avatar![0] == 'w',
                          type: _avatar![1],
                        )
                      : titleGold(_name.isEmpty ? 'P' : _name.characters.first),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Settings',
              onPressed: _openSettings,
              icon: const Icon(Icons.settings_rounded),
            ),
            IconButton(
              tooltip: 'Inbox',
              onPressed: () => _go(1, tab: 2),
              icon: const Icon(Icons.mail_rounded),
            ),
          ] else
            SizedBox(
              width: MediaQuery.sizeOf(context).width * .33,
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(child: titleGold(_pages[_page], size: 22)),
              ),
            ),
          _balance(true, _gems),
          const SizedBox(width: 5),
          _balance(false, _coins),
        ],
      ),
    ),
  );

  Widget _nav() => Wood(
    bar: true,
    child: Row(
      children: [
        for (int i = 0; i < _pages.length; i++)
          Expanded(
            child: Semantics(
              selected: _page == i,
              button: true,
              child: InkWell(
                onTap: () => _go(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 170),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: i == _page ? const Color(0x44ffcf80) : null,
                    border: Border(
                      top: BorderSide(
                        width: 3,
                        color: i == _page ? gold : Colors.transparent,
                      ),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Badge(
                        isLabelVisible: i == 3 && _loaded && !_dailyClaimed,
                        child: Icon(
                          _icons[i],
                          size: 30,
                          color: i == _page
                              ? const Color(0xffffed98)
                              : const Color(0xffffad4e),
                          shadows: const [
                            Shadow(
                              color: Colors.black54,
                              blurRadius: 5,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      FittedBox(child: titleGold(_pages[i], size: 13)),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _panel(Widget child, {Color color = ink}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    margin: const EdgeInsets.only(bottom: 12),
    decoration: enamel(color),
    child: child,
  );
  Widget _ribbon(String title) => Container(
    margin: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
    padding: const EdgeInsets.all(10),
    decoration: enamel(const Color(0xffce650e), radius: 9),
    child: titleGold(title, size: 21),
  );
  Widget _pair(Widget a, Widget b) => Row(
    children: [
      Expanded(child: a),
      const SizedBox(width: 10),
      Expanded(child: b),
    ],
  );
  Widget _tabs(List<String> names) => Row(
    children: [
      for (int i = 0; i < names.length; i++)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: plaque(
              names[i],
              () => setState(() => _tab = i),
              color: _tab == i ? maple : ink,
              size: 14,
            ),
          ),
        ),
    ],
  );

  Widget _enter3D(int index, Widget child) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: Duration(milliseconds: 340 + index * 70),
    curve: Curves.easeOutBack,
    builder: (context, v, c) => Opacity(
      opacity: v.clamp(0.0, 1.0),
      child: Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.0014)
          ..translateByDouble(0.0, (1 - v) * 22, 0.0, 1.0)
          ..rotateX((1 - v) * 0.22),
        child: c,
      ),
    ),
    child: child,
  );

  List<Widget> _home() => [
    _enter3D(
      0,
      Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: gold.withValues(alpha: 0.35)),
                ),
                child: titleGold(_name, size: 19, lines: 1),
              ),
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: () => _go(3),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: enamel(const Color(0xff6b3a16), radius: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.star_rounded, color: gold, size: 20),
                  const SizedBox(width: 4),
                  titleGold('Lv $_stars', size: 14, color: gold),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
    const SizedBox(height: 12),
    _enter3D(
      1,
      InkWell(
        onTap: () => _go(3),
        borderRadius: BorderRadius.circular(16),
        child: _panel(
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: gold.withValues(alpha: 0.16),
                  border: Border.all(color: gold.withValues(alpha: 0.6)),
                ),
                child: const Icon(
                  Icons.workspace_premium,
                  size: 28,
                  color: gold,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleGold('CHESS PASS', color: gold, size: 18, lines: 1),
                    Text(
                      _dailyClaimed
                          ? 'Daily reward claimed'
                          : 'Tap to claim daily gift!',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: _dailyClaimed
                      ? Colors.white.withValues(alpha: 0.12)
                      : gold,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _dailyClaimed ? 'Claimed' : 'Claim',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: _dailyClaimed ? Colors.white : ink,
                  ),
                ),
              ),
              const SizedBox(width: 2),
              const Icon(Icons.chevron_right, color: gold),
            ],
          ),
          color: const Color(0xff5a3194),
        ),
      ),
    ),
    _enter3D(
      2,
      InkWell(
        onTap: _openClassicSelection,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: enamel(const Color(0xffb44b16), radius: 18),
          child: Column(
            children: [
              const SizedBox(height: 2),
              const _Floating3DHero(
                child: ArenaCrest(knights: true, height: 152),
              ),
              const SizedBox(height: 12),
              titleGold('Classic Chess', size: 30),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Live arenas  •  1 to 30 min',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xffffecd1),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              plaque(
                'Choose arena',
                _openClassicSelection,
                icon: Icons.public,
                size: 18,
              ),
            ],
          ),
        ),
      ),
    ),
    _enter3D(
      3,
      _pair(
        plaque('Vs AI', _chooseAi, icon: Icons.memory, color: sky),
        plaque(
          'Play Friend',
          _friendRoom,
          icon: Icons.people_alt,
          color: const Color(0xff9b48ad),
        ),
      ),
    ),
    const SizedBox(height: 12),
    _enter3D(
      4,
      _pair(
        plaque('Practice', () => _play('local'), color: const Color(0xff4a2417)),
        plaque(
          'Quick Chess',
          () => _openClassicSelection(1),
          color: const Color(0xff6c3419),
        ),
      ),
    ),
    const SizedBox(height: 12),
    _enter3D(
      5,
      _pair(
        plaque('My games', _games, color: const Color(0xff3e2017)),
        plaque('Rankings', _leaders, color: const Color(0xff522e12)),
      ),
    ),
    if (widget.canUseAssistant) ...[
      const SizedBox(height: 12),
      _enter3D(
        6,
        plaque(
          'Learn from AI',
          () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => LearnAiScreen(token: widget.token),
            ),
          ),
          color: sky,
        ),
      ),
    ],
  ];

  Widget _grid(int count, Widget Function(int) item) => LayoutBuilder(
    builder: (context, c) {
      final width = c.maxWidth;
      final cols =
          width < 290 || MediaQuery.textScalerOf(context).scale(14) > 19
          ? 2
          : 3;
      return Wrap(
        spacing: 8,
        runSpacing: 12,
        children: [
          for (int i = 0; i < count; i++)
            SizedBox(width: (width - 8 * (cols - 1)) / cols, child: item(i)),
        ],
      );
    },
  );

  Widget _card(
    String label,
    Widget art,
    Widget footer, {
    Color color = maple,
    bool selected = false,
    String? note,
  }) => Container(
    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 5),
    decoration: enamel(color, active: selected, radius: 12),
    child: Column(
      children: [
        SizedBox(
          height: 32,
          child: Center(
            child: FittedBox(child: titleGold(label, size: 15, color: gold)),
          ),
        ),
        if (note != null) FittedBox(child: titleGold(note, size: 11)),
        const SizedBox(height: 6),
        AspectRatio(aspectRatio: 1.15, child: art),
        const SizedBox(height: 10),
        footer,
      ],
    ),
  );

  List<Widget> _equipment() => [
    _tabs(['Pieces', 'Boards']),
    const SizedBox(height: 14),
    _grid(boards.length, (i) {
      final active = _styles[_tab] == i;
      final unlocked = _owned(i);
      return _card(
        (_tab == 0 ? pieces : boards)[i],
        _tab == 0
            ? knightPair(i)
            : Padding(
                padding: const EdgeInsets.all(7),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: gold, width: 2),
                  ),
                  child: Column(
                    children: [
                      for (int row = 0; row < 2; row++)
                        Expanded(
                          child: Row(
                            children: [
                              for (int col = 0; col < 2; col++)
                                Expanded(
                                  child: ColoredBox(
                                    color: Color(palettes[i][(row + col) % 2]),
                                    child: const SizedBox.expand(),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
        plaque(
          active
              ? 'Using'
              : unlocked
              ? 'Equip'
              : chests[tiers[i]],
          active
              ? null
              : () {
                  if (!unlocked) {
                    _go(4);
                    return;
                  }
                  final key = 'style_${_club!["id"]}_$_tab';
                  setState(() => _styles[_tab] = i);
                  SharedPreferences.getInstance().then(
                    (prefs) => prefs.setInt(key, i),
                  );
                },
          icon: unlocked ? null : Icons.lock,
          size: 12,
          color: unlocked ? moss : ink,
        ),
        selected: active,
        note: tiers[i] == 2
            ? 'EPIC'
            : tiers[i] == 1
            ? 'RARE'
            : 'STANDARD',
        color: tiers[i] == 2
            ? const Color(0xff992844)
            : tiers[i] == 1
            ? const Color(0xff985311)
            : maple,
      );
    }),
  ];

  List<Widget> _shop() => [
    _ribbon('Premium Chests'),
    _grid(3, (i) {
      final price = _club!['prices'][i] as int;
      final owned = (_club!['owned'] as List).contains('$i');
      final contents = [
        for (int j = 0; j < tiers.length; j++)
          if (tiers[j] == i) '${pieces[j]} + ${boards[j]}',
      ].join('\n');
      return _card(
        '${chests[i]} Chest',
        InkWell(
          onTap: () => showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(chests[i]),
              content: Text(contents),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('OK'),
                ),
              ],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(painter: Treasure(i)),
              const Align(
                alignment: Alignment.topRight,
                child: Icon(Icons.info, color: Colors.white, size: 19),
              ),
            ],
          ),
        ),
        plaque(
          owned ? 'Owned' : '$price',
          owned
              ? null
              : () => _send(
                  'chest',
                  tier: i,
                  confirm:
                      'Spend $price gems to permanently unlock these piece and board sets?\n\n$contents',
                ),
          icon: owned ? null : Icons.diamond,
          size: 14,
        ),
      );
    }),
    _ribbon('Gems'),
    titleGold('Exchange earned coins for gems', size: 15),
    const SizedBox(height: 12),
    _grid((_club!['packs'] as List).length, (i) {
      final gems = _club!['packs'][i] as int;
      final cost = gems * (_club!['coinsPerGem'] as int);
      return _card(
        '$gems Gems',
        CustomPaint(painter: Treasure(-i - 1)),
        plaque(
          '$cost',
          () => _send(
            'exchange',
            tier: gems,
            confirm: 'Exchange $cost coins for $gems gems?',
          ),
          icon: Icons.monetization_on,
          size: 14,
        ),
      );
    }),
  ];
  Future<void> _addFriend() async {
    String code = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add a friend'),
        content: TextField(
          autofocus: true,
          maxLength: 36,
          onChanged: (v) => code = v.trim(),
          decoration: const InputDecoration(labelText: 'Player code'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Send request'),
          ),
        ],
      ),
    );
    if (!mounted || ok != true) return;
    if (!RegExp(
      r'^[a-fA-F0-9]{8}(-[a-fA-F0-9]{4}){3}-[a-fA-F0-9]{12}$',
    ).hasMatch(code)) {
      _note('Paste the full player code.');
      return;
    }
    await _send('request', peer: code);
  }

  List<Widget> _friends() {
    final contacts = (_club!['contacts'] as List).where((v) {
      final status = v['status'] as String;
      return (_tab == 2
              ? status == 'pending' || status.contains(':')
              : status != 'pending') &&
          (v['name'] as String).toLowerCase().contains(_filter.toLowerCase());
    }).toList();
    return [
      _tabs(['Challenge', 'Gifts', 'Inbox']),
      const SizedBox(height: 14),
      if (_tab == 0) ...[
        _panel(
          Column(
            children: [
              titleGold('Invite your friends!'),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: gold.withValues(alpha: .35)),
                ),
                child: Column(
                  children: [
                    const Text(
                      'My Player Code',
                      style: TextStyle(fontSize: 11, color: Colors.white60),
                    ),
                    const SizedBox(height: 4),
                    SelectableText(
                      _club!['id'].toString(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12,
                        fontFamily: 'monospace',
                        color: gold,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _pair(
                plaque(
                  'Copy my code',
                  () async {
                    await Clipboard.setData(ClipboardData(text: _club!['id']));
                    _note('Player code copied');
                  },
                  color: sky,
                  size: 13,
                ),
                plaque('Add friend', _addFriend, color: maple, size: 13),
              ),
              TextButton(
                onPressed: _friendRoom,
                child: const Text('Create or join a room'),
              ),
              TextField(
                onChanged: (v) => setState(() => _filter = v.trim()),
                decoration: const InputDecoration(
                  hintText: 'Search friends',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ],
          ),
        ),
      ],
      if (_tab == 1) ...[
        const Text('Send 10 of your coins to one friend per UTC day.'),
        const SizedBox(height: 12),
      ],
      for (final v in contacts)
        _panel(
          Builder(
            builder: (_) {
              final status = v['status'] as String;
              final peer = v['peer'] as String;
              final name = v['name'] as String;
              return Column(
                children: [
                  Row(
                    children: [
                      const CircleAvatar(
                        backgroundColor: maple,
                        child: Icon(Icons.person, color: gold),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            titleGold(name, lines: 1),
                            Row(
                              children: [
                                Icon(
                                  Icons.circle,
                                  size: 8,
                                  color: v['online'] == true
                                      ? const Color(0xFF4ADE80)
                                      : Colors.white38,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  v['online'] == true ? 'Online' : 'Offline',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: v['online'] == true
                                        ? const Color(0xFF4ADE80)
                                        : Colors.white54,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove',
                        onPressed: () => _send(
                          'remove',
                          peer: peer,
                          confirm: 'Remove $name from your list?',
                        ),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (status == 'pending')
                    _pair(
                      plaque('Accept', () => _send('accept', peer: peer)),
                      plaque(
                        'Delete',
                        () => _send(
                          'remove',
                          peer: peer,
                          confirm: 'Delete friend request from $name?',
                        ),
                        color: maple,
                      ),
                    )
                  else if (status == 'sent')
                    _pair(
                      const Center(child: Text('Request sent')),
                      plaque(
                        'Cancel',
                        () => _send(
                          'remove',
                          peer: peer,
                          confirm: 'Cancel friend request to $name?',
                        ),
                        color: maple,
                      ),
                    )
                  else if (_tab == 1)
                    plaque(
                      'Send gift',
                      () => _send(
                        'gift',
                        peer: peer,
                        confirm: 'Send 10 coins to $name?',
                      ),
                    )
                  else if (status.contains(':'))
                    _pair(
                      plaque('Join game', () => _play(status.split(':').last)),
                      plaque(
                        'Clear invite',
                        () => _send('close', peer: peer),
                        color: maple,
                      ),
                    )
                  else
                    plaque(
                      'Challenge',
                      () => _send('challenge', peer: peer),
                      color: sky,
                    ),
                ],
              );
            },
          ),
        ),
      if (_tab == 2)
        for (final gift in _club!['inbox'])
          _panel(
            ListTile(
              leading: const Icon(Icons.card_giftcard, color: gold),
              title: Text('${gift["detail"]} sent you ${gift["delta"]} coins'),
              subtitle: Text(gift['at'].toString().split('T').first),
            ),
          ),
      if (contacts.isEmpty && (_tab != 2 || (_club!['inbox'] as List).isEmpty))
        _panel(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: titleGold(
              _tab == 2
                  ? 'Your inbox is empty'
                  : _filter.isNotEmpty
                  ? 'No matching friends'
                  : 'Add a friend to get started.',
            ),
          ),
        ),
      TextButton.icon(
        onPressed: _loadClub,
        icon: const Icon(Icons.refresh),
        label: const Text('Refresh'),
      ),
    ];
  }

  List<Widget> _events() => [
    _ribbon('Chess Pass'),
    _panel(
      Column(
        children: [
          const Icon(Icons.stars_rounded, size: 72, color: gold),
          titleGold('Level $_stars', size: 24),
          const SizedBox(height: 12),
          if (_club != null) ...[
            LinearProgressIndicator(
              value: (_club!['wins'] % 3) / 3,
              minHeight: 10,
              borderRadius: BorderRadius.circular(8),
            ),
            const SizedBox(height: 10),
            Text('${_club!["wins"] % 3} / 3 wins  •  Reward 5 gems'),
          ],
          const SizedBox(height: 12),
          const Text(
            'Win three arena games to level up. Each game must last at least 10 half-moves.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          plaque('Play arena', _openClassicSelection),
        ],
      ),
      color: const Color(0xff623681),
    ),
    _panel(
      Column(
        children: [
          titleGold('Daily bonus', size: 21),
          const SizedBox(height: 10),
          plaque(
            _dailyClaimed
                ? 'Collected'
                : _claiming
                ? 'Checking…'
                : 'Claim 200 coins',
            _dailyClaimed || _claiming ? null : _claimDailyReward,
            icon: Icons.monetization_on,
          ),
        ],
      ),
    ),
    plaque('Rankings', _leaders, icon: Icons.emoji_events, color: maple),
  ];

  @override
  Widget build(BuildContext context) {
    final body = switch (_page) {
      0 => _home(),
      3 => _events(),
      _ when _club == null => <Widget>[],
      1 => _friends(),
      2 => _equipment(),
      _ => _shop(),
    };
    return PopScope<Object?>(
      canPop: _page == 0,
      onPopInvokedWithResult: (popped, result) {
        if (!popped) _go(0);
      },
      child: Scaffold(
        bottomNavigationBar: SafeArea(top: false, child: _nav()),
        body: Wood(
          child: SafeArea(
            child: Column(
              children: [
                _header(),
                if (_pending ||
                    (_page != 0 && _club == null && _clubError == null))
                  const LinearProgressIndicator(),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: RefreshIndicator(
                        onRefresh: () async {
                          await _syncFromBackend();
                          if (mounted && _page != 0) await _loadClub();
                        },
                        child: AbsorbPointer(
                          absorbing: _pending,
                          child: ListView(
                            key: ValueKey('$_page/$_tab'),
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
                            children: [
                              if (_page != 0 && _clubError != null)
                                _panel(
                                  Column(
                                    children: [
                                      Text(_clubError!),
                                      TextButton(
                                        onPressed: _loadClub,
                                        child: const Text('Retry'),
                                      ),
                                    ],
                                  ),
                                ),
                              ...body,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Floating3DHero extends StatefulWidget {
  const _Floating3DHero({required this.child});
  final Widget child;

  @override
  State<_Floating3DHero> createState() => _Floating3DHeroState();
}

class _Floating3DHeroState extends State<_Floating3DHero>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _ctrl,
    builder: (_, child) {
      final v = Curves.easeInOutSine.transform(_ctrl.value);
      final angle = (v - 0.5) * 0.08;
      final dy = (v - 0.5) * -7.0;
      return Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.0014)
          ..translateByDouble(0.0, dy, 0.0, 1.0)
          ..rotateY(angle)
          ..rotateX(-angle * 0.5),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: gold.withValues(alpha: 0.16 + v * 0.14),
                blurRadius: 20,
                spreadRadius: 1,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: child,
        ),
      );
    },
    child: widget.child,
  );
}
