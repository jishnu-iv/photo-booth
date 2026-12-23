import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../services/ai_service.dart';
import '../services/idle.dart';
import '../services/share_server.dart';
import '../widgets.dart';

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

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 20),
            Text(
              done
                  ? 'Here you are! 🎉'
                  : (failed ? 'Oops 😕' : '✨ ${widget.style.name} in progress'),
              style: const TextStyle(fontSize: 42, fontWeight: FontWeight.w900),
            ),
            Expanded(
              flex: 5,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: AspectRatio(
                  aspectRatio: 2 / 3,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: _mainView(job, failed, secs),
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
                    Expanded(
                      child: Column(
                        children: [
                          const Text(
                            'Original',
                            style: TextStyle(
                              fontSize: 20,
                              color: Colors.white70,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Expanded(
                            child: AspectRatio(
                              aspectRatio: 3 / 4,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: BoothPhoto(image: widget.image),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 24),
                    Expanded(child: _qrBox(done)),
                  ],
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 10, 24, 0),
              child: Text(
                'Your photo is sent to OpenAI to create the AI image.',
                style: TextStyle(fontSize: 14, color: Colors.white38),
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
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      );
    }
    if (preview != null) {
      // Partial images arrive blurry and sharpen; final image replaces them.
      final badge = switch (job?.status) {
        AiStatus.checking => '🔍 Quality check…',
        AiStatus.generating when (job?.attempts ?? 1) > 1 =>
          '✨ Improving the result…',
        AiStatus.generating || AiStatus.uploading => '✨ Creating…',
        _ => null,
      };
      return Stack(
        fit: StackFit.expand,
        children: [
          _previewImage(preview),
          if (badge != null)
            Positioned(
              top: 16,
              left: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  badge,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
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

  /// Waiting for the first partial image: blurred original + status.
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
                widget.style.colors.last.withValues(alpha: 0.75),
              ],
            ),
          ),
        ),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.style.icon, size: 96, color: Colors.white),
              const SizedBox(height: 24),
              const SizedBox(
                width: 56,
                height: 56,
                child: CircularProgressIndicator(strokeWidth: 6),
              ),
              const SizedBox(height: 24),
              Text(
                _messages[(secs ~/ 6) % _messages.length],
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${secs}s',
                style: const TextStyle(fontSize: 20, color: Colors.white70),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _qrBox(bool done) {
    if (_url == null) {
      return const Center(
        child: Text(
          'No network: ask staff for your photo.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 18),
        ),
      );
    }
    return Column(
      children: [
        Text(
          done ? 'Scan to download' : 'Scan now, it arrives on your phone',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 18, color: Colors.white70),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: AspectRatio(
            aspectRatio: 1,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: QrImageView(data: _url!, padding: EdgeInsets.zero),
            ),
          ),
        ),
      ],
    );
  }
}
