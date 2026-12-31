import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../features/super_tools_api.dart';
import '../platform/file_saver.dart';
import '../settings/app_preferences.dart';

Future<void> showSlideDeckSheet(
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
    builder: (_) => _SlideDeckSheet(
      initialTopic: initialTopic,
      lessonContext: lessonContext,
      ragDocId: ragDocId,
    ),
  );
}

class _SlideDeckSheet extends StatefulWidget {
  const _SlideDeckSheet({
    required this.initialTopic,
    required this.lessonContext,
    required this.ragDocId,
  });

  final String initialTopic;
  final String lessonContext;
  final String ragDocId;

  @override
  State<_SlideDeckSheet> createState() => _SlideDeckSheetState();
}

class _SlideDeckSheetState extends State<_SlideDeckSheet> {
  late final TextEditingController _topicCtrl = TextEditingController(text: widget.initialTopic);
  bool _loading = false;
  List<Map<String, dynamic>> _slides = [];
  String _deckTitle = '';
  int _activeIndex = 0;

  @override
  void dispose() {
    _topicCtrl.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final topic = _topicCtrl.text.trim();
    if (topic.isEmpty || _loading) return;
    setState(() => _loading = true);
    final res = await SuperToolsApi.instance.generateSlideDeck(
      topic: topic,
      slideCount: 6,
      lessonContext: widget.lessonContext,
      ragDocId: widget.ragDocId,
      isEnglish: AppPreferencesController.instance.isEnglish,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _deckTitle = '${res?['title'] ?? topic}';
      _slides = (res?['slides'] as List? ?? const []).whereType<Map<String, dynamic>>().toList();
      _activeIndex = 0;
    });
  }

  Future<void> _exportHtmlSlides() async {
    final esc = const HtmlEscape();
    final en = AppPreferencesController.instance.isEnglish;
    final sections = _slides.map((s) {
      final bullets = (s['bullets'] as List? ?? const []).map((b) => '<li>${esc.convert('$b')}</li>').join();
      final notes = esc.convert('${s['speaker_notes'] ?? ''}');
      return '<section style="page-break-after:always;padding:48px;border:1px solid #cbd5e1;border-radius:16px;margin:24px auto;max-width:900px;background:#fff">'
          '<h2 style="color:#0284c7">${esc.convert('${s['title'] ?? ''}')}</h2>'
          '<ul style="font-size:18px;line-height:1.9">$bullets</ul>'
          '<p style="margin-top:24px;color:#64748b;font-size:13px">Notes: $notes</p></section>';
    }).join();
    final html = '<!doctype html><html dir="${en ? 'ltr' : 'rtl'}"><head><meta charset="utf-8"><title>${esc.convert(_deckTitle)}</title></head>'
        '<body style="background:#f1f5f9;font-family:system-ui,sans-serif"><h1 style="text-align:center">${esc.convert(_deckTitle)}</h1>$sections</body></html>';
    await saveBinaryFile(
      fileName: 'tobi_slides.html',
      bytes: Uint8List.fromList(utf8.encode(html)),
      mimeType: 'text/html',
    );
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final accent = palette.resolveAccent(const Color(0xFF818CF8));
    final active = _slides.isNotEmpty ? _slides[_activeIndex.clamp(0, _slides.length - 1)] : null;

    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: DraggableScrollableSheet(
        initialChildSize: 0.84,
        minChildSize: 0.45,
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
                    Icon(Icons.slideshow_rounded, color: accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        en ? 'AI Slide Deck Maker' : 'مولّد العروض التقديمية (Slides)',
                        style: TextStyle(color: palette.textPrimary, fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (_slides.isNotEmpty)
                      FilledButton.tonalIcon(
                        onPressed: _exportHtmlSlides,
                        icon: const Icon(Icons.download_rounded, size: 16),
                        label: Text(en ? 'Export' : 'تصدير'),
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
                          hintText: en ? 'Presentation topic...' : 'عنوان العرض التقديمي...',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _loading ? null : _generate,
                      style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white),
                      child: Text(en ? 'Create' : 'توليد'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_loading)
                  const Padding(padding: EdgeInsets.all(36), child: Center(child: CircularProgressIndicator()))
                else if (active != null) ...[
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      gradient: LinearGradient(
                        begin: AlignmentDirectional.topStart,
                        end: AlignmentDirectional.bottomEnd,
                        colors: [accent.withValues(alpha: 0.22), palette.surfaceHigh],
                      ),
                      border: Border.all(color: accent.withValues(alpha: 0.55)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${en ? 'Slide' : 'شريحة'} ${_activeIndex + 1} / ${_slides.length}',
                          style: TextStyle(color: accent, fontSize: 11.5, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${active['title'] ?? ''}',
                          style: TextStyle(color: palette.textPrimary, fontSize: 20, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 14),
                        for (final b in (active['bullets'] as List? ?? const []))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(Icons.check_circle_rounded, size: 17, color: accent),
                                const SizedBox(width: 8),
                                Expanded(child: Text('$b', style: TextStyle(color: palette.textPrimary, fontSize: 14, height: 1.45))),
                              ],
                            ),
                          ),
                        if ('${active['speaker_notes'] ?? ''}'.isNotEmpty) ...[
                          const Divider(height: 22),
                          Text(
                            '${en ? 'Speaker Notes: ' : 'ملاحظات المتحدث: '}${active['speaker_notes']}',
                            style: TextStyle(color: palette.textMuted, fontSize: 12, fontStyle: FontStyle.italic),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _activeIndex > 0 ? () => setState(() => _activeIndex--) : null,
                        icon: const Icon(Icons.chevron_left_rounded),
                        label: Text(en ? 'Prev' : 'السابقة'),
                      ),
                      FilledButton.icon(
                        onPressed: _activeIndex < _slides.length - 1 ? () => setState(() => _activeIndex++) : null,
                        style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white),
                        icon: const Icon(Icons.chevron_right_rounded),
                        label: Text(en ? 'Next' : 'التالية'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
