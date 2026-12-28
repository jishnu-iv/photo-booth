import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../styles/ai_styles.dart';

/// Premium abstract artwork for a style (used when it has no reference
/// picture): deep cinematic gradient, a soft light bloom, fine engraved
/// lines and a thin-line icon.
class StyleArt extends StatelessWidget {
  const StyleArt({super.key, required this.style, this.iconScale = 0.36});
  final AiStyle style;

  /// Icon size relative to the shortest side.
  final double iconScale;

  @override
  Widget build(BuildContext context) {
    final c1 = style.colors.first, c2 = style.colors.last;
    return LayoutBuilder(
      builder: (context, box) {
        final side = math.min(box.maxWidth, box.maxHeight);
        return Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.lerp(c1, Colors.black, 0.35)!,
                    c1,
                    Color.lerp(c2, Colors.black, 0.25)!,
                  ],
                  stops: const [0, 0.55, 1],
                ),
              ),
            ),
            CustomPaint(painter: _ArtPainter(c2, style.id.hashCode)),
            Center(
              child: Icon(
                style.icon,
                size: side * iconScale,
                color: Colors.white.withValues(alpha: 0.92),
                shadows: [
                  Shadow(color: c2, blurRadius: side * 0.12),
                  Shadow(
                    color: c2.withValues(alpha: 0.6),
                    blurRadius: side * 0.3,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ArtPainter extends CustomPainter {
  _ArtPainter(this.glow, this.seed);
  final Color glow;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rnd = math.Random(seed);
    final centre = Offset(w * 0.5, h * 0.42);

    // Light bloom behind the icon.
    canvas.drawCircle(
      centre,
      w * 0.75,
      Paint()
        ..shader = RadialGradient(
          colors: [glow.withValues(alpha: 0.45), glow.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: centre, radius: w * 0.75)),
    );

    // Engraved concentric rings.
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.10);
    for (var i = 1; i <= 4; i++) {
      final r = w * (0.22 + i * 0.12);
      final start = rnd.nextDouble() * math.pi * 2;
      canvas.drawArc(
        Rect.fromCircle(center: centre, radius: r),
        start,
        math.pi * (0.9 + rnd.nextDouble() * 0.8),
        false,
        ring,
      );
    }

    // Fine diagonal light streaks.
    final streak = Paint()
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.05);
    for (var x = -h; x < w; x += 14) {
      canvas.drawLine(Offset(x, h), Offset(x + h, 0), streak);
    }

    // A few "stars" / particles.
    final dot = Paint()..color = Colors.white.withValues(alpha: 0.5);
    for (var i = 0; i < 14; i++) {
      canvas.drawCircle(
        Offset(rnd.nextDouble() * w, rnd.nextDouble() * h * 0.7),
        rnd.nextDouble() * 1.4 + 0.3,
        dot,
      );
    }

    // Vignette towards the bottom (text area).
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black.withValues(alpha: 0.75)],
          stops: const [0.45, 1],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(covariant _ArtPainter old) =>
      old.glow != glow || old.seed != seed;
}
