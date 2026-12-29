import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Futuristic "HUD" design system: neon colours, sci-fi fonts, angled
/// (chamfered) panels, animated grid, scan lines and reactor rings.
class Hud {
  Hud._();

  // MERGE FUTURE brand palette (deep purple, violet -> pink, yellow dot).
  static const bg = Color(0xFF14072B);
  static const panel = Color(0xCC24104A);
  static const cyan = Color(0xFFB794FF); // primary accent (lavender violet)
  static const magenta = Color(0xFFEC4899); // brand pink
  static const violet = Color(0xFF7C3AED);
  static const green = Color(0xFF4ADE80);
  static const amber = Color(0xFFFACC15); // brand yellow dot
  static const dim = Color(0xB3E9DDFF);

  /// Brand gradient (as in "Chase the Change").
  static const brand = [
    Color(0xFFA78BFA),
    Color(0xFFD946EF),
    Color(0xFFEC4899),
  ];

  static List<Shadow> glow(Color c, [double blur = 16]) => [
    Shadow(color: c.withValues(alpha: 0.9), blurRadius: blur),
    Shadow(color: c.withValues(alpha: 0.45), blurRadius: blur * 2.5),
  ];

  /// Headline font (Outfit, bold geometric like the MERGE FUTURE site).
  static TextStyle display(
    double size, {
    Color color = Colors.white,
    Color? glowColor,
    double weight = 750,
    double spacing = 0.5,
  }) => TextStyle(
    fontFamily: 'Outfit',
    fontSize: size,
    fontWeight: FontWeight.normal,
    fontVariations: [ui.FontVariation('wght', weight)],
    letterSpacing: spacing,
    color: color,
    height: 1.1,
    shadows: glowColor == null ? null : glow(glowColor, size * 0.25),
  );

  /// Body / label font (Outfit).
  static TextStyle label(
    double size, {
    Color color = Colors.white,
    FontWeight weight = FontWeight.w600,
    double spacing = 1.2,
  }) => TextStyle(
    fontFamily: 'Outfit',
    fontSize: size,
    fontWeight: weight,
    // Outfit is a variable font: set the weight axis explicitly.
    fontVariations: [ui.FontVariation('wght', weight.value.toDouble())],
    letterSpacing: spacing,
    color: color,
    height: 1.15,
  );

  /// Rounded panel shape ([cut] = corner radius), like the brand's cards.
  static ShapeBorder shape({double cut = 18, Color? side, double width = 2}) =>
      RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(cut),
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
    final w = size.width, h = size.height;
    if (opaque) {
      canvas.drawRect(
        r,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(0, h),
            const [Color(0xFF12062A), Color(0xFF1E0A3C), Color(0xFF2A0B45)],
            const [0, 0.55, 1],
          ),
      );
    }
    // Soft glows: pink "beam" top-right, violet bottom-left.
    final t = a.value * math.pi * 2;
    canvas.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(w * (0.85 + 0.05 * math.sin(t)), h * 0.08),
          w * 0.9,
          [Hud.magenta.withValues(alpha: 0.22), Colors.transparent],
        ),
    );
    canvas.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(w * 0.1, h * (0.9 + 0.03 * math.cos(t))),
          w,
          [Hud.violet.withValues(alpha: 0.30), Colors.transparent],
        ),
    );

    // Flowing wave lines near the bottom, like the brand artwork.
    for (var k = 0; k < 7; k++) {
      final path = Path();
      final base = h * (0.78 + k * 0.03);
      final amp = h * (0.012 + k * 0.003);
      for (var x = 0.0; x <= w; x += 8) {
        final y =
            base +
            amp * math.sin(x / w * math.pi * 3 + t + k * 0.6) +
            amp * 0.5 * math.sin(x / w * math.pi * 7 - t * 1.5);
        x == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = Color.lerp(
            Hud.cyan,
            Hud.magenta,
            k / 6,
          )!.withValues(alpha: 0.10 + k * 0.025),
      );
    }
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
