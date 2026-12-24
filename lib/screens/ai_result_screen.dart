import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../services/ai_service.dart';
import '../services/idle.dart';
import '../services/share_server.dart';
import '../ui/hud.dart';
import '../widgets.dart';
import 'result_screen.dart';

/// Starts an AI generation and shows it appearing live (streamed partial
/// images). The QR code is shown immediately: the phone page updates itself,
/// so the visitor can leave before the AI is done.
class AiResultScreen extends StatefulWidget {
  const AiResultScreen({
    super.key,
    required this.style,
    this.cutout,
    required this.photo,
    required this.image,
  });
  final AiScene style;

  /// Person mask from on-device segmentation (keeps the person original).
  final ui.Image? cutout;
  final File photo;
  final ImageProvider image;

  @override
  State<AiResultScreen> createState() => _AiResultScreenState();
}

class _AiResultScreenState extends State<AiResultScreen> {
  static const _messages = [
    'Warming up the GPUs…',
    'Studying your best angle…',
    'Mixing pixels and magic…',
    'Adding the finishing touches…',
    'Almost there…',
  ];

  late final String _id = DateTime.now().millisecondsSinceEpoch.toString();
  AiJob? _job;
  String? _url;
  Timer? _ticker;
  bool _holding = false;

  @override
  void initState() {
    super.initState();
    _start();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _start() async {
    final server = ShareServer.instance;
    await widget.photo.copy(server.originalFile(_id).path);
    await server.refreshIp();
    final job = AiService.instance.start(
      _id,
      widget.photo,
      widget.style,
      cutout: widget.cutout,
    );
    job.addListener(_onJob);
    idleHolds++;
    _holding = true;
    if (!mounted) return;
    setState(() {
      _job = job;
      _url = server.urlFor(_id);
    });
  }

  void _onJob() {
    final j = _job!;
    if ((j.status == AiStatus.done || j.status == AiStatus.failed) &&
        _holding) {
      idleHolds--;
      _holding = false;
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _job?.removeListener(_onJob);
    if (_holding) idleHolds--;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final job = _job;
    final status = job?.status ?? AiStatus.queued;
    final done = status == AiStatus.done;
    final failed = status == AiStatus.failed;
    final secs = job == null
        ? 0
        : DateTime.now().difference(job.started).inSeconds;
    final accent = failed ? Colors.redAccent : (done ? Hud.cyan : Hud.magenta);

    return Scaffold(
      body: HudBackground(
        child: SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 28),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    done
                        ? 'IMAGE READY'
                        : (failed
                              ? 'GENERATION FAILED'
                              : widget.style.name.toUpperCase()),
                    style: Hud.display(38, glowColor: accent),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              done
                  ? const HudTag('Render complete', color: Hud.green)
                  : failed
                  ? const HudTag('Error', color: Colors.redAccent)
                  : HudTag(
                      'AI generating · ${secs}s',
                      color: Hud.magenta,
                      blink: true,
                    ),
              Expanded(
                flex: 5,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: 2 / 3,
                      child: Container(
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
                        child: _mainView(job, failed, secs),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Row(
                    children: [
                      Expanded(child: OriginalPanel(image: widget.image)),
                      const SizedBox(width: 24),
                      Expanded(
                        child: HudPanel(
                          color: Hud.magenta,
                          padding: const EdgeInsets.all(14),
                          child: _qrBox(done),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                child: Text(
                  'Your photo is sent to OpenAI to create the AI image.',
                  style: Hud.label(16, color: Colors.white38),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 32),
                child: Wrap(
                  spacing: 20,
                  runSpacing: 12,
                  alignment: WrapAlignment.center,
                  children: [
                    if (failed)
                      BigButton(
                        icon: Icons.style,
                        label: 'Try a template',
                        secondary: true,
                        onTap: () => Navigator.of(context).pop(),
                      ),
                    BigButton(
                      icon: Icons.done_all,
                      label: 'Done',
                      onTap: () =>
                          Navigator.of(context).popUntil((r) => r.isFirst),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _mainView(AiJob? job, bool failed, int secs) {
    final ui.Image? preview = job?.preview;
    if (failed) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Opacity(opacity: 0.3, child: BoothPhoto(image: widget.image)),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Text(
                'The AI image could not be created.\n\n${job?.error ?? ''}',
                textAlign: TextAlign.center,
                style: Hud.label(24, weight: FontWeight.w700),
              ),
            ),
          ),
        ],
      );
    }
    if (preview != null) {
      // Partial images arrive blurry and sharpen; final image replaces them.
      final badge = switch (job?.status) {
        AiStatus.checking => 'Quality check',
        AiStatus.generating when (job?.attempts ?? 1) > 1 => 'Improving result',
        AiStatus.generating || AiStatus.uploading => 'Rendering',
        _ => null,
      };
      return Stack(
        fit: StackFit.expand,
        children: [
          _previewImage(preview),
          if (badge != null) ...[
            const HudFrame(color: Hud.magenta, inset: 14, length: 40),
            Positioned(
              top: 28,
              left: 28,
              child: HudPanel(
                color: Hud.magenta,
                cut: 10,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: HudTag(badge, color: Hud.magenta, blink: true),
              ),
            ),
          ],
        ],
      );
    }
    return _waiting(secs);
  }

  Widget _previewImage(ui.Image preview) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 600),
      child: RawImage(
        key: ValueKey(preview),
        image: preview,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
      ),
    );
  }

  /// Waiting for the first partial image: blurred original + reactor.
  Widget _waiting(int secs) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: BoothPhoto(image: widget.image),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                widget.style.colors.first.withValues(alpha: 0.55),
                Hud.bg.withValues(alpha: 0.85),
              ],
            ),
          ),
        ),
        const HudFrame(color: Hud.magenta, inset: 14, length: 40),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ReactorRing(
                size: 260,
                // Rough progress: most jobs show a first preview by ~45s.
                progress: (secs / 45).clamp(0.02, 0.95),
                child: Icon(
                  widget.style.icon,
                  size: 84,
                  color: Colors.white,
                  shadows: Hud.glow(Hud.magenta, 18),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                _messages[(secs ~/ 6) % _messages.length],
                style: Hud.label(28, weight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                '${secs}s',
                style: Hud.display(26, color: Hud.cyan, glowColor: Hud.cyan),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _qrBox(bool done) {
    if (_url == null) {
      return Center(
        child: Text(
          'No network: ask staff for your photo.',
          textAlign: TextAlign.center,
          style: Hud.label(20),
        ),
      );
    }
    return QrPanelContent(
      url: _url!,
      title: done ? 'SCAN TO DOWNLOAD' : 'SCAN NOW · IT ARRIVES ON YOUR PHONE',
    );
  }
}
