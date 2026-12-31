import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'chess_piece_3d.dart';

const gold = Color(0xffffcf64);
const ink = Color(0xff32150e);
const maple = Color(0xffac5530);
const sky = Color(0xff2977cb);
const moss = Color(0xff51a000);
const boards = [
  'Maple',
  'Oak',
  'Ash',
  'Olive',
  'Cherry',
  'Azure',
  'Lavender',
  'Padauk',
  'Shade',
];
const pieces = [
  'Marl',
  'Terracotta',
  'Chalk',
  'Basalt',
  'Maohi',
  'Marble',
  'Aztec',
  'Amethyst',
  'Hawk Eye',
];
const tiers = [-1, 0, 0, 1, 0, 1, 1, 2, 2];
const chests = ['Pro', 'Master', 'Supreme'];
const palettes = [
  [0xfff9dfbd, 0xffb67550],
  [0xfff0c895, 0xff75432f],
  [0xffe8e7da, 0xff626568],
  [0xffd9e7ce, 0xff377963],
  [0xffffebca, 0xff9f4839],
  [0xffcaedff, 0xff246489],
  [0xffe5dffc, 0xff69609f],
  [0xffffdfbf, 0xff8e2944],
  [0xffd8cdbd, 0xff474445],
];

Widget titleGold(
  String text, {
  double size = 17,
  Color color = Colors.white,
  int lines = 2,
}) => Text(
  text,
  textAlign: TextAlign.center,
  maxLines: lines,
  overflow: TextOverflow.ellipsis,
  style: TextStyle(
    fontSize: size,
    height: 1.15,
    color: color,
    fontWeight: FontWeight.w900,
    shadows: const [
      Shadow(color: Color(0xaa220800), offset: Offset(0, 2), blurRadius: 2),
    ],
  ),
);

BoxDecoration enamel(Color color, {bool active = false, double radius = 16}) =>
    BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(color, Colors.white, .24)!,
          color,
          Color.lerp(color, Colors.black, .34)!,
        ],
        stops: const [0, .42, 1],
      ),
      border: Border.all(
        color: active ? const Color(0xffbaf931) : const Color(0xb8ffd07a),
        width: active ? 2.5 : 1.3,
      ),
      boxShadow: [
        BoxShadow(
          color: Color.lerp(color, Colors.black, .62)!,
          blurRadius: 0,
          offset: const Offset(0, 4),
        ),
        const BoxShadow(
          color: Color(0x99180000),
          blurRadius: 12,
          offset: Offset(0, 8),
        ),
      ],
    );

class Wood extends StatelessWidget {
  const Wood({super.key, required this.child, this.bar = false});
  final Widget child;
  final bool bar;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: bar
          ? const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xffac6135), Color(0xff7a391e), Color(0xff502010)],
            )
          : const RadialGradient(
              center: Alignment(0, -.42),
              radius: 1.2,
              colors: [Color(0xff933f24), Color(0xff572016), Color(0xff200c0c)],
            ),
    ),
    child: CustomPaint(painter: _Grain(bar), child: child),
  );
}

class _Grain extends CustomPainter {
  final bool bar;
  const _Grain(this.bar);
  @override
  void paint(Canvas c, Size s) {
    if (bar) {
      final rng = math.Random(9);
      final p = Paint()
        ..color = const Color(0x15ffd093)
        ..style = PaintingStyle.stroke;
      for (double y = 0; y < s.height; y += 2.4) {
        c.drawPath(
          Path()
            ..moveTo(0, y)
            ..cubicTo(
              s.width * .35,
              y + rng.nextDouble() * 6,
              s.width * .7,
              y - rng.nextDouble() * 6,
              s.width,
              y,
            ),
          p,
        );
      }
      c.drawLine(Offset.zero, Offset(s.width, 0), p..color = gold);
    } else {
      final p = Paint()..color = const Color(0x08000000);
      for (int x = 0; x * 48 < s.width; x++) {
        for (int y = x % 2; y * 48 < s.height; y += 2) {
          c.drawRect(Rect.fromLTWH(x * 48.0, y * 48.0, 48, 48), p);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_Grain old) => old.bar != bar;
}

Widget plaque(
  String label,
  VoidCallback? action, {
  IconData? icon,
  Color color = moss,
  double size = 15,
}) => Opacity(
  opacity: action == null ? .65 : 1,
  child: DecoratedBox(
    decoration: enamel(color, radius: 11),
    child: TextButton(
      onPressed: action,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        minimumSize: const Size(48, 46),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) Icon(icon, color: Colors.white, size: 19),
          if (icon != null) const SizedBox(width: 4),
          Flexible(child: titleGold(label, size: size)),
        ],
      ),
    ),
  ),
);

