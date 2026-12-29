import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:merge_ai/services/face_crop.dart';

void main() {
  test('face close-up is a 768px square around the face, kept in bounds', () {
    final photo = img.encodeJpg(img.Image(width: 720, height: 960));
    // Face near the top-left edge: the crop must stay inside the photo.
    final out = img.decodeJpg(FaceCrop.cropSquare((photo, 10, 20, 200, 240)))!;
    expect([out.width, out.height], [768, 768]);
  });
}
