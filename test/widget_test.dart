import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:merge_ai/services/settings.dart';
import 'package:merge_ai/templates/templates.dart';

void main() {
  for (final longText in [false, true]) {
    testWidgets(
      'every template renders (long text: $longText) at canvas size without errors',
      (tester) async {
        if (longText) {
          BoothSettings.instance
            ..eventName = 'INTERNATIONAL DEVELOPER SUMMIT KOCHI 2026'
            ..hashtag = '#InternationalDevSummit2026';
        }
        for (final t in kTemplates) {
          await tester.pumpWidget(
            MaterialApp(
              home: FittedBox(
                child: TemplateCanvas(
                  template: t,
                  photo: const ColoredBox(color: Colors.grey),
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull, reason: t.name);
        }
      },
    );
  }
}
