import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/settings.dart';
import 'scene_templates.dart';

/// Every template is drawn on this fixed portrait canvas. The final image is
/// exported at exactly this size (1080 x 1440 px), then scaled for display.
const kCanvasSize = Size(1080, 1440);

typedef TemplateBuilder = Widget Function(Widget photo, BoothSettings s);

class BoothTemplate {
  const BoothTemplate(
    this.id,
    this.name,
    this.builder, {
    this.needsCutout = false,
  });
  final String id;
  final String name;
  final TemplateBuilder builder;

  /// True for background-removal scenes: the builder gets the cut-out person
  /// (transparent background) instead of the full photo.
  final bool needsCutout;
}

final List<BoothTemplate> kTemplates = [
  BoothTemplate('event', 'Event Frame', _eventFrame),
  BoothTemplate('space', 'Space Explorer', spaceScene, needsCutout: true),
  BoothTemplate(
    'synthwave',
    'Synthwave City',
    synthwaveScene,
    needsCutout: true,
  ),
  BoothTemplate('coderain', 'Code Rain', codeRainScene, needsCutout: true),
  BoothTemplate('keynote', 'Keynote Speaker', keynoteScene, needsCutout: true),
  BoothTemplate('neon', 'Neon Cyber', _neonCyber),
  BoothTemplate('polaroid', 'Polaroid', _polaroid),
  BoothTemplate('magazine', 'Magazine Cover', _magazine),
  BoothTemplate('terminal', 'Hacker Mode', _terminal),
  BoothTemplate('comic', 'Comic Pop', _comic),
];

/// Renders a template at canvas size. Wrap in FittedBox to show it smaller.
class TemplateCanvas extends StatelessWidget {
  const TemplateCanvas({
    super.key,
    required this.template,
    required this.photo,
  });
  final BoothTemplate template;
  final Widget photo;

  @override
  Widget build(BuildContext context) {
    return SizedBox.fromSize(
      size: kCanvasSize,
      child: ClipRect(
        child: DefaultTextStyle(
          style: const TextStyle(
            color: Colors.white,
            fontFamily: 'sans-serif',
            height: 1.1,
          ),
          child: template.builder(photo, BoothSettings.instance),
        ),
      ),
    );
  }
}

/// Shrinks a single line of text so long event names/hashtags never overflow.
Widget _fit(Widget child) => FittedBox(fit: BoxFit.scaleDown, child: child);

