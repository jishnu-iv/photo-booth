import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../services/camera_service.dart';
import '../services/gesture_service.dart';
import '../services/settings.dart';

/// Futuristic "HUD" design system: neon colours, sci-fi fonts, angled
/// (chamfered) panels, animated grid, scan lines and reactor rings.
class Hud {
  Hud._();

  static const bg = Color(0xFF04060D);
  static const panel = Color(0xCC0A1022);
  static const cyan = Color(0xFF00E5FF);
  static const magenta = Color(0xFFFF2BD6);
  static const violet = Color(0xFF8B5CF6);
  static const green = Color(0xFF39FF88);
  static const amber = Color(0xFFFFC14D);
  static const dim = Color(0xB3CFFAFE);

  static List<Shadow> glow(Color c, [double blur = 16]) => [
    Shadow(color: c.withValues(alpha: 0.9), blurRadius: blur),
    Shadow(color: c.withValues(alpha: 0.45), blurRadius: blur * 2.5),
  ];

  /// Headline font (Orbitron).
  static TextStyle display(
    double size, {
    Color color = Colors.white,
    Color? glowColor,
    double weight = 800,
    double spacing = 3,
  }) => TextStyle(
    fontFamily: 'Orbitron',
    fontSize: size,
    fontWeight: FontWeight.normal,
    fontVariations: [ui.FontVariation('wght', weight)],
    letterSpacing: spacing,
    color: color,
    height: 1.1,
    shadows: glowColor == null ? null : glow(glowColor, size * 0.25),
  );

  /// Body / label font (Rajdhani).
  static TextStyle label(
    double size, {
    Color color = Colors.white,
    FontWeight weight = FontWeight.w600,
    double spacing = 1.2,
  }) => TextStyle(
    fontFamily: 'Rajdhani',
    fontSize: size,
    fontWeight: weight,
    letterSpacing: spacing,
    color: color,
    height: 1.15,
  );

  /// Panel shape with two cut corners (top-left, bottom-right).
  static ShapeBorder shape({double cut = 18, Color? side, double width = 2}) =>
      BeveledRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(cut),
          bottomRight: Radius.circular(cut),
        ),
        side: side == null
            ? BorderSide.none
            : BorderSide(color: side, width: width),
      );

  /// Clips a child to [shape].
  static Widget clip(Widget child, {double cut = 18}) => ClipPath(
    clipper: ShapeBorderClipper(shape: shape(cut: cut)),
    child: child,
  );
}

/// Glassy chamfered panel with a neon outline.
class HudPanel extends StatelessWidget {
  const HudPanel({
    super.key,
    required this.child,
    this.color = Hud.cyan,
    this.padding = const EdgeInsets.all(20),
    this.cut = 18,
    this.glow = true,
    this.fill = Hud.panel,
  });
  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;
  final double cut;
  final bool glow;
  final Color fill;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: ShapeDecoration(
        color: fill,
        shape: Hud.shape(cut: cut, side: color.withValues(alpha: 0.85)),
        shadows: glow
            ? [BoxShadow(color: color.withValues(alpha: 0.28), blurRadius: 22)]
            : null,
      ),
      child: child,
    );
  }
}

/// Fades its child in and out (status lights, "touch to start").
class Blink extends StatefulWidget {
  const Blink({
    super.key,
    required this.child,
    this.period = const Duration(milliseconds: 900),
  });
  final Widget child;
  final Duration period;

  @override
  State<Blink> createState() => _BlinkState();
}

class _BlinkState extends State<Blink> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: widget.period)
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween(begin: 0.25, end: 1.0).animate(_c),
    child: widget.child,
  );
}

/// Small uppercase status label with a (blinking) light: "● SYSTEM ONLINE".
class HudTag extends StatelessWidget {
  const HudTag(
    this.text, {
    super.key,
    this.color = Hud.cyan,
    this.blink = false,
    this.size = 16,
  });
  final String text;
  final Color color;
  final bool blink;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: size * 0.6,
      height: size * 0.6,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: color, blurRadius: 10)],
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        blink ? Blink(child: dot) : dot,
        SizedBox(width: size * 0.6),
        Flexible(
          child: Text(
            text.toUpperCase(),
            style: Hud.label(
              size,
              color: color,
              weight: FontWeight.w700,
              spacing: size * 0.25,
            ),
          ),
        ),
      ],
    );
  }
}

