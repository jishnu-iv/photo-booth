import 'package:flutter/material.dart';

import '../services/camera_service.dart';
import '../services/settings.dart';
import '../styles/ai_styles.dart';
import '../styles/style_refs.dart';
import '../ui/hud.dart';
import '../ui/style_art.dart';
import '../widgets.dart';
import 'capture_screen.dart';
import 'staff_gate.dart';

/// Start screen: the visitor picks a fun AI style, then presses START.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  StyleCategory? _category; // null = all
  AiStyle? _selected;
  final _grid = ScrollController();

  @override
  void initState() {
    super.initState();
    // Warm up the camera so the countdown can start right away.
    CameraService.instance.init();
  }

  @override
  void dispose() {
    _grid.dispose();
    super.dispose();
  }

  List<AiStyle> get _all => StyleRefs.instance.allStyles;

  List<AiStyle> get _visible => _category == null
      ? _all
      : _all.where((s) => s.category == _category).toList();

  Future<void> _start() async {
    final style = _selected;
    if (style == null) return;
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => CaptureScreen(style: style)));
    // Back on the start screen (finished, cancelled or idle reset): fresh
    // state for the next visitor.
    if (!mounted) return;
    setState(() {
      _selected = null;
      _category = null;
    });
    if (_grid.hasClients) _grid.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        BoothSettings.instance,
        StyleRefs.instance,
      ]),
      builder: (context, _) {
        final s = BoothSettings.instance;
        return Scaffold(
          body: HudBackground(
            child: Stack(
              children: [
                SafeArea(
                  child: Column(
                    children: [
                      _header(s),
                      _categories(),
                      Expanded(child: _styleGrid()),
                      _bottomBar(s),
                    ],
                  ),
                ),
                // Hidden staff corner: long-press top-right.
                Positioned(
                  top: 0,
                  right: 0,
                  width: 120,
                  height: 120,
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onLongPress: () => StaffGate.open(context),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _header(BoothSettings s) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 22, 32, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              HudTag('AI Photo Booth', color: Hud.amber, blink: true),
              Spacer(),
              HudClock(),
            ],
          ),
          const SizedBox(height: 16),
          // Event lock-up: MERGE FUTURE | subtitle, details
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(s.eventName, style: Hud.display(50, weight: 800)),
                Container(
                  width: 3,
                  height: 54,
                  margin: const EdgeInsets.symmetric(horizontal: 18),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: Hud.brand,
                    ),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.eventSubtitle,
                      style: Hud.display(20, weight: 700, spacing: 1),
                    ),
                    const SizedBox(height: 4),
                    Text(s.eventDetails, style: Hud.label(18, color: Hud.dim)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _Tagline(s.tagline),
          const SizedBox(height: 16),
          const _Steps(),
        ],
      ),
    );
  }

  Widget _categories() {
    Widget chip(String label, StyleCategory? c, IconData icon) {
      final on = _category == c;
      return GestureDetector(
        onTap: () {
          setState(() => _category = c);
          if (_grid.hasClients) _grid.jumpTo(0);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: ShapeDecoration(
            color: on ? Hud.cyan.withValues(alpha: 0.18) : Hud.panel,
            shape: Hud.shape(
              cut: 10,
              side: on ? Hud.cyan : Colors.white24,
              width: on ? 2 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22, color: on ? Hud.cyan : Colors.white60),
              const SizedBox(width: 8),
              Text(
                label,
                style: Hud.label(
                  19,
                  color: on ? Hud.cyan : Colors.white70,
                  weight: FontWeight.w700,
                  spacing: 1.5,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      height: 68,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 8),
        children: [
          chip('ALL', null, Icons.apps_rounded),
          for (final c in StyleCategory.values.where(
            (c) => _all.any((s) => s.category == c),
          )) ...[
            const SizedBox(width: 12),
            chip(c.label.toUpperCase(), c, c.icon),
          ],
        ],
      ),
    );
  }

  Widget _styleGrid() {
    final styles = _visible;
    return GridView.builder(
      controller: _grid,
      padding: const EdgeInsets.fromLTRB(28, 12, 28, 20),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 18,
        crossAxisSpacing: 18,
        childAspectRatio: 0.8,
      ),
      itemCount: styles.length,
      itemBuilder: (_, i) {
        final st = styles[i];
        return _StyleCard(
          style: st,
          image: StyleRefs.instance.imageFor(st),
          selected: _selected?.id == st.id,
          onTap: () => setState(() => _selected = st),
        );
      },
    );
  }

  Widget _bottomBar(BoothSettings s) {
    final st = _selected;
    return Container(
      padding: const EdgeInsets.fromLTRB(28, 16, 28, 36),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Hud.bg.withValues(alpha: 0.95)],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!s.aiReady)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'AI is not set up yet. Staff: long-press the top-right corner.',
                textAlign: TextAlign.center,
                style: Hud.label(19, color: Colors.orangeAccent),
              ),
            ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: st == null
                ? Blink(
                    key: const ValueKey('pick'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 26),
                      child: Text(
                        'TAP A STYLE TO BEGIN',
                        style: Hud.display(26, glowColor: Hud.cyan, spacing: 4),
                      ),
                    ),
                  )
                : Row(
                    key: ValueKey(st.id),
                    children: [
                      SizedBox(
                        width: 72,
                        height: 72,
                        child: Hud.clip(
                          StyleRefs.instance.imageFor(st) != null
                              ? Image(
                                  image: StyleRefs.instance.imageFor(st)!,
                                  fit: BoxFit.cover,
                                )
                              : StyleArt(style: st, iconScale: 0.5),
                          cut: 10,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'YOUR STYLE',
                              style: Hud.label(
                                16,
                                color: Hud.dim,
                                weight: FontWeight.w700,
                                spacing: 3,
                              ),
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                st.name.toUpperCase(),
                                style: Hud.display(24, glowColor: Hud.cyan),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      BigButton(
                        icon: Icons.play_arrow_rounded,
                        label: 'Start',
                        onTap: s.aiReady ? _start : null,
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// "Chase the Change." with the last word in the brand gradient and the
/// yellow dot, like the MERGE FUTURE site.
class _Tagline extends StatelessWidget {
  const _Tagline(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    var t = text.trim();
    final dot = t.endsWith('.');
    if (dot) t = t.substring(0, t.length - 1);
    final cut = t.lastIndexOf(' ');
    final head = cut < 0 ? '' : '${t.substring(0, cut)} ';
    final last = cut < 0 ? t : t.substring(cut + 1);
    final style = Hud.display(40, weight: 800, spacing: -0.5);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text.rich(
        TextSpan(
          style: style,
          children: [
            TextSpan(text: head),
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (r) =>
                    const LinearGradient(colors: Hud.brand).createShader(r),
                child: Text(last, style: style),
              ),
            ),
            if (dot)
              TextSpan(
                text: '.',
                style: style.copyWith(color: Hud.amber),
              ),
          ],
        ),
      ),
    );
  }
}

/// "1 Pick · 2 Pose · 3 Scan" strip.
class _Steps extends StatelessWidget {
  const _Steps();

  @override
  Widget build(BuildContext context) {
    Widget step(String n, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: ShapeDecoration(shape: Hud.shape(cut: 6, side: Hud.cyan)),
          child: Text(n, style: Hud.display(15, color: Hud.cyan)),
        ),
        const SizedBox(width: 8),
        Text(text, style: Hud.label(19, weight: FontWeight.w700)),
      ],
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        children: [
          step('1', 'Pick a style'),
          const SizedBox(width: 22),
          step('2', 'Strike a pose'),
          const SizedBox(width: 22),
          step('3', 'Scan & download'),
        ],
      ),
    );
  }
}

