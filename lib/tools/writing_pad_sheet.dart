import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../platform/file_saver.dart';
import '../settings/app_preferences.dart';

Future<void> showWritingPadSheet(
  BuildContext context, {
  Future<String?> Function(String tone, String text)? onRewriteTone,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _WritingPadSheet(onRewriteTone: onRewriteTone),
  );
}

class _WritingPadSheet extends StatefulWidget {
  const _WritingPadSheet({this.onRewriteTone});
  final Future<String?> Function(String tone, String text)? onRewriteTone;

  @override
  State<_WritingPadSheet> createState() => _WritingPadSheetState();
}

class _WritingPadSheetState extends State<_WritingPadSheet> {
  static const _prefKey = 'tobi.writing.pad.v1';
  final _ctrl = TextEditingController();
  Timer? _saveDebounce;
  bool _rewriting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey) ?? '';
      if (mounted && saved.isNotEmpty) {
        setState(() => _ctrl.text = saved);
      }
    } catch (_) {}
  }

  void _onChanged(String val) {
    setState(() {});
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefKey, val);
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    _saveDebounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _rewrite(String tone) async {
    if (widget.onRewriteTone == null || _ctrl.text.trim().isEmpty || _rewriting) return;
    setState(() => _rewriting = true);
    try {
      final out = await widget.onRewriteTone!(tone, _ctrl.text);
      if (out != null && out.trim().isNotEmpty && mounted) {
        _ctrl.text = out.trim();
        _onChanged(_ctrl.text);
      }
    } finally {
      if (mounted) setState(() => _rewriting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final accent = palette.resolveAccent(const Color(0xFF818CF8));
    final text = _ctrl.text.trim();
    final words = text.isEmpty ? 0 : text.split(RegExp(r'\s+')).length;
    final readMin = (words / 180).ceil().clamp(0, 99);

    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: DraggableScrollableSheet(
        initialChildSize: 0.82,
        minChildSize: 0.45,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, __) => Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: palette.hairline),
          ),
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: Container(width: 42, height: 4, decoration: BoxDecoration(color: palette.hairline, borderRadius: BorderRadius.circular(99)))),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.edit_document, color: accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      en ? 'Auto-Saved Writing Pad' : 'دفتر الكتابة السريع (حفظ تلقائي)',
                      style: TextStyle(color: palette.textPrimary, fontSize: 16.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton(
                    tooltip: en ? 'Copy' : 'نسخ',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _ctrl.text));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(en ? 'Copied!' : 'تم النسخ!')),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 19),
                  ),
                  IconButton(
                    tooltip: en ? 'Download .txt' : 'تحميل .txt',
                    onPressed: () => saveBinaryFile(
                      fileName: 'tobi_notes.txt',
                      bytes: Uint8List.fromList(utf8.encode(_ctrl.text)),
                      mimeType: 'text/plain',
                    ),
                    icon: const Icon(Icons.download_rounded, size: 19),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  Chip(label: Text('$words ${en ? 'words' : 'كلمة'} • ${_ctrl.text.length} ${en ? 'chars' : 'حرف'} • ~$readMin min', style: const TextStyle(fontSize: 11)), visualDensity: VisualDensity.compact),
                  if (widget.onRewriteTone != null)
                    for (final tone in [
                      ('formal', en ? 'Formal' : 'رسمي'),
                      ('friendly', en ? 'Friendly' : 'ودّي'),
                      ('academic', en ? 'Academic' : 'أكاديمي'),
                      ('concise', en ? 'Concise' : 'مختصر'),
                    ])
                      ActionChip(
                        label: Text(tone.$2, style: const TextStyle(fontSize: 11)),
                        visualDensity: VisualDensity.compact,
                        onPressed: _rewriting ? null : () => _rewrite(tone.$1),
                      ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  onChanged: _onChanged,
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  decoration: InputDecoration(
                    hintText: en ? 'Draft notes, essays, or posts — auto-saved locally...' : 'اكتب مسودتك أو ملاحظاتك هنا — تُحفظ تلقائياً...',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
