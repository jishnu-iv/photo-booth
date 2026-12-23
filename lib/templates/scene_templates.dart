// Background-removal templates: the person is cut out of the photo (see
// SegmentationService) and placed into a scene drawn entirely in code.
//
// Each builder receives the cut-out widget (transparent background) instead of
// the full photo.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../services/settings.dart';

Widget _fit(Widget child) => FittedBox(fit: BoxFit.scaleDown, child: child);

/// Coloured blurred halo behind the person — makes the cut-out pop and hides
/// small mask imperfections at the edges.
Widget _glow(Widget cutout, Color color, {double sigma = 18}) => Stack(
  fit: StackFit.expand,
  children: [
    ImageFiltered(
      imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
      child: ColorFiltered(
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
        child: cutout,
      ),
    ),
    cutout,
  ],
);

const _shadowText = [Shadow(color: Colors.black87, blurRadius: 18)];

// ---------------------------------------------------------------------------
// 1. Space explorer
// ---------------------------------------------------------------------------
Widget spaceScene(Widget cutout, BoothSettings s) {
  return Stack(
    fit: StackFit.expand,
    children: [
      CustomPaint(painter: _SpacePainter()),
      Positioned(
        left: 0,
        right: 0,
        top: 230,
        bottom: 0,
        child: _glow(cutout, const Color(0xFF60A5FA), sigma: 24),
      ),
      Positioned(
        top: 50,
        left: 40,
        right: 40,
        child: Column(
          children: [
            const Text(
              'MISSION CONTROL',
              style: TextStyle(
                fontSize: 40,
                letterSpacing: 14,
                color: Color(0xFF93C5FD),
              ),
            ),
            _fit(
              Text(
                s.eventName,
                style: const TextStyle(
                  fontSize: 96,
                  fontWeight: FontWeight.w900,
                  shadows: _shadowText,
                ),
              ),
            ),
          ],
        ),
      ),
      Positioned(
        bottom: 50,
        left: 40,
        right: 40,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 18),
          decoration: BoxDecoration(
            color: Colors.black54,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFF60A5FA), width: 3),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.rocket_launch,
                size: 56,
                color: Color(0xFF93C5FD),
              ),
              const SizedBox(width: 20),
              const Expanded(
                child: Text(
                  'OFFICIAL ASTRONAUT',
                  style: TextStyle(fontSize: 46, fontWeight: FontWeight.w900),
                ),
              ),
              Flexible(
                child: _fit(
                  Text(
                    s.hashtag,
                    style: const TextStyle(
                      fontSize: 34,
                      color: Color(0xFF93C5FD),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

class _SpacePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = const Color(0xFF030712));
    // Nebula clouds
    for (final (c, color, r) in [
      (const Offset(200, 400), const Color(0xAA7C3AED), 520.0),
      (const Offset(900, 900), const Color(0x882563EB), 600.0),
      (const Offset(500, 1300), const Color(0x66DB2777), 500.0),
    ]) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }
    // Stars (seeded so every photo looks the same)
    final rnd = math.Random(7);
    final star = Paint()..color = Colors.white;
    for (var i = 0; i < 450; i++) {
      final o = Offset(
        rnd.nextDouble() * size.width,
        rnd.nextDouble() * size.height,
      );
      star.color = Colors.white.withValues(alpha: 0.3 + rnd.nextDouble() * 0.7);
      canvas.drawCircle(o, rnd.nextDouble() * 2.6 + 0.4, star);
    }
    // Ringed planet, top right
    const pc = Offset(870, 300);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..color = const Color(0xCCFDE68A);
    canvas.save();
    canvas.translate(pc.dx, pc.dy);
    canvas.rotate(-0.35);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 420, height: 110),
      ring,
    );
    canvas.restore();
    canvas.drawCircle(
      pc,
      130,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFBBF24), Color(0xFFEA580C), Color(0xFF7C2D12)],
        ).createShader(Rect.fromCircle(center: pc, radius: 130)),
    );
    // Front half of the ring over the planet
    canvas.save();
    canvas.translate(pc.dx, pc.dy);
    canvas.rotate(-0.35);
    canvas.drawArc(
      Rect.fromCenter(center: Offset.zero, width: 420, height: 110),
      0,
      math.pi,
      false,
      ring,
    );
    canvas.restore();
    // Earth-like horizon glow at the bottom
    const ec = Offset(540, 2050);
    canvas.drawCircle(
      ec,
      900,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFF1D4ED8), Color(0xFF0EA5E9), Color(0x000EA5E9)],
          stops: [0.85, 0.93, 1],
        ).createShader(Rect.fromCircle(center: ec, radius: 900)),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// 2. Synthwave city: striped sun, skyline, neon grid floor
