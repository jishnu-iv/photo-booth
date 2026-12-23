import 'dart:async';

import 'package:flutter/material.dart';

import '../services/camera_service.dart';
import '../services/gesture_service.dart';
import '../services/settings.dart';
import '../widgets.dart';
import 'capture_screen.dart';
import 'settings_screen.dart';

/// Idle "come and try me" screen shown between visitors.
class AttractScreen extends StatefulWidget {
  const AttractScreen({super.key});

  @override
  State<AttractScreen> createState() => _AttractScreenState();
}

class _AttractScreenState extends State<AttractScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  )..repeat();

  StreamSubscription<void>? _waveSub;

  @override
  void initState() {
    super.initState();
    // Warm up the camera so the first visitor doesn't wait.
    CameraService.instance.init();
    // Touchless start: wave at the screen.
    _waveSub = GestureService.instance.waves.listen((_) {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) _start();
    });
  }

  @override
  void dispose() {
    _waveSub?.cancel();
    _anim.dispose();
    super.dispose();
  }

  void _start() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const CaptureScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final s = BoothSettings.instance;
    return Scaffold(
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _start,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Live camera behind a dim gradient: people see themselves and walk over.
            const Opacity(opacity: 0.45, child: BoothCameraView()),
            AnimatedBuilder(
              animation: _anim,
              builder: (_, _) => DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment(-1 + 2 * _anim.value, -1),
                    end: Alignment(1 - 2 * _anim.value, 1),
                    colors: const [
                      Color(0xCC7C3AED),
                      Color(0x6606B6D4),
                      Color(0xCC0B0F1A),
                    ],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  const SizedBox(height: 80),
                  Text(
                    s.eventName,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 64,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 3,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'PHOTO BOOTH',
                    style: TextStyle(
                      fontSize: 32,
                      letterSpacing: 12,
                      color: Colors.white70,
                    ),
                  ),
                  const Spacer(),
                  AnimatedBuilder(
                    animation: _anim,
                    builder: (_, child) {
                      final t = (_anim.value * 6) % 1;
                      return Transform.scale(
                        scale: 1 + 0.06 * (1 - (2 * t - 1).abs()),
                        child: child,
                      );
                    },
                    child: Container(
                      width: 240,
                      height: 240,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [Color(0xFF7C3AED), Color(0xFF06B6D4)],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Color(0x997C3AED),
                            blurRadius: 60,
                            spreadRadius: 10,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.photo_camera,
                        size: 120,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 40),
                  const Text(
                    'Tap anywhere to take a photo!',
                    style: TextStyle(fontSize: 36, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 24),
                  const _WaveHint(),
                  const SizedBox(height: 90),
                ],
              ),
            ),
            // Hidden staff corner: long-press top-right for 2s to open settings.
            Positioned(
              top: 0,
              right: 0,
              width: 120,
              height: 120,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onLongPress: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Wave to start" pill. Lights up when someone is standing in front.
class _WaveHint extends StatelessWidget {
  const _WaveHint();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: GestureService.instance,
      builder: (context, _) {
        final g = GestureService.instance;
        if (!g.enabled) return const SizedBox(height: 64);
        final here = g.tracker.personPresent;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: here ? const Color(0xFF06B6D4) : Colors.white12,
            boxShadow: here
                ? const [BoxShadow(color: Color(0x9906B6D4), blurRadius: 30)]
                : null,
          ),
          child: Text(
            here
                ? 'Hi there! Wave 👋 to start'
                : 'or just wave 👋 at the screen',
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
          ),
        );
      },
    );
  }
}