Widget knightPair(int style) => FittedBox(
  child: SizedBox(
    width: 120,
    height: 88,
    child: Stack(
      children: [
        for (final white in [true, false])
          Positioned(
            left: white ? 0 : 37,
            top: white ? 0 : 9,
            width: 82,
            height: 79,
            child: styledPiece(style, white, 'n'),
          ),
      ],
    ),
  ),
);

Widget styledPiece(int style, bool white, String type) {
  final image = ChessPiece3D(isWhite: white, type: type);
  if (style == 0) return image;
  final tint = Color(palettes[style][white ? 0 : 1]);
  return ColorFiltered(
    colorFilter: ColorFilter.mode(
      tint.withValues(alpha: white ? .52 : .68),
      BlendMode.srcATop,
    ),
    child: image,
  );
}

class Treasure extends CustomPainter {
  final int tier;
  const Treasure(this.tier);
  @override
  void paint(Canvas c, Size size) {
    c.save();
    c.scale(size.width / 120, size.height / 100);
    final p = Paint();
    void box(
      double x,
      double y,
      double w,
      double h,
      Color color, [
      double radius = 3,
    ]) {
      final r = Rect.fromLTWH(x, y, w, h);
      p.color = Colors.white;
      p.shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(color, Colors.white, .6)!,
          color,
          Color.lerp(color, Colors.black, .48)!,
        ],
      ).createShader(r);
      c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(radius)), p);
      p.shader = null;
    }

    c.drawOval(const Rect.fromLTWH(9, 80, 102, 13), p..color = Colors.black38);
    if (tier >= 0) {
      final trim = [
        const Color(0xffec9d45),
        const Color(0xffd5edfc),
        const Color(0xffffc114),
      ][tier];
      final body = [
        const Color(0xffbb2d14),
        sky,
        const Color(0xff9921a7),
      ][tier];
      box(13, 28, 94, 59, body, 8);
      box(10, 17, 100, 30, body, 12);
      for (final x in [15.0, 92.0]) {
        box(x, 19, 13, 66, trim);
      }
      box(9, 41, 102, 9, trim);
      box(12, 78, 96, 10, trim);
      for (int i = 0; i < 5; i++) {
        box(12 + i * 20.0, 10, 15, 13, trim);
      }
      box(40, 36, 40, 28, trim, 6);
      c.drawCircle(const Offset(60, 47), 5, p..color = ink);
      c.drawRect(const Rect.fromLTWH(58, 48, 4, 10), p);
      for (final x in [21.0, 99.0]) {
        c.drawCircle(Offset(x, 72), 3, p..color = gold);
      }
    } else {
      final gems = math.min(-tier, 6);
      for (int i = 0; i < gems; i++) {
        final center = [
          const Offset(57, 62),
          const Offset(32, 56),
          const Offset(85, 52),
          const Offset(45, 33),
          const Offset(74, 30),
          const Offset(56, 18),
        ][i];
        c.save();
        c.translate(center.dx, center.dy);
        c.rotate(i * .87);
        final points = List.generate(
          6,
          (j) => Offset(
            23 * math.cos(j * math.pi / 3),
            21 * math.sin(j * math.pi / 3),
          ),
        );
        for (int j = 0; j < 6; j++) {
          c.drawPath(
            Path()
              ..moveTo(-5, -6)
              ..lineTo(points[j].dx, points[j].dy)
              ..lineTo(points[(j + 1) % 6].dx, points[(j + 1) % 6].dy)
              ..close(),
            p
              ..color = Color(
                const [
                  0xff124aaa,
                  0xff1787ef,
                  0xff4ce3ff,
                  0xffdeffff,
                  0xff1a9cfc,
                  0xff2551e9,
                ][j],
              ),
          );
        }
        c.restore();
      }
    }
    c.restore();
  }

  @override
  bool shouldRepaint(Treasure old) => tier != old.tier;
}

