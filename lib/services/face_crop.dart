import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Rect;
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

/// Result of looking for faces in the guest photo.
class FaceResult {
  const FaceResult(this.faces, this.closeUp, {this.box});

  /// Number of faces found; -1 = detection not available (unknown).
  final int faces;

  /// Close-up of the single main face, or null (no face / group photo).
  final Uint8List? closeUp;

  /// Largest face's box, normalised to 0..1 of the photo (null = unknown).
  /// Used to crop the photo around the face.
  final Rect? box;

  static const unknown = FaceResult(-1, null);
}

/// Finds the visitor's face on the device (ML Kit, offline).
///
/// * No face at all: the booth asks the guest to step in front of the camera
///   instead of letting the AI invent a person.
/// * One main face: a sharp square close-up, the identity reference for the
///   face-match pass.
/// * Group photo: no close-up (nobody gets someone else's face).
class FaceCrop {
  static FaceDetector? _detector;

  static Future<FaceResult> detect(Uint8List uprightJpeg) async {
    if (!Platform.isAndroid && !Platform.isIOS) return FaceResult.unknown;
    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}/face_${DateTime.now().microsecondsSinceEpoch}.jpg',
    );
    try {
      await file.writeAsBytes(uprightJpeg);
      // Small minimum size: a guest 1.5–2 m from a wide TV camera has a
      // small face in the frame.
      _detector ??= FaceDetector(
        options: FaceDetectorOptions(
          performanceMode: FaceDetectorMode.accurate,
          minFaceSize: 0.04,
        ),
      );
      final faces = await _detector!.processImage(
        InputImage.fromFilePath(file.path),
      );
      if (faces.isEmpty) return const FaceResult(0, null);
      faces.sort(
        (a, b) => (b.boundingBox.width * b.boundingBox.height).compareTo(
          a.boundingBox.width * a.boundingBox.height,
        ),
      );
      final info = img
          .findDecoderForData(uprightJpeg)
          ?.startDecode(uprightJpeg);
      final bb = faces.first.boundingBox;
      final box = info == null
          ? null
          : Rect.fromLTRB(
              bb.left / info.width,
              bb.top / info.height,
              bb.right / info.width,
              bb.bottom / info.height,
            );
      // A second clearly visible face = group photo.
      if (faces.length > 1 &&
          faces[1].boundingBox.width > faces[0].boundingBox.width * 0.45) {
        return FaceResult(faces.length, null, box: box);
      }
      final b = faces.first.boundingBox;
      final crop = await compute(cropSquare, (
        uprightJpeg,
        b.left,
        b.top,
        b.width,
        b.height,
      ));
      return FaceResult(faces.length, crop, box: box);
    } catch (e) {
      debugPrint('Face detection failed: $e');
      return FaceResult.unknown; // never block the booth on a detector error
    } finally {
      if (file.existsSync()) file.deleteSync();
    }
  }

  /// Square around the face box, enlarged to include hair, ears and beard,
  /// resized to 768 px.
  @visibleForTesting
  static Uint8List cropSquare((Uint8List, double, double, double, double) job) {
    final (jpeg, left, top, w, h) = job;
    final im = img.decodeImage(jpeg)!;
    final side = (w > h ? w : h) * 1.8;
    final cx = left + w / 2, cy = top + h / 2 - h * 0.05;
    var x = (cx - side / 2).round(), y = (cy - side / 2).round();
    var s = side.round();
    s = s.clamp(16, im.width < im.height ? im.width : im.height);
    x = x.clamp(0, im.width - s);
    y = y.clamp(0, im.height - s);
    final crop = img.copyResize(
      img.copyCrop(im, x: x, y: y, width: s, height: s),
      width: 768,
      height: 768,
      interpolation: img.Interpolation.cubic,
    );
    return img.encodeJpg(crop, quality: 92);
  }
}
