import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../services/ai_service.dart';
import '../services/settings.dart';
import '../templates/templates.dart';
import '../ui/hud.dart';
import '../widgets.dart';
import 'ai_result_screen.dart';
import 'result_screen.dart';

/// Shows the visitor's own photo inside every template so they can pick.
class TemplateScreen extends StatefulWidget {
  const TemplateScreen({
    super.key,
    required this.photo,
    required this.image,
    required this.cutout,
  });
  final File photo;
  final ImageProvider image;

  /// Background-removal result (started when the photo was taken).
  final Future<ui.Image?> cutout;

  @override
  State<TemplateScreen> createState() => _TemplateScreenState();
}

class _TemplateScreenState extends State<TemplateScreen> {
  int _selected = 0;

  /// Selected AI style (null = a normal template is selected).
  int? _ai;
  ui.Image? _cutout;
  bool _cutoutDone = false;

  @override
  void initState() {
    super.initState();
    widget.cutout.then((img) {
      if (!mounted) return;
      setState(() {
        _cutout = img;
        _cutoutDone = true;
      });
    });
  }

  bool _available(BoothTemplate t) =>
      !t.needsCutout || !_cutoutDone || _cutout != null;

  /// The template rendered with the right subject (photo or cut-out), or a
  /// "working on it" placeholder while background removal is still running.
  Widget _canvas(BoothTemplate t, Widget photo, {bool big = false}) {
    if (!t.needsCutout) {
      return FittedBox(
        child: TemplateCanvas(template: t, photo: photo),
      );
    }
    if (_cutout != null) {
      return FittedBox(
        child: TemplateCanvas(
          template: t,
          photo: BoothCutout(image: _cutout!),
        ),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        // Scene without the person, dimmed, as a teaser.
        Opacity(
          opacity: 0.45,
          child: FittedBox(
            child: TemplateCanvas(template: t, photo: const SizedBox()),
          ),
        ),
        Center(
          child: _cutoutDone
              ? Text(
                  'NOT AVAILABLE',
                  style: Hud.label(
                    big ? 28 : 16,
                    weight: FontWeight.w700,
                    spacing: 3,
                  ),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    if (big) ...[
                      const SizedBox(height: 16),
                      Text(
                        'REMOVING BACKGROUND…',
                        style: Hud.display(20, glowColor: Hud.cyan),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  /// Big preview for an AI style: the visitor's photo with a style banner.
  Widget _aiCard(AiScene style, Widget photo) {
    return Stack(
      fit: StackFit.expand,
      children: [
        photo,
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.transparent,
                style.colors.first.withValues(alpha: 0.6),
                style.colors.last.withValues(alpha: 0.95),
              ],
              stops: const [0.35, 0.7, 1],
            ),
          ),
        ),
        const HudFrame(color: Hud.magenta, inset: 16, length: 44),
        Positioned(
          left: 32,
          right: 32,
          bottom: 32,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const HudTag('AI scene', color: Hud.magenta, blink: true),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(style.icon, size: 44, shadows: Hud.glow(Colors.white)),
                  const SizedBox(width: 14),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        style.name.toUpperCase(),
                        style: Hud.display(34, glowColor: Hud.magenta),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'AI changes only the background and colours.\nYou stay 100% original · about 20–60 seconds.',
                style: Hud.label(22, weight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _aiRow() {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 28, bottom: 10),
            child: Text(
              '✦ AI SCENES',
              style: Hud.display(
                20,
                color: Hud.magenta,
                glowColor: Hud.magenta,
              ),
            ),
          ),
          SizedBox(
            height: 124,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 6),
              itemCount: kAiScenes.length,
              separatorBuilder: (_, _) => const SizedBox(width: 16),
              itemBuilder: (_, i) {
                final st = kAiScenes[i];
                final selected = _ai == i;
                return GestureDetector(
                  onTap: () => setState(() => _ai = i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 156,
                    decoration: ShapeDecoration(
                      gradient: LinearGradient(colors: st.colors),
                      shape: Hud.shape(
                        cut: 16,
                        side: selected ? Colors.white : Colors.white24,
                        width: selected ? 4 : 1.5,
                      ),
                      shadows: selected
                          ? [
                              BoxShadow(
                                color: Hud.magenta.withValues(alpha: 0.7),
                                blurRadius: 22,
                              ),
                            ]
                          : null,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(st.icon, size: 42),
                        const SizedBox(height: 6),
                        Text(
                          st.name.toUpperCase(),
                          textAlign: TextAlign.center,
                          style: Hud.label(
                            17,
                            weight: FontWeight.w700,
                            spacing: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final photo = BoothPhoto(image: widget.image);
    final current = kTemplates[_selected];
    final ai = _ai == null ? null : kAiScenes[_ai!];
    // AI waits for background removal so the person mask is always sent.
    final ready = ai != null
        ? _cutoutDone
        : (!current.needsCutout || _cutout != null);
    final accent = ai != null ? Hud.magenta : Hud.cyan;
    return Scaffold(
      body: HudBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 28, 28, 0),
                child: Row(
                  children: [
                    HudIconButton(
                      icon: Icons.arrow_back,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 22),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'SELECT STYLE',
                            style: Hud.display(34, glowColor: Hud.cyan),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '// tap a style to preview it',
                            style: Hud.label(20, color: Hud.dim),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // Big preview
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: kCanvasSize.width / kCanvasSize.height,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        decoration: ShapeDecoration(
                          color: Colors.black,
                          shape: Hud.shape(cut: 28),
                          shadows: [
                            BoxShadow(
                              color: accent.withValues(alpha: 0.45),
                              blurRadius: 32,
                            ),
                          ],
                        ),
                        foregroundDecoration: ShapeDecoration(
                          shape: Hud.shape(
                            cut: 28,
                            side: accent.withValues(alpha: 0.9),
                            width: 3,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 250),
                          child: KeyedSubtree(
                            key: ValueKey('$_selected-$_ai-${_cutout != null}'),
                            child: ai != null
                                ? _aiCard(ai, photo)
                                : _canvas(current, photo, big: true),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Thumbnails
              SizedBox(
                height: 296,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 8,
                  ),
                  itemCount: kTemplates.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 20),
                  itemBuilder: (_, i) {
                    final t = kTemplates[i];
                    final selected = _ai == null && i == _selected;
                    return GestureDetector(
                      onTap: _available(t)
                          ? () => setState(() {
                              _selected = i;
                              _ai = null;
                            })
                          : null,
                      child: Column(
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            height: 232,
                            width: 174,
                            decoration: ShapeDecoration(
                              color: Colors.black,
                              shape: Hud.shape(cut: 16),
                              shadows: selected
                                  ? [
                                      BoxShadow(
                                        color: Hud.cyan.withValues(alpha: 0.6),
                                        blurRadius: 20,
                                      ),
                                    ]
                                  : null,
                            ),
                            foregroundDecoration: ShapeDecoration(
                              shape: Hud.shape(
                                cut: 16,
                                side: selected ? Hud.cyan : Colors.white24,
                                width: selected ? 4 : 1.5,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: _canvas(t, photo),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            t.name.toUpperCase(),
                            style: Hud.label(
                              18,
                              color: selected ? Hud.cyan : Hud.dim,
                              weight: FontWeight.w700,
                              spacing: 2,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              if (BoothSettings.instance.aiEnabled) _aiRow(),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 40),
                child: BigButton(
                  icon: ai != null ? Icons.auto_awesome : Icons.check_circle,
                  label: ai != null ? 'Create with AI' : 'Create my photo',
                  onTap: !ready
                      ? null
                      : ai != null
                      ? () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => AiResultScreen(
                              style: ai,
                              photo: widget.photo,
                              image: widget.image,
                              cutout: _cutout,
                            ),
                          ),
                        )
                      : () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ResultScreen(
                              template: current,
                              photo: widget.photo,
                              image: widget.image,
                              cutout: _cutout,
                            ),
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
