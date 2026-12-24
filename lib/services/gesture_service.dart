import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import 'camera_service.dart';
import 'settings.dart';

/// Key body points of the main person, in upright image coordinates
/// (x to the right, y downwards).
class BodyPoints {
  const BodyPoints({
    required this.leftShoulder,
    required this.rightShoulder,
    this.leftWrist,
    this.rightWrist,
    required this.frameWidth,
  });
  final Offset leftShoulder, rightShoulder;
  final Offset? leftWrist, rightWrist;
  final double frameWidth;
}

/// Pure gesture logic (no camera / ML Kit), so it can be unit-tested.
///
/// * **Raised hand**: a wrist above the shoulders (about face height),
///   held for [holdSeconds] (short detection gaps are tolerated).
/// * **Wave**: a wrist at chest height or above moving side to side. On fast
///   devices two direction changes are needed; on slow ones (few samples in
///   the window) one clear back-and-forth is enough.
///
/// Only a person close to the screen counts (shoulder width at least
/// [minShoulderFraction] of the frame), so passers-by in the background
/// don't trigger anything.
class GestureTracker {
  static const holdSeconds = 1.0;
  static const waveWindow = 2.0;
  static const minShoulderFraction = 0.10;

  /// Wrist must be this many shoulder widths above the shoulder line to count
  /// as a raised hand (0.25 ≈ face height).
  static const raiseLevel = 0.25;

  /// Wave samples count from this many shoulder widths *below* the shoulder
  /// line upwards (chest height), since many people wave low.
  static const waveLevel = 0.35;
  static const _gapTolerance = 0.6;
  static const _waveAmplitude = 0.25; // in shoulder widths
  static const _waveCooldown = 2.0;

  /// Fewer samples than this in the wave window = slow device.
  static const _slowSamples = 8;

  bool personPresent = false;
  bool handRaised = false;

  /// 0..1 while a hand is being held up.
  double raiseProgress = 0;

  double? _raiseStart;
  double _lastRaisedT = -100;
  double _lastSeenT = -100;
  double _lastWaveT = -100;
  final _history = <(double, double)>[]; // (time, x in shoulder widths)

  void reset() {
    personPresent = false;
    handRaised = false;
    raiseProgress = 0;
    _raiseStart = null;
    _history.clear();
  }

  /// Feed one detection result at time [t] (seconds). Returns true when a
  /// wave was just detected.
  bool update(BodyPoints? b, double t) {
    _history.removeWhere((e) => t - e.$1 > waveWindow);
    final sw = b == null ? 0.0 : (b.leftShoulder - b.rightShoulder).distance;
    if (b == null || sw < b.frameWidth * minShoulderFraction) {
      // Nobody close enough. Tolerate brief misses (motion blur, a dropped
      // frame) before resetting anything.
      if (t - _lastSeenT > _gapTolerance) {
        personPresent = false;
        _history.clear();
      }
      if (t - _lastRaisedT > _gapTolerance) {
        handRaised = false;
        raiseProgress = 0;
        _raiseStart = null;
      }
      return false;
    }
    personPresent = true;
    _lastSeenT = t;
    final shoulderY = (b.leftShoulder.dy + b.rightShoulder.dy) / 2;
    final centerX = (b.leftShoulder.dx + b.rightShoulder.dx) / 2;

    // Highest wrist (smallest y).
    Offset? wrist;
    for (final w in [b.leftWrist, b.rightWrist]) {
      if (w != null && (wrist == null || w.dy < wrist.dy)) wrist = w;
    }

    // Raised hand + hold timer
    final raised = wrist != null && wrist.dy < shoulderY - raiseLevel * sw;
    if (raised) {
      _lastRaisedT = t;
      _raiseStart ??= t;
    } else if (t - _lastRaisedT > _gapTolerance) {
      _raiseStart = null;
    }
    handRaised = _raiseStart != null;
    raiseProgress = _raiseStart == null
        ? 0
        : ((t - _raiseStart!) / holdSeconds).clamp(0.0, 1.0);

    // Wave: side-to-side motion of a wrist at chest height or above
    if (wrist != null && wrist.dy < shoulderY + waveLevel * sw) {
      _history.add((t, (wrist.dx - centerX) / sw));
    }
    final needed = _history.length < _slowSamples ? 1 : 2;
    if (_history.length >= 3 &&
        t - _lastWaveT > _waveCooldown &&
        _reversals() >= needed) {
      _lastWaveT = t;
      _history.clear();
      return true;
    }
    return false;
  }

