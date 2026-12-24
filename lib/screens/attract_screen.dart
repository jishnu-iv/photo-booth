import 'dart:async';

import 'package:flutter/material.dart';

import '../services/camera_service.dart';
import '../services/gesture_service.dart';
import '../services/settings.dart';
import '../ui/hud.dart';
import '../widgets.dart';
import 'capture_screen.dart';
import 'settings_screen.dart';

/// Idle "come and try me" screen shown between visitors.
class AttractScreen extends StatefulWidget {
  const AttractScreen({super.key});

  @override
  State<AttractScreen> createState() => _AttractScreenState();
}

class _AttractScreenState extends State<AttractScreen> {
  StreamSubscription<void>? _gestureSub;

  @override
  void initState() {
    super.initState();
    // Warm up the camera so the first visitor doesn't wait.
    CameraService.instance.init();
    // Touchless start: wave, or raise a hand and hold it.
    _gestureSub = GestureService.instance.triggers.listen((_) {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) _start();
    });
  }

  @override
  void dispose() {
    _gestureSub?.cancel();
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
            // Live camera: people see themselves and walk over.
            const Opacity(opacity: 0.5, child: BoothCameraView()),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xE604060D),
                    Color(0x5504060D),
                    Color(0x6604060D),
                    Color(0xF204060D),
                  ],
                  stops: [0, 0.3, 0.6, 1],
                ),
              ),
            ),
            const HudBackground(opaque: false),
            const HudFrame(inset: 20, length: 70),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 44),
                child: Column(
                  children: [
                    const SizedBox(height: 32),
                    const Row(
                      children: [
                        HudTag('System online', color: Hud.green, blink: true),
                        Spacer(),
                        HudClock(),
                      ],
                    ),
                    const SizedBox(height: 56),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        s.eventName.toUpperCase(),
                        textAlign: TextAlign.center,
                        style: Hud.display(
                          54,
                          glowColor: Hud.cyan,
                          weight: 900,
                          spacing: 4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'AI  PHOTO  BOOTH',
                      style: Hud.label(
                        28,
                        color: Hud.magenta,
                        weight: FontWeight.w700,
                        spacing: 12,
                      ).copyWith(shadows: Hud.glow(Hud.magenta, 12)),
                    ),
                    if (s.hashtag.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        s.hashtag,
                        style: Hud.label(22, color: Hud.dim, spacing: 3),
                      ),
                    ],
                    const Spacer(),
                    ListenableBuilder(
                      listenable: GestureService.instance,
                      builder: (_, _) {
                        final g = GestureService.instance;
                        return ReactorRing(
                          size: 320,
                          progress: g.enabled ? g.tracker.raiseProgress : 0,
                          accent: Hud.green,
                          child: Icon(
                            Icons.photo_camera_outlined,
                            size: 110,
                            color: Colors.white,
                            shadows: Hud.glow(Hud.cyan, 20),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 36),
                    Blink(
                      period: const Duration(milliseconds: 1100),
                      child: Text(
                        'TOUCH TO START',
                        style: Hud.display(30, glowColor: Hud.cyan, spacing: 6),
                      ),
                    ),
                    const Spacer(),
                    const _GesturePanel(),
                    const SizedBox(height: 48),
                  ],
                ),
              ),
            ),
            // Hidden staff corner: long-press top-right to open settings.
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

/// Live gesture status: body scanner + what to do. Turns green when a
/// visitor is detected.
class _GesturePanel extends StatelessWidget {
  const _GesturePanel();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: GestureService.instance,
      builder: (context, _) {
        final g = GestureService.instance;
        if (!g.enabled) return const SizedBox.shrink();
        final t = g.tracker;
        final (String head, Color color) = !t.personPresent
            ? ('Scanning for visitors', Hud.cyan)
            : t.handRaised
            ? ('Hold it…', Hud.green)
            : ('Visitor detected', Hud.green);
        return HudPanel(
          color: color,
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              const BodyScanner(width: 110),
              const SizedBox(width: 22),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    HudTag(head, color: color, blink: !t.personPresent),
                    const SizedBox(height: 12),
                    Text(
                      'Wave 👋 or raise your hand ✋ to start',
                      style: Hud.label(28, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      t.personPresent
                          ? 'Keep your hand up for a second'
                          : 'Stand 1–2 m in front of the screen',
                      style: Hud.label(20, color: Hud.dim),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