/// HH:MM clock for the HUD header.
class HudClock extends StatefulWidget {
  const HudClock({super.key});

  @override
  State<HudClock> createState() => _HudClockState();
}

class _HudClockState extends State<HudClock> {
  late final Timer _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 10), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return Text(
      '${two(n.hour)}:${two(n.minute)}',
      style: Hud.display(20, color: Hud.cyan, spacing: 3),
    );
  }
}

/// Animated background: dark base, neon glows, a slowly scrolling grid and a
/// scan band. With [opaque] false it is an overlay (e.g. over the camera).
class HudBackground extends StatefulWidget {
  const HudBackground({super.key, this.child, this.opaque = true});
  final Widget? child;
  final bool opaque;

  @override
  State<HudBackground> createState() => _HudBackgroundState();
}

class _HudBackgroundState extends State<HudBackground>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(painter: _GridPainter(_c, widget.opaque)),
          ),
        ),
        if (widget.child != null) widget.child!,
      ],
    );
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter(this.a, this.opaque) : super(repaint: a);
  final Animation<double> a;
  final bool opaque;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    if (opaque) canvas.drawRect(r, Paint()..color = Hud.bg);
    canvas.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(size.width * 0.5, size.height * 0.04),
          size.width * 0.9,
          [Hud.cyan.withValues(alpha: 0.16), Colors.transparent],
        ),
    );
    canvas.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(size.width * 0.9, size.height * 0.96),
          size.width * 0.9,
          [Hud.magenta.withValues(alpha: 0.14), Colors.transparent],
        ),
    );

    // Grid, scrolling slowly downwards.
    const step = 48.0;
    final g = Paint()
      ..color = Hud.cyan.withValues(alpha: 0.07)
      ..strokeWidth = 1;
    for (var x = 0.0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), g);
    }
    final drift = (a.value * step * 4) % step;
    for (var y = drift - step; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), g);
    }

    // Scan band
    final y = a.value * (size.height + 240) - 120;
    canvas.drawRect(
      Rect.fromLTWH(0, y - 120, size.width, 240),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, y - 120),
          Offset(0, y + 120),
          [
            Colors.transparent,
            Hud.cyan.withValues(alpha: 0.07),
            Colors.transparent,
          ],
          const [0, 0.5, 1],
        ),
    );
    canvas.drawLine(
      Offset(0, y),
      Offset(size.width, y),
      Paint()
        ..color = Hud.cyan.withValues(alpha: 0.18)
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.opaque != opaque;
}

/// Viewfinder overlay: glowing corner brackets, edge ticks and an optional
/// moving scan line. Fills its parent; ignores touches.
class HudFrame extends StatefulWidget {
  const HudFrame({
    super.key,
    this.color = Hud.cyan,
    this.scan = true,
    this.inset = 24,
    this.length = 56,
  });
  final Color color;
  final bool scan;
  final double inset;
  final double length;

  @override
  State<HudFrame> createState() => _HudFrameState();
}

class _HudFrameState extends State<HudFrame>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  );

  @override
  void initState() {
    super.initState();
    if (widget.scan) _c.repeat();
  }

  @override
  void didUpdateWidget(HudFrame old) {
    super.didUpdateWidget(old);
    if (widget.scan && !_c.isAnimating) _c.repeat();
    if (!widget.scan && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: SizedBox.expand(
          child: CustomPaint(
            painter: _FramePainter(
              _c,
              widget.color,
              widget.scan,
              widget.inset,
              widget.length,
            ),
          ),
        ),
      ),
    );
  }
}

class _FramePainter extends CustomPainter {
  _FramePainter(this.a, this.color, this.scan, this.inset, this.len)
    : super(repaint: a);
  final Animation<double> a;
  final Color color;
  final bool scan;
  final double inset, len;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(inset);
    final path = Path();
    void corner(Offset p, double dx, double dy) {
      path
        ..moveTo(p.dx + dx * len, p.dy)
        ..lineTo(p.dx, p.dy)
        ..lineTo(p.dx, p.dy + dy * len);
    }

