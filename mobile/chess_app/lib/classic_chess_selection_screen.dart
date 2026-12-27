import 'package:flutter/material.dart';

class ClassicCategory {
  final int stake;
  final String stateName;
  final String subtitle;
  final String badge;
  final IconData icon;
  final List<Color> gradientColors;
  final Color accentColor;

  const ClassicCategory({
    required this.stake,
    required this.stateName,
    required this.subtitle,
    required this.badge,
    required this.icon,
    required this.gradientColors,
    required this.accentColor,
  });

  String get formattedStake {
    final s = stake.toString();
    final buffer = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      final posFromEnd = s.length - i;
      buffer.write(s[i]);
      if (posFromEnd > 1 && posFromEnd % 3 == 1) {
        buffer.write(',');
      }
    }
    return '\$$buffer';
  }
}

const List<ClassicCategory> kClassicCategories = [
  ClassicCategory(
    stake: 100,
    stateName: 'Goa',
    subtitle: 'Coastal Breeze Arena',
    badge: 'STARTER',
    icon: Icons.beach_access_rounded,
    gradientColors: [Color(0xFF0E7490), Color(0xFF155E75), Color(0xFF083344)],
    accentColor: Color(0xFF67E8F9),
  ),
  ClassicCategory(
    stake: 250,
    stateName: 'Kerala',
    subtitle: 'Backwater Mist Court',
    badge: 'ROOKIE',
    icon: Icons.eco_rounded,
    gradientColors: [Color(0xFF15803D), Color(0xFF166534), Color(0xFF052E16)],
    accentColor: Color(0xFF86EFAC),
  ),
  ClassicCategory(
    stake: 500,
    stateName: 'Rajasthan',
    subtitle: 'Desert Royal Palace',
    badge: 'CHALLENGER',
    icon: Icons.fort_rounded,
    gradientColors: [Color(0xFFD97706), Color(0xFFB45309), Color(0xFF451A03)],
    accentColor: Color(0xFFFDE68A),
  ),
  ClassicCategory(
    stake: 1000,
    stateName: 'Himachal',
    subtitle: 'Alpine Peak Sanctuary',
    badge: 'SKILLED',
    icon: Icons.terrain_rounded,
    gradientColors: [Color(0xFF2563EB), Color(0xFF1E40AF), Color(0xFF172554)],
    accentColor: Color(0xFF93C5FD),
  ),
  ClassicCategory(
    stake: 2500,
    stateName: 'Punjab',
    subtitle: 'Golden Harvest Hall',
    badge: 'VETERAN',
    icon: Icons.wb_sunny_rounded,
    gradientColors: [Color(0xFFEA580C), Color(0xFFC2410C), Color(0xFF431407)],
    accentColor: Color(0xFFFDBA74),
  ),
  ClassicCategory(
    stake: 5000,
    stateName: 'Maharashtra',
    subtitle: 'Metro Skyline Club',
    badge: 'PRO',
    icon: Icons.location_city_rounded,
    gradientColors: [Color(0xFF4F46E5), Color(0xFF3730A3), Color(0xFF1E1B4B)],
    accentColor: Color(0xFFA5B4FC),
  ),
  ClassicCategory(
    stake: 10000,
    stateName: 'Karnataka',
    subtitle: 'Silicon Heights Lounge',
    badge: 'MASTER',
    icon: Icons.memory_rounded,
    gradientColors: [Color(0xFF7C3AED), Color(0xFF5B21B6), Color(0xFF2E1065)],
    accentColor: Color(0xFFD8B4FE),
  ),
  ClassicCategory(
    stake: 25000,
    stateName: 'Tamil Nadu',
    subtitle: 'Temple Bronze Sanctum',
    badge: 'GRAND',
    icon: Icons.account_balance_rounded,
    gradientColors: [Color(0xFFBE123C), Color(0xFF9F1239), Color(0xFF4C0519)],
    accentColor: Color(0xFFFDA4AF),
  ),
  ClassicCategory(
    stake: 50000,
    stateName: 'Sikkim',
    subtitle: 'Mystic Glacier Summit',
    badge: 'ELITE',
    icon: Icons.ac_unit_rounded,
    gradientColors: [Color(0xFF0284C7), Color(0xFF0369A1), Color(0xFF0C4A6E)],
    accentColor: Color(0xFF7DD3FC),
  ),
  ClassicCategory(
    stake: 100000,
    stateName: 'Delhi',
    subtitle: 'Imperial Crown Arena',
    badge: 'LEGEND',
    icon: Icons.workspace_premium_rounded,
    gradientColors: [Color(0xFF1F2937), Color(0xFF3F2E0F), Color(0xFF0F172A)],
    accentColor: Color(0xFFFFD54F),
  ),
];

class ClassicChessSelectionScreen extends StatelessWidget {
  final int playerBalance;

  const ClassicChessSelectionScreen({
    super.key,
    required this.playerBalance,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF07112B), Color(0xFF0D1E4D), Color(0xFF060E24)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 16, 6),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Classic Chess',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                            ),
                          ),
                          Text(
                            'Select your stake & state arena (\$100 – \$100,000) • Balance: \$$playerBalance',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
                  itemCount: kClassicCategories.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final category = kClassicCategories[index];
                    final canAfford = playerBalance >= category.stake;
                    return _CategoryCard(
                      category: category,
                      tierNumber: index + 1,
                      canAfford: canAfford,
                      onTap: () {
                        if (!canAfford) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Insufficient balance for ${category.stateName} (${category.formattedStake}). You have \$$playerBalance.',
                              ),
                              backgroundColor: const Color(0xFF991B1B),
                            ),
                          );
                          return;
                        }
                        Navigator.of(context).pop(category);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  final ClassicCategory category;
  final int tierNumber;
  final bool canAfford;
  final VoidCallback onTap;

  const _CategoryCard({
    required this.category,
    required this.tierNumber,
    required this.canAfford,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          height: 104,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: category.gradientColors,
            ),
            border: Border.all(
              color: category.accentColor.withValues(alpha: 0.55),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: category.gradientColors.first.withValues(alpha: 0.35),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Stack(
            children: [
              Positioned(
                right: -12,
                bottom: -14,
                child: Icon(
                  category.icon,
                  size: 98,
                  color: Colors.white.withValues(alpha: 0.12),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black.withValues(alpha: 0.25),
                        border: Border.all(
                          color: category.accentColor.withValues(alpha: 0.7),
                          width: 1.4,
                        ),
                      ),
                      child: Icon(
                        category.icon,
                        color: category.accentColor,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.3),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'TIER $tierNumber • ${category.badge}',
                                  style: TextStyle(
                                    color: category.accentColor,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            category.stateName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              height: 1.05,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            category.subtitle,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.8),
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          category.formattedStake,
                          style: TextStyle(
                            color: category.accentColor,
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: canAfford
                                ? Colors.white.withValues(alpha: 0.16)
                                : Colors.black.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!canAfford) ...[
                                const Icon(
                                  Icons.lock_rounded,
                                  color: Colors.white70,
                                  size: 11,
                                ),
                                const SizedBox(width: 4),
                              ],
                              Text(
                                canAfford ? 'PLAY' : 'LOCKED',
                                style: TextStyle(
                                  color: canAfford
                                      ? Colors.white
                                      : Colors.white70,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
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
      ),
    );
  }
}
