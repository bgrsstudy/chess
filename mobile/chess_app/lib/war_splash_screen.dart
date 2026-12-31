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

class _Spark {
  _Spark(this.angle, this.speed, this.size, this.color, this.life);
  final double angle;
  final double speed;
  final double size;
  final Color color;
  final double life;
}

class _Ember {
  _Ember(this.x, this.y, this.speed, this.size, this.phase);
  final double x;
  final double y;
  final double speed;
  final double size;
  final double phase;
}

class _WarSplashScreenState extends State<WarSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final AudioPlayer _player;
  late final List<_Spark> _sparks;
  late final List<_Ember> _embers;

  bool _clashPlayed = false;
  bool _fanfarePlayed = false;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    final rng = Random(7);
    _sparks = List.generate(36, (i) {
      final colors = [
        Colors.white,
        const Color(0xFFFFF3B0),
        const Color(0xFFFFB82E),
        const Color(0xFFFF6B2B),
      ];
      return _Spark(
        rng.nextDouble() * pi * 2,
        70 + rng.nextDouble() * 190,
        1.8 + rng.nextDouble() * 2.8,
        colors[i % colors.length],
        0.5 + rng.nextDouble() * 0.5,
      );
    });
    _embers = List.generate(
      28,
      (_) => _Ember(
        rng.nextDouble(),
        rng.nextDouble(),
        0.16 + rng.nextDouble() * 0.28,
        1.5 + rng.nextDouble() * 2.5,
        rng.nextDouble() * pi * 2,
      ),
    );

    _player = AudioPlayer();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    )..addListener(_onTick);
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) _goNext();
    });
    _controller.forward();
  }

  void _onTick() {
    final t = _controller.value;
    if (!_clashPlayed && t >= 0.36) {
      _clashPlayed = true;
      unawaited(_play('capture.wav', 0.95));
    }
    if (!_fanfarePlayed && t >= 0.58) {
      _fanfarePlayed = true;
      unawaited(_play('checkmate.wav', 0.75));
    }
  }

  Future<void> _play(String asset, double volume) async {
    try {
      await _player.stop();
      await _player.play(AssetSource(asset), volume: volume);
    } catch (_) {
      // Never block app launch if audio fails.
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

  Widget _king3D({
    required String asset,
    required double size,
    required double rotateY,
    required double tiltZ,
    required Color aura,
    required double impact,
    bool reflection = false,
  }) {
    final matrix = Matrix4.identity()
      ..setEntry(3, 2, 0.0022)
      ..rotateY(rotateY)
      ..rotateZ(tiltZ);
    if (reflection) {
      matrix.multiply(Matrix4.diagonal3Values(1.0, -0.55, 1.0));
    }
    return Transform(
      alignment: Alignment.bottomCenter,
      transform: matrix,
      child: Opacity(
        opacity: reflection ? 0.22 : 1.0,
        child: Container(
          decoration: reflection
              ? null
              : BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: aura.withValues(alpha: 0.35 + impact * 0.4),
                      blurRadius: size * 0.42,
                      spreadRadius: 2 + impact * 6,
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFD4AF37);
    return GestureDetector(
      onTap: _goNext,
      child: Scaffold(
        backgroundColor: const Color(0xFF0A090B),
        body: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _controller.value;
            final charge = Curves.easeOutCubic.transform((t / 0.38).clamp(0, 1));
            final recoil = t >= 0.38 && t <= 0.62
                ? sin(((t - 0.38) / 0.24) * pi) * 14
                : 0.0;
            final clashT = ((t - 0.35) / 0.42).clamp(0.0, 1.0);
            final impact = t >= 0.35 && t <= 0.62
                ? sin(((t - 0.35) / 0.27) * pi)
                : 0.0;
            final shakeX = t >= 0.35 && t <= 0.50
                ? sin(t * 170) * 6.5 * (1 - ((t - 0.35) / 0.15))
                : 0.0;
            final titleScale = Curves.easeOutBack.transform(
              ((t - 0.48) / 0.26).clamp(0, 1),
            );
            final titleFade = ((t - 0.45) / 0.20).clamp(0.0, 1.0);

            return LayoutBuilder(
              builder: (context, box) {
                final w = box.maxWidth;
                final h = box.maxHeight;
                final cx = w / 2;
                final floorY = h * 0.58;
                final kingSize = (w * 0.44).clamp(140.0, 210.0);
                final offsetX = (1 - charge) * (w * 0.42) + recoil;
                final breath = sin(t * 10) * 4;

                return Transform.translate(
                  offset: Offset(shakeX, 0),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Layer 1: Dual-tone 3D background blend (White light vs Black shadow) + glossy arena floor
                      CustomPaint(
                        painter: _DuelStagePainter(
                          t: t,
                          floorY: floorY,
                          impact: impact,
                          clashT: clashT,
                          embers: _embers,
                          sparks: _sparks,
                        ),
                      ),

                      // Layer 2: Floor reflections of both kings
                      Positioned(
                        left: cx - kingSize * 0.88 - offsetX,
                        top: floorY - kingSize * 0.08,
                        child: _king3D(
                          asset: 'wk',
                          size: kingSize,
                          rotateY: 0.26 * charge,
                          tiltZ: 0.10 * charge,
                          aura: Colors.white,
                          impact: impact,
                          reflection: true,
                        ),
                      ),
                      Positioned(
                        right: cx - kingSize * 0.88 - offsetX,
                        top: floorY - kingSize * 0.08,
                        child: _king3D(
                          asset: 'bk',
                          size: kingSize,
                          rotateY: -0.26 * charge,
                          tiltZ: -0.10 * charge,
                          aura: const Color(0xFFFF6B35),
                          impact: impact,
                          reflection: true,
                        ),
                      ),

                      // Layer 3: Ground contact shadows
                      Positioned(
                        left: cx - kingSize * 0.72 - offsetX,
                        top: floorY - 12,
                        child: Container(
                          width: kingSize * 0.62,
                          height: 20,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(100),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.65),
                                blurRadius: 18,
                                spreadRadius: 4,
                              ),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        right: cx - kingSize * 0.72 - offsetX,
                        top: floorY - 12,
                        child: Container(
                          width: kingSize * 0.62,
                          height: 20,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(100),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.75),
                                blurRadius: 18,
                                spreadRadius: 4,
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Layer 4: 3D White King (left) vs 3D Black King (right)
                      Positioned(
                        left: cx - kingSize * 0.88 - offsetX,
                        top: floorY - kingSize + 8 + breath,
                        child: _king3D(
                          asset: 'wk',
                          size: kingSize,
                          rotateY: 0.26 * charge,
                          tiltZ: 0.14 * charge - (recoil * 0.008),
                          aura: const Color(0xFFFFF3C4),
                          impact: impact,
                        ),
                      ),
                      Positioned(
                        right: cx - kingSize * 0.88 - offsetX,
                        top: floorY - kingSize + 8 - breath,
                        child: _king3D(
                          asset: 'bk',
                          size: kingSize,
                          rotateY: -0.26 * charge,
                          tiltZ: -0.14 * charge + (recoil * 0.008),
                          aura: const Color(0xFFFF6B35),
                          impact: impact,
                        ),
                      ),

                      // Layer 5: Center clash energy burst + VS emblem
                      Positioned(
                        left: cx - 28,
                        top: floorY - kingSize * 0.56 - 28,
                        child: Transform.scale(
                          scale: 0.6 + charge * 0.4 + impact * 0.35,
                          child: Container(
                            width: 56,
                            height: 56,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFF2B2118), Color(0xFF0E0B09)],
                              ),
                              border: Border.all(color: gold, width: 2.2),
                              boxShadow: [
                                BoxShadow(
                                  color: gold.withValues(
                                    alpha: 0.45 + impact * 0.5,
                                  ),
                                  blurRadius: 22 + impact * 18,
                                  spreadRadius: 1 + impact * 4,
                                ),
                              ],
                            ),
                            child: const Text(
                              'VS',
                              style: TextStyle(
                                color: gold,
                                fontWeight: FontWeight.w900,
                                fontSize: 18,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Layer 6: Title & progress bar
                      SafeArea(
                        child: Column(
                          children: [
                            const SizedBox(height: 44),
                            Opacity(
                              opacity: titleFade,
                              child: Transform.scale(
                                scale: 0.8 + titleScale * 0.2,
                                child: Column(
                                  children: [
                                    const Text(
                                      'CHESS ACADEMY',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: gold,
                                        fontSize: 32,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 3.4,
                                        shadows: [
                                          Shadow(
                                            color: Colors.black,
                                            blurRadius: 14,
                                            offset: Offset(0, 3),
                                          ),
                                          Shadow(
                                            color: Color(0xBBFFB82E),
                                            blurRadius: 24,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'WHITE KING  VS  BLACK KING',
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: 0.78,
                                        ),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 3.2,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const Spacer(),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 60,
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: LinearProgressIndicator(
                                  value: t,
                                  minHeight: 4,
                                  backgroundColor: Colors.white12,
                                  valueColor:
                                      const AlwaysStoppedAnimation<Color>(gold),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Tap to skip',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.4),
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(height: 20),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _DuelStagePainter extends CustomPainter {
  _DuelStagePainter({
    required this.t,
    required this.floorY,
    required this.impact,
    required this.clashT,
    required this.embers,
    required this.sparks,
  });

  final double t;
  final double floorY;
  final double impact;
  final double clashT;
  final List<_Ember> embers;
  final List<_Spark> sparks;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;

    // 1. Dual-tone 3D blend: Warm Ivory-Gold (left) vs Deep Crimson-Charcoal (right)
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFF423626),
            Color(0xFF1F1814),
            Color(0xFF130F12),
            Color(0xFF2B1416),
          ],
          stops: [0.0, 0.42, 0.58, 1.0],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    // 2. Center collision aura blend
    final flashR = (110 + impact * 220);
    canvas.drawCircle(
      Offset(cx, floorY - 78),
      flashR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFFFFF).withValues(alpha: 0.35 + impact * 0.5),
            const Color(0xFFFFD166).withValues(alpha: 0.22 + impact * 0.35),
            const Color(0xFFFF5A1F).withValues(alpha: 0.08 + impact * 0.16),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: Offset(cx, floorY - 78), radius: flashR)),
    );

    // 3. Sleek glossy 3D perspective arena pedestal floor
    const rows = 6;
    const cols = 8;
    final floorH = h - floorY;
    for (var r = 0; r < rows; r++) {
      final p0 = pow(r / rows, 1.5).toDouble();
      final p1 = pow((r + 1) / rows, 1.5).toDouble();
      final y0 = floorY + p0 * floorH;
      final y1 = floorY + p1 * floorH;
      final s0 = w * (0.55 + p0 * 0.72);
      final s1 = w * (0.55 + p1 * 0.72);
      for (var c = 0; c < cols; c++) {
        final f0 = c / cols - 0.5;
        final f1 = (c + 1) / cols - 0.5;
        final tile = Path()
          ..moveTo(cx + f0 * s0, y0)
          ..lineTo(cx + f1 * s0, y0)
          ..lineTo(cx + f1 * s1, y1)
          ..lineTo(cx + f0 * s1, y1)
          ..close();
        final light = (r + c).isEven;
        canvas.drawPath(
          tile,
          Paint()
            ..color = light
                ? const Color(0xFF3A332A).withValues(alpha: 0.72)
                : const Color(0xFF141214).withValues(alpha: 0.88),
        );
      }
    }

    // 4. Golden shockwave ring expanding across the floor on clash
    if (clashT > 0 && clashT < 1) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx, floorY + 6),
          width: 40 + clashT * w * 0.95,
          height: 12 + clashT * 84,
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (1 - clashT) * 5.5
          ..color = const Color(0xFFFFD166).withValues(alpha: (1 - clashT) * 0.8)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    }

    // 5. Radiating collision sparks
    if (clashT > 0 && clashT < 1) {
      final cy = floorY - 78;
      for (final s in sparks) {
        final local = (clashT / s.life).clamp(0.0, 1.0);
        if (local >= 1) continue;
        final d = s.speed * Curves.easeOut.transform(local);
        final p1 = Offset(cx + cos(s.angle) * d, cy + sin(s.angle) * d);
        final p0 = Offset(
          cx + cos(s.angle) * max(0, d - 16),
          cy + sin(s.angle) * max(0, d - 16),
        );
        canvas.drawLine(
          p0,
          p1,
          Paint()
            ..color = s.color.withValues(alpha: 1 - local)
            ..strokeWidth = s.size * (1 - local * 0.5)
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    // 6. Floating warm gold embers
    for (final e in embers) {
      final ey = (e.y - t * e.speed) % 1.0;
      final py = ey < 0 ? ey + 1.0 : ey;
      final px = (e.x + sin(t * 6 + e.phase) * 0.03) % 1.0;
      final alpha = sin(py * pi).clamp(0.0, 1.0) * 0.72;
      canvas.drawCircle(
        Offset(px * w, py * h),
        e.size,
        Paint()
          ..color = const Color(0xFFFFD166).withValues(alpha: alpha)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      );
    }
  }

  @override
  bool shouldRepaint(_DuelStagePainter old) => true;
}
