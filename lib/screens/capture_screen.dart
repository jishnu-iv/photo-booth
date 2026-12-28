import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/camera_service.dart';
import '../services/gesture_service.dart';
import '../services/segmentation_service.dart';
import '../services/settings.dart';
import '../ui/hand_controls.dart';
import '../ui/hud.dart';
import '../widgets.dart';
import 'template_screen.dart';

enum _Stage { ready, countdown, capturing, review }

class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key});

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen> {
  _Stage _stage = _Stage.ready;
  int _count = 0;
  bool _flash = false;
  File? _photo;
  ImageProvider? _photoImage;
  Future<ui.Image?>? _cutout;
  Timer? _timer;
  String? _error;

  /// Raise-hand trigger only "arms" once the hand has been down, so a visitor
  /// who waved to get here doesn't start the countdown by accident.
  bool _armed = false;
  DateTime _readySince = DateTime.now();
  bool _gesturesPaused = false;

  /// Hand mode (👍 continue / 👎 retake) while reviewing the photo.
  bool _reviewHands = false;
  StreamSubscription<void>? _upSub, _downSub;

  @override
  void initState() {
    super.initState();
    CameraService.instance.init();
    GestureService.instance.addListener(_onGesture);
    _upSub = GestureService.instance.thumbsUp.listen((_) {
      if (_reviewActive) _continue();
    });
    _downSub = GestureService.instance.thumbsDown.listen((_) {
      if (_reviewActive) _retake();
    });
  }

  bool get _reviewActive =>
      _reviewHands &&
      mounted &&
      _stage == _Stage.review &&
      (ModalRoute.of(context)?.isCurrent ?? false);

  void _reviewHandsOn() {
    if (_reviewHands || !GestureService.instance.enabled) return;
    _reviewHands = true;
    _resumeGestures();
    GestureService.instance.startHandMode();
  }

  /// [pause] keeps frame analysis stopped afterwards (e.g. the template
  /// screen takes over and turns it back on itself).
  void _reviewHandsOff({bool pause = false}) {
    if (_reviewHands) {
      _reviewHands = false;
      GestureService.instance.stopHandMode();
    }
    if (pause && !_gesturesPaused) {
      _gesturesPaused = true;
      GestureService.instance.pause();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    GestureService.instance.removeListener(_onGesture);
    _upSub?.cancel();
    _downSub?.cancel();
    _reviewHandsOff();
    _resumeGestures();
    super.dispose();
  }

  void _onGesture() {
    if (_stage != _Stage.ready || !mounted) return;
    final g = GestureService.instance.tracker;
    if (!_armed) {
      final settled =
          DateTime.now().difference(_readySince).inMilliseconds > 800;
      if (settled && !g.handRaised) setState(() => _armed = true);
    } else if (g.raiseProgress >= 1) {
      _startCountdown();
    }
  }

  void _resumeGestures() {
    if (_gesturesPaused) {
      _gesturesPaused = false;
      GestureService.instance.resume();
    }
  }

  void _backToReady() {
    _resumeGestures();
    _armed = false;
    _readySince = DateTime.now();
  }

  void _startCountdown() {
    if (!CameraService.instance.isReady) return;
    _armed = false;
    setState(() {
      _stage = _Stage.countdown;
      _count = BoothSettings.instance.countdownSeconds;
      _error = null;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_count <= 1) {
        t.cancel();
        _capture();
      } else {
        setState(() => _count--);
      }
    });
  }

  Future<void> _capture() async {
    setState(() {
      _stage = _Stage.capturing;
      _flash = true;
    });
    SystemSound.play(SystemSoundType.click);
    try {
      // Stop frame analysis while the full-resolution photo is taken.
      if (!_gesturesPaused) {
        _gesturesPaused = true;
        await GestureService.instance.pause();
      }
      final x = await CameraService.instance.takePicture();
      final file = File(x.path);
      final image = BoothPhoto.provider(file);
      // Start background removal right away, while the visitor reviews.
      _cutout = SegmentationService.instance.cutout(file);
      if (!mounted) return;
      await precacheImage(image, context);
      if (!mounted) return;
      setState(() {
        _photo = file;
        _photoImage = image;
        _stage = _Stage.review;
        _flash = false;
      });
      _reviewHandsOn();
    } catch (e) {
      if (!mounted) return;
      _backToReady();
      setState(() {
        _error = 'Could not take photo: $e';
        _stage = _Stage.ready;
        _flash = false;
      });
    }
  }

  void _retake() {
    _reviewHandsOff();
    _cutout?.then((img) => img?.dispose());
    _cutout = null;
    _backToReady();
    setState(() {
      _photo = null;
      _photoImage = null;
      _stage = _Stage.ready;
    });
  }

  Future<void> _continue() async {
    _reviewHandsOff(pause: true);
    final result = await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TemplateScreen(
          photo: _photo!,
          image: _photoImage!,
          cutout: _cutout!,
        ),
      ),
    );
    if (!mounted || _stage != _Stage.review) return;
    if (result == kRetake) {
      _retake(); // 👎 on the style screen
    } else {
      _reviewHandsOn();
    }
  }

  @override
  Widget build(BuildContext context) {
    final review = _stage == _Stage.review && _photoImage != null;
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (review)
            BoothPhoto(image: _photoImage!)
          else
            const BoothCameraView(),
          // Viewfinder overlay
          HudFrame(
            key: ValueKey(review),
            color: review ? Hud.green : Hud.cyan,
            scan: _stage == _Stage.ready,
            inset: 20,
            length: 70,
          ),

          // Countdown: number inside a spinning reactor ring
          if (_stage == _Stage.countdown)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TweenAnimationBuilder<double>(
                    key: ValueKey(_count),
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 950),
                    builder: (_, v, _) => ReactorRing(
                      size: 420,
                      progress: v,
                      child: Transform.scale(
                        scale:
                            1.5 -
                            0.5 *
                                Curves.easeOutBack.transform(
                                  (v * 2).clamp(0.0, 1.0),
                                ),
                        child: Text(
                          '$_count',
                          style: Hud.display(
                            180,
                            glowColor: Hud.cyan,
                            weight: 900,
                            spacing: 0,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    _count == 1 ? 'SMILE!' : 'GET READY',
                    style: Hud.display(36, glowColor: Hud.magenta, spacing: 8),
                  ),
                ],
              ),
            ),

          // White camera flash
          IgnorePointer(
            child: AnimatedOpacity(
              opacity: _flash ? 1 : 0,
              duration: Duration(milliseconds: _flash ? 60 : 400),
              child: const ColoredBox(color: Colors.white),
            ),
          ),
          if (_stage == _Stage.capturing && !_flash)
            const Center(child: CircularProgressIndicator()),

          // Top bar
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(36, 36, 40, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    children: [
                      HudIconButton(
                        icon: Icons.close,
                        onTap: () => Navigator.of(context).pop(),
                      ),
                      const Spacer(),
                      review
                          ? const HudTag('Capture OK', color: Hud.green)
                          : const HudTag(
                              'Live feed',
                              color: Hud.magenta,
                              blink: true,
                            ),
                    ],
                  ),
                  if (_stage == _Stage.ready &&
                      GestureService.instance.enabled) ...[
                    const SizedBox(height: 20),
                    const BodyScanner(width: 100),
                  ],
                ],
              ),
            ),
          ),

          // Bottom controls
          Positioned(
            left: 0,
            right: 0,
            bottom: 80,
            child: Column(
              children: [
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: Hud.label(22, color: Colors.redAccent),
                    ),
                  ),
                if (_stage == _Stage.ready) _RaiseHandHint(armed: _armed),
                if (_stage == _Stage.ready)
                  ListenableBuilder(
                    listenable: CameraService.instance,
                    builder: (_, _) => BigButton(
                      icon: Icons.camera_alt,
                      label: 'Ready? Start!',
                      onTap: CameraService.instance.isReady
                          ? _startCountdown
                          : null,
                    ),
                  ),
                if (_stage == _Stage.review &&
                    GestureService.instance.enabled) ...[
                  const HandHoldRing(),
                  const SizedBox(height: 16),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 40),
                    child: HandHint(
                      actions: '👍 CHOOSE STYLE · 👎 RETAKE',
                      upLabel: 'CONTINUE',
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
                if (_stage == _Stage.review)
                  Wrap(
                    spacing: 24,
                    runSpacing: 16,
                    alignment: WrapAlignment.center,
                    children: [
                      BigButton(
                        icon: Icons.refresh,
                        label: 'Retake',
                        secondary: true,
                        onTap: _retake,
                      ),
                      BigButton(
                        icon: Icons.auto_awesome,
                        label: 'Choose style',
                        onTap: _continue,
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Raise your hand" prompt with a ring that fills while the hand is held up.
class _RaiseHandHint extends StatelessWidget {
  const _RaiseHandHint({required this.armed});
  final bool armed;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: GestureService.instance,
      builder: (context, _) {
        final g = GestureService.instance;
        if (!g.enabled) return const SizedBox.shrink();
        final t = g.tracker;
        final progress = armed ? t.raiseProgress : 0.0;
        final String text;
        var color = Hud.cyan;
        if (!t.personPresent) {
          text = 'Step into the frame';
        } else if (!armed) {
          text = 'Get ready…';
        } else if (progress > 0) {
          text = 'Hold it…';
          color = Hud.green;
        } else {
          text = 'Raise your hand ✋ to take the photo';
          color = Hud.green;
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 28),
          child: Column(
            children: [
              ReactorRing(
                size: 170,
                progress: progress,
                accent: Hud.green,
                child: AnimatedScale(
                  scale: progress > 0 ? 1.15 : 1,
                  duration: const Duration(milliseconds: 200),
                  child: const Text('✋', style: TextStyle(fontSize: 64)),
                ),
              ),
              const SizedBox(height: 12),
              HudPanel(
                color: color,
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 12,
                ),
                child: Text(
                  text,
                  style: Hud.label(28, weight: FontWeight.w700),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