    corner(r.topLeft, 1, 1);
    corner(r.topRight, -1, 1);
    corner(r.bottomLeft, 1, -1);
    corner(r.bottomRight, -1, -1);
    // Edge ticks
    for (final p in [r.centerLeft, r.centerRight]) {
      path
        ..moveTo(p.dx, p.dy - 18)
        ..lineTo(p.dx, p.dy + 18);
    }
    for (final p in [r.topCenter, r.bottomCenter]) {
      path
        ..moveTo(p.dx - 18, p.dy)
        ..lineTo(p.dx + 18, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..color = color.withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.square
        ..color = color,
    );

    if (scan) {
      final y = r.top + a.value * r.height;
      canvas.drawRect(
        Rect.fromLTRB(r.left, y - 90, r.right, y),
        Paint()
          ..shader = ui.Gradient.linear(Offset(0, y - 90), Offset(0, y), [
            Colors.transparent,
            color.withValues(alpha: 0.16),
          ]),
      );
      canvas.drawLine(
        Offset(r.left, y),
        Offset(r.right, y),
        Paint()
          ..color = color.withValues(alpha: 0.8)
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_FramePainter old) =>
      old.color != color || old.scan != scan;
}

/// Spinning "reactor" rings with a progress arc in the middle.
class ReactorRing extends StatefulWidget {
  const ReactorRing({
    super.key,
    required this.size,
    this.child,
    this.progress = 0,
    this.color = Hud.cyan,
    this.accent = Hud.magenta,
  });
  final double size;
  final Widget? child;
  final double progress;
  final Color color;
  final Color accent;

  @override
  State<ReactorRing> createState() => _ReactorRingState();
}

class _ReactorRingState extends State<ReactorRing>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: widget.size,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _RingPainter(
            _c,
            widget.progress,
            widget.color,
            widget.accent,
          ),
          child: Center(child: widget.child),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.a, this.progress, this.color, this.accent)
    : super(repaint: a);
  final Animation<double> a;
  final double progress;
  final Color color, accent;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final t = a.value * 2 * math.pi;

    // Inner glow disc
    canvas.drawCircle(
      c,
      r * 0.6,
      Paint()
        ..shader = ui.Gradient.radial(c, r * 0.6, [
          color.withValues(alpha: 0.22),
          Colors.transparent,
        ]),
    );
    // Faint outer circle
    canvas.drawCircle(
      c,
      r * 0.97,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = color.withValues(alpha: 0.25),
    );
    // Outer rotating arcs
    final arcRect = Rect.fromCircle(center: c, radius: r * 0.9);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.035
      ..strokeCap = StrokeCap.round
      ..color = color;
    for (var i = 0; i < 3; i++) {
      canvas.drawArc(arcRect, t + i * 2 * math.pi / 3, 1.2, false, arc);
    }
    // Tick ring, rotating the other way
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-t * 0.6);
    final tick = Paint()
      ..strokeWidth = 2
      ..color = color.withValues(alpha: 0.55);
    for (var i = 0; i < 60; i++) {
      final ang = i * 2 * math.pi / 60;
      final dir = Offset(math.cos(ang), math.sin(ang));
      final len = i % 5 == 0 ? r * 0.08 : r * 0.04;
      canvas.drawLine(dir * (r * 0.78), dir * (r * 0.78 - len), tick);
    }
    canvas.restore();
    // Progress track + arc
    final pr = Rect.fromCircle(center: c, radius: r * 0.64);
    canvas.drawCircle(
      c,
      r * 0.64,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.06
        ..color = Colors.white.withValues(alpha: 0.08),
    );
    if (progress > 0) {
      final sweep = 2 * math.pi * progress.clamp(0.0, 1.0);
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.06
        ..strokeCap = StrokeCap.round
        ..color = accent;
      canvas.drawArc(
        pr,
        -math.pi / 2,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.1
          ..color = accent.withValues(alpha: 0.5)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
      );
      canvas.drawArc(pr, -math.pi / 2, sweep, false, p);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color || old.accent != accent;
}

/// Small square icon button in HUD style (back / close).
class HudIconButton extends StatelessWidget {
  const HudIconButton({super.key, required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = Hud.shape(cut: 14);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        customBorder: shape,
        onTap: onTap,
        child: Ink(
          width: 76,
          height: 76,
          decoration: ShapeDecoration(
            color: Hud.panel,
            shape: Hud.shape(cut: 14, side: Hud.cyan.withValues(alpha: 0.7)),
          ),
          child: Icon(icon, size: 38, color: Hud.cyan),
        ),
      ),
    );
  }
}

