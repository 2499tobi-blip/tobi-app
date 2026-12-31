import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../platform/file_saver.dart';
import '../settings/app_preferences.dart';

class ExtractedCodeBlock {
  const ExtractedCodeBlock({required this.language, required this.code});
  final String language;
  final String code;
}

List<ExtractedCodeBlock> extractCodeBlocks(String markdown) {
  final re = RegExp(r'```([a-zA-Z0-9_+#-]*)\s*\n([\s\S]*?)```');
  return re.allMatches(markdown).map((m) {
    final lang = (m.group(1) ?? '').trim();
    final body = (m.group(2) ?? '').trimRight();
    return ExtractedCodeBlock(
      language: lang.isEmpty ? 'text' : lang.toLowerCase(),
      code: body,
    );
  }).where((b) => b.code.isNotEmpty).toList();
}

Future<void> showCodeSandboxSheet(
  BuildContext context, {
  required List<ExtractedCodeBlock> blocks,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _CodeSandboxSheet(blocks: blocks),
  );
}

class _CodeSandboxSheet extends StatefulWidget {
  const _CodeSandboxSheet({required this.blocks});
  final List<ExtractedCodeBlock> blocks;

  @override
  State<_CodeSandboxSheet> createState() => _CodeSandboxSheetState();
}

class _CodeSandboxSheetState extends State<_CodeSandboxSheet> {
  int _selected = 0;

  String _extFor(String lang) => switch (lang) {
        'python' || 'py' => 'py',
        'dart' => 'dart',
        'javascript' || 'js' => 'js',
        'typescript' || 'ts' => 'ts',
        'html' => 'html',
        'css' => 'css',
        'json' => 'json',
        'sql' => 'sql',
        'bash' || 'sh' => 'sh',
        _ => 'txt',
      };

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final active = widget.blocks[_selected.clamp(0, widget.blocks.length - 1)];
    final lines = active.code.split('\n');

    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: DraggableScrollableSheet(
        initialChildSize: 0.78,
        minChildSize: 0.45,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, scrollCtrl) => Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: palette.hairline),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(color: palette.hairline, borderRadius: BorderRadius.circular(99)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                child: Row(
                  children: [
                    const Icon(Icons.code_rounded, color: Color(0xFF38BDF8)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        en ? 'Code Sandbox Viewer' : 'مستعرض ومحرر الأكواد',
                        style: TextStyle(color: palette.textPrimary, fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                    ),
                    IconButton(
                      tooltip: en ? 'Copy code' : 'نسخ الكود',
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: active.code));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(en ? 'Code copied!' : 'تم نسخ الكود!')),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 19),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => saveBinaryFile(
                        fileName: 'tobi_snippet_${_selected + 1}.${_extFor(active.language)}',
                        bytes: Uint8List.fromList(utf8.encode(active.code)),
                        mimeType: 'text/plain',
                      ),
                      icon: const Icon(Icons.download_rounded, size: 16),
                      label: Text(en ? 'Save' : 'تحميل'),
                    ),
                  ],
                ),
              ),
              if (widget.blocks.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                  child: Wrap(
                    spacing: 6,
                    children: [
                      for (var i = 0; i < widget.blocks.length; i++)
                        ChoiceChip(
                          label: Text('#${i + 1} • ${widget.blocks[i].language.toUpperCase()}', style: const TextStyle(fontSize: 11)),
                          selected: i == _selected,
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) => setState(() => _selected = i),
                        ),
                    ],
                  ),
                ),
              Expanded(
                child: Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0B1120),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.3)),
                  ),
                  child: SingleChildScrollView(
                    controller: scrollCtrl,
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1E293B),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${active.language.toUpperCase()} • ${lines.length} lines',
                                style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 11, fontWeight: FontWeight.w700),
                              ),
                            ),
                            for (var i = 0; i < lines.length; i++)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 1),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(
                                      width: 34,
                                      child: Text(
                                        '${i + 1}',
                                        style: const TextStyle(
                                          color: Color(0xFF64748B),
                                          fontFamily: 'monospace',
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ),
                                    SelectableText(
                                      lines[i],
                                      style: TextStyle(
                                        color: lines[i].trimLeft().startsWith('#') ||
                                                lines[i].trimLeft().startsWith('//')
                                            ? const Color(0xFF6EE7B7)
                                            : const Color(0xFFE2E8F0),
                                        fontFamily: 'monospace',
                                        fontSize: 12.5,
                                        height: 1.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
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