String arenaTitle(int fee) =>
    const {
      0: 'Garden',
      100: 'London',
      200: 'Paris',
      500: 'Delhi',
      1000: 'New York',
      5000: 'Tokyo',
    }[fee] ??
    'Arena $fee';

class ArenaCrest extends StatelessWidget {
  const ArenaCrest({super.key, this.knights = false, this.height = 124});
  final bool knights;
  final double height;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: CustomPaint(
      painter: _Skyline(),
      child: Center(
        child: knights
            ? Padding(
                padding: const EdgeInsets.fromLTRB(0, 12, 0, 3),
                child: knightPair(0),
              )
            : const Icon(
                Icons.account_balance_rounded,
                color: gold,
                size: 74,
                shadows: [
                  Shadow(color: ink, blurRadius: 5, offset: Offset(0, 4)),
                ],
              ),
      ),
    ),
  );
}

class _Skyline extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    c.save();
    c.clipRRect(
      RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(12)),
    );
    final p = Paint();
    p.shader = const RadialGradient(
      center: Alignment(0, .22),
      radius: .62,
      colors: [
        Color(0xffffee9a),
        Color(0xfff99529),
        Color(0xff8e3040),
        Color(0xff381e46),
      ],
    ).createShader(Offset.zero & s);
    c.drawRect(Offset.zero & s, p);
    p.shader = null;
    final mid = Offset(w / 2, h * .65);
    for (int i = 0; i < 18; i++) {
      final a = i * math.pi / 9;
      c.drawPath(
        Path()
          ..moveTo(mid.dx, mid.dy)
          ..lineTo(mid.dx + w * math.cos(a), mid.dy + w * math.sin(a))
          ..lineTo(
            mid.dx + w * math.cos(a + .16),
            mid.dy + w * math.sin(a + .16),
          )
          ..close(),
        p..color = const Color(0x18fff1b1),
      );
    }
    final random = math.Random(5);
    for (int i = 0; i < 60; i++) {
      c.drawCircle(
        Offset(random.nextDouble() * w, random.nextDouble() * h),
        .4 + random.nextDouble(),
        p..color = const Color(0xadfff4b6),
      );
    }
    for (int layer = 0; layer < 2; layer++) {
      final color = layer == 0
          ? const Color(0x775c2143)
          : const Color(0xff42172a);
      for (double x = 0; x < w; x += 16) {
        final top = h * (.38 + .34 * random.nextDouble() + layer * .15);
        c.drawRect(Rect.fromLTWH(x, top, 16, h - top), p..color = color);
        if (random.nextBool()) {
          c.drawRect(Rect.fromLTWH(x + 3, top - 6, 10, 7), p);
          c.drawRect(Rect.fromLTWH(x + 7, top - 14, 2, 9), p);
        }
        for (double y = top + 5; y < h; y += 7) {
          for (int col = 0; col < 2; col++) {
            if (random.nextBool()) {
              c.drawRect(
                Rect.fromLTWH(x + 3 + col * 6, y, 3, 3),
                p..color = const Color(0x99ffcf6a),
              );
            }
          }
        }
      }
    }
    c.drawRect(Rect.fromLTWH(0, h - 4, w, 4), p..color = gold);
    c.restore();
  }

  @override
  bool shouldRepaint(_Skyline old) => false;
}

class EntryCoins extends StatelessWidget {
  const EntryCoins({super.key});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 1800,
    ),
    builder: (_, progress, child) => SizedBox(
      height: 96,
      child: Stack(
        alignment: Alignment.center,
        children: [
          for (final side in [-1, 1])
            for (int i = 0; i < 7; i++)
              Builder(
                builder: (_) {
                  final t = (progress * 1.7 - i * .11).clamp(0.0, 1.0);
                  return Transform.translate(
                    offset: Offset(
                      side * (98 * (1 - t) + i % 3 * 6),
                      -20 + 50 * t - 15 * math.sin(t * math.pi) - i * 3 * t,
                    ),
                    child: Opacity(
                      opacity: math.min(1, t * 8),
                      child: Transform.rotate(
                        angle: side * math.pi * 2 * t,
                        child: const Icon(
                          Icons.monetization_on_rounded,
                          color: gold,
                          size: 26,
                          shadows: [
                            Shadow(
                              color: ink,
                              blurRadius: 3,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
        ],
      ),
    ),
  );
}