/// Live "body scanner": a stick figure of what the camera sees, so visitors
/// get feedback that their hand is being tracked.
class BodyScanner extends StatelessWidget {
  const BodyScanner({super.key, this.width = 120});
  final double width;

  static bool get _mirror {
    final cam = CameraService.instance.current;
    // Selfie-style view: the person sees themselves like in a mirror.
    final selfie = cam != null && cam.lensDirection != CameraLensDirection.back;
    return selfie != BoothSettings.instance.previewMirror;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: GestureService.instance,
      builder: (context, _) {
        final g = GestureService.instance;
        final size = g.uprightSize.isEmpty
            ? const Size(720, 1280)
            : g.uprightSize;
        return Container(
          width: width,
          height: width * size.height / size.width,
          decoration: ShapeDecoration(
            color: const Color(0x99000000),
            shape: Hud.shape(
              cut: 10,
              side: Hud.cyan.withValues(alpha: 0.5),
              width: 1.5,
            ),
          ),
          child: CustomPaint(
            painter: BodyScanPainter(
              g.lastBody,
              size,
              g.tracker,
              mirror: _mirror,
            ),
          ),
        );
      },
    );
  }
}

class BodyScanPainter extends CustomPainter {
  BodyScanPainter(this.b, this.frame, this.t, {this.mirror = false});
  final BodyPoints? b;
  final Size frame;
  final GestureTracker t;
  final bool mirror;

  @override
  void paint(Canvas canvas, Size size) {
    // Faint grid
    final grid = Paint()
      ..color = Hud.cyan.withValues(alpha: 0.08)
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += size.width / 6) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (var y = 0.0; y < size.height; y += size.width / 6) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final body = b;
    if (body == null || !t.personPresent) {
      final tp = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: 'NO\nSIGNAL',
          style: Hud.label(
            size.width * 0.14,
            color: Hud.cyan.withValues(alpha: 0.6),
            weight: FontWeight.w700,
            spacing: 2,
          ),
        ),
        textAlign: TextAlign.center,
      )..layout(maxWidth: size.width);
      tp.paint(
        canvas,
        Offset((size.width - tp.width) / 2, (size.height - tp.height) / 2),
      );
      return;
    }
    final sx = size.width / frame.width, sy = size.height / frame.height;
    Offset m(Offset p) =>
        Offset((mirror ? frame.width - p.dx : p.dx) * sx, p.dy * sy);

    final ls = m(body.leftShoulder), rs = m(body.rightShoulder);
    final swImg = (body.leftShoulder - body.rightShoulder).distance;
    final sw = (ls - rs).distance;
    final mid = Offset((ls.dx + rs.dx) / 2, (ls.dy + rs.dy) / 2);
    final line = Paint()
      ..color = Hud.cyan
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    // Head, shoulders, torso
    canvas.drawCircle(
      mid - Offset(0, sw * 0.75),
      sw * 0.32,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Hud.cyan,
    );
    canvas.drawLine(ls, rs, line);
    canvas.drawLine(mid, Offset(mid.dx, size.height), line..strokeWidth = 2);

    // Raise line: the hand must go above it.
    final shoulderY = (body.leftShoulder.dy + body.rightShoulder.dy) / 2;
    final y = (shoulderY - GestureTracker.raiseLevel * swImg) * sy;
    final dash = Paint()
      ..color = Hud.magenta.withValues(alpha: 0.8)
      ..strokeWidth = 2;
    for (var x = 0.0; x < size.width; x += 10) {
      canvas.drawLine(Offset(x, y), Offset(x + 5, y), dash);
    }

    final handColor = t.handRaised ? Hud.green : Hud.magenta;
    for (final (w, sh) in [(body.leftWrist, ls), (body.rightWrist, rs)]) {
      if (w == null) continue;
      final p = m(w);
      canvas.drawLine(
        sh,
        p,
        Paint()
          ..color = Hud.cyan.withValues(alpha: 0.6)
          ..strokeWidth = 2.5,
      );
      canvas.drawCircle(
        p,
        sw * 0.16 + 6,
        Paint()
          ..color = handColor.withValues(alpha: 0.5)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
      canvas.drawCircle(p, sw * 0.08 + 3, Paint()..color = handColor);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
