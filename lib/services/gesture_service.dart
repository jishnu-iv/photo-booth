import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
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
    this.leftElbow,
    this.rightElbow,
    required this.frameWidth,
  });
  final Offset leftShoulder, rightShoulder;
  final Offset? leftWrist, rightWrist, leftElbow, rightElbow;
  final double frameWidth;

  double get shoulderWidth => (leftShoulder - rightShoulder).distance;
  double get shoulderY => (leftShoulder.dy + rightShoulder.dy) / 2;
  double get centerX => (leftShoulder.dx + rightShoulder.dx) / 2;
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

/// Detects a hand swipe: a wrist moving quickly sideways in one direction.
///
/// Works in image coordinates (+1 = towards larger x). The caller flips the
/// sign when the screen shows a mirrored preview.
class SwipeTracker {
  /// The movement must happen within this time...
  static const window = 0.8;

  /// ...and cover at least this many shoulder widths.
  static const distance = 0.7;

  /// Wrist must be above this many shoulder widths below the shoulder line
  /// (roughly the belly button), so swinging arms while walking don't count.
  static const handLevel = 1.0;

  /// Same-direction swipes need this gap (one swipe = one step).
  static const repeatGap = 0.6;

  /// After a swipe, the hand coming back the other way is ignored for this
  /// long, so "swipe left, return hand" doesn't step back again.
  static const reverseBlock = 1.5;

  final _hist = [<(double, double)>[], <(double, double)>[]];
  double _lastT = -100;
  int _lastDir = 0;

  void reset() {
    for (final h in _hist) {
      h.clear();
    }
    _lastT = -100;
    _lastDir = 0;
  }

  /// Returns -1 / +1 when a swipe towards smaller / larger x was just
  /// detected, otherwise 0.
  int update(BodyPoints? b, double t) {
    for (final h in _hist) {
      h.removeWhere((e) => t - e.$1 > window);
    }
    if (b == null) return 0;
    final sw = b.shoulderWidth;
    if (sw < b.frameWidth * GestureTracker.minShoulderFraction) return 0;
    final wrists = [b.leftWrist, b.rightWrist];
    for (var i = 0; i < 2; i++) {
      final w = wrists[i];
      if (w != null && w.dy < b.shoulderY + handLevel * sw) {
        _hist[i].add((t, (w.dx - b.centerX) / sw));
      } else {
        _hist[i].clear();
      }
    }
    if (t - _lastT < repeatGap) return 0;
    for (final h in _hist) {
      if (h.length < 2) continue;
      final last = h.last.$2;
      var minX = last, maxX = last;
      for (final (_, x) in h) {
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
      }
      final dir = last - minX >= distance
          ? 1
          : maxX - last >= distance
          ? -1
          : 0;
      if (dir == 0) continue;
      if (dir == -_lastDir && t - _lastT < reverseBlock) {
        h.clear(); // the hand returning after the previous swipe
        continue;
      }
      _lastT = t;
      _lastDir = dir;
      for (final hh in _hist) {
        hh.clear();
      }
      return dir;
    }
    return 0;
  }
}

/// Turns per-frame "thumbs up seen" results into one confirm event after
/// the thumb has been held up for [hold] seconds. The thumb must go down
/// again before it can fire a second time.
class ThumbTracker {
  static const hold = 0.6;
  static const _gap = 0.45;

  double progress = 0;
  double? _start;
  double _lastSeen = -100;
  bool _fired = false;

  /// After a reset the thumb must be seen *down* first, so a thumbs up
  /// that opened this screen doesn't also confirm something on it.
  void reset() {
    progress = 0;
    _start = null;
    _lastSeen = -100;
    _fired = true;
  }

