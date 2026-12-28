import 'package:flutter_test/flutter_test.dart';
import 'package:merge_ai/styles/ai_styles.dart';
import 'package:merge_ai/styles/style_refs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every style has a bundled sample picture for its card', () async {
    await StyleRefs.instance.init();
    for (final s in kAiStyles) {
      expect(StyleRefs.instance.hasPreview(s.id), isTrue, reason: s.id);
      expect(StyleRefs.instance.imageFor(s), isNotNull, reason: s.id);
    }
  });

  test(
    'samples are display-only: never sent to the AI as a template',
    () async {
      await StyleRefs.instance.init();
      final viking = kAiStyles.firstWhere((s) => s.id == 'viking');
      expect(StyleRefs.instance.has('viking'), isFalse);
      expect(await StyleRefs.instance.bytesFor(viking), isNull);
    },
  );
}
