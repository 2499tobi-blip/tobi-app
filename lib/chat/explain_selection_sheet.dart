import 'package:flutter/material.dart';

import '../settings/app_preferences.dart';

Future<void> showExplainSelectionSheet(
  BuildContext context, {
  required String selectedText,
  required ValueChanged<String> onAskInChat,
  Future<void> Function(String text)? onSpeak,
}) {
  final prefs = AppPreferencesController.instance;
  final en = prefs.isEnglish;
  final palette = TobiSurfaceColors.of(prefs.isLightMode);
  final accent = palette.resolveAccent(const Color(0xFF38BDF8));

  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: Container(
        margin: const EdgeInsets.all(14),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: accent.withValues(alpha: 0.45)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.menu_book_rounded, color: accent),
                const SizedBox(width: 8),
                Text(
                  en ? 'Quick Dictionary & Explain' : 'القاموس والشرح السريع',
                  style: TextStyle(color: palette.textPrimary, fontWeight: FontWeight.w800, fontSize: 15.5),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: palette.surfaceHigh,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.hairline),
              ),
              child: Text(
                selectedText.length > 180 ? '${selectedText.substring(0, 180)}...' : selectedText,
                style: TextStyle(color: palette.textPrimary, fontSize: 12.5, height: 1.45),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    onAskInChat(en
                        ? 'Explain this clearly with a simple example: "$selectedText"'
                        : 'اشرح لي هذا النص أو المصطلح بوضوح مع مثال بسيط: «$selectedText»');
                  },
                  icon: const Icon(Icons.lightbulb_rounded, size: 16),
                  label: Text(en ? 'Explain' : 'اشرحه'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    onAskInChat(en
                        ? 'Translate accurately between Arabic and English: "$selectedText"'
                        : 'ترجم هذا النص بدقة بين العربية والإنجليزية: «$selectedText»');
                  },
                  icon: const Icon(Icons.translate_rounded, size: 16),
                  label: Text(en ? 'Translate' : 'ترجمة'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    onAskInChat(en
                        ? 'Give 3 practical examples using: "$selectedText"'
                        : 'أعطني 3 أمثلة عملية واضحة على: «$selectedText»');
                  },
                  icon: const Icon(Icons.format_list_bulleted_rounded, size: 16),
                  label: Text(en ? 'Examples' : 'أمثلة'),
                ),
                if (onSpeak != null)
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      onSpeak(selectedText);
                    },
                    icon: const Icon(Icons.volume_up_rounded, size: 16),
                    label: Text(en ? 'Pronounce' : 'نطق'),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
