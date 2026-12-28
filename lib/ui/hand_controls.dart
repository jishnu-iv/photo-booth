import 'package:flutter/material.dart';

import '../services/gesture_service.dart';
import 'hud.dart';

/// Status bar for touchless controls: tells the visitor what the camera sees
/// and which hand gestures do what on this screen.
class HandHint extends StatelessWidget {
  const HandHint({super.key, required this.actions, this.upLabel = 'SELECT'});

  /// Shown while a hand is visible but no gesture is in progress,
  /// e.g. 'SWIPE ← → TO BROWSE · 👍 SELECT · 👎 RETAKE'.
  final String actions;

  /// What a held thumbs up does here ('SELECT', 'CONTINUE', ...).
  final String upLabel;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: GestureService.instance,
      builder: (context, _) {
        final g = GestureService.instance;
        final body = g.lastBody;
        final handVisible =
            body != null && (body.leftWrist != null || body.rightWrist != null);
        final String text;
        final Color color;
        if (!g.tracker.personPresent) {
          text = 'STEP INTO VIEW · 1–2 M FROM THE SCREEN';
          color = Hud.dim;
        } else if (g.handGesture == 'Thumb_Down' ||
            g.thumbDownTracker.progress > 0) {
          text = 'HOLD 👎 TO RETAKE';
          color = Hud.amber;
        } else if (g.handGesture == 'Thumb_Up' || g.thumbTracker.progress > 0) {
          text = 'HOLD 👍 TO $upLabel';
          color = Hud.green;
        } else if (!handVisible) {
          text = 'STEP BACK SO YOUR HANDS ARE IN VIEW';
          color = Hud.dim;
        } else {
          text = actions;
          color = Hud.cyan;
        }
        return HudPanel(
          color: color,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Blink(
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: color, blurRadius: 8)],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    text,
                    style: Hud.label(
                      19,
                      color: color,
                      weight: FontWeight.w700,
                      spacing: 1.5,
                    ),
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

/// Ring that fills while a thumbs up (green) or thumbs down (amber) is held.
/// Invisible otherwise.
class HandHoldRing extends StatelessWidget {
  const HandHoldRing({super.key, this.size = 220});
  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ListenableBuilder(
        listenable: GestureService.instance,
        builder: (context, _) {
          final g = GestureService.instance;
          final up = g.thumbTracker.progress;
          final down = g.thumbDownTracker.progress;
          if (up <= 0 && down <= 0) return const SizedBox.shrink();
          final isUp = up >= down;
          final color = isUp ? Hud.green : Hud.amber;
          return ReactorRing(
            size: size,
            progress: isUp ? up : down,
            color: color,
            accent: color,
            child: Text(
              isUp ? '👍' : '👎',
              style: TextStyle(fontSize: size * 0.38),
            ),
          );
        },
      ),
    );
  }
}
