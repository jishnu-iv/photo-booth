import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:merge_ai/screens/home_screen.dart';
import 'package:merge_ai/services/settings.dart';
import 'package:merge_ai/styles/ai_styles.dart';

void main() {
  // Portrait kiosk at the 720 dp design width (phone and 9:16 TV heights).
  for (final height in [1560.0, 1280.0]) {
    testWidgets(
      'style picker lays out at 720x$height and Start needs a style',
      (tester) async {
        tester.view.physicalSize = Size(720, height);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        BoothSettings.instance
          ..geminiKey = 'g-test'
          ..eventName = 'INTERNATIONAL DEVELOPER SUMMIT KOCHI 2026';

        await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);
        expect(find.text('TAP A STYLE TO BEGIN'), findsOneWidget);

        // Pick the first style -> Start button appears.
        await tester.tap(find.text(kAiStyles.first.name.toUpperCase()));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('START'), findsOneWidget);

        // Every category tab shows its styles without layout errors.
        for (final c in StyleCategory.values.where(
          (c) => c != StyleCategory.special,
        )) {
          final tab = find.text(c.label.toUpperCase());
          await tester.ensureVisible(tab);
          await tester.pump();
          await tester.tap(tab);
          await tester.pump(const Duration(milliseconds: 300));
          expect(tester.takeException(), isNull, reason: c.label);
        }
      },
    );
  }
}