class _StyleCard extends StatelessWidget {
  const _StyleCard({
    required this.style,
    required this.selected,
    required this.onTap,
    this.image,
  });
  final AiStyle style;

  /// Template reference picture; generated artwork is shown when absent.
  final ImageProvider? image;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = Color.lerp(style.colors.last, Colors.white, 0.25)!;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedScale(
        duration: const Duration(milliseconds: 180),
        scale: selected ? 1.04 : 1,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          decoration: ShapeDecoration(
            color: Colors.black,
            shape: Hud.shape(
              cut: 18,
              side: selected ? accent : Colors.white.withValues(alpha: 0.14),
              width: selected ? 3 : 1,
            ),
            shadows: selected
                ? [
                    BoxShadow(
                      color: style.colors.last.withValues(alpha: 0.7),
                      blurRadius: 28,
                    ),
                  ]
                : null,
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (image != null) ...[
                Image(image: image!, fit: BoxFit.cover),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0xE6000000)],
                      stops: [0.45, 1],
                    ),
                  ),
                ),
              ] else
                StyleArt(style: style),
              // Photoreal / stylised tag
              Positioned(
                top: 10,
                left: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    style.photoreal ? 'PHOTOREAL' : 'STYLISED',
                    style: Hud.label(
                      12,
                      color: Colors.white.withValues(alpha: 0.9),
                      weight: FontWeight.w700,
                      spacing: 2,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(width: 26, height: 2, color: accent),
                    const SizedBox(height: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        style.name.toUpperCase(),
                        style: Hud.display(16, spacing: 1.2),
                      ),
                    ),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        style.tagline,
                        style: Hud.label(
                          16,
                          color: Colors.white.withValues(alpha: 0.72),
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Icon(Icons.check_circle, color: accent, size: 28),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
