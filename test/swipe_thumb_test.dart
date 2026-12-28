import 'package:flutter_test/flutter_test.dart';
import 'package:merge_ai/services/gesture_service.dart';

/// Person facing the camera, shoulders 200px apart in a 720px wide frame,
/// shoulder line at y=600.
BodyPoints body({Offset? lw, Offset? rw}) => BodyPoints(
  leftShoulder: const Offset(460, 600),
  rightShoulder: const Offset(260, 600),
  leftWrist: lw,
  rightWrist: rw,
  frameWidth: 720,
);

/// Moves the right wrist from x0 to x1 (pixels) at chest height over
/// [seconds], sampled every [dt]. Returns the detected swipes.
List<int> sweep(
  SwipeTracker s,
  double t0,
  double x0,
  double x1,
  double seconds, {
  double dt = 0.14,
  double y = 700,
}) {
  final out = <int>[];
  final n = (seconds / dt).round();
  for (var i = 0; i <= n; i++) {
    final x = x0 + (x1 - x0) * i / n;
    final r = s.update(body(rw: Offset(x, y)), t0 + i * dt);
    if (r != 0) out.add(r);
  }
  return out;
}

void main() {
  group('SwipeTracker', () {
    test('fast sideways movement is one swipe in that direction', () {
      final s = SwipeTracker();
      expect(sweep(s, 0, 200, 420, 0.5), [1]);
      final s2 = SwipeTracker();
      expect(sweep(s2, 0, 420, 200, 0.5), [-1]);
    });

    test('slow drift is not a swipe', () {
      final s = SwipeTracker();
      expect(sweep(s, 0, 200, 420, 3.0), isEmpty);
    });

    test('small movement is not a swipe', () {
      final s = SwipeTracker();
      expect(sweep(s, 0, 300, 380, 0.4), isEmpty); // 0.4 shoulder widths
    });

    test('hand hanging by the hips does not swipe', () {
      final s = SwipeTracker();
      expect(sweep(s, 0, 200, 420, 0.5, y: 900), isEmpty);
    });

    test('bringing the hand back does not step back', () {
      final s = SwipeTracker();
      final out = [
        ...sweep(s, 0, 200, 420, 0.5), // swipe
        ...sweep(s, 0.7, 420, 200, 0.5), // return stroke
      ];
      expect(out, [1]);
    });

    test('two swipes in the same direction give two steps', () {
      final s = SwipeTracker();
      final out = [
        ...sweep(s, 0, 200, 420, 0.4),
        ...sweep(s, 0.6, 420, 200, 1.6), // slow return, ignored
        ...sweep(s, 2.4, 200, 420, 0.4),
      ];
      expect(out, [1, 1]);
    });

    test('works at emulator-like frame rates (~4 fps)', () {
      final s = SwipeTracker();
      expect(sweep(s, 0, 200, 420, 0.5, dt: 0.25), [1]);
    });
  });

  group('ThumbTracker', () {
    test('fires once after holding the thumb up', () {
      final th = ThumbTracker();
      var fired = 0;
      for (var t = 0.0; t < 2.0; t += 0.15) {
        if (th.update(true, t)) fired++;
      }
      expect(fired, 1);
    });

    test('tolerates a missed frame but not a lowered thumb', () {
      final th = ThumbTracker();
      expect(th.update(true, 0), isFalse);
      expect(th.update(false, 0.15), isFalse); // one missed recognition
      expect(th.update(true, 0.3), isFalse);
      expect(th.update(true, 0.6), isTrue);
      // Lower the thumb, then raise it again -> fires again.
      for (var t = 0.75; t < 1.5; t += 0.15) {
        th.update(false, t);
      }
      var fired = false;
      for (var t = 1.5; t < 2.5; t += 0.15) {
        fired |= th.update(true, t);
      }
      expect(fired, isTrue);
    });

    test('after a screen change the thumb must drop before it fires', () {
      final th = ThumbTracker();
      // Thumbs up held from the previous screen...
      th.reset();
      var fired = false;
      for (var t = 0.0; t < 2; t += 0.15) {
        fired |= th.update(true, t);
      }
      expect(fired, isFalse);
      // ...lowered, then raised again on purpose.
      for (var t = 2.0; t < 2.8; t += 0.15) {
        th.update(false, t);
      }
      for (var t = 2.8; t < 4; t += 0.15) {
        fired |= th.update(true, t);
      }
      expect(fired, isTrue);
    });

    test('a brief flash of thumbs up does not select', () {
      final th = ThumbTracker();
      var fired = false;
      fired |= th.update(true, 0);
      fired |= th.update(true, 0.15);
      for (var t = 0.3; t < 2; t += 0.15) {
        fired |= th.update(false, t);
      }
      expect(fired, isFalse);
      expect(th.progress, 0);
    });
  });
}
