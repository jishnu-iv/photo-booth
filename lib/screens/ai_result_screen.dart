import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../services/ai_service.dart';
import '../services/idle.dart';
import '../services/share_server.dart';
import '../styles/ai_styles.dart';
import '../ui/hud.dart';
import '../ui/qr_panel.dart';
import '../widgets.dart';
import 'capture_screen.dart';

/// Runs the AI transformation, shows progress, then the framed result with a
/// QR code to download it. On failure: error + retake.
class AiResultScreen extends StatefulWidget {
  const AiResultScreen({
    super.key,
    required this.style,
    required this.photo,
    required this.image,
  });
  final AiStyle style;
  final File photo;
  final ImageProvider image;

  @override
  State<AiResultScreen> createState() => _AiResultScreenState();
}

class _AiResultScreenState extends State<AiResultScreen> {
  static const _messages = [
    'Scanning your best angle…',
    'Choosing the perfect look…',
    'Mixing pixels and magic…',
    'Painting the details…',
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
    final job = AiService.instance.start(_id, widget.photo, widget.style);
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

  void _retake() => Navigator.of(context).pushReplacement(
    MaterialPageRoute(builder: (_) => CaptureScreen(style: widget.style)),
  );

  void _home() => Navigator.of(context).popUntil((r) => r.isFirst);

  @override
  Widget build(BuildContext context) {
    final job = _job;
    final status = job?.status ?? AiStatus.queued;
    final done = status == AiStatus.done;
    final failed = status == AiStatus.failed;
    final secs = job == null
        ? 0
        : DateTime.now().difference(job.started).inSeconds;
    final st = widget.style;
    final accent = failed
        ? Colors.redAccent
        : (done ? Hud.green : st.colors.last);

    return Scaffold(
      body: HudBackground(
        child: SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 26),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    done
                        ? 'TA-DA! ✨'
                        : failed
                        ? (job!.noPerson ? 'STEP IN!' : 'OOPS!')
                        : st.name.toUpperCase(),
                    style: Hud.display(40, glowColor: accent),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              done
                  ? const HudTag('Your photo is ready', color: Hud.green)
                  : failed
                  ? HudTag(
                      job!.noPerson
                          ? 'No one in the photo'
                          : 'Something went wrong',
                      color: job.noPerson ? Hud.amber : Colors.redAccent,
                    )
                  : HudTag(
                      '${_statusText(job)} · ${secs}s',
                      color: Hud.magenta,
                      blink: true,
                    ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(36, 20, 36, 16),
                  child: done
                      ? _result(job!)
                      : failed
                      ? _failure(job!)
                      : _working(job, secs),
                ),
              ),
              _bottom(done, failed),
            ],
          ),
        ),
      ),
    );
  }

  String _statusText(AiJob? job) => switch (job?.status) {
    _ when job?.faceMatching ?? false => 'Matching your face',
    AiStatus.checking => 'Quality check',
    AiStatus.generating when (job?.attempts ?? 1) > 1 => 'Improving result',
    _ => 'AI is creating',
  };

  /// While generating: the photo (or streamed preview) under a scanner.
  Widget _working(AiJob? job, int secs) {
    final preview = job?.preview;
    final progress = (secs / 40).clamp(0.03, 0.95);
    return Stack(
      fit: StackFit.expand,
      children: [
        Center(
          child: AspectRatio(
            aspectRatio: 3 / 4,
            child: Container(
              decoration: ShapeDecoration(
                color: Colors.black,
                shape: Hud.shape(cut: 26),
                shadows: [
                  BoxShadow(
                    color: widget.style.colors.last.withValues(alpha: 0.5),
                    blurRadius: 30,
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (preview != null)
                    RawImage(image: preview, fit: BoxFit.cover)
                  else
                    Opacity(
                      opacity: 0.55,
                      child: BoothPhoto(image: widget.image),
                    ),
                  HudFrame(color: widget.style.colors.last, scan: true),
                ],
              ),
            ),
          ),
        ),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ReactorRing(
                size: 230,
                progress: progress,
                color: Hud.cyan,
                accent: widget.style.colors.last,
                child: Icon(
                  widget.style.icon,
                  size: 86,
                  color: Colors.white,
                  shadows: Hud.glow(widget.style.colors.last),
                ),
              ),
              const SizedBox(height: 22),
              HudPanel(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 12,
                ),
                child: Text(
                  _messages[(secs ~/ 5) % _messages.length],
                  style: Hud.label(22, weight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _result(AiJob job) {
    final framed = job.framed ?? job.preview;
    return Center(
      child: framed == null
          ? const SizedBox()
          : AspectRatio(
              aspectRatio: framed.width / framed.height,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  boxShadow: [
                    BoxShadow(
                      color: widget.style.colors.last.withValues(alpha: 0.6),
                      blurRadius: 40,
                    ),
                  ],
                ),
                child: RawImage(
                  image: framed,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                ),
              ),
            ),
    );
  }

  Widget _failure(AiJob job) {
    final noPerson = job.noPerson;
    return Center(
      child: HudPanel(
        color: noPerson ? Hud.amber : Colors.redAccent,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              noPerson ? Icons.person_search : Icons.sentiment_dissatisfied,
              size: 90,
              color: noPerson ? Hud.amber : Colors.redAccent,
            ),
            const SizedBox(height: 16),
            Text(
              noPerson
                  ? 'We couldn\'t see you!'
                  : 'The AI could not create your picture.',
              textAlign: TextAlign.center,
              style: Hud.display(
                26,
                glowColor: noPerson ? Hud.amber : Colors.redAccent,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              noPerson
                  ? 'Stand in front of the camera, about 1–2 m away,\nwith your face visible, and retake.'
                  : 'Please try again with a new photo.',
              textAlign: TextAlign.center,
              style: Hud.label(22, weight: FontWeight.w700),
            ),
            if (!noPerson) ...[
              const SizedBox(height: 16),
              // Technical reason, small, for staff.
              Text(
                job.error ?? '',
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Hud.label(16, color: Hud.dim),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _bottom(bool done, bool failed) {
    if (failed) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 48),
        child: Wrap(
          spacing: 24,
          runSpacing: 16,
          alignment: WrapAlignment.center,
          children: [
            BigButton(
              icon: Icons.home,
              label: 'Home',
              secondary: true,
              onTap: _home,
            ),
            BigButton(icon: Icons.camera_alt, label: 'Retake', onTap: _retake),
          ],
        ),
      );
    }
    if (!done) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 48),
        child: Text(
          'This usually takes 20–40 seconds',
          style: Hud.label(20, color: Hud.dim),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(36, 0, 36, 44),
      child: SizedBox(
        height: 270,
        child: Row(
          children: [
            SizedBox(
              width: 250,
              child: HudPanel(
                color: Hud.magenta,
                padding: const EdgeInsets.all(14),
                child: _url == null
                    ? Center(
                        child: Text(
                          'Saved ✔\nAsk staff for your photo (no network).',
                          textAlign: TextAlign.center,
                          style: Hud.label(18),
                        ),
                      )
                    : QrPanelContent(url: _url!, title: 'SCAN ME'),
              ),
            ),
            const SizedBox(width: 26),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'SCAN TO DOWNLOAD',
                    style: Hud.display(24, glowColor: Hud.magenta),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Open your phone camera and scan the code.\n'
                    'Connect to the booth Wi-Fi first.',
                    style: Hud.label(20, weight: FontWeight.w600),
                  ),
                  const SizedBox(height: 22),
                  BigButton(
                    icon: Icons.check_circle,
                    label: 'Done',
                    onTap: _home,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
