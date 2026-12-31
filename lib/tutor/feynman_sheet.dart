import 'package:flutter/material.dart';

import '../features/super_tools_api.dart';
import '../settings/app_preferences.dart';

Future<void> showFeynmanSheet(BuildContext context, {String initialTopic = ''}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _FeynmanSheet(initialTopic: initialTopic),
  );
}

class _FeynmanSheet extends StatefulWidget {
  const _FeynmanSheet({required this.initialTopic});
  final String initialTopic;

  @override
  State<_FeynmanSheet> createState() => _FeynmanSheetState();
}

class _FeynmanSheetState extends State<_FeynmanSheet> {
  late final TextEditingController _topicCtrl = TextEditingController(text: widget.initialTopic);
  final TextEditingController _explainCtrl = TextEditingController();
  bool _loading = false;
  Map<String, dynamic>? _result;

  @override
  void dispose() {
    _topicCtrl.dispose();
    _explainCtrl.dispose();
    super.dispose();
  }

  Future<void> _evaluate() async {
    final topic = _topicCtrl.text.trim();
    final expl = _explainCtrl.text.trim();
    if (topic.isEmpty || expl.length < 10 || _loading) return;
    setState(() => _loading = true);
    final res = await SuperToolsApi.instance.evaluateFeynman(
      topic: topic,
      explanation: expl,
      isEnglish: AppPreferencesController.instance.isEnglish,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _result = res;
    });
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final accent = palette.resolveAccent(const Color(0xFFF59E0B));
    final score = (_result?['score'] as num?)?.toInt() ?? 0;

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
                    Icon(Icons.psychology_rounded, color: accent),
                    const SizedBox(width: 8),
                    Text(
                      en ? 'Feynman Reverse-Explain Mode' : 'تحدي الشرح العكسي (فاينمان)',
                      style: TextStyle(color: palette.textPrimary, fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  en
                      ? 'Teach the concept in your own words — Tobi grades your mastery and finds gaps.'
                      : 'اشرح الدرس بأسلوبك كأنك تشرحه لصديق، وتوبي سيقيّم فهمك ويكشف النقاط الناقصة.',
                  style: TextStyle(color: palette.textMuted, fontSize: 12.5),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _topicCtrl,
                  decoration: InputDecoration(
                    labelText: en ? 'Concept / Lesson' : 'المفهوم أو الدرس',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _explainCtrl,
                  maxLines: 5,
                  decoration: InputDecoration(
                    hintText: en ? 'Write your explanation here...' : 'اكتب شرحك للدرس بأسلوبك هنا...',
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _loading ? null : _evaluate,
                  style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white),
                  icon: _loading
                      ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.fact_check_rounded),
                  label: Text(en ? 'Grade My Explanation' : 'تقييم شرحي الآن'),
                ),
                if (_result != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: palette.surfaceHigh,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: accent.withValues(alpha: 0.45)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text('$score%', style: TextStyle(color: accent, fontSize: 32, fontWeight: FontWeight.w900)),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text('${_result?['level'] ?? ''}', style: TextStyle(color: palette.textPrimary, fontSize: 16, fontWeight: FontWeight.w800)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        for (final s in (_result?['strengths'] as List? ?? const []))
                          Text('✓ $s', style: const TextStyle(color: Color(0xFF10B981), fontSize: 13, height: 1.5)),
                        const SizedBox(height: 8),
                        for (final m in (_result?['missing_points'] as List? ?? const []))
                          Text('• $m', style: const TextStyle(color: Color(0xFFF59E0B), fontSize: 13, height: 1.5)),
                        if ('${_result?['refined_explanation'] ?? ''}'.isNotEmpty) ...[
                          const Divider(height: 18),
                          Text('${_result?['refined_explanation']}', style: TextStyle(color: palette.textPrimary, fontSize: 12.5, height: 1.5)),
                        ],
                      ],
                    ),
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
