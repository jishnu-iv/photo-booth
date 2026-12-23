import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_selfie_segmentation/google_mlkit_selfie_segmentation.dart';
import 'package:image/image.dart' as img;

/// On-device background removal (Google ML Kit Selfie Segmentation).
///
/// Works fully offline — the model is bundled in the APK.
/// Result: the photo as a `ui.Image` where the background is transparent.
class SegmentationService {
  SegmentationService._();
  static final SegmentationService instance = SegmentationService._();

  /// Long side of the processed cut-out. Keeps processing ~1s on TV boxes.
  static const _maxSide = 1440;

  SelfieSegmenter? _segmenter;

  Future<ui.Image?> cutout(File photo) async {
    try {
      // Raw-size mask (~256x256) is fast to transfer; we upscale it ourselves.
      _segmenter ??= SelfieSegmenter(
        mode: SegmenterMode.single,
        enableRawSizeMask: true,
      );
      final mask = await _segmenter!.processImage(
        InputImage.fromFilePath(photo.path),
      );
      if (mask == null) return null;

      final result = await compute(
        _applyMask,
        _MaskJob(
          await photo.readAsBytes(),
          mask.width,
          mask.height,
          Float32List.fromList(mask.confidences),
        ),
      );
      if (result == null) return null;
      return _toUiImage(result.rgba, result.width, result.height);
    } catch (e) {
      debugPrint('Segmentation failed: $e');
      return null;
    }
  }

  Future<ui.Image> _toUiImage(Uint8List rgba, int w, int h) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(rgba);
    final desc = ui.ImageDescriptor.raw(
      buffer,
      width: w,
      height: h,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await desc.instantiateCodec();
    final frame = await codec.getNextFrame();
    codec.dispose();
    desc.dispose();
    buffer.dispose();
    return frame.image;
  }
}

class _MaskJob {
  _MaskJob(this.jpeg, this.maskW, this.maskH, this.conf);
  final Uint8List jpeg;
  final int maskW, maskH;
  final Float32List conf;
}

class _MaskResult {
  _MaskResult(this.rgba, this.width, this.height);
  final Uint8List rgba;
  final int width, height;
}

/// Runs in a background isolate: decode photo, upscale mask (bilinear),
/// turn confidence into a soft alpha edge, return premultiplied RGBA.
_MaskResult? _applyMask(_MaskJob job) {
  var photo = img.decodeImage(job.jpeg);
  if (photo == null) return null;
  // ML Kit's fromFilePath honours EXIF rotation, so do the same here.
  photo = img.bakeOrientation(photo);
  final longSide = photo.width > photo.height ? photo.width : photo.height;
  if (longSide > SegmentationService._maxSide) {
    photo = photo.width >= photo.height
        ? img.copyResize(photo, width: SegmentationService._maxSide)
        : img.copyResize(photo, height: SegmentationService._maxSide);
  }
  final w = photo.width, h = photo.height;
  final mw = job.maskW, mh = job.maskH, conf = job.conf;
  final out = Uint8List(w * h * 4);

  double sample(double x, double y) {
    // Bilinear sample of the mask at mask-space coords.
    final x0 = x.floor().clamp(0, mw - 1), y0 = y.floor().clamp(0, mh - 1);
    final x1 = (x0 + 1).clamp(0, mw - 1), y1 = (y0 + 1).clamp(0, mh - 1);
    final fx = (x - x0).clamp(0.0, 1.0), fy = (y - y0).clamp(0.0, 1.0);
    final a = conf[y0 * mw + x0], b = conf[y0 * mw + x1];
    final c = conf[y1 * mw + x0], d = conf[y1 * mw + x1];
    return (a + (b - a) * fx) + ((c + (d - c) * fx) - (a + (b - a) * fx)) * fy;
  }

  final sx = mw / w, sy = mh / h;
  var i = 0;
  for (var y = 0; y < h; y++) {
    final my = (y + 0.5) * sy - 0.5;
    for (var x = 0; x < w; x++) {
      final p = photo.getPixel(x, y);
      // Smoothstep 0.35..0.75 gives a soft, clean edge without halo.
      var t = ((sample((x + 0.5) * sx - 0.5, my) - 0.35) / 0.4).clamp(0.0, 1.0);
      t = t * t * (3 - 2 * t);
      // Flutter treats raw RGBA as PREMULTIPLIED alpha: colour must be
      // scaled by alpha, otherwise the "removed" background is added on top.
      out[i++] = (p.r * t).round();
      out[i++] = (p.g * t).round();
      out[i++] = (p.b * t).round();
      out[i++] = (t * 255).round();
    }
  }
  return _MaskResult(out, w, h);
}