  int _reversals() {
    var dir = 0, reversals = 0;
    var ext = _history.first.$2;
    for (final (_, x) in _history) {
      if (dir <= 0 && x - ext > _waveAmplitude) {
        if (dir == -1) reversals++;
        dir = 1;
        ext = x;
      } else if (dir >= 0 && ext - x > _waveAmplitude) {
        if (dir == 1) reversals++;
        dir = -1;
        ext = x;
      } else if ((dir == 1 && x > ext) || (dir == -1 && x < ext)) {
        ext = x; // keep tracking the extreme in the current direction
      }
    }
    return reversals;
  }
}

/// Runs ML Kit pose detection on the live camera stream and turns it into
/// gestures. Screens listen to it (for the raise-hand progress ring) and to
/// [triggers] (wave or raise-hand to start).
class GestureService extends ChangeNotifier {
  GestureService._();
  static final GestureService instance = GestureService._();

  final tracker = GestureTracker();
  final _waves = StreamController<void>.broadcast();
  Stream<void> get waves => _waves.stream;

  /// Fires on a wave **or** when a raised hand has been held long enough.
  /// Used for touchless start.
  final _triggers = StreamController<void>.broadcast();
  Stream<void> get triggers => _triggers.stream;
  bool _raiseFired = false;

  PoseDetector? _detector;
  final _clock = Stopwatch()..start();
  bool _busy = false;
  int _lastFrameMs = -1000;
  int _pauses = 0;
  Future<void> _op = Future.value();

  /// Diagnostics for the staff screen.
  String status = 'off';
  double fps = 0;

  /// Debug info for the staff screen's stick-figure view.
  BodyPoints? lastBody;
  Size uprightSize = Size.zero;
  int lastPoseCount = 0;
  String frameInfo = '';
  int _lastLogMs = 0;

  /// Minimum time between analysed frames (~8 fps keeps weak TV boxes smooth).
  static const _frameIntervalMs = 120;

  bool get enabled => BoothSettings.instance.gesturesEnabled;

  void attach() {
    CameraService.instance.addListener(_sync);
    BoothSettings.instance.addListener(_sync);
    _sync();
  }

  /// Stop analysing (e.g. while taking the full-resolution photo).
  /// Every pause() must be matched by a resume().
  Future<void> pause() {
    _pauses++;
    return _sync();
  }

  void resume() {
    if (_pauses > 0) _pauses--;
    _sync();
  }

  Future<void> _sync() => _op = _op.then((_) => _doSync()).catchError((_) {});

  Future<void> _doSync() async {
    final c = CameraService.instance.controller;
    if (c == null || !c.value.isInitialized) {
      status = 'waiting for camera';
      return;
    }
    final want = enabled && _pauses == 0 && Platform.isAndroid;
    try {
      if (want && !c.value.isStreamingImages) {
        _detector ??= PoseDetector(options: PoseDetectorOptions());
        await c.startImageStream(_onFrame);
        status = 'running';
      } else if (!want && c.value.isStreamingImages) {
        await c.stopImageStream();
        status = enabled ? 'paused' : 'off';
        tracker.reset();
      } else if (!want) {
        status = enabled ? 'paused' : 'off';
      }
    } catch (e) {
      status = 'error: $e';
    }
    notifyListeners();
  }

