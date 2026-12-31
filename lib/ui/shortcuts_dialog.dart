import 'package:flutter/material.dart';

import '../settings/app_preferences.dart';

Future<void> showShortcutsDialog(BuildContext context) {
  final prefs = AppPreferencesController.instance;
  final en = prefs.isEnglish;
  final palette = TobiSurfaceColors.of(prefs.isLightMode);
  final accent = palette.resolveAccent(const Color(0xFF38BDF8));

  final rows = [
    ('Ctrl + K', en ? 'Open Command Palette' : 'فتح لوحة الأوامر السريعة'),
    ('Ctrl + Shift + T', en ? 'Open Super Tools Hub' : 'فتح منصة الأدوات المتقدمة'),
    ('Ctrl + Shift + P', en ? 'Open Prompt Library' : 'فتح مكتبة القوالب'),
    ('/', en ? 'Slash Commands inside Chat' : 'أوامر السلاش السريعة داخل الشات'),
    ('Enter', en ? 'Send message' : 'إرسال الرسالة'),
    ('Esc', en ? 'Close active dialog or sheet' : 'إغلاق النافذة الحالية'),
  ];

  return showDialog<void>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: palette.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            Icon(Icons.keyboard_rounded, color: accent),
            const SizedBox(width: 8),
            Text(
              en ? 'Keyboard Shortcuts' : 'اختصارات لوحة المفاتيح',
              style: TextStyle(color: palette.textPrimary, fontSize: 17, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(r.$2, style: TextStyle(color: palette.textPrimary, fontSize: 13)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: palette.surfaceHigh,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: palette.hairline),
                        ),
                        child: Text(
                          r.$1,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(color: accent, fontSize: 11.5, fontWeight: FontWeight.w800, fontFamily: 'monospace'),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(en ? 'Done' : 'حسناً')),
        ],
      ),
    ),
  );
}
