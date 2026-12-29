import 'package:flutter_test/flutter_test.dart';
import 'package:merge_ai/services/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'staff PIN is stored only as a salted hash and checked correctly',
    () async {
      SharedPreferences.setMockInitialValues({});
      final s = BoothSettings.instance;
      await s.load();
      expect(s.hasStaffPin, isFalse);
      expect(s.checkStaffPin('1234'), isFalse, reason: 'no PIN set yet');

      await s.setStaffPin('2027');
      expect(s.hasStaffPin, isTrue);
      expect(s.checkStaffPin('2027'), isTrue);
      expect(s.checkStaffPin('2026'), isFalse);

      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getKeys().map((k) => '${prefs.get(k)}').join(' ');
      expect(
        stored.contains('2027'),
        isFalse,
        reason: 'PIN never stored in clear',
      );

      // Survives a restart (reload from storage).
      await s.load();
      expect(s.checkStaffPin('2027'), isTrue);
    },
  );

  test(
    'built-in keys from secrets.json: used, overridable, never stored',
    () async {
      final original = BoothSettings.builtIn;
      addTearDown(() => BoothSettings.builtIn = original);
      BoothSettings.builtIn = {
        'geminiKey': 'built-gemini',
        'cfAccountId': 'built-acc',
        'cfToken': 'built-token',
        'aiProvider': 'cloudflare',
      };
      SharedPreferences.setMockInitialValues({});
      final s = BoothSettings.instance;
      await s.load();
      expect(s.geminiKey, 'built-gemini');
      expect(s.cfToken, 'built-token');
      expect(s.aiProvider, 'cloudflare');
      expect(s.isBuiltIn('geminiKey', s.geminiKey), isTrue);

      // Saving other settings must not copy built-in keys into storage.
      await s.update((s) => s.countdownSeconds = 3);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('geminiKey'), '');
      expect(prefs.getString('cfToken'), '');

      // A key typed on the staff screen overrides the built-in one.
      await s.update((s) => s.geminiKey = 'staff-gemini');
      await s.load();
      expect(s.geminiKey, 'staff-gemini');
      expect(s.cfToken, 'built-token');
    },
  );
}