  Future<void> _onFrame(CameraImage frame) async {
    final now = _clock.elapsedMilliseconds;
    if (_busy || now - _lastFrameMs < _frameIntervalMs) return;
    final dt = now - _lastFrameMs;
    _lastFrameMs = now;
    _busy = true;
    try {
      final input = _toInputImage(frame);
      if (input == null) return;
      final poses = await _detector!.processImage(input);
      final rotation = input.metadata!.rotation.rawValue;
      final rotated = rotation % 180 != 0;
      final frameW = (rotated ? frame.height : frame.width).toDouble();
      final frameH = (rotated ? frame.width : frame.height).toDouble();
      final body = _mainPerson(poses, frameW);
      final wave = tracker.update(body, now / 1000);
      lastBody = body;
      uprightSize = Size(frameW, frameH);
      lastPoseCount = poses.length;
      frameInfo =
          '${frame.width}x${frame.height} · ${frame.planes.length} plane(s) · rot $rotation°';
      if (now - _lastLogMs > 2000) {
        _lastLogMs = now;
        final sw = body == null
            ? 0
            : (body.leftShoulder - body.rightShoulder).distance / frameW;
        debugPrint(
          'GESTURE frame=$frameInfo poses=${poses.length} '
          'shoulders=${body == null ? '-' : '${(sw * 100).round()}% of width'} '
          'wrists=${body?.leftWrist != null ? 'L' : ''}${body?.rightWrist != null ? 'R' : ''} '
          'present=${tracker.personPresent} raised=${tracker.handRaised} '
          'progress=${tracker.raiseProgress.toStringAsFixed(2)} fps=${fps.toStringAsFixed(1)}',
        );
      }
      fps = fps * 0.8 + (1000 / dt.clamp(1, 5000)) * 0.2;
      notifyListeners();
      final raiseDone = tracker.raiseProgress >= 1;
      final raiseEdge = raiseDone && !_raiseFired;
      _raiseFired = raiseDone;
      if (_pauses == 0) {
        if (wave) _waves.add(null);
        if (wave || raiseEdge) _triggers.add(null);
      }
    } catch (e) {
      status = 'error: $e';
    } finally {
      _busy = false;
    }
  }

  /// Largest (closest) person with confidently detected shoulders.
  BodyPoints? _mainPerson(List<Pose> poses, double frameW) {
    BodyPoints? best;
    var bestW = 0.0;
    Offset? pt(Pose p, PoseLandmarkType t, [double min = 0.5]) {
      final l = p.landmarks[t];
      return (l == null || l.likelihood < min) ? null : Offset(l.x, l.y);
    }

    for (final p in poses) {
      final ls = pt(p, PoseLandmarkType.leftShoulder);
      final rs = pt(p, PoseLandmarkType.rightShoulder);
      if (ls == null || rs == null) continue;
      final w = (ls - rs).distance;
      if (w > bestW) {
        bestW = w;
        best = BodyPoints(
          leftShoulder: ls,
          rightShoulder: rs,
          // A waving hand is motion-blurred, so ML Kit is less sure of it.
          leftWrist: pt(p, PoseLandmarkType.leftWrist, 0.3),
          rightWrist: pt(p, PoseLandmarkType.rightWrist, 0.3),
          frameWidth: frameW,
        );
      }
    }
    return best;
  }

  InputImage? _toInputImage(CameraImage frame) {
    final cam = CameraService.instance.current;
    if (cam == null) return null;
    // Kiosk is portrait-locked: sensor orientation plus the staff rotation fix.
    final degrees =
        (cam.sensorOrientation + BoothSettings.instance.photoTurns * 90) % 360;
    final rotation = InputImageRotationValue.fromRawValue(degrees);
    if (rotation == null) return null;

    final Uint8List bytes;
    final int bytesPerRow;
    if (frame.planes.length == 1) {
      bytes = frame.planes.first.bytes; // already NV21
      bytesPerRow = frame.planes.first.bytesPerRow;
    } else if (frame.planes.length == 3) {
      bytes = _yuv420ToNv21(frame);
      bytesPerRow = frame.width;
    } else {
      return null;
    }
    return InputImage.fromBytes(
      bytes: bytes,
      metadata: InputImageMetadata(
        size: Size(frame.width.toDouble(), frame.height.toDouble()),
        rotation: rotation,
        format: InputImageFormat.nv21,
        bytesPerRow: bytesPerRow,
      ),
    );
  }

  /// Fallback for devices that deliver 3-plane YUV_420_888 instead of NV21.
  Uint8List _yuv420ToNv21(CameraImage f) {
    final w = f.width, h = f.height;
    final out = Uint8List(w * h * 3 ~/ 2);
    final y = f.planes[0], u = f.planes[1], v = f.planes[2];
    var o = 0;
    for (var r = 0; r < h; r++) {
      out.setRange(o, o + w, y.bytes, r * y.bytesPerRow);
      o += w;
    }
    final ups = u.bytesPerPixel ?? 1, vps = v.bytesPerPixel ?? 1;
    for (var r = 0; r < h ~/ 2; r++) {
      for (var c = 0; c < w ~/ 2; c++) {
        out[o++] = v.bytes[r * v.bytesPerRow + c * vps];
        out[o++] = u.bytes[r * u.bytesPerRow + c * ups];
      }
    }
    return out;
  }
}
