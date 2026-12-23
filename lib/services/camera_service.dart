import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';

import 'settings.dart';

/// Keeps one camera controller alive for the whole event so each visitor
/// doesn't wait for the (often slow) camera start-up on TV boxes.
class CameraService extends ChangeNotifier {
  CameraService._();
  static final CameraService instance = CameraService._();

  List<CameraDescription> cameras = [];
  CameraController? controller;
  String? error;
  bool _initializing = false;

  bool get isReady => controller?.value.isInitialized ?? false;
  CameraDescription? get current => controller?.description;

  Future<void> init({bool force = false}) async {
    if (_initializing) return;
    if (isReady && !force) return;
    _initializing = true;
    error = null;
    notifyListeners();
    try {
      cameras = await availableCameras();
      if (cameras.isEmpty) {
        error = 'No camera found. Check the USB camera connection.';
        return;
      }
      final old = controller;
      controller = null;
      notifyListeners();
      await old?.dispose();

      final c = CameraController(
        _pickCamera(),
        BoothSettings.instance.highResolution
            ? ResolutionPreset.veryHigh
            : ResolutionPreset.high,
        enableAudio: false,
        // NV21 frames go straight into ML Kit for hand-gesture detection.
        imageFormatGroup: ImageFormatGroup.nv21,
      );
      await c.initialize();
      controller = c;
    } catch (e) {
      error = 'Camera error: $e';
    } finally {
      _initializing = false;
      notifyListeners();
    }
  }

  CameraDescription _pickCamera() {
    final idx = BoothSettings.instance.cameraIndex;
    if (idx >= 0 && idx < cameras.length) return cameras[idx];
    for (final dir in [
      CameraLensDirection.external,
      CameraLensDirection.front,
      CameraLensDirection.back,
    ]) {
      final match = cameras.where((c) => c.lensDirection == dir);
      if (match.isNotEmpty) return match.first;
    }
    return cameras.first;
  }

  Future<XFile> takePicture() => controller!.takePicture();

  Future<void> release() async {
    final c = controller;
    controller = null;
    notifyListeners();
    await c?.dispose();
  }
}
