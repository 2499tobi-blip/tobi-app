import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../settings/app_preferences.dart';

class AppLockController {
  AppLockController._();
  static const _pinHashKey = 'tobi.app.pin.hash.v1';

  static String _hashPin(String pin) {
    // Salted iterative mixing (FNV-1a style) — no plaintext PIN stored on device.
    var h = 2166136261;
    final salted = 'tobi_lock_v1::$pin::guard';
    for (var round = 0; round < 64; round++) {
      for (final unit in salted.codeUnits) {
        h ^= unit + round;
        h = (h * 16777619) & 0xFFFFFFFF;
      }
    }
    return h.toRadixString(16).padLeft(8, '0');
  }

  static Future<bool> hasPin() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getString(_pinHashKey) ?? '').isNotEmpty;
  }

  static Future<void> setPin(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pinHashKey, _hashPin(pin));
  }

  static Future<void> clearPin() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_pinHashKey);
  }

  static Future<bool> verifyPin(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_pinHashKey) ?? '';
    return saved.isNotEmpty && saved == _hashPin(pin);
  }
}

Future<void> showManageAppLockDialog(BuildContext context) async {
  final hasExisting = await AppLockController.hasPin();
  if (!context.mounted) return;
  final prefs = AppPreferencesController.instance;
  final en = prefs.isEnglish;
  final ctrl = TextEditingController();

  await showDialog<void>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.lock_rounded, color: Color(0xFF14B8A6)),
            const SizedBox(width: 8),
            Text(en ? 'PIN App Lock' : 'قفل التطبيق برمز PIN'),
          ],
        ),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          maxLength: 6,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: hasExisting
                ? (en ? 'Enter new PIN (4–6 digits) or leave blank to lock' : 'أدخل رمزاً جديداً (4–6 أرقام)')
                : (en ? 'Choose a 4–6 digit PIN' : 'اختر رمزاً من 4 إلى 6 أرقام'),
          ),
        ),
        actions: [
          if (hasExisting)
            TextButton(
              onPressed: () async {
                await AppLockController.clearPin();
                if (ctx.mounted) Navigator.pop(ctx);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(en ? 'PIN lock disabled.' : 'تم إلغاء قفل التطبيق.')),
                  );
                }
              },
              child: Text(en ? 'Remove PIN' : 'إلغاء القفل', style: const TextStyle(color: Color(0xFFF43F5E))),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(en ? 'Cancel' : 'إلغاء')),
          FilledButton(
            onPressed: () async {
              final pin = ctrl.text.trim();
              if (pin.length < 4) return;
              await AppLockController.setPin(pin);
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(en ? 'PIN saved securely!' : 'تم تفعيل وحفظ رمز القفل بنجاح!')),
                );
              }
            },
            child: Text(en ? 'Save PIN' : 'حفظ الرمز'),
          ),
        ],
      ),
    ),
  );
  ctrl.dispose();
}

Future<void> showPinLockOverlay(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _PinUnlockDialog(),
  );
}

class _PinUnlockDialog extends StatefulWidget {
  const _PinUnlockDialog();

  @override
  State<_PinUnlockDialog> createState() => _PinUnlockDialogState();
}

class _PinUnlockDialogState extends State<_PinUnlockDialog> {
  final _ctrl = TextEditingController();
  bool _wrong = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final ok = await AppLockController.verifyPin(_ctrl.text.trim());
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _wrong = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final en = AppPreferencesController.instance.isEnglish;
    return PopScope(
      canPop: false,
      child: AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.lock_rounded, color: Color(0xFF14B8A6)),
            const SizedBox(width: 8),
            Text(en ? 'Tobi is Locked' : 'تطبيق توبي مقفل'),
          ],
        ),
        content: TextField(
          controller: _ctrl,
          obscureText: true,
          autofocus: true,
          keyboardType: TextInputType.number,
          onSubmitted: (_) => _check(),
          decoration: InputDecoration(
            labelText: en ? 'Enter PIN' : 'أدخل رمز المرور',
            errorText: _wrong ? (en ? 'Incorrect PIN' : 'الرمز غير صحيح') : null,
          ),
        ),
        actions: [
          FilledButton(onPressed: _check, child: Text(en ? 'Unlock' : 'فتح القفل')),
        ],
      ),
    );
  }
}
