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
  _Ember(this.x, this.y, this.speed, this.drift, this.size, this.phase);
  final double x;
  final double y;
  final double speed;
  final double drift;
  final double size;
  final double phase;
}

class _Shard {
  _Shard(this.dx, this.vx, this.vy, this.size, this.rot, this.light);
  final double dx;
  final double vx;
  final double vy;
  final double size;
  final double rot;
  final bool light;
}

class _WarSplashScreenState extends State<WarSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final AudioPlayer _player;
  late final List<_Spark> _sparks;
  late final List<_Ember> _embers;
  late final List<_Shard> _shards;

  bool _clashPlayed = false;
  bool _fanfarePlayed = false;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    final rng = Random(42);
    _sparks = List.generate(42, (i) {
      final colors = [
        const Color(0xFFFFFFFF),
        const Color(0xFFFFF3B0),
        const Color(0xFFFFB82E),
        const Color(0xFFFF6B2B),
      ];
      return _Spark(
        rng.nextDouble() * pi * 2,
        65 + rng.nextDouble() * 190,
        1.8 + rng.nextDouble() * 3.0,
        colors[i % colors.length],
        0.55 + rng.nextDouble() * 0.45,
      );
    });
    _embers = List.generate(36, (_) {
      return _Ember(
        rng.nextDouble(),
        rng.nextDouble(),
        0.18 + rng.nextDouble() * 0.34,
        (rng.nextDouble() - 0.5) * 0.14,
        1.4 + rng.nextDouble() * 2.8,
        rng.nextDouble() * pi * 2,
      );
    });
    _shards = List.generate(22, (i) {
      return _Shard(
        (rng.nextDouble() - 0.5) * 140,
        (rng.nextDouble() - 0.5) * 210,
        -(90 + rng.nextDouble() * 150),
        4 + rng.nextDouble() * 7,
        rng.nextDouble() * pi,
        i.isEven,
      );
    });

    _player = AudioPlayer();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    )..addListener(_onTick);
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) _goNext();
    });
    _controller.forward();
  }

  void _onTick() {
    final t = _controller.value;
    if (!_clashPlayed && t >= 0.34) {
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

  Widget _piece(
    String asset,
    double size, {
    double tilt = 0,
    Color? glow,
    bool flipX = false,
  }) {
    Widget img = Image.asset(
      'assets/pieces/$asset.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
    if (flipX) {
      img = Transform.scale(scaleX: -1, scaleY: 1, child: img);
    }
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
                    blurRadius: size * 0.42,
                    spreadRadius: 1,
                  ),
                ],
              ),
        child: img,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFD4AF37);
    return GestureDetector(
      onTap: _goNext,
      child: Scaffold(
        backgroundColor: const Color(0xFF0E0C0C),
        body: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _controller.value;
            final march = Curves.easeOutCubic.transform((t / 0.36).clamp(0, 1));
            final clashT = ((t - 0.33) / 0.45).clamp(0.0, 1.0);
            final impact = t >= 0.33 && t <= 0.60
                ? sin(((t - 0.33) / 0.27) * pi)
                : 0.0;
            final shakeX = t >= 0.33 && t <= 0.50
                ? sin(t * 175) * 7.5 * (1 - ((t - 0.33) / 0.17))
                : 0.0;
            final shakeY = t >= 0.33 && t <= 0.50
                ? cos(t * 130) * 3.5 * (1 - ((t - 0.33) / 0.17))
                : 0.0;
            final titleScale = Curves.easeOutBack.transform(
              ((t - 0.48) / 0.28).clamp(0, 1),
            );
            final titleFade = ((t - 0.46) / 0.20).clamp(0.0, 1.0);
            final knightRear = sin(march * pi * 0.5);
            final pawnBob = sin(t * 24) * 2.5 * (1 - clashT * 0.6);

            return LayoutBuilder(
              builder: (context, box) {
                final w = box.maxWidth;
                final h = box.maxHeight;
                final cx = w / 2;
                final horizonY = h * 0.56;
                final unit = (w / 400).clamp(0.75, 1.35);

                return Transform.translate(
                  offset: Offset(shakeX, shakeY),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Layer 1: Stormy sky, sunbeams, smoke, perspective chessboard
                      CustomPaint(
                        painter: _BattlefieldPainter(
                          t: t,
                          impact: impact,
                          clashT: clashT,
                          horizonY: horizonY,
                          embers: _embers,
                          shards: _shards,
                          sparks: _sparks,
                        ),
                      ),

                      // Layer 2: Back-row armies (Rook, Bishop, Queen, King)
                      Positioned(
                        left: cx - (188 + (1 - march) * 90) * unit,
                        top: horizonY - 120 * unit,
                        child: _piece('wr', 66 * unit, tilt: -0.04),
                      ),
                      Positioned(
                        left: cx - (136 + (1 - march) * 70) * unit,
                        top: horizonY - 126 * unit,
                        child: _piece('wb', 60 * unit, tilt: -0.02),
                      ),
                      Positioned(
                        left: cx - (102 + (1 - march) * 55) * unit,
                        top: horizonY - 142 * unit,
                        child: _piece(
                          'wq',
                          72 * unit,
                          glow: Colors.amber.withValues(alpha: 0.26),
                        ),
                      ),
                      Positioned(
                        left: cx - (60 + (1 - march) * 40) * unit,
                        top: horizonY - 156 * unit,
                        child: _piece(
                          'wk',
                          84 * unit,
                          glow: Colors.white.withValues(alpha: 0.34),
                        ),
                      ),

                      Positioned(
                        right: cx - (188 + (1 - march) * 90) * unit,
                        top: horizonY - 120 * unit,
                        child: _piece('br', 66 * unit, tilt: 0.04),
                      ),
                      Positioned(
                        right: cx - (136 + (1 - march) * 70) * unit,
                        top: horizonY - 126 * unit,
                        child: _piece('bb', 60 * unit, tilt: 0.02),
                      ),
                      Positioned(
                        right: cx - (102 + (1 - march) * 55) * unit,
                        top: horizonY - 142 * unit,
                        child: _piece(
                          'bq',
                          72 * unit,
                          glow: const Color(0xFFFF6B35).withValues(alpha: 0.24),
                        ),
                      ),
                      Positioned(
                        right: cx - (60 + (1 - march) * 40) * unit,
                        top: horizonY - 156 * unit,
                        child: _piece(
                          'bk',
                          84 * unit,
                          glow: const Color(0xFF93C5FD).withValues(alpha: 0.28),
                        ),
                      ),

                      // Layer 3: Advancing pawns on both flanks
                      for (var i = 0; i < 3; i++) ...[
                        Positioned(
                          left:
                              cx -
                              ((170 - i * 32) + (1 - march) * (95 - i * 12)) *
                                  unit,
                          top: horizonY - (36 - i * 14) * unit + pawnBob,
                          child: _piece(
                            'wp',
                            (44 + i * 5) * unit,
                            tilt: 0.08 + i * 0.02,
                          ),
                        ),
                        Positioned(
                          right:
                              cx -
                              ((170 - i * 32) + (1 - march) * (95 - i * 12)) *
                                  unit,
                          top: horizonY - (36 - i * 14) * unit - pawnBob,
                          child: _piece(
                            'bp',
                            (44 + i * 5) * unit,
                            tilt: -0.08 - i * 0.02,
                          ),
                        ),
                      ],

                      // Layer 4: Hero Knights charging & rearing in the center
                      Positioned(
                        left: cx - (96 + (1 - march) * 140) * unit,
                        top: horizonY - (74 + knightRear * 12) * unit,
                        child: _piece(
                          'wn',
                          98 * unit,
                          tilt: 0.14 * knightRear,
                          glow: Colors.white.withValues(alpha: 0.30),
                          flipX: true,
                        ),
                      ),
                      Positioned(
                        right: cx - (96 + (1 - march) * 140) * unit,
                        top: horizonY - (74 + knightRear * 12) * unit,
                        child: _piece(
                          'bn',
                          98 * unit,
                          tilt: -0.14 * knightRear,
                          glow: const Color(0xFFFF8C42).withValues(alpha: 0.30),
                        ),
                      ),

                      // Layer 5: Crossed lance/sword clash flash & sparks overlay
                      CustomPaint(
                        painter: _WeaponClashPainter(
                          cx: cx,
                          cy: horizonY - 40 * unit,
                          march: march,
                          impact: impact,
                          clashT: clashT,
                          unit: unit,
                          sparks: _sparks,
                        ),
                      ),

                      // Layer 6: Epic Title & progress bar
                      SafeArea(
                        child: Column(
                          children: [
                            const SizedBox(height: 36),
                            Opacity(
                              opacity: titleFade,
                              child: Transform.scale(
                                scale: 0.78 + titleScale * 0.22,
                                child: Column(
                                  children: [
                                    Text(
                                      'CHESS ACADEMY',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: gold,
                                        fontSize: 33 * unit.clamp(0.85, 1.15),
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 3.2,
                                        shadows: const [
                                          Shadow(
                                            color: Colors.black,
                                            blurRadius: 12,
                                            offset: Offset(0, 3),
                                          ),
                                          Shadow(
                                            color: Color(0xCCFFB82E),
                                            blurRadius: 24,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(
                                          alpha: 0.55,
                                        ),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: gold.withValues(alpha: 0.6),
                                        ),
                                      ),
                                      child: const Text(
                                        'BLACK  VS  WHITE  ·  WAR',
                                        style: TextStyle(
                                          color: Color(0xFFF5F5F0),
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 3.0,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const Spacer(),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 56,
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: LinearProgressIndicator(
                                  value: t,
                                  minHeight: 4,
                                  backgroundColor: Colors.white24,
                                  valueColor:
                                      const AlwaysStoppedAnimation<Color>(gold),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Tap to skip',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.5),
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(height: 18),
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

class _BattlefieldPainter extends CustomPainter {
  _BattlefieldPainter({
    required this.t,
    required this.impact,
    required this.clashT,
    required this.horizonY,
    required this.embers,
    required this.shards,
    required this.sparks,
  });

  final double t;
  final double impact;
  final double clashT;
  final double horizonY;
  final List<_Ember> embers;
  final List<_Shard> shards;
  final List<_Spark> sparks;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;

    // 1. Stormy sky gradient
    final skyPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFF4A4D52),
          Color(0xFF2B282A),
          Color(0xFF191514),
          Color(0xFF0E0C0C),
        ],
        stops: [0.0, 0.35, 0.62, 1.0],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), skyPaint);

    // 2. Drifting storm clouds & dark smoke plumes
    for (var i = 0; i < 8; i++) {
      final drift = ((t * (14 + i * 3)) + i * 75) % (w + 220) - 110;
      final cy = h * (0.08 + (i % 3) * 0.11);
      final r = 70.0 + (i % 4) * 28;
      canvas.drawCircle(
        Offset(drift, cy),
        r,
        Paint()
          ..color = (i < 4 ? const Color(0xFF6B7078) : const Color(0xFF121010))
              .withValues(alpha: i < 4 ? 0.16 : 0.38)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 40),
      );
    }

    // 3. Dramatic golden sunbeams breaking from upper-left onto battlefield
    canvas.save();
    for (var i = 0; i < 3; i++) {
      final beamOffset = i * 48.0 + sin(t * 2 + i) * 10;
      final beam = Path()
        ..moveTo(w * 0.08 + beamOffset, 0)
        ..lineTo(w * 0.24 + beamOffset, 0)
        ..lineTo(cx + 90 + beamOffset, horizonY + 80)
        ..lineTo(cx - 80 + beamOffset, horizonY + 80)
        ..close();
      canvas.drawPath(
        beam,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              const Color(0xFFFFF3C4).withValues(alpha: 0.16 + impact * 0.14),
              const Color(0xFFFFD166).withValues(alpha: 0.05 + impact * 0.08),
              Colors.transparent,
            ],
          ).createShader(Rect.fromLTWH(0, 0, w, horizonY + 80)),
      );
    }
    canvas.restore();

    // 4. Perspective marble chessboard battlefield floor
    const rows = 7;
    const cols = 10;
    final floorH = h - horizonY;
    for (var r = 0; r < rows; r++) {
      final p0 = pow(r / rows, 1.55).toDouble();
      final p1 = pow((r + 1) / rows, 1.55).toDouble();
      final y0 = horizonY + p0 * floorH;
      final y1 = horizonY + p1 * floorH;
      final spread0 = w * (0.42 + p0 * 0.72);
      final spread1 = w * (0.42 + p1 * 0.72);

      for (var c = 0; c < cols; c++) {
        final f0 = c / cols - 0.5;
        final f1 = (c + 1) / cols - 0.5;
        final tile = Path()
          ..moveTo(cx + f0 * spread0, y0)
          ..lineTo(cx + f1 * spread0, y0)
          ..lineTo(cx + f1 * spread1, y1)
          ..lineTo(cx + f0 * spread1, y1)
          ..close();
        final light = (r + c).isEven;
        final baseColor = light
            ? Color.lerp(const Color(0xFF9C968A), const Color(0xFFD9D3C7), p1)!
            : Color.lerp(const Color(0xFF1A1A1D), const Color(0xFF2B2C30), p1)!;
        canvas.drawPath(tile, Paint()..color = baseColor);
        canvas.drawPath(
          tile,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.6
            ..color = Colors.black.withValues(alpha: 0.32),
        );
      }
    }

    // 5. Golden shockwave ring on the floor at weapon impact
    if (clashT > 0 && clashT < 1) {
      final rx = 24 + clashT * w * 0.68;
      final ry = 8 + clashT * 66;
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, horizonY + 18), width: rx, height: ry),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (1 - clashT) * 5
          ..color = const Color(0xFFFFD166).withValues(alpha: (1 - clashT) * 0.75)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    }

    // 6. Flying marble debris shards popping off the cracked board
    if (clashT > 0) {
      for (final s in shards) {
        final px = cx + s.dx + s.vx * clashT;
        final py = horizonY + 24 + s.vy * clashT + 260 * clashT * clashT;
        final alpha = (1 - clashT).clamp(0.0, 1.0);
        canvas.save();
        canvas.translate(px, py);
        canvas.rotate(s.rot + clashT * 6);
        canvas.drawRect(
          Rect.fromCenter(center: Offset.zero, width: s.size, height: s.size * 0.65),
          Paint()
            ..color = (s.light
                    ? const Color(0xFFD5CEC0)
                    : const Color(0xFF33343A))
                .withValues(alpha: alpha),
        );
        canvas.restore();
      }
    }

    // 7. Rising fire embers across the war zone
    for (final e in embers) {
      final ey = (e.y - t * e.speed) % 1.0;
      final py = ey < 0 ? ey + 1.0 : ey;
      final px = (e.x + sin(t * 7 + e.phase) * 0.025 + e.drift * t) % 1.0;
      final alpha = sin(py * pi).clamp(0.0, 1.0) * 0.85;
      canvas.drawCircle(
        Offset(px * w, py * h),
        e.size,
        Paint()
          ..color = Color.lerp(
            const Color(0xFFFF5A1F),
            const Color(0xFFFFD166),
            e.phase / (pi * 2),
          )!.withValues(alpha: alpha)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      );
    }

    // 8. Atmospheric vignette along bottom/edges
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = RadialGradient(
          radius: 0.95,
          colors: [
            Colors.transparent,
            Colors.black.withValues(alpha: 0.45),
          ],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );
  }

  @override
  bool shouldRepaint(_BattlefieldPainter old) => true;
}

class _WeaponClashPainter extends CustomPainter {
  _WeaponClashPainter({
    required this.cx,
    required this.cy,
    required this.march,
    required this.impact,
    required this.clashT,
    required this.unit,
    required this.sparks,
  });

  final double cx;
  final double cy;
  final double march;
  final double impact;
  final double clashT;
  final double unit;
  final List<_Spark> sparks;

  @override
  void paint(Canvas canvas, Size size) {
    // Draw White's lance thrusting right & Black's blade striking left
    final reach = (1 - march) * 90 * unit;
    final lancePaint = Paint()
      ..strokeWidth = 3.2 * unit
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFF3EFE6);
    final swordPaint = Paint()
      ..strokeWidth = 3.4 * unit
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF9EA4B0);

    canvas.drawLine(
      Offset(cx - (98 * unit + reach), cy + 28 * unit),
      Offset(cx - reach * 0.3, cy - 2 * unit),
      lancePaint,
    );
    canvas.drawLine(
      Offset(cx + (98 * unit + reach), cy - 30 * unit),
      Offset(cx + reach * 0.3, cy + 2 * unit),
      swordPaint,
    );

    // Blazing star flash right at the collision point
    if (impact > 0.02) {
      final glowR = (38 + impact * 92) * unit;
      canvas.drawCircle(
        Offset(cx, cy),
        glowR,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(alpha: 0.95 * impact),
              const Color(0xFFFFD166).withValues(alpha: 0.65 * impact),
              const Color(0xFFFF5A1F).withValues(alpha: 0.25 * impact),
              Colors.transparent,
            ],
          ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: glowR)),
      );
    }

    // Radiating clash sparks
    if (clashT > 0 && clashT < 1) {
      for (final s in sparks) {
        final local = (clashT / s.life).clamp(0.0, 1.0);
        if (local >= 1) continue;
        final dist = s.speed * unit * Curves.easeOut.transform(local);
        final p1 = Offset(cx + cos(s.angle) * dist, cy + sin(s.angle) * dist);
        final p0 = Offset(
          cx + cos(s.angle) * max(0, dist - 14 * unit),
          cy + sin(s.angle) * max(0, dist - 14 * unit),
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
  }

  @override
  bool shouldRepaint(_WeaponClashPainter old) => true;
}
