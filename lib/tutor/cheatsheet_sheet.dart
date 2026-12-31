import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../features/super_tools_api.dart';
import '../platform/file_saver.dart';
import '../settings/app_preferences.dart';

Future<void> showCheatSheetDialog(
  BuildContext context, {
  String initialTopic = '',
  String lessonContext = '',
  String ragDocId = '',
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _CheatSheetSheet(
      initialTopic: initialTopic,
      lessonContext: lessonContext,
      ragDocId: ragDocId,
    ),
  );
}

class _CheatSheetSheet extends StatefulWidget {
  const _CheatSheetSheet({
    required this.initialTopic,
    required this.lessonContext,
    required this.ragDocId,
  });

  final String initialTopic;
  final String lessonContext;
  final String ragDocId;

  @override
  State<_CheatSheetSheet> createState() => _CheatSheetSheetState();
}

class _CheatSheetSheetState extends State<_CheatSheetSheet> {
  late final TextEditingController _topicCtrl = TextEditingController(text: widget.initialTopic);
  bool _loading = false;
  String _title = '';
  List<Map<String, dynamic>> _sections = [];

  @override
  void dispose() {
    _topicCtrl.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final topic = _topicCtrl.text.trim();
    if (topic.isEmpty || _loading) return;
    setState(() => _loading = true);
    final res = await SuperToolsApi.instance.generateCheatSheet(
      topic: topic,
      lessonContext: widget.lessonContext,
      ragDocId: widget.ragDocId,
      isEnglish: AppPreferencesController.instance.isEnglish,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _title = '${res?['title'] ?? topic}';
      _sections = (res?['sections'] as List? ?? const []).whereType<Map<String, dynamic>>().toList();
    });
  }

  Future<void> _exportHtml() async {
    final esc = const HtmlEscape();
    final en = AppPreferencesController.instance.isEnglish;
    final cards = _sections.map((s) {
      final f = '${s['key_formula'] ?? ''}';
      final bullets = (s['bullets'] as List? ?? const []).map((b) => '<li>${esc.convert('$b')}</li>').join();
      return '<div style="border:1px solid #cbd5e1;border-radius:10px;padding:14px;break-inside:avoid">'
          '<h3 style="margin:0 0 6px;color:#0f766e">${esc.convert('${s['heading'] ?? ''}')}</h3>'
          '${f.isNotEmpty ? '<div style="background:#f1f5f9;padding:6px 10px;border-radius:6px;margin-bottom:6px;font-family:monospace">${esc.convert(f)}</div>' : ''}'
          '<ul style="margin:0;padding-inline-start:18px;font-size:13px;line-height:1.6">$bullets</ul></div>';
    }).join();
    final html = '<!doctype html><html dir="${en ? 'ltr' : 'rtl'}"><head><meta charset="utf-8"><title>${esc.convert(_title)}</title></head>'
        '<body style="font-family:system-ui,sans-serif;max-width:960px;margin:20px auto;padding:0 16px">'
        '<h1 style="border-bottom:2px solid #0f766e;padding-bottom:6px">${esc.convert(_title)}</h1>'
        '<div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(280px,1fr));gap:12px">$cards</div></body></html>';
    await saveBinaryFile(
      fileName: 'tobi_cheatsheet_A4.html',
      bytes: Uint8List.fromList(utf8.encode(html)),
      mimeType: 'text/html',
    );
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final accent = palette.resolveAccent(const Color(0xFF14B8A6));

    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: DraggableScrollableSheet(
        initialChildSize: 0.82,
        minChildSize: 0.45,
        maxChildSize: 0.94,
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
                    Icon(Icons.article_rounded, color: accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        en ? 'A4 Cheat Sheet Builder' : 'مولّد ورقة المراجعة (A4)',
                        style: TextStyle(color: palette.textPrimary, fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (_sections.isNotEmpty)
                      FilledButton.tonalIcon(
                        onPressed: _exportHtml,
                        icon: const Icon(Icons.print_rounded, size: 16),
                        label: Text(en ? 'Print/Save' : 'حفظ للطباعة'),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _topicCtrl,
                        decoration: InputDecoration(
                          hintText: en ? 'Chapter or subject...' : 'اسم الفصل أو المادة...',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _loading ? null : _generate,
                      style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white),
                      child: Text(en ? 'Build' : 'إنشاء'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (_loading)
                  const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
                else
                  for (final s in _sections)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: palette.surfaceHigh,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: accent.withValues(alpha: 0.4)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${s['heading'] ?? ''}', style: TextStyle(color: accent, fontWeight: FontWeight.w800, fontSize: 14)),
                          if ('${s['key_formula'] ?? ''}'.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(color: palette.surface, borderRadius: BorderRadius.circular(8)),
                              child: Text('${s['key_formula']}', style: TextStyle(color: palette.textPrimary, fontFamily: 'monospace', fontSize: 12.5)),
                            ),
                          ],
                          const SizedBox(height: 6),
                          for (final b in (s['bullets'] as List? ?? const []))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Text('• $b', style: TextStyle(color: palette.textPrimary, fontSize: 12.5, height: 1.45)),
                            ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