// ---------------------------------------------------------------------------
// 1. Event frame: gradient border + event name + hashtag
// ---------------------------------------------------------------------------
Widget _eventFrame(Widget photo, BoothSettings s) {
  return Container(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF7C3AED), Color(0xFF2563EB), Color(0xFF06B6D4)],
      ),
    ),
    padding: const EdgeInsets.fromLTRB(48, 40, 48, 0),
    child: Column(
      children: [
        _fit(
          Text(
            s.eventName,
            style: const TextStyle(
              fontSize: 88,
              fontWeight: FontWeight.w900,
              letterSpacing: 4,
            ),
          ),
        ),
        const SizedBox(height: 28),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(36),
              border: Border.all(color: Colors.white, width: 10),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black38,
                  blurRadius: 30,
                  offset: Offset(0, 12),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(26),
              child: photo,
            ),
          ),
        ),
        SizedBox(
          height: 150,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: _fit(
                  Text(
                    s.hashtag,
                    style: const TextStyle(
                      fontSize: 56,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 24),
              Flexible(
                child: _fit(
                  const Text(
                    'I WAS HERE ✦',
                    style: TextStyle(
                      fontSize: 40,
                      fontWeight: FontWeight.w600,
                      color: Colors.white70,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// 2. Neon cyber: dark grid, glowing frame
// ---------------------------------------------------------------------------
Widget _neonCyber(Widget photo, BoothSettings s) {
  const pink = Color(0xFFFF2BD6);
  const cyan = Color(0xFF00F0FF);
  return Stack(
    fit: StackFit.expand,
    children: [
      const ColoredBox(color: Color(0xFF07041A)),
      CustomPaint(painter: _GridPainter(cyan.withValues(alpha: 0.18))),
      Positioned(
        left: 70,
        right: 70,
        top: 190,
        bottom: 230,
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: pink, width: 8),
            boxShadow: [
              BoxShadow(
                color: pink.withValues(alpha: 0.8),
                blurRadius: 40,
                spreadRadius: 4,
              ),
              BoxShadow(
                color: cyan.withValues(alpha: 0.5),
                blurRadius: 90,
                spreadRadius: 10,
              ),
            ],
          ),
          child: photo,
        ),
      ),
      Positioned(
        top: 60,
        left: 0,
        right: 0,
        child: Text(
          '// ${s.eventName}',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 72,
            fontWeight: FontWeight.w900,
            color: cyan,
            letterSpacing: 6,
            shadows: [Shadow(color: cyan, blurRadius: 24)],
          ),
        ),
      ),
      Positioned(
        bottom: 70,
        left: 0,
        right: 0,
        child: Column(
          children: [
            const Text(
              'ACCESS GRANTED',
              style: TextStyle(
                fontSize: 80,
                fontWeight: FontWeight.w900,
                color: pink,
                letterSpacing: 10,
                shadows: [Shadow(color: pink, blurRadius: 30)],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              s.hashtag,
              style: const TextStyle(
                fontSize: 40,
                color: Colors.white70,
                letterSpacing: 4,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _GridPainter extends CustomPainter {
  _GridPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 2;
    for (double x = 0; x < size.width; x += 60) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }
    for (double y = 0; y < size.height; y += 60) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter old) => old.color != color;
}

// ---------------------------------------------------------------------------
// 3. Polaroid: tilted instant photo with handwritten-style caption
// ---------------------------------------------------------------------------
Widget _polaroid(Widget photo, BoothSettings s) {
  return Container(
    decoration: const BoxDecoration(
      gradient: RadialGradient(
        radius: 1.2,
        colors: [Color(0xFFFDE68A), Color(0xFFF59E0B), Color(0xFFB45309)],
      ),
    ),
    child: Center(
      child: Transform.rotate(
        angle: -4 * math.pi / 180,
        child: Container(
          width: 880,
          height: 1160,
          padding: const EdgeInsets.fromLTRB(40, 40, 40, 0),
          decoration: const BoxDecoration(
            color: Color(0xFFFFFDF7),
            boxShadow: [
              BoxShadow(
                color: Colors.black45,
                blurRadius: 40,
                offset: Offset(10, 20),
              ),
            ],
          ),
          child: Column(
            children: [
              SizedBox(width: 800, height: 900, child: photo),
              Expanded(
                child: Center(
                  child: Text(
                    '${s.eventName} ♥',
                    style: const TextStyle(
                      fontSize: 64,
                      color: Color(0xFF1F2937),
                      fontStyle: FontStyle.italic,
                      fontWeight: FontWeight.w600,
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

// ---------------------------------------------------------------------------
// 4. Magazine cover: full-bleed photo with masthead and cover lines
// ---------------------------------------------------------------------------
Widget _magazine(Widget photo, BoothSettings s) {
  const red = Color(0xFFE11D48);
  Widget line(String big, String small) => Padding(
    padding: const EdgeInsets.only(bottom: 30),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          big,
          style: const TextStyle(
            fontSize: 56,
            fontWeight: FontWeight.w900,
            shadows: [Shadow(color: Colors.black87, blurRadius: 16)],
          ),
        ),
        Text(
          small,
          style: const TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w500,
            shadows: [Shadow(color: Colors.black87, blurRadius: 12)],
          ),
        ),
      ],
    ),
  );
  return Stack(
    fit: StackFit.expand,
    children: [
      photo,
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.black54,
              Colors.transparent,
              Colors.transparent,
              Colors.black87,
            ],
            stops: [0, 0.25, 0.55, 1],
          ),
        ),
      ),
      Positioned(
        top: 30,
        left: 40,
        right: 40,
        height: 230,
        child: _fit(
          const Text(
            'TECHLIFE',
            style: TextStyle(
              fontSize: 210,
              fontWeight: FontWeight.w900,
              color: red,
              letterSpacing: -6,
            ),
          ),
        ),
      ),
      Positioned(
        top: 270,
        left: 50,
        child: Text(
          'SPECIAL EDITION · ${s.eventName}',
          style: const TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w700,
            letterSpacing: 3,
          ),
        ),
      ),
      Positioned(
        left: 50,
        bottom: 60,
        width: 620,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              color: red,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              margin: const EdgeInsets.only(bottom: 24),
              child: const Text(
                'EXCLUSIVE',
                style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900),
              ),
            ),
            line('TECH PERSON OF THE YEAR', 'How they won the internet'),
            line('10X DEVELOPER', 'Secrets, coffee & late-night deploys'),
          ],
        ),
      ),
      Positioned(
        right: 50,
        bottom: 70,
        child: Text(
          s.hashtag,
          style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700),
        ),
      ),
    ],
  );
}

// ---------------------------------------------------------------------------
// 5. Hacker terminal: photo inside a terminal window, green tint
// ---------------------------------------------------------------------------
Widget _terminal(Widget photo, BoothSettings s) {
  const green = Color(0xFF22C55E);
  const mono = TextStyle(fontFamily: 'monospace', color: green, fontSize: 34);
  return Container(
    color: const Color(0xFF020617),
    padding: const EdgeInsets.all(50),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '\$ ./${s.eventName.toLowerCase().replaceAll(' ', '_')} --run',
          style: mono,
        ),
        const SizedBox(height: 8),
        Text(
          '> loading awesome_human.exe ... [OK]',
          style: mono.copyWith(color: green.withValues(alpha: 0.7)),
        ),
        const SizedBox(height: 30),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: green, width: 4),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Container(
                  height: 64,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  color: green.withValues(alpha: 0.15),
                  child: Row(
                    children: [
                      for (final c in [Colors.red, Colors.amber, green])
                        Container(
                          width: 26,
                          height: 26,
                          margin: const EdgeInsets.only(right: 14),
                          decoration: BoxDecoration(
                            color: c,
                            shape: BoxShape.circle,
                          ),
                        ),
                      const Spacer(),
                      Text('root@booth:~', style: mono.copyWith(fontSize: 28)),
                    ],
                  ),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(12),
                    ),
                    child: ColorFiltered(
                      // Slight green "matrix" tint while keeping the face visible.
                      colorFilter: const ColorFilter.matrix([
                        0.6,
                        0.2,
                        0.1,
                        0,
                        0,
                        0.3,
                        0.9,
                        0.2,
                        0,
                        10,
                        0.2,
                        0.2,
                        0.5,
                        0,
                        0,
                        0,
                        0,
                        0,
                        1,
                        0,
                      ]),
                      child: photo,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 30),
        Text(
          '> STATUS: CERTIFIED HACKER ✔',
          style: mono.copyWith(fontSize: 48, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text('> ${s.hashtag}', style: mono),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// 6. Comic pop: halftone dots, speech bubble, starburst
// ---------------------------------------------------------------------------
Widget _comic(Widget photo, BoothSettings s) {
  return Stack(
    fit: StackFit.expand,
    children: [
      const ColoredBox(color: Color(0xFFFFD60A)),
      CustomPaint(painter: _DotsPainter()),
      Positioned(
        left: 60,
        right: 60,
        top: 260,
        bottom: 160,
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: Colors.black, width: 14),
            boxShadow: const [
              BoxShadow(color: Colors.black, offset: Offset(24, 24)),
            ],
          ),
          child: photo,
        ),
      ),
      // Speech bubble
      Positioned(
        top: 50,
        left: 50,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 26),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(60),
            border: Border.all(color: Colors.black, width: 8),
          ),
          child: const Text(
            'I ❤ CODE!',
            style: TextStyle(
              fontSize: 84,
              fontWeight: FontWeight.w900,
              color: Colors.black,
            ),
          ),
        ),
      ),
      // Starburst
      Positioned(
        top: 40,
        right: 30,
        width: 300,
        height: 300,
        child: CustomPaint(
          painter: _BurstPainter(),
          child: Center(
            child: Transform.rotate(
              angle: 0.25,
              child: const Text(
                'BOOM!',
                style: TextStyle(
                  fontSize: 70,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  shadows: [Shadow(color: Colors.black, offset: Offset(4, 4))],
                ),
              ),
            ),
          ),
        ),
      ),
      Positioned(
        bottom: 40,
        left: 0,
        right: 0,
        child: Text(
          '${s.eventName}  ${s.hashtag}',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 46,
            fontWeight: FontWeight.w900,
            color: Colors.black,
          ),
        ),
      ),
    ],
  );
}

class _DotsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = const Color(0xFFF97316).withValues(alpha: 0.45);
    for (double y = 0; y < size.height; y += 36) {
      for (double x = (y ~/ 36).isEven ? 0 : 18; x < size.width; x += 36) {
        canvas.drawCircle(Offset(x, y), 8, p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _BurstPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final path = Path();
    const points = 14;
    for (var i = 0; i < points * 2; i++) {
      final r = (i.isEven ? size.width / 2 : size.width / 3.2);
      final a = i * math.pi / points;
      final o = c + Offset(math.cos(a) * r, math.sin(a) * r);
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = const Color(0xFFE11D48));
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.black
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