// ---------------------------------------------------------------------------
Widget synthwaveScene(Widget cutout, BoothSettings s) {
  const pink = Color(0xFFFF2BD6);
  const cyan = Color(0xFF22D3EE);
  return Stack(
    fit: StackFit.expand,
    children: [
      CustomPaint(painter: _SynthwavePainter()),
      Positioned(
        left: 0,
        right: 0,
        top: 260,
        bottom: 0,
        child: _glow(cutout, pink, sigma: 22),
      ),
      Positioned(
        top: 50,
        left: 40,
        right: 40,
        child: _fit(
          Text(
            s.eventName,
            style: const TextStyle(
              fontSize: 100,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              color: cyan,
              shadows: [
                Shadow(color: cyan, blurRadius: 30),
                Shadow(color: pink, offset: Offset(6, 6)),
              ],
            ),
          ),
        ),
      ),
      Positioned(
        bottom: 50,
        left: 0,
        right: 0,
        child: Column(
          children: [
            const Text(
              'NIGHT CITY CODER',
              style: TextStyle(
                fontSize: 64,
                fontWeight: FontWeight.w900,
                letterSpacing: 6,
                shadows: [Shadow(color: pink, blurRadius: 26)],
              ),
            ),
            Text(
              s.hashtag,
              style: const TextStyle(
                fontSize: 36,
                color: cyan,
                letterSpacing: 4,
                shadows: _shadowText,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _SynthwavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final horizon = h * 0.62;
    // Sky
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, horizon),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF0F0524),
            Color(0xFF581C87),
            Color(0xFFDB2777),
            Color(0xFFF97316),
          ],
          stops: [0, 0.45, 0.8, 1],
        ).createShader(Rect.fromLTWH(0, 0, w, horizon)),
    );
    // Striped sun
    final sc = Offset(w / 2, horizon - 120);
    const r = 300.0;
    final sun = Path()..addOval(Rect.fromCircle(center: sc, radius: r));
    final stripes = Path()..addRect(Rect.fromLTWH(0, 0, w, sc.dy));
    var gap = 8.0;
    for (var y = sc.dy; y < sc.dy + r; y += 46) {
      stripes.addRect(Rect.fromLTWH(0, y + gap, w, 46 - gap));
      gap += 4;
    }
    canvas.drawPath(
      Path.combine(PathOperation.intersect, sun, stripes),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFDE047), Color(0xFFF472B6)],
        ).createShader(Rect.fromCircle(center: sc, radius: r)),
    );
    // Skyline
    final rnd = math.Random(3);
    final building = Paint()..color = const Color(0xFF12051F);
    var x = -20.0;
    while (x < w) {
      final bw = 70 + rnd.nextDouble() * 90;
      final bh = 120 + rnd.nextDouble() * 330;
      final r0 = Rect.fromLTWH(x, horizon - bh, bw, bh);
      canvas.drawRect(r0, building);
      final win = Paint()
        ..color = (rnd.nextBool()
            ? const Color(0xFF22D3EE)
            : const Color(0xFFFDE047));
      for (var wy = r0.top + 16; wy < r0.bottom - 20; wy += 26) {
        for (var wx = r0.left + 12; wx < r0.right - 14; wx += 22) {
          if (rnd.nextDouble() < 0.35) {
            win.color = win.color.withValues(
              alpha: 0.5 + rnd.nextDouble() * 0.5,
            );
            canvas.drawRect(Rect.fromLTWH(wx, wy, 9, 12), win);
          }
        }
      }
      x += bw + 6;
    }
    // Floor + perspective grid
    canvas.drawRect(
      Rect.fromLTWH(0, horizon, w, h - horizon),
      Paint()..color = const Color(0xFF0B0118),
    );
    final grid = Paint()
      ..color = const Color(0xFFFF2BD6)
      ..strokeWidth = 3;
    for (var i = -12; i <= 12; i++) {
      canvas.drawLine(
        Offset(w / 2 + i * 14, horizon),
        Offset(w / 2 + i * 220, h),
        grid,
      );
    }
    for (var t = 0.0; t < 1; t += 0.1) {
      final y = horizon + (h - horizon) * t * t;
      canvas.drawLine(Offset(0, y), Offset(w, y), grid);
    }
    canvas.drawLine(
      Offset(0, horizon),
      Offset(w, horizon),
      Paint()
        ..color = const Color(0xFFFF2BD6)
        ..strokeWidth = 6
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// 3. Code rain: falling green characters
// ---------------------------------------------------------------------------
Widget codeRainScene(Widget cutout, BoothSettings s) {
  const green = Color(0xFF22C55E);
  return Stack(
    fit: StackFit.expand,
    children: [
      const ColoredBox(color: Colors.black),
      CustomPaint(painter: _CodeRainPainter()),
      Positioned(
        left: 0,
        right: 0,
        top: 200,
        bottom: 0,
        child: _glow(cutout, green, sigma: 20),
      ),
      Positioned(
        top: 60,
        left: 40,
        right: 40,
        child: _fit(
          Text(
            '> ${s.eventName}_',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 76,
              fontWeight: FontWeight.w900,
              color: green,
              shadows: [Shadow(color: green, blurRadius: 24)],
            ),
          ),
        ),
      ),
      Positioned(
        bottom: 50,
        left: 0,
        right: 0,
        child: Column(
          children: [
            const Text(
              'THE CHOSEN DEV',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 80,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                shadows: [Shadow(color: green, blurRadius: 30)],
              ),
            ),
            Text(
              s.hashtag,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 36,
                color: green,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _CodeRainPainter extends CustomPainter {
  static const _chars = 'ｱｲｳｴｵｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄ0123456789ABCDEF<>{}=+*';

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(11);
    const colW = 40.0;
    for (var x = 0.0; x < size.width; x += colW) {
      // One TextPainter per column (fast): random characters stacked vertically.
      final len = 10 + rnd.nextInt(26);
      final top = -200 + rnd.nextDouble() * size.height * 0.7;
      final text = List.generate(
        len,
        (_) => _chars[rnd.nextInt(_chars.length)],
      ).join('\n');
      final colH = len * 38.0;
      final tp = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 30,
            height: 38 / 30,
            fontWeight: FontWeight.w700,
            foreground: Paint()
              ..shader = ui.Gradient.linear(
                Offset(0, top),
                Offset(0, top + colH),
                [
                  const Color(0x0022C55E),
                  const Color(0xCC22C55E),
                  const Color(0xFFD9F99D),
                ],
                [0, 0.85, 1],
              ),
          ),
        ),
      )..layout();
      tp.paint(canvas, Offset(x + 6, top));
      tp.dispose();
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// 4. Keynote speaker: on stage, big screen, spotlights, audience in front
// ---------------------------------------------------------------------------
Widget keynoteScene(Widget cutout, BoothSettings s) {
  const accent = Color(0xFF06B6D4);
  return Stack(
    fit: StackFit.expand,
    children: [
      CustomPaint(painter: _StagePainter()),
      // Big screen behind the speaker
      Positioned(
        top: 90,
        left: 70,
        right: 70,
        height: 560,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF7C3AED), Color(0xFF2563EB), Color(0xFF06B6D4)],
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x997C3AED),
                blurRadius: 80,
                spreadRadius: 10,
              ),
            ],
          ),
          padding: const EdgeInsets.all(40),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              _fit(
                Text(
                  s.eventName,
                  style: const TextStyle(
                    fontSize: 90,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'THE FUTURE IS NOW',
                style: TextStyle(
                  fontSize: 40,
                  letterSpacing: 10,
                  color: Colors.white70,
                ),
              ),
            ],
          ),
        ),
      ),
      // Speaker
      Positioned(
        left: 60,
        right: 60,
        top: 330,
        bottom: 0,
        child: _glow(cutout, Colors.white, sigma: 30),
      ),
      // Audience heads in the foreground
      CustomPaint(painter: _AudiencePainter()),
      // Lower-third banner
      Positioned(
        left: 50,
        right: 50,
        bottom: 210,
        child: Row(
          children: [
            Container(width: 18, height: 150, color: accent),
            Expanded(
              child: Container(
                height: 150,
                color: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 30),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'KEYNOTE SPEAKER',
                      style: TextStyle(
                        fontSize: 56,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    _fit(
                      Text(
                        'Changing the world, one commit at a time · ${s.hashtag}',
                        style: const TextStyle(
                          fontSize: 28,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _StagePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF020617), Color(0xFF111827), Color(0xFF1E1B4B)],
        ).createShader(Offset.zero & size),
    );
    // Spotlight cones
    for (final sx in [w * 0.15, w * 0.85]) {
      final cone = Path()
        ..moveTo(sx - 20, 0)
        ..lineTo(sx + 20, 0)
        ..lineTo(w / 2 + 260, h)
        ..lineTo(w / 2 - 260, h)
        ..close();
      canvas.drawPath(
        cone,
        Paint()
          ..shader = ui.Gradient.linear(Offset(sx, 0), Offset(w / 2, h), [
            const Color(0x55FFFFFF),
            const Color(0x00FFFFFF),
          ]),
      );
    }
    // Stage floor
    canvas.drawRect(
      Rect.fromLTWH(0, h * 0.8, w, h * 0.2),
      Paint()..color = const Color(0xFF0B0B14),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _AudiencePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = const Color(0xFF000000);
    final rnd = math.Random(5);
    for (var x = -30.0; x < size.width + 60; x += 120 + rnd.nextDouble() * 30) {
      final headR = 46 + rnd.nextDouble() * 14;
      final baseY = size.height - 40 + rnd.nextDouble() * 30;
      canvas.drawCircle(Offset(x, baseY - 110), headR, p);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(x, baseY + 20),
            width: headR * 3.2,
            height: 200,
          ),
          const Radius.circular(70),
        ),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
