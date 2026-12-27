import 'package:shared_preferences/shared_preferences.dart';
import 'ai.dart';
import 'config.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'chess_piece_3d.dart';
import 'classic_chess_selection_screen.dart';
import 'leaderboard_screen.dart';
import 'learn_ai_screen.dart';
import 'profile_screen.dart';

class ChessLobbyScreen extends StatefulWidget {
  final String displayName;
  final String token;
  final bool isOwner;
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
    required this.displayName,
    required this.token,
    required this.isOwner,
    required this.onPlay,
    required this.onLogout,
  });

  @override
  State<ChessLobbyScreen> createState() => _ChessLobbyScreenState();
}

class _ChessLobbyScreenState extends State<ChessLobbyScreen> {
  int _gems = 0;
  int _coins = 0;
  int _stars = 1;

  bool _soundOn = true;
  bool _board3d = true;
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
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _soundOn = prefs.getBool('board_sound') ?? true;
      _board3d = prefs.getBool('board_tilt') ?? true;
    });
  }

  Future<void> _saveSetting(String name, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(name, value);
  }

  Future<void> _syncFromBackend() async {
    try {
      final res = await http
          .get(
            Uri.parse('$apiBase/api/profile'),
            headers: {'Authorization': 'Bearer ${widget.token}'},
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) throw Exception();
      final data = jsonDecode(res.body);
      if (!mounted) return;
      setState(() {
        _name = data['displayName'];
        _avatar = data['avatarKey'];
        _coins = data['coins'];
        _stars = data['stars'];
        _gems = data['gems'];
        _dailyClaimed = data['dailyClaimed'] == true;
        _loaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loaded = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Profile unavailable'),
          action: SnackBarAction(label: 'Retry', onPressed: _syncFromBackend),
        ),
      );
    }
  }

  Future<void> _claimDailyReward() async {
    if (_claiming) return;
    setState(() => _claiming = true);
    try {
      final response = await http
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
    if (mounted) _syncFromBackend();
  }

  Future<void> _openClassicSelection() async {
    final selected = await Navigator.of(context).push<ClassicCategory>(
      MaterialPageRoute(
        builder: (_) => ClassicChessSelectionScreen(playerBalance: _coins),
      ),
    );
    if (!mounted || selected == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Searching ${selected.stateName} (${selected.formattedStake}) match...',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
    await _play('random');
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

  Widget _currencyPill({
    required IconData icon,
    required Color iconColor,
    required String value,
    required VoidCallback onAdd,
  }) {
    return Container(
      width: 108,
      padding: const EdgeInsets.fromLTRB(6, 3, 3, 3),
      decoration: BoxDecoration(
        color: const Color(0xFF0A1438).withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x663B82F6), width: 1),
      ),
      child: Row(
        children: [
          Icon(icon, color: iconColor, size: 17),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          ),
          GestureDetector(
            onTap: onAdd,
            child: Container(
              width: 20,
              height: 20,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [Color(0xFF4ADE80), Color(0xFF16A34A)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
              child: const Icon(Icons.add, color: Colors.white, size: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniActionButton(
    IconData icon,
    String title,
    String sub,
    VoidCallback onTap,
  ) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF1E3A8A), Color(0xFF112052)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: const Color(0xFF3B82F6).withValues(alpha: 0.7),
            ),
          ),
          child: Column(
            children: [
              Icon(icon, color: const Color(0xFFFFB82E), size: 22),
              const SizedBox(height: 4),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                sub,
                style: const TextStyle(color: Colors.white70, fontSize: 9),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _modeBanner({
    required String title,
    required List<Color> colors,
    required VoidCallback onTap,
    required Widget trailing,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        height: 76,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: colors,
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFFDF8A), width: 2),
          boxShadow: const [
            BoxShadow(
              color: Colors.black54,
              blurRadius: 8,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                ),
              ),
            ),
            trailing,
          ],
        ),
      ),
    );
  }

  Widget _smallModeCard({
    required String title,
    required List<Color> colors,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          height: 68,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: colors,
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white38, width: 1.5),
            boxShadow: const [
              BoxShadow(
                color: Colors.black45,
                blurRadius: 6,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Icon(icon, color: Colors.white, size: 28),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF14296B), Color(0xFF0B1437), Color(0xFF060B21)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Top bar matching Chess Master design
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF102057), Color(0xFF0A1438)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  border: Border(
                    bottom: BorderSide(color: Color(0x663B82F6), width: 1.2),
                  ),
                ),
                child: Row(
                  children: [
                    // Profile pill card
                    Expanded(
                      child: GestureDetector(
                        onTap: _profile,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFF0B163C,
                            ).withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(36),
                            border: Border.all(
                              color: const Color(0x883B82F6),
                              width: 1.2,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(2.2),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: const LinearGradient(
                                    colors: [Colors.white, Color(0xFF60A5FA)],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(
                                        0xFF3B82F6,
                                      ).withValues(alpha: 0.55),
                                      blurRadius: 8,
                                    ),
                                  ],
                                ),
                                child: CircleAvatar(
                                  radius: 21,
                                  backgroundColor: const Color(0xFF2563EB),
                                  child:
                                      RegExp(
                                        r'^[wb][kqnbr]$',
                                      ).hasMatch(_avatar ?? '')
                                      ? ChessPiece3D(
                                          isWhite: _avatar![0] == 'w',
                                          type: _avatar![1],
                                        )
                                      : Text(
                                          _name.isNotEmpty
                                              ? _name[0].toUpperCase()
                                              : 'P',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w900,
                                            fontSize: 18,
                                          ),
                                        ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _name,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.workspace_premium,
                                          size: 13,
                                          color: Color(0xFFFFB82E),
                                        ),
                                        const SizedBox(width: 3),
                                        Text(
                                          'Level $_stars',
                                          style: const TextStyle(
                                            color: Color(0xFFE2E8F0),
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: Container(
                                        height: 6,
                                        width: double.infinity,
                                        color: const Color(0xFF172554),
                                        child: FractionallySizedBox(
                                          alignment: Alignment.centerLeft,
                                          widthFactor:
                                              (_stars.clamp(1, 5)) / 5.0,
                                          child: Container(
                                            decoration: const BoxDecoration(
                                              gradient: LinearGradient(
                                                colors: [
                                                  Color(0xFFFFD56B),
                                                  Color(0xFFF59E0B),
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
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Stacked Coins & Gems pills
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _currencyPill(
                          icon: Icons.monetization_on,
                          iconColor: const Color(0xFFFFC12E),
                          value: _loaded ? '$_coins' : '--',
                          onAdd: _claimDailyReward,
                        ),
                        const SizedBox(height: 5),
                        _currencyPill(
                          icon: Icons.diamond,
                          iconColor: const Color(0xFF38BDF8),
                          value: _loaded ? '$_gems' : '--',
                          onAdd: _claimDailyReward,
                        ),
                      ],
                    ),
                    const SizedBox(width: 8),
                    // Circular Settings button
                    GestureDetector(
                      onTap: _openSettings,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF102057),
                          border: Border.all(
                            color: const Color(0x883B82F6),
                            width: 1.4,
                          ),
                        ),
                        child: const Icon(
                          Icons.settings,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      Image.asset(
                        'assets/chess_academy_logo.png',
                        height: 150,
                        fit: BoxFit.contain,
                      ),
                      const SizedBox(height: 22),
                      _modeBanner(
                        title: 'Classic Chess',
                        colors: const [Color(0xFF22C55E), Color(0xFF15803D)],
                        onTap: _openClassicSelection,
                        trailing: const SizedBox(
                          width: 96,
                          height: 58,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              SizedBox(
                                width: 30,
                                height: 44,
                                child: ChessPiece3D(isWhite: false, type: 'b'),
                              ),
                              SizedBox(
                                width: 38,
                                height: 56,
                                child: ChessPiece3D(isWhite: true, type: 'k'),
                              ),
                              SizedBox(
                                width: 28,
                                height: 42,
                                child: ChessPiece3D(isWhite: false, type: 'r'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _modeBanner(
                        title: 'Quick Chess',
                        colors: const [Color(0xFF3B82F6), Color(0xFF1D4ED8)],
                        onTap: () => _play('random'),
                        trailing: const SizedBox(
                          width: 72,
                          height: 54,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              SizedBox(
                                width: 28,
                                height: 40,
                                child: ChessPiece3D(isWhite: true, type: 'p'),
                              ),
                              SizedBox(
                                width: 40,
                                height: 52,
                                child: ChessPiece3D(isWhite: false, type: 'n'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _smallModeCard(
                            title: 'Vs AI',
                            colors: const [
                              Color(0xFF8B5CF6),
                              Color(0xFF5B21B6),
                            ],
                            icon: Icons.computer,
                            onTap: _chooseAi,
                          ),
                          const SizedBox(width: 10),
                          _smallModeCard(
                            title: 'Play\nFriend',
                            colors: const [
                              Color(0xFFF59E0B),
                              Color(0xFFB45309),
                            ],
                            icon: Icons.group,
                            onTap: _friendRoom,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _modeBanner(
                        title: 'Learn from AI',
                        colors: const [Color(0xFF06B6D4), Color(0xFF0E7490)],
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const LearnAiScreen(),
                          ),
                        ),
                        trailing: const Icon(
                          Icons.school,
                          color: Colors.white,
                          size: 38,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          _miniActionButton(
                            Icons.monetization_on,
                            'Daily bonus',
                            _claiming
                                ? 'Checking...'
                                : _dailyClaimed
                                ? 'Collected'
                                : '200 coins',
                            _claimDailyReward,
                          ),
                          const SizedBox(width: 8),
                          _miniActionButton(
                            Icons.history,
                            'My games',
                            'Resume',
                            _games,
                          ),
                          const SizedBox(width: 8),
                          _miniActionButton(
                            Icons.emoji_events,
                            'Rankings',
                            'Top players',
                            _leaders,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: const BoxDecoration(
                  color: Color(0xFF0D1940),
                  border: Border(
                    top: BorderSide(color: Color(0xFF3B82F6), width: 1.5),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _navItem(_friendRoom, Icons.people, 'Friends'),
                    _navItem(_games, Icons.history, 'Games'),
                    _navItem(_leaders, Icons.emoji_events, 'Rankings'),
                    _navItem(_profile, Icons.person, 'Profile'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem(VoidCallback action, IconData icon, String label) {
    return InkWell(
      onTap: action,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white70, size: 24),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              color: Colors.white70,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
