import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/settings.dart';
import 'settings_screen.dart';

/// Opens the staff screen. A PIN is optional: only asked if staff have set
/// one (staff screen > App > Set staff PIN). After 3 wrong attempts the gate
/// locks for a minute (rising after).
class StaffGate {
  static int _failures = 0;
  static DateTime _lockedUntil = DateTime(2000);

  static Future<void> open(BuildContext context) async {
    final ok = !BoothSettings.instance.hasStaffPin || await _enterPin(context);
    if (ok && context.mounted) {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const SettingsScreen()));
    }
  }

  /// "Set / change staff PIN" from inside the staff screen.
  static Future<void> change(BuildContext context) async {
    final done = await _createPin(context, 'New staff PIN');
    if (done && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Staff PIN saved')));
    }
  }

  static Future<bool> _enterPin(BuildContext context) async {
    final wait = _lockedUntil.difference(DateTime.now());
    if (!wait.isNegative) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Too many wrong PINs. Try again in ${wait.inSeconds + 1} s.',
          ),
        ),
      );
      return false;
    }
    final pin = await _ask(context, 'Staff PIN', 'Enter the staff PIN');
    if (pin == null) return false;
    if (BoothSettings.instance.checkStaffPin(pin)) {
      _failures = 0;
      return true;
    }
    _failures++;
    if (_failures % 3 == 0) {
      _lockedUntil = DateTime.now().add(Duration(minutes: _failures ~/ 3));
    }
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Wrong PIN')));
    }
    return false;
  }

  static Future<bool> _createPin(BuildContext context, String title) async {
    final pin = await _ask(context, title, '4–8 digits', create: true);
    if (pin == null) return false;
    if (!context.mounted) return false;
    final again = await _ask(context, 'Repeat the PIN', 'Enter it again');
    if (again != pin) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PINs did not match. Not saved.')),
        );
      }
      return false;
    }
    await BoothSettings.instance.setStaffPin(pin);
    return true;
  }

  static Future<String?> _ask(
    BuildContext context,
    String title,
    String hint, {
    bool create = false,
  }) {
    final c = TextEditingController();
    String? error;
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(title),
          content: TextField(
            controller: c,
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(8),
            ],
            decoration: InputDecoration(hintText: hint, errorText: error),
            style: const TextStyle(fontSize: 28, letterSpacing: 8),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final v = c.text.trim();
                if (create && v.length < 4) {
                  setState(() => error = 'At least 4 digits');
                  return;
                }
                Navigator.pop(ctx, v);
              },
              child: const Text('OK'),
            ),
          ],
        ),
      ),
    );
  }
}
