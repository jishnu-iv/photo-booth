import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:merge_ai/services/gesture_service.dart';

/// Person facing the camera, shoulders 200px apart in a 720px wide frame.
BodyPoints body({
  Offset? lw,
  Offset? rw,
  double sw = 200,
  double frameW = 720,
}) => BodyPoints(
  leftShoulder: Offset(360 + sw / 2, 600),
  rightShoulder: Offset(360 - sw / 2, 600),
  leftWrist: lw,
  rightWrist: rw,
  frameWidth: frameW,
);

void main() {
  const dt = 0.12; // ~8 fps, like the real service

  test('hand held up for 1s completes the raise progress', () {
    final g = GestureTracker();
    var t = 0.0;
    for (; t < 0.5; t += dt) {
      g.update(body(rw: const Offset(260, 900)), t); // hand down
    }
    expect(g.personPresent, isTrue);
    expect(g.raiseProgress, 0);
    final start = t;
    for (; t < start + 1.1; t += dt) {
      g.update(body(rw: const Offset(260, 400)), t); // hand above shoulders
    }
    expect(g.handRaised, isTrue);
    expect(g.raiseProgress, 1.0);
  });

  test('a single missed detection does not reset the hold', () {
    final g = GestureTracker();
    var t = 0.0;
    for (var i = 0; i < 5; i++, t += dt) {
      g.update(body(rw: const Offset(260, 400)), t);
    }
    final before = g.raiseProgress;
    g.update(body(), t); // wrist not detected for one frame
    t += dt;
    g.update(body(rw: const Offset(260, 400)), t);
    expect(g.raiseProgress, greaterThan(before));
  });

  test('lowering the hand resets progress', () {
    final g = GestureTracker();
    var t = 0.0;
    for (var i = 0; i < 5; i++, t += dt) {
      g.update(body(rw: const Offset(260, 400)), t);
    }
    for (var i = 0; i < 8; i++, t += dt) {
      g.update(body(rw: const Offset(260, 900)), t);
    }
    expect(g.raiseProgress, 0);
    expect(g.handRaised, isFalse);
  });

  test('waving side to side is detected once (with cooldown)', () {
    final g = GestureTracker();
    var waves = 0;
    for (var t = 0.0; t < 1.5; t += dt) {
      final x = 360 + 120 * math.sin(t * 2 * math.pi * 1.5); // 1.5 waves/s
      if (g.update(body(rw: Offset(x, 450)), t)) waves++;
    }
    expect(waves, 1);
  });

  test('hand raised but still is NOT a wave', () {
    final g = GestureTracker();
    var waves = 0;
    for (var t = 0.0; t < 2; t += dt) {
      if (g.update(body(rw: const Offset(300, 450)), t)) waves++;
    }
    expect(waves, 0);
  });

  test('waving below the shoulders is ignored', () {
    final g = GestureTracker();
    var waves = 0;
    for (var t = 0.0; t < 2; t += dt) {
      final x = 360 + 120 * math.sin(t * 2 * math.pi * 1.5);
      if (g.update(body(rw: Offset(x, 800)), t)) waves++;
    }
    expect(waves, 0);
  });

  test('people far away (small in frame) are ignored', () {
    final g = GestureTracker();
    var waves = 0;
    for (var t = 0.0; t < 2; t += dt) {
      final x = 360 + 30 * math.sin(t * 2 * math.pi * 1.5);
      if (g.update(body(sw: 50, rw: Offset(x, 500)), t)) waves++;
    }
    expect(waves, 0);
    expect(g.personPresent, isFalse);
    expect(g.raiseProgress, 0);
  });

  test('wave still detected on a slow box (~3.5 fps)', () {
    final g = GestureTracker();
    var waves = 0;
    for (var t = 0.0; t < 2.0; t += 0.29) {
      final x = 360 + 120 * math.sin(t * 2 * math.pi * 1.2);
      if (g.update(body(rw: Offset(x, 450)), t)) waves++;
    }
    expect(waves, 1);
  });

  test('wave detected on the emulator (~2 fps)', () {
    final g = GestureTracker();
    var waves = 0;
    for (var t = 0.0; t < 2.5; t += 0.45) {
      final x = 360 + 130 * math.sin(t * 2 * math.pi * 0.9);
      if (g.update(body(rw: Offset(x, 450)), t)) waves++;
    }
    expect(waves, 1);
  });

  test('missed frames in the middle of a wave do not cancel it', () {
    final g = GestureTracker();
    var waves = 0, i = 0;
    for (var t = 0.0; t < 1.6; t += dt, i++) {
      final x = 360 + 120 * math.sin(t * 2 * math.pi * 1.5);
      // Every third frame ML Kit loses the person entirely.
      final b = i % 3 == 2 ? null : body(rw: Offset(x, 450));
      if (g.update(b, t)) waves++;
    }
    expect(waves, 1);
  });

  test('waving at chest height counts', () {
    final g = GestureTracker();
    var waves = 0;
    for (var t = 0.0; t < 1.6; t += dt) {
      final x = 360 + 120 * math.sin(t * 2 * math.pi * 1.5);
      if (g.update(body(rw: Offset(x, 640)), t)) {
        waves++; // just below shoulders
      }
    }
    expect(waves, 1);
  });

  test('hand at face height counts as raised', () {
    final g = GestureTracker();
    for (var t = 0.0; t < 1.2; t += dt) {
      g.update(body(rw: const Offset(260, 530)), t); // 0.35 sw above shoulders
    }
    expect(g.raiseProgress, 1.0);
  });

  test('raising and lowering an arm straight is not a wave', () {
    final g = GestureTracker();
    var waves = 0;
    for (var t = 0.0; t < 2; t += dt) {
      final y = 900 - 500 * math.sin(t / 2 * math.pi); // up then down
      if (g.update(body(rw: Offset(240, y)), t)) waves++;
    }
    expect(waves, 0);
  });
}
