import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/camera_service.dart';
import '../services/settings.dart';
import '../styles/ai_styles.dart';
import '../ui/hud.dart';
import '../widgets.dart';
import 'ai_result_screen.dart';

enum _Stage { waiting, countdown, capturing, review }

/// Live camera -> automatic countdown -> photo -> short review that moves on
/// to the AI by itself (with a Retake button).
class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key, required this.style});
  final AiStyle style;

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen>
    with SingleTickerProviderStateMixin {
  /// How long the review screen waits before starting the AI.
  static const _reviewSeconds = 5;

  _Stage _stage = _Stage.waiting;
  int _count = 0;
  bool _flash = false;
  File? _photo;
  ImageProvider? _photoImage;
  Timer? _timer;
  String? _error;

  late final _review =
      AnimationController(
        vsync: this,
        duration: const Duration(seconds: _reviewSeconds),
      )..addStatusListener((s) {
        if (s == AnimationStatus.completed) _transform();
      });

  @override
  void initState() {
    super.initState();
    CameraService.instance.addListener(_maybeStart);
    CameraService.instance.init();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeStart());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _review.dispose();
    CameraService.instance.removeListener(_maybeStart);
    super.dispose();
  }

  /// Starts the countdown as soon as the camera is ready.
  void _maybeStart() {
    if (!mounted || _stage != _Stage.waiting || _error != null) return;
    if (!CameraService.instance.isReady) return;
    _startCountdown();
  }

  void _startCountdown() {
    if (!mounted) return;
    setState(() {
      _stage = _Stage.countdown;
      _count = BoothSettings.instance.countdownSeconds;
      _error = null;
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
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
      final x = await CameraService.instance.takePicture();
      final file = File(x.path);
      final image = BoothPhoto.provider(file);
      if (!mounted) return;
      await precacheImage(image, context);
      if (!mounted) return;
      setState(() {
        _photo = file;
        _photoImage = image;
        _stage = _Stage.review;
        _flash = false;
      });
      _review.forward(from: 0);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not take photo: $e';
        _stage = _Stage.waiting;
        _flash = false;
      });
    }
  }

  void _retake() {
    _review.stop();
    setState(() {
      _photo = null;
      _photoImage = null;
    });
    _startCountdown();
  }

  void _transform() {
    if (_photo == null || !mounted) return;
    _review.stop();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => AiResultScreen(
          style: widget.style,
          photo: _photo!,
          image: _photoImage!,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final review = _stage == _Stage.review && _photoImage != null;
    final st = widget.style;
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (review)
            BoothPhoto(image: _photoImage!)
          else
            const BoothCameraView(),
          HudFrame(
            key: ValueKey(review),
            color: review ? Hud.green : Hud.cyan,
            scan: _stage == _Stage.countdown,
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
                      size: 400,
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
                    _count == 1 ? 'SMILE!' : 'STRIKE A POSE',
                    style: Hud.display(36, glowColor: Hud.magenta, spacing: 6),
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

          // Top bar: close + chosen style
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(36, 36, 36, 0),
              child: Row(
                children: [
                  HudIconButton(
                    icon: Icons.close,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const Spacer(),
                  Flexible(
                    child: HudPanel(
                      color: st.colors.last,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(st.icon, size: 30, color: Colors.white),
                          const SizedBox(width: 10),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                st.name.toUpperCase(),
                                style: Hud.display(
                                  18,
                                  glowColor: st.colors.last,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Bottom controls
          Positioned(
            left: 0,
            right: 0,
            bottom: 70,
            child: Column(
              children: [
                if (_error != null) ...[
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: Hud.label(22, color: Colors.redAccent),
                    ),
                  ),
                  BigButton(
                    icon: Icons.camera_alt,
                    label: 'Try again',
                    onTap: _startCountdown,
                  ),
                ],
                if (_stage == _Stage.waiting && _error == null)
                  HudPanel(
                    child: Text(
                      'STARTING CAMERA…',
                      style: Hud.display(20, glowColor: Hud.cyan),
                    ),
                  ),
                if (review) ...[
                  HudPanel(
                    color: Hud.green,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 12,
                    ),
                    child: Text(
                      'LOOKING GOOD? THE MAGIC STARTS IN A MOMENT…',
                      style: Hud.label(
                        20,
                        color: Hud.green,
                        weight: FontWeight.w700,
                        spacing: 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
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
                      Stack(
                        alignment: Alignment.bottomCenter,
                        children: [
                          BigButton(
                            icon: Icons.auto_awesome,
                            label: 'Make magic',
                            onTap: _transform,
                          ),
                          // Auto-continue progress
                          Positioned(
                            left: 14,
                            right: 14,
                            bottom: 6,
                            child: IgnorePointer(
                              child: AnimatedBuilder(
                                animation: _review,
                                builder: (_, _) => LinearProgressIndicator(
                                  value: _review.value,
                                  minHeight: 4,
                                  color: Colors.white,
                                  backgroundColor: Colors.white24,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