  /// Returns true once, when the hold completes.
  bool update(bool thumbUp, double t) {
    if (thumbUp) {
      _lastSeen = t;
      _start ??= t;
    } else if (t - _lastSeen > _gap) {
      _start = null;
      _fired = false;
    }
    progress = _start == null || _fired
        ? 0
        : ((t - _start!) / hold).clamp(0.0, 1.0);
    if (thumbUp && !_fired && t - _start! >= hold) {
      _fired = true;
      progress = 1;
      return true;
    }
    return false;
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

  // ---- Hand mode (template screen): swipe to browse, thumbs up to pick ----
  static const _hands = MethodChannel('booth/hands');
  final swipeTracker = SwipeTracker();
  final thumbTracker = ThumbTracker();
  final thumbDownTracker = ThumbTracker();
  int _handUsers = 0;
  int _handTurn = 0;
  bool get handMode => _handUsers > 0;

  /// Swipe direction as the visitor sees it on screen:
  /// -1 = hand moved towards the screen's left, +1 = towards its right.
  final _swipes = StreamController<int>.broadcast();
  Stream<int> get swipes => _swipes.stream;

  /// Fires when a thumbs up has been held long enough.
  final _thumbs = StreamController<void>.broadcast();
  Stream<void> get thumbsUp => _thumbs.stream;

  /// Fires when a thumbs down has been held long enough (= retake).
  final _thumbsDown = StreamController<void>.broadcast();
  Stream<void> get thumbsDown => _thumbsDown.stream;

  /// Last MediaPipe result, for on-screen feedback ('Thumb_Up', 'Open_Palm',
  /// 'None', '' = no hand checked, 'error').
  String handGesture = '';
  String? handError;

  void startHandMode() {
    _handUsers++;
    swipeTracker.reset();
    thumbTracker.reset();
    thumbDownTracker.reset();
    handGesture = '';
  }

  void stopHandMode() {
    if (_handUsers > 0) _handUsers--;
    if (_handUsers == 0) {
      thumbTracker.reset();
      thumbDownTracker.reset();
      handGesture = '';
    }
  }

  /// Whether the preview on screen is mirrored relative to camera frames.
  static bool get screenMirrored {
    final cam = CameraService.instance.current;
    final selfie = cam != null && cam.lensDirection != CameraLensDirection.back;
    return selfie != BoothSettings.instance.previewMirror;
  }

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
    _warmUpHands();
  }

  /// Hand model status for the staff screen.
  String handModel = 'not loaded';

