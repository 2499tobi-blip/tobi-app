import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../platform/file_saver.dart';
import '../settings/app_preferences.dart';

Future<void> showCvBuilderSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _CvBuilderSheet(),
  );
}

class _CvBuilderSheet extends StatefulWidget {
  const _CvBuilderSheet();

  @override
  State<_CvBuilderSheet> createState() => _CvBuilderSheetState();
}

class _CvBuilderSheetState extends State<_CvBuilderSheet> {
  final _nameCtrl = TextEditingController();
  final _roleCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  final _summaryCtrl = TextEditingController();
  final _expCtrl = TextEditingController();
  final _eduCtrl = TextEditingController();
  final _skillsCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _roleCtrl.dispose();
    _contactCtrl.dispose();
    _summaryCtrl.dispose();
    _expCtrl.dispose();
    _eduCtrl.dispose();
    _skillsCtrl.dispose();
    super.dispose();
  }

  int get _atsScore {
    var score = 0;
    if (_nameCtrl.text.trim().length >= 3) score += 15;
    if (_roleCtrl.text.trim().length >= 3) score += 15;
    if (_contactCtrl.text.contains('@') || _contactCtrl.text.trim().length >= 8) score += 15;
    if (_summaryCtrl.text.trim().length >= 30) score += 15;
    if (_expCtrl.text.trim().length >= 25) score += 20;
    if (_eduCtrl.text.trim().length >= 10) score += 10;
    if (_skillsCtrl.text.split(RegExp(r'[,،]')).where((s) => s.trim().isNotEmpty).length >= 3) score += 10;
    return score;
  }

  Future<void> _exportHtml() async {
    final esc = const HtmlEscape();
    final en = AppPreferencesController.instance.isEnglish;
    final skills = _skillsCtrl.text
        .split(RegExp(r'[,،]'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .map((s) => '<span style="display:inline-block;padding:4px 10px;border-radius:99px;background:#e0f2fe;color:#0369a1;margin:3px;font-size:12px">${esc.convert(s)}</span>')
        .join();
    final html = '''<!doctype html>
<html dir="${en ? 'ltr' : 'rtl'}"><head><meta charset="utf-8"><title>${esc.convert(_nameCtrl.text)}</title></head>
<body style="font-family:system-ui,sans-serif;max-width:780px;margin:32px auto;padding:32px;border:1px solid #cbd5e1;border-radius:12px;color:#0f172a;line-height:1.65">
<h1 style="margin:0;color:#0f172a">${esc.convert(_nameCtrl.text)}</h1>
<h3 style="margin:4px 0 8px;color:#0284c7">${esc.convert(_roleCtrl.text)}</h3>
<p style="margin:0 0 18px;color:#475569;font-size:13px">${esc.convert(_contactCtrl.text)}</p>
<hr style="border:none;border-top:2px solid #0284c7;margin:14px 0"/>
<h4>${en ? 'Professional Summary' : 'الملخص المهني'}</h4><p>${esc.convert(_summaryCtrl.text).replaceAll('\n', '<br>')}</p>
<h4>${en ? 'Experience' : 'الخبرات العملية'}</h4><p>${esc.convert(_expCtrl.text).replaceAll('\n', '<br>')}</p>
<h4>${en ? 'Education' : 'التعليم والمؤهلات'}</h4><p>${esc.convert(_eduCtrl.text).replaceAll('\n', '<br>')}</p>
<h4>${en ? 'Key Skills' : 'المهارات'}</h4><div>$skills</div>
</body></html>''';
    await saveBinaryFile(
      fileName: 'tobi_cv_ats.html',
      bytes: Uint8List.fromList(utf8.encode(html)),
      mimeType: 'text/html',
    );
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final accent = palette.resolveAccent(const Color(0xFF0EA5E9));
    final ats = _atsScore;
    final atsColor = ats >= 80 ? const Color(0xFF10B981) : (ats >= 50 ? const Color(0xFFF59E0B) : const Color(0xFFF43F5E));

    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: DraggableScrollableSheet(
        initialChildSize: 0.88,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, scrollCtrl) => Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: palette.hairline),
          ),
          child: SingleChildScrollView(
            controller: scrollCtrl,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: Container(width: 42, height: 4, decoration: BoxDecoration(color: palette.hairline, borderRadius: BorderRadius.circular(99)))),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.badge_rounded, color: accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        en ? 'Smart ATS CV Builder' : 'مصمم السيرة الذاتية (ATS)',
                        style: TextStyle(color: palette.textPrimary, fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                    ),
                    Chip(
                      label: Text('ATS $ats%', style: TextStyle(color: atsColor, fontWeight: FontWeight.w800, fontSize: 11.5)),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(value: ats / 100, minHeight: 6, color: atsColor, backgroundColor: palette.chipFill),
                ),
                const SizedBox(height: 12),
                TextField(controller: _nameCtrl, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: en ? 'Full Name' : 'الاسم الكامل', isDense: true)),
                const SizedBox(height: 8),
                TextField(controller: _roleCtrl, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: en ? 'Target Job Title' : 'المسمى الوظيفي المستهدف', isDense: true)),
                const SizedBox(height: 8),
                TextField(controller: _contactCtrl, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: en ? 'Email • Phone • City' : 'البريد • الهاتف • المدينة', isDense: true)),
                const SizedBox(height: 8),
                TextField(controller: _summaryCtrl, maxLines: 2, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: en ? 'Professional Summary' : 'الملخص المهني', isDense: true)),
                const SizedBox(height: 8),
                TextField(controller: _expCtrl, maxLines: 3, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: en ? 'Experience & Achievements' : 'الخبرات والإنجازات', isDense: true)),
                const SizedBox(height: 8),
                TextField(controller: _eduCtrl, maxLines: 2, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: en ? 'Education' : 'التعليم والمؤهلات', isDense: true)),
                const SizedBox(height: 8),
                TextField(controller: _skillsCtrl, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: en ? 'Skills (comma separated)' : 'المهارات (مفصولة بفاصلة)', isDense: true)),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _exportHtml,
                  style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white),
                  icon: const Icon(Icons.download_rounded),
                  label: Text(en ? 'Export Printable CV (HTML/PDF)' : 'تصدير السيرة الذاتية للطباعة (HTML/PDF)'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
