import 'package:flutter/material.dart';

import '../features/super_tools_api.dart';
import '../settings/app_preferences.dart';

Future<void> showMindMapSheet(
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
    builder: (_) => _MindMapSheet(
      initialTopic: initialTopic,
      lessonContext: lessonContext,
      ragDocId: ragDocId,
    ),
  );
}

class _MindMapSheet extends StatefulWidget {
  const _MindMapSheet({
    required this.initialTopic,
    required this.lessonContext,
    required this.ragDocId,
  });

  final String initialTopic;
  final String lessonContext;
  final String ragDocId;

  @override
  State<_MindMapSheet> createState() => _MindMapSheetState();
}

class _MindMapSheetState extends State<_MindMapSheet> {
  late final TextEditingController _topicCtrl = TextEditingController(text: widget.initialTopic);
  bool _loading = false;
  Map<String, dynamic>? _root;
  String _title = '';

  @override
  void initState() {
    super.initState();
    if (widget.initialTopic.trim().isNotEmpty) {
      _generate();
    }
  }

  @override
  void dispose() {
    _topicCtrl.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final topic = _topicCtrl.text.trim();
    if (topic.isEmpty || _loading) return;
    setState(() => _loading = true);
    final res = await SuperToolsApi.instance.generateMindMap(
      topic: topic,
      lessonContext: widget.lessonContext,
      ragDocId: widget.ragDocId,
      isEnglish: AppPreferencesController.instance.isEnglish,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _title = '${res?['title'] ?? topic}';
      _root = res?['root'] as Map<String, dynamic>?;
    });
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final accent = palette.resolveAccent(const Color(0xFF10B981));
    final branchColors = [
      const Color(0xFF38BDF8),
      const Color(0xFF818CF8),
      const Color(0xFF10B981),
      const Color(0xFFF59E0B),
      const Color(0xFFF472B6),
    ];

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
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(width: 42, height: 4, decoration: BoxDecoration(color: palette.hairline, borderRadius: BorderRadius.circular(99))),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                child: Row(
                  children: [
                    Icon(Icons.account_tree_rounded, color: accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        en ? 'Interactive Mind Map' : 'الخريطة الذهنية التفاعلية',
                        style: TextStyle(color: palette.textPrimary, fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _topicCtrl,
                        decoration: InputDecoration(
                          hintText: en ? 'Enter topic or chapter...' : 'أدخل اسم الدرس أو الموضوع...',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _loading ? null : _generate,
                      style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white),
                      child: Text(en ? 'Build' : 'توليد'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _root == null
                        ? Center(
                            child: Text(
                              en ? 'Enter a topic and tap Build.' : 'اكتب عنوان الدرس واضغط توليد.',
                              style: TextStyle(color: palette.textMuted),
                            ),
                          )
                        : ListView(
                            controller: scrollCtrl,
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                            children: [
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(18),
                                  gradient: LinearGradient(
                                    colors: [accent.withValues(alpha: 0.22), palette.surfaceHigh],
                                  ),
                                  border: Border.all(color: accent.withValues(alpha: 0.55)),
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      _title,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: accent, fontSize: 17, fontWeight: FontWeight.w900),
                                    ),
                                    if ('${_root?['summary'] ?? ''}'.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        '${_root?['summary'] ?? ''}',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(color: palette.textMuted, fontSize: 12),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              for (var i = 0; i < ((_root?['children'] as List?)?.length ?? 0); i++) ...[
                                Builder(builder: (_) {
                                  final b = ((_root?['children'] as List)[i]) as Map<String, dynamic>;
                                  final col = branchColors[i % branchColors.length];
                                  final subs = (b['children'] as List? ?? const []).whereType<Map<String, dynamic>>().toList();
                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    decoration: BoxDecoration(
                                      color: palette.surfaceHigh,
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(color: col.withValues(alpha: 0.45)),
                                    ),
                                    child: ExpansionTile(
                                      initiallyExpanded: i < 2,
                                      leading: CircleAvatar(
                                        radius: 13,
                                        backgroundColor: col.withValues(alpha: 0.18),
                                        child: Text('${i + 1}', style: TextStyle(color: col, fontWeight: FontWeight.w800, fontSize: 12)),
                                      ),
                                      title: Text('${b['label'] ?? ''}', style: TextStyle(color: col, fontWeight: FontWeight.w800, fontSize: 14)),
                                      subtitle: '${b['summary'] ?? ''}'.isEmpty
                                          ? null
                                          : Text('${b['summary']}', style: TextStyle(color: palette.textMuted, fontSize: 12)),
                                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                                      children: [
                                        for (final s in subs)
                                          Container(
                                            margin: const EdgeInsets.only(top: 6),
                                            padding: const EdgeInsets.all(10),
                                            decoration: BoxDecoration(
                                              color: palette.surface,
                                              borderRadius: BorderRadius.circular(12),
                                              border: Border.all(color: palette.hairline),
                                            ),
                                            child: Row(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Container(
                                                  width: 7,
                                                  height: 7,
                                                  margin: const EdgeInsets.only(top: 6),
                                                  decoration: BoxDecoration(color: col, shape: BoxShape.circle),
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Text('${s['label'] ?? ''}', style: TextStyle(color: palette.textPrimary, fontWeight: FontWeight.w700, fontSize: 13)),
                                                      if ('${s['summary'] ?? ''}'.isNotEmpty)
                                                        Text('${s['summary']}', style: TextStyle(color: palette.textMuted, fontSize: 11.5)),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                      ],
                                    ),
                                  );
                                }),
                              ],
                            ],
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