  Future<void> _warmUpHands() async {
    if (!Platform.isAndroid) return;
    handModel = 'loading…';
    try {
      final r = await _hands.invokeMapMethod<String, dynamic>('warmUp');
      handModel = r?['error'] != null
          ? 'error: ${r!['error']}'
          : 'ready (${r?['ms']} ms)';
    } catch (e) {
      handModel = 'error: $e';
    }
    debugPrint('GESTURE hand model $handModel');
    notifyListeners();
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
      final nv21 = _toNv21(frame);
      if (nv21 == null) return;
      final input = InputImage.fromBytes(
        bytes: nv21.bytes,
        metadata: InputImageMetadata(
          size: Size(frame.width.toDouble(), frame.height.toDouble()),
          rotation: nv21.rotation,
          format: InputImageFormat.nv21,
          bytesPerRow: nv21.bytesPerRow,
        ),
      );
      final poses = await _detector!.processImage(input);
      final rotation = input.metadata!.rotation.rawValue;
      final rotated = rotation % 180 != 0;
      final frameW = (rotated ? frame.height : frame.width).toDouble();
      final frameH = (rotated ? frame.width : frame.height).toDouble();
      final body = _mainPerson(poses, frameW);
      final t = now / 1000;
      final wave = tracker.update(body, t);
      var swipe = 0;
      var thumb = false;
      var thumbDown = false;
      if (handMode) {
        final s = swipeTracker.update(body, t);
        // A hand held still for a thumbs up/down must not also browse.
        final holding =
            thumbTracker.progress > 0 || thumbDownTracker.progress > 0;
        if (s != 0 && !holding) {
          swipe = screenMirrored ? -s : s;
        }
        final g = s == 0 ? await _handGesture(frame, nv21, body) : null;
        thumb = thumbTracker.update(g == 'Thumb_Up', t);
        thumbDown = thumbDownTracker.update(g == 'Thumb_Down', t);
      }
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
          'progress=${tracker.raiseProgress.toStringAsFixed(2)} fps=${fps.toStringAsFixed(1)}'
          '${handMode ? ' hand=$handGesture${handError == null ? '' : ' ($handError)'}' : ''}',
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
        if (swipe != 0) _swipes.add(swipe);
        if (thumb) _thumbs.add(null);
        if (thumbDown) _thumbsDown.add(null);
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
          leftElbow: pt(p, PoseLandmarkType.leftElbow, 0.3),
          rightElbow: pt(p, PoseLandmarkType.rightElbow, 0.3),
          frameWidth: frameW,
        );
      }
    }
    return best;
  }

  ({Uint8List bytes, int bytesPerRow, InputImageRotation rotation})? _toNv21(
    CameraImage frame,
  ) {
    final cam = CameraService.instance.current;
    if (cam == null) return null;
    // Kiosk is portrait-locked: sensor orientation plus the staff rotation fix.
    final degrees =
        (cam.sensorOrientation + BoothSettings.instance.photoTurns * 90) % 360;
    final rotation = InputImageRotationValue.fromRawValue(degrees);
    if (rotation == null) return null;

    if (frame.planes.length == 1) {
      // already NV21
      return (
        bytes: frame.planes.first.bytes,
        bytesPerRow: frame.planes.first.bytesPerRow,
        rotation: rotation,
      );
    } else if (frame.planes.length == 3) {
      return (
        bytes: _yuv420ToNv21(frame),
        bytesPerRow: frame.width,
        rotation: rotation,
      );
    }
    return null;
  }

  /// Square region (upright image coordinates) around the most likely hand,
  /// or null if no hand is up. Alternates between both hands when both are.
  (Offset, double)? _handCrop(BodyPoints b) {
    final sw = b.shoulderWidth;
    if (sw < b.frameWidth * GestureTracker.minShoulderFraction) return null;
    final crops = <(Offset, double)>[];
    for (final (wrist, elbow) in [
      (b.leftWrist, b.leftElbow),
      (b.rightWrist, b.rightElbow),
    ]) {
      // Hands hanging down by the hips can't be giving a thumbs up.
      if (wrist == null || wrist.dy > b.shoulderY + 1.3 * sw) continue;
      // The hand sits beyond the wrist, along the forearm.
      final center = elbow != null
          ? wrist + (wrist - elbow) * 0.45
          : wrist - Offset(0, 0.2 * sw);
      crops.add((center, (1.4 * sw).clamp(96.0, 2000.0)));
    }
    if (crops.isEmpty) return null;
    _handTurn++;
    return crops[_handTurn % crops.length];
  }

  /// MediaPipe gesture name for the visitor's hand ('Thumb_Up',
  /// 'Thumb_Down', ...) when it is confident enough, else null.
  Future<String?> _handGesture(
    CameraImage frame,
    ({Uint8List bytes, int bytesPerRow, InputImageRotation rotation}) nv21,
    BodyPoints? body,
  ) async {
    final crop = body == null ? null : _handCrop(body);
    if (crop == null) {
      handGesture = '';
      return null;
    }
    try {
      final r = await _hands.invokeMapMethod<String, dynamic>('recognize', {
        'bytes': nv21.bytes,
        'width': frame.width,
        'height': frame.height,
        'bytesPerRow': nv21.bytesPerRow,
        'rotation': nv21.rotation.rawValue,
        'cx': crop.$1.dx,
        'cy': crop.$1.dy,
        'size': crop.$2,
      });
      handError = r?['error'] as String?;
      if (handError != null) {
        handGesture = 'error';
        return null;
      }
      final score = (r?['score'] as num?)?.toDouble() ?? 0;
      final name = (r?['gesture'] as String?) ?? 'None';
      handGesture = score >= 0.5 ? name : 'None';
      return score >= 0.5 ? name : null;
    } catch (e) {
      handError = '$e';
      handGesture = 'error';
      return null;
    }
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
