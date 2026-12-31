import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../platform/file_saver.dart';
import '../settings/app_preferences.dart';

Future<void> showLiveCanvasSheet(
  BuildContext context, {
  required String initialContent,
  String title = '',
  Future<String?> Function(String instruction, String currentText)? onRefineWithAi,
  Future<void> Function(String title, String content)? onExportPdf,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => LiveCanvasSheet(
      initialContent: initialContent,
      title: title,
      onRefineWithAi: onRefineWithAi,
      onExportPdf: onExportPdf,
    ),
  );
}

class LiveCanvasSheet extends StatefulWidget {
  const LiveCanvasSheet({
    super.key,
    required this.initialContent,
    this.title = '',
    this.onRefineWithAi,
    this.onExportPdf,
  });

  final String initialContent;
  final String title;
  final Future<String?> Function(String instruction, String currentText)?
      onRefineWithAi;
  final Future<void> Function(String title, String content)? onExportPdf;

  @override
  State<LiveCanvasSheet> createState() => _LiveCanvasSheetState();
}

class _LiveCanvasSheetState extends State<LiveCanvasSheet> {
  late final TextEditingController _editor;
  late final TextEditingController _titleCtrl;
  bool _refining = false;
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    _editor = TextEditingController(text: widget.initialContent);
    _titleCtrl = TextEditingController(
      text: widget.title.isNotEmpty ? widget.title : 'Tobi Canvas',
    );
  }

  @override
  void dispose() {
    _editor.dispose();
    _titleCtrl.dispose();
    super.dispose();
  }

  Future<void> _refine(String instruction) async {
    final fn = widget.onRefineWithAi;
    if (fn == null || _refining) return;
    setState(() => _refining = true);
    try {
      final result = await fn(instruction, _editor.text);
      if (result != null && result.trim().isNotEmpty && mounted) {
        setState(() => _editor.text = result.trim());
      }
    } finally {
      if (mounted) setState(() => _refining = false);
    }
  }

  Future<void> _exportHtml() async {
    final title = _titleCtrl.text.trim().isEmpty ? 'tobi_canvas' : _titleCtrl.text.trim();
    final escapedBody = const HtmlEscape()
        .convert(_editor.text)
        .replaceAll('\n', '<br>');
    final html = '''<!DOCTYPE html>
<html lang="ar" dir="${AppPreferencesController.instance.isEnglish ? 'ltr' : 'rtl'}">
<head><meta charset="utf-8"><title>${const HtmlEscape().convert(title)}</title>
<style>body{font-family:system-ui,sans-serif;max-width:820px;margin:40px auto;padding:0 24px;line-height:1.8;color:#0f172a;}</style>
</head><body><h1>${const HtmlEscape().convert(title)}</h1><div>$escapedBody</div></body></html>''';
    await saveBinaryFile(
      fileName: 'tobi_canvas.html',
      bytes: Uint8List.fromList(utf8.encode(html)),
      mimeType: 'text/html',
    );
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final accent = palette.resolveAccent(const Color(0xFF38BDF8));
    final wordCount = _editor.text
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length;

    final refineActions = [
      (
        en ? 'Shorter' : 'اختصار',
        en
            ? 'Make this text clearer and 40% shorter without losing key facts.'
            : 'اختصر هذا النص واجعله أوضح وأقوى مع الحفاظ على المعنى الأساسي.',
        Icons.compress_rounded,
      ),
      (
        en ? 'Formal' : 'أسلوب رسمي',
        en
            ? 'Rewrite this in a polished, executive formal tone.'
            : 'أعد صياغة هذا النص بأسلوب رسمي واحترافي رفيع.',
        Icons.business_center_rounded,
      ),
      (
        en ? 'Fix Grammar' : 'تصحيح لغوي',
        en
            ? 'Proofread spelling and grammar while keeping original meaning.'
            : 'صحّح الأخطاء الإملائية والنحوية وحسّن علامات الترقيم.',
        Icons.spellcheck_rounded,
      ),
      (
        en ? 'To Arabic' : 'ترجمة لإنجليزي',
        en
            ? 'Translate this accurately into fluent Modern Standard Arabic.'
            : 'ترجم هذا النص بدقة واحترافية إلى اللغة الإنجليزية.',
        Icons.translate_rounded,
      ),
    ];

    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: Container(
        height: MediaQuery.sizeOf(context).height * 0.90,
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(top: BorderSide(color: palette.hairline)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4.5,
                decoration: BoxDecoration(
                  color: palette.textMuted.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0EA5E9), Color(0xFF6366F1)],
                    ),
                  ),
                  child: const Icon(Icons.draw_rounded,
                      color: Colors.white, size: 19),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _titleCtrl,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                    decoration: const InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      fillColor: Colors.transparent,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: palette.chipFill,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    en ? '$wordCount words' : '$wordCount كلمة',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: palette.textMuted,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: palette.textMuted),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (widget.onRefineWithAi != null)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final r in refineActions)
                    ActionChip(
                      avatar: Icon(r.$3, size: 15, color: accent),
                      label: Text(r.$1,
                          style: TextStyle(
                              fontSize: 11.8, color: palette.textPrimary)),
                      backgroundColor: palette.chipFill,
                      side: BorderSide(color: palette.hairline),
                      onPressed: _refining ? null : () => _refine(r.$2),
                    ),
                ],
              ),
            if (_refining)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: LinearProgressIndicator(minHeight: 2.5),
              ),
            const SizedBox(height: 10),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: palette.surfaceHigh,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: palette.hairline),
                ),
                child: TextField(
                  controller: _editor,
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 14.5,
                    height: 1.75,
                  ),
                  decoration: InputDecoration(
                    hintText: en
                        ? 'Edit or refine your content live here...'
                        : 'عدّل أو حسّن النص أو الكود هنا مباشرة...',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    fillColor: Colors.transparent,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: _editor.text));
                    if (mounted) {
                      setState(() => _copied = true);
                      Future.delayed(const Duration(seconds: 2), () {
                        if (mounted) setState(() => _copied = false);
                      });
                    }
                  },
                  icon: Icon(_copied ? Icons.check_rounded : Icons.copy_rounded,
                      size: 17),
                  label: Text(_copied
                      ? (en ? 'Copied!' : 'تم النسخ!')
                      : (en ? 'Copy' : 'نسخ')),
                ),
                OutlinedButton.icon(
                  onPressed: _exportHtml,
                  icon: const Icon(Icons.code_rounded, size: 17),
                  label: Text(en ? 'Export HTML' : 'تصدير HTML'),
                ),
                if (widget.onExportPdf != null)
                  FilledButton.icon(
                    onPressed: () =>
                        widget.onExportPdf!(_titleCtrl.text.trim(), _editor.text),
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 17),
                    label: Text(en ? 'Export PDF' : 'تصدير PDF'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
