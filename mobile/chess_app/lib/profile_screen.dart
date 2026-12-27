import 'config.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'chess_piece_3d.dart';

class ProfileScreen extends StatefulWidget {
  final String displayName;
  final String token;
  final bool isOwner;
  final int stars;
  final int coins;

  const ProfileScreen({
    super.key,
    required this.displayName,
    required this.token,
    required this.isOwner,
    required this.stars,
    required this.coins,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const _avatarOptions = [
    (id: 'wk', label: 'White King', isWhite: true, type: 'k'),
    (id: 'wq', label: 'White Queen', isWhite: true, type: 'q'),
    (id: 'wn', label: 'White Knight', isWhite: true, type: 'n'),
    (id: 'wb', label: 'White Bishop', isWhite: true, type: 'b'),
    (id: 'wr', label: 'White Rook', isWhite: true, type: 'r'),
    (id: 'bk', label: 'Black King', isWhite: false, type: 'k'),
    (id: 'bq', label: 'Black Queen', isWhite: false, type: 'q'),
    (id: 'bn', label: 'Black Knight', isWhite: false, type: 'n'),
    (id: 'bb', label: 'Black Bishop', isWhite: false, type: 'b'),
    (id: 'br', label: 'Black Rook', isWhite: false, type: 'r'),
  ];

  int _tab = 0;
  String? _selectedAvatarId;
  String _serverRank = 'Beginner';
  int _gamesPlayed = 0;
  int _gamesWon = 0;
  double _winRate = 0;
  int _currentStreak = 0;
  int _bestStreak = 0;
  int _compPlayed = 0;
  int _compWon = 0;
  int _serverStars = 1;
  String _playerId = '';
  late String _currentName;
  String _worldRank = '-';

  @override
  void initState() {
    super.initState();
    _currentName = widget.displayName;
    _fetchProfile();
  }

  Future<void> _editName() async {
    final controller = TextEditingController(text: _currentName);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1F1610),
        title: const Text(
          'Change Display Name',
          style: TextStyle(color: Color(0xFFD4AF37)),
        ),
        content: TextField(
          controller: controller,
          maxLength: 40,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'Enter new name',
            hintStyle: TextStyle(color: Colors.white38),
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Colors.white60),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFD4AF37),
              foregroundColor: const Color(0xFF121212),
            ),
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (newName == null || newName.length < 2) return;
    try {
      final res = await http.put(
        Uri.parse('$apiBase/api/profile/name'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${widget.token}',
        },
        body: jsonEncode({'displayName': newName}),
      );
      if (res.statusCode == 200 && mounted) {
        setState(() => _currentName = newName);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Name updated to $newName!')));
      } else if (mounted) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        final msg =
            body['error']?.toString() ??
            'That display name is already taken. Please choose another.';
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: const Color(0xFF1F1610),
            title: const Text(
              'Name Already Exists',
              style: TextStyle(color: Colors.redAccent),
            ),
            content: Text(msg, style: const TextStyle(color: Colors.white70)),
            actions: [
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFD4AF37),
                  foregroundColor: const Color(0xFF121212),
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to update name on server.')),
        );
      }
    }
  }

  Future<void> _fetchProfile() async {
    try {
      final res = await http.get(
        Uri.parse('$apiBase/api/profile'),
        headers: {'Authorization': 'Bearer ${widget.token}'},
      );
      if (res.statusCode != 200 || !mounted) return;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      setState(() {
        _currentName = data['displayName'] ?? _currentName;
        _selectedAvatarId = _avatarOptions.any((a) => a.id == data['avatarKey'])
            ? data['avatarKey']
            : null;
        _playerId = (data['id']?.toString() ?? '')
            .split('-')
            .first
            .toUpperCase();
        _serverRank = data['rank']?.toString() ?? 'Beginner';
        _gamesPlayed = (data['gamesPlayed'] as num?)?.toInt() ?? 0;
        _gamesWon = (data['gamesWon'] as num?)?.toInt() ?? 0;
        _winRate = (data['winRate'] as num?)?.toDouble() ?? 0;
        _currentStreak = (data['currentWinStreak'] as num?)?.toInt() ?? 0;
        _bestStreak = (data['bestWinStreak'] as num?)?.toInt() ?? 0;
        _compPlayed = (data['computerGamesPlayed'] as num?)?.toInt() ?? 0;
        _compWon = (data['computerGamesWon'] as num?)?.toInt() ?? 0;
        _serverStars = (data['stars'] as num?)?.toInt() ?? widget.stars;
        _worldRank = data['worldRank']?.toString() ?? '-';
      });
    } catch (_) {
      // Keep default values if backend is unreachable
    }
  }

  Future<void> _selectAvatar(String id) async {
    try {
      final res = await http
          .put(
            Uri.parse('$apiBase/api/profile/avatar'),
            headers: {
              'Authorization': 'Bearer ${widget.token}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'avatarKey': id}),
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) throw Exception();
      if (mounted) setState(() => _selectedAvatarId = id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Avatar could not be saved.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF4A2511), Color(0xFF2B140A), Color(0xFF1A0D07)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Top bar
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: const BoxDecoration(
                  color: Color(0xFF6B3E1E),
                  border: Border(
                    bottom: BorderSide(color: Color(0xFFD4AF37), width: 1.5),
                  ),
                ),
                child: const Row(
                  children: [
                    Text(
                      'Profile',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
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
                      // Profile summary card
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.black38,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 78,
                              height: 78,
                              decoration: BoxDecoration(
                                color: const Color(0xFF1E3A5F),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFFD4AF37),
                                  width: 2.5,
                                ),
                              ),
                              child: Center(
                                child: _selectedAvatarId != null
                                    ? Padding(
                                        padding: const EdgeInsets.all(6),
                                        child: ChessPiece3D(
                                          isWhite: _selectedAvatarId!
                                              .startsWith('w'),
                                          type: _selectedAvatarId!.substring(1),
                                        ),
                                      )
                                    : Text(
                                        widget.displayName.isNotEmpty
                                            ? widget.displayName[0]
                                                  .toUpperCase()
                                            : 'P',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 34,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Text(
                                        '🇮🇳',
                                        style: TextStyle(fontSize: 22),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '$_currentName${widget.isOwner ? " (OWNER)" : ""}',
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 17,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            Text(
                                              'ID: ${_playerId.isNotEmpty ? _playerId : "..."}',
                                              style: const TextStyle(
                                                color: Color(0xFFFFD76B),
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      GestureDetector(
                                        onTap: _editName,
                                        child: Container(
                                          width: 30,
                                          height: 30,
                                          decoration: BoxDecoration(
                                            gradient: const LinearGradient(
                                              colors: [
                                                Color(0xFF38BDF8),
                                                Color(0xFF1D4ED8),
                                              ],
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                            border: Border.all(
                                              color: Colors.white70,
                                              width: 1,
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.edit,
                                            color: Colors.white,
                                            size: 17,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    'Rank: $_serverRank',
                                    style: const TextStyle(
                                      color: Color(0xFFFFD76B),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          child: LinearProgressIndicator(
                                            value: (_serverStars / 5).clamp(
                                              0.0,
                                              1.0,
                                            ),
                                            minHeight: 10,
                                            backgroundColor: Colors.black45,
                                            valueColor:
                                                const AlwaysStoppedAnimation(
                                                  Color(0xFFFFC107),
                                                ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFD4AF37),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.star,
                                              size: 12,
                                              color: Color(0xFF121212),
                                            ),
                                            Text(
                                              '$_serverStars',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF121212),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 14),

                      // Tabs
                      Row(
                        children: [
                          _tabButton(0, 'Info'),
                          const SizedBox(width: 6),
                          _tabButton(1, 'Avatars'),
                          const SizedBox(width: 6),
                          _tabButton(2, 'Frames'),
                        ],
                      ),

                      const SizedBox(height: 12),

                      if (_tab == 0) ...[
                        // Equipped pieces & board
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                height: 112,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.black38,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.white12),
                                ),
                                child: const Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        SizedBox(
                                          width: 44,
                                          height: 44,
                                          child: ChessPiece3D(
                                            isWhite: true,
                                            type: 'n',
                                          ),
                                        ),
                                        SizedBox(
                                          width: 44,
                                          height: 44,
                                          child: ChessPiece3D(
                                            isWhite: false,
                                            type: 'n',
                                          ),
                                        ),
                                      ],
                                    ),
                                    SizedBox(height: 6),
                                    Text(
                                      'Marl • STANDARD',
                                      style: TextStyle(
                                        color: Color(0xFFFFD76B),
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Container(
                                height: 112,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.black38,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.white12),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    SizedBox(
                                      width: 52,
                                      height: 52,
                                      child: GridView.count(
                                        crossAxisCount: 2,
                                        physics:
                                            const NeverScrollableScrollPhysics(),
                                        children: const [
                                          ColoredBox(color: Color(0xFFD5D7DA)),
                                          ColoredBox(color: Color(0xFF5A5D62)),
                                          ColoredBox(color: Color(0xFF5A5D62)),
                                          ColoredBox(color: Color(0xFFD5D7DA)),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    const Text(
                                      'Slate • STANDARD',
                                      style: TextStyle(
                                        color: Color(0xFFFFD76B),
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 12),

                        // Total winnings
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: Colors.black38,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'Coin balance: ${widget.coins}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Icon(
                                Icons.monetization_on,
                                color: Color(0xFFFFD700),
                                size: 22,
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 12),

                        // Stats card
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.black38,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _StatLine(
                                label: 'Games Won',
                                value: '$_gamesWon out of $_gamesPlayed',
                              ),
                              _StatLine(
                                label: 'Win Rate',
                                value: '${_winRate.toStringAsFixed(1)}%',
                              ),
                              _StatLine(
                                label: 'Current Win Streak',
                                value: '$_currentStreak',
                              ),
                              _StatLine(
                                label: 'Best Win Streak',
                                value: '$_bestStreak',
                              ),
                              _StatLine(
                                label: 'World Rank Record',
                                value: _worldRank,
                              ),
                              const Divider(color: Colors.white24, height: 18),
                              _StatLine(
                                label: 'Computer Wins (Separate)',
                                value: '$_compWon out of $_compPlayed',
                              ),
                            ],
                          ),
                        ),
                      ] else if (_tab == 1) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.black38,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Column(
                            children: [
                              const Text(
                                'Choose an approved safe chess avatar:',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 12),
                              GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                gridDelegate:
                                    const SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: 5,
                                      crossAxisSpacing: 8,
                                      mainAxisSpacing: 8,
                                    ),
                                itemCount: _avatarOptions.length,
                                itemBuilder: (context, index) {
                                  final opt = _avatarOptions[index];
                                  final selected = _selectedAvatarId == opt.id;
                                  return GestureDetector(
                                    onTap: () => _selectAvatar(opt.id),
                                    child: Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: selected
                                            ? const Color(
                                                0xFFD4AF37,
                                              ).withValues(alpha: 0.25)
                                            : Colors.black26,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: selected
                                              ? const Color(0xFFD4AF37)
                                              : Colors.white24,
                                          width: selected ? 2 : 1,
                                        ),
                                      ),
                                      child: ChessPiece3D(
                                        isWhite: opt.isWhite,
                                        type: opt.type,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ] else ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: Colors.black38,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: const Text(
                            'More profile frames unlock as you earn Star Levels!',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white70),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // Back button bar
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: const BoxDecoration(
                  color: Color(0xFF3E2212),
                  border: Border(
                    top: BorderSide(color: Color(0xFF8C5A30), width: 1.5),
                  ),
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF9C5E31),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('Back'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabButton(int index, String label) {
    final active = _tab == index;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() => _tab = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: active ? const Color(0xFFB35D28) : const Color(0xFF4A2511),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: active ? const Color(0xFFFFD76B) : Colors.white24,
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: active ? Colors.white : Colors.white60,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}

class _StatLine extends StatelessWidget {
  final String label;
  final String value;

  const _StatLine({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: RichText(
        text: TextSpan(
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            TextSpan(
              text: value,
              style: const TextStyle(
                color: Color(0xFFFFD76B),
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
