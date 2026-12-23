import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/camera_service.dart';
import '../services/gesture_service.dart';
import '../services/segmentation_service.dart';
import '../services/settings.dart';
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

  @override
  void initState() {
    super.initState();
    CameraService.instance.init();
    GestureService.instance.addListener(_onGesture);
  }

  @override
  void dispose() {
    _timer?.cancel();
    GestureService.instance.removeListener(_onGesture);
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
    _cutout?.then((img) => img?.dispose());
    _cutout = null;
    _backToReady();
    setState(() {
      _photo = null;
      _photoImage = null;
      _stage = _Stage.ready;
    });
  }

  void _continue() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TemplateScreen(
          photo: _photo!,
          image: _photoImage!,
          cutout: _cutout!,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_stage == _Stage.review && _photoImage != null)
            BoothPhoto(image: _photoImage!)
          else
            const BoothCameraView(),

          // Countdown number
          if (_stage == _Stage.countdown)
            Center(
              child: TweenAnimationBuilder<double>(
                key: ValueKey(_count),
                tween: Tween(begin: 1.6, end: 1.0),
                duration: const Duration(milliseconds: 500),
                curve: Curves.easeOutBack,
                builder: (_, scale, child) =>
                    Transform.scale(scale: scale, child: child),
                child: Text(
                  '$_count',
                  style: const TextStyle(
                    fontSize: 320,
                    fontWeight: FontWeight.w900,
                    shadows: [Shadow(color: Colors.black87, blurRadius: 40)],
                  ),
                ),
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
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: IconButton.filledTonal(
                  iconSize: 40,
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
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
                      style: const TextStyle(
                        color: Colors.redAccent,
                        fontSize: 20,
                      ),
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
        if (!t.personPresent) {
          text = 'Step closer to the screen';
        } else if (!armed) {
          text = 'Get ready…';
        } else if (progress > 0) {
          text = 'Hold it…';
        } else {
          text = 'Raise your hand ✋ to take the photo';
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 28),
          child: Column(
            children: [
              SizedBox(
                width: 150,
                height: 150,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 12,
                      backgroundColor: Colors.white24,
                      color: const Color(0xFF06B6D4),
                    ),
                    Center(
                      child: AnimatedScale(
                        scale: progress > 0 ? 1.15 : 1,
                        duration: const Duration(milliseconds: 200),
                        child: const Text('✋', style: TextStyle(fontSize: 72)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  text,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
