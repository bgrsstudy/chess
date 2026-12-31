import 'dart:async';
import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

class WarSplashScreen extends StatefulWidget {
  const WarSplashScreen({super.key, required this.next});

  final Widget next;

  @override
  State<WarSplashScreen> createState() => _WarSplashScreenState();
}

class _WarSplashScreenState extends State<WarSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final AudioPlayer _player;
  bool _clashPlayed = false;
  bool _fanfarePlayed = false;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _player = AudioPlayer();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..addListener(_onTick);

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _goNext();
      }
    });

    _controller.forward();
  }

  void _onTick() {
    final t = _controller.value;
    if (!_clashPlayed && t >= 0.34) {
      _clashPlayed = true;
      unawaited(_play('capture.wav', 0.9));
    }
    if (!_fanfarePlayed && t >= 0.56) {
      _fanfarePlayed = true;
      unawaited(_play('checkmate.wav', 0.75));
    }
  }

  Future<void> _play(String asset, double volume) async {
    try {
      await _player.stop();
      await _player.play(AssetSource(asset), volume: volume);
    } catch (_) {
      // Audio playback is best-effort (never block app launch).
    }
  }

  void _goNext() {
    if (_navigated || !mounted) return;
    _navigated = true;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => widget.next,
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 420),
      ),
    );
  }

  @override
  void dispose() {
    _controller.removeListener(_onTick);
    _controller.dispose();
    _player.dispose();
    super.dispose();
  }

  Widget _piece(String asset, double size, {double tilt = 0, Color? glow}) {
    return Transform.rotate(
      angle: tilt,
      child: Container(
        decoration: glow == null
            ? null
            : BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: glow,
                    blurRadius: size * 0.45,
                    spreadRadius: 1,
                  ),
                ],
              ),
        child: Image.asset(
          'assets/pieces/$asset.png',
          width: size,
          height: size,
          fit: BoxFit.contain,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFD4AF37);
    return GestureDetector(
      onTap: _goNext,
      child: Scaffold(
        body: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _controller.value;
            final charge = Curves.easeOutCubic.transform((t / 0.38).clamp(0, 1));
            final impact = t >= 0.34 && t <= 0.56
                ? sin(((t - 0.34) / 0.22) * pi)
                : 0.0;
            final shakeX = t >= 0.34 && t <= 0.50
                ? sin(t * 140) * 6 * (1 - ((t - 0.34) / 0.16))
                : 0.0;
            final titleIn = Curves.easeOutBack.transform(
              ((t - 0.44) / 0.28).clamp(0, 1),
            );
            final titleFade = ((t - 0.42) / 0.2).clamp(0.0, 1.0);
            final leftSlide = (1 - charge) * -170;
            final rightSlide = (1 - charge) * 170;

            return Container(
              width: double.infinity,
              height: double.infinity,
              decoration: const BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -0.1),
                  radius: 1.05,
                  colors: [
                    Color(0xFF2B1C12),
                    Color(0xFF14100E),
                    Color(0xFF09080A),
                  ],
                ),
              ),
              child: Transform.translate(
                offset: Offset(shakeX, 0),
                child: SafeArea(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Spacer(flex: 2),
                      // Battleground arena: White Army vs Black Army
                      SizedBox(
                        height: 230,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            // Golden clash aura on impact
                            Container(
                              width: 120 + impact * 220,
                              height: 120 + impact * 220,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  colors: [
                                    gold.withValues(alpha: 0.48 * impact),
                                    const Color(0xFFFF6B35)
                                        .withValues(alpha: 0.24 * impact),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                            ),
                            // Subtle vertical clash divider
                            Opacity(
                              opacity: (0.2 + impact * 0.8).clamp(0, 1),
                              child: Container(
                                width: 2 + impact * 2,
                                height: 150 + impact * 35,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.transparent,
                                      gold,
                                      Colors.transparent,
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            // White Army (left, charging right)
                            Transform.translate(
                              offset: Offset(leftSlide - 86, 0),
                              child: SizedBox(
                                width: 150,
                                height: 210,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Positioned(
                                      left: 0,
                                      top: 12,
                                      child: _piece('wr', 52, tilt: -0.10),
                                    ),
                                    Positioned(
                                      left: 24,
                                      bottom: 10,
                                      child: _piece('wb', 54, tilt: -0.06),
                                    ),
                                    Positioned(
                                      right: 4,
                                      top: 26,
                                      child: _piece(
                                        'wq',
                                        64,
                                        tilt: 0.08,
                                        glow: Colors.amber.withValues(alpha: 0.22),
                                      ),
                                    ),
                                    Positioned(
                                      left: 16,
                                      top: 70,
                                      child: _piece(
                                        'wk',
                                        76,
                                        tilt: 0.05,
                                        glow: Colors.white.withValues(alpha: 0.28),
                                      ),
                                    ),
                                    Positioned(
                                      right: -2,
                                      bottom: 34,
                                      child: _piece('wn', 62, tilt: 0.14),
                                    ),
                                    Positioned(
                                      right: 6,
                                      bottom: 4,
                                      child: _piece('wp', 40, tilt: 0.12),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            // Black Army (right, charging left)
                            Transform.translate(
                              offset: Offset(rightSlide + 86, 0),
                              child: SizedBox(
                                width: 150,
                                height: 210,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Positioned(
                                      right: 0,
                                      top: 12,
                                      child: _piece('br', 52, tilt: 0.10),
                                    ),
                                    Positioned(
                                      right: 24,
                                      bottom: 10,
                                      child: _piece('bb', 54, tilt: 0.06),
                                    ),
                                    Positioned(
                                      left: 4,
                                      top: 26,
                                      child: _piece(
                                        'bq',
                                        64,
                                        tilt: -0.08,
                                        glow: Colors.blueAccent
                                            .withValues(alpha: 0.25),
                                      ),
                                    ),
                                    Positioned(
                                      right: 16,
                                      top: 70,
                                      child: _piece(
                                        'bk',
                                        76,
                                        tilt: -0.05,
                                        glow: const Color(0xFF60A5FA)
                                            .withValues(alpha: 0.28),
                                      ),
                                    ),
                                    Positioned(
                                      left: -2,
                                      bottom: 34,
                                      child: _piece('bn', 62, tilt: -0.14),
                                    ),
                                    Positioned(
                                      left: 6,
                                      bottom: 4,
                                      child: _piece('bp', 40, tilt: -0.12),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            // VS badge in the center clash point
                            Transform.scale(
                              scale: 0.65 + charge * 0.35 + impact * 0.25,
                              child: Container(
                                width: 46,
                                height: 46,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: const Color(0xFF140E0A),
                                  border: Border.all(color: gold, width: 2),
                                  boxShadow: [
                                    BoxShadow(
                                      color: gold.withValues(alpha: 0.55),
                                      blurRadius: 18,
                                    ),
                                  ],
                                ),
                                child: const Text(
                                  'VS',
                                  style: TextStyle(
                                    color: gold,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 15,
                                    letterSpacing: 1,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 28),
                      // Title reveal: CHESS ACADEMY
                      Opacity(
                        opacity: titleFade,
                        child: Transform.scale(
                          scale: 0.8 + titleIn * 0.2,
                          child: Column(
                            children: [
                              const Text(
                                'CHESS ACADEMY',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: gold,
                                  fontSize: 32,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 3.2,
                                  shadows: [
                                    Shadow(
                                      color: Color(0xAAFFB82E),
                                      blurRadius: 18,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'BLACK  VS  WHITE',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.72),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const Spacer(flex: 2),
                      // Progress bar
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 64),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: t,
                            minHeight: 4,
                            backgroundColor: Colors.white12,
                            valueColor: const AlwaysStoppedAnimation<Color>(gold),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Tap to skip',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.35),
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
