import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../services/ai_service.dart';
import '../services/settings.dart';
import '../templates/templates.dart';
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
                  'Not available',
                  style: TextStyle(
                    fontSize: big ? 28 : 16,
                    fontWeight: FontWeight.w700,
                  ),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    if (big) ...[
                      const SizedBox(height: 16),
                      const Text(
                        'Removing background…',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                        ),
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
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Stack(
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
          Positioned(
            left: 28,
            right: 28,
            bottom: 28,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(style.icon, size: 44),
                    const SizedBox(width: 12),
                    Text(
                      style.name,
                      style: const TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  '✨ AI changes only the background and colours.\nYou stay 100% original · about 20–60 seconds.',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _aiRow() {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 24, bottom: 8),
            child: Text(
              '✨ AI Scenes',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
            ),
          ),
          SizedBox(
            height: 120,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              itemCount: kAiScenes.length,
              separatorBuilder: (_, _) => const SizedBox(width: 16),
              itemBuilder: (_, i) {
                final st = kAiScenes[i];
                final selected = _ai == i;
                return GestureDetector(
                  onTap: () => setState(() => _ai = i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 150,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: LinearGradient(colors: st.colors),
                      border: Border.all(
                        color: selected ? Colors.white : Colors.transparent,
                        width: 5,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(st.icon, size: 44),
                        const SizedBox(height: 6),
                        Text(
                          st.name,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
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
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Row(
                children: [
                  IconButton.filledTonal(
                    iconSize: 40,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const SizedBox(width: 20),
                  const Text(
                    'Pick your style',
                    style: TextStyle(fontSize: 40, fontWeight: FontWeight.w900),
                  ),
                ],
              ),
            ),
            // Big preview
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: AspectRatio(
                  aspectRatio: kCanvasSize.width / kCanvasSize.height,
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
            // Thumbnails
            SizedBox(
              height: 300,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 24),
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
                          height: 240,
                          width: 180,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: selected
                                  ? const Color(0xFF06B6D4)
                                  : Colors.white24,
                              width: selected ? 6 : 2,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: _canvas(t, photo),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          t.name,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: selected
                                ? FontWeight.w800
                                : FontWeight.w500,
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
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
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
    );
  }
}
