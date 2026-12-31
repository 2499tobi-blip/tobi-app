import 'package:flutter/material.dart';

import '../features/features_api.dart';
import '../settings/app_preferences.dart';

Future<void> showMistakeVaultSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const MistakeVaultSheet(),
  );
}

class MistakeVaultSheet extends StatefulWidget {
  const MistakeVaultSheet({super.key});

  @override
  State<MistakeVaultSheet> createState() => _MistakeVaultSheetState();
}

class _MistakeVaultSheetState extends State<MistakeVaultSheet> {
  bool _loading = true;
  final Set<String> _revealed = {};
  List<MistakeVaultItem> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final list = await FeaturesApi.instance.listMistakes();
    if (mounted) {
      setState(() {
        _items = list;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);

    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: Container(
        height: MediaQuery.sizeOf(context).height * 0.84,
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(top: BorderSide(color: palette.hairline)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4.5,
                decoration: BoxDecoration(
                  color: palette.textMuted.withValues(alpha: 0.38),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF43F5E).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(Icons.bookmark_remove_rounded,
                      color: Color(0xFFF43F5E), size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        en ? 'Mistake Vault' : 'بنك أخطائي',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 17.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        en
                            ? 'Missed quiz questions saved for targeted revision'
                            : 'الأسئلة التي أخطأت فيها محفوظة تلقائياً لمراجعتها قبل الامتحان',
                        style: TextStyle(
                          color: palette.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: palette.textMuted),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _items.isEmpty
                      ? Center(
                          child: Text(
                            en
                                ? 'No mistakes saved — awesome job!'
                                : 'لا توجد أخطاء محفوظة حالياً — أداء رائع!',
                            style: TextStyle(color: palette.textMuted),
                          ),
                        )
                      : ListView.separated(
                          itemCount: _items.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, idx) {
                            final m = _items[idx];
                            final revealed = _revealed.contains(m.id);
                            final correctOpt =
                                m.correctIndex >= 0 && m.correctIndex < m.options.length
                                    ? m.options[m.correctIndex]
                                    : '';
                            return Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: palette.surfaceHigh,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: const Color(0xFFF43F5E)
                                      .withValues(alpha: 0.35),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Chip(
                                        visualDensity: VisualDensity.compact,
                                        label: Text(
                                          m.skillTag.isNotEmpty
                                              ? m.skillTag
                                              : m.subject,
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        en
                                            ? 'Missed ${m.timesMissed}x'
                                            : 'تكرر ${m.timesMissed}×',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFFF43F5E),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    m.questionText,
                                    style: TextStyle(
                                      color: palette.textPrimary,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (revealed) ...[
                                    const SizedBox(height: 8),
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF10B981)
                                            .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (correctOpt.isNotEmpty)
                                            Text(
                                              en
                                                  ? 'Answer: $correctOpt'
                                                  : 'الإجابة الصحيحة: $correctOpt',
                                              style: const TextStyle(
                                                color: Color(0xFF10B981),
                                                fontWeight: FontWeight.w800,
                                                fontSize: 12.5,
                                              ),
                                            ),
                                          if (m.explanationText.isNotEmpty)
                                            Text(
                                              m.explanationText,
                                              style: TextStyle(
                                                color: palette.textSecondary,
                                                fontSize: 12,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      OutlinedButton(
                                        onPressed: () {
                                          setState(() {
                                            if (revealed) {
                                              _revealed.remove(m.id);
                                            } else {
                                              _revealed.add(m.id);
                                            }
                                          });
                                        },
                                        child: Text(revealed
                                            ? (en ? 'Hide' : 'إخفاء')
                                            : (en ? 'Reveal Answer' : 'إظهار الحل')),
                                      ),
                                      FilledButton.tonalIcon(
                                        onPressed: () async {
                                          await FeaturesApi.instance
                                              .markMistakeResolved(m.id, true);
                                          setState(() => _items = _items
                                              .where((e) => e.id != m.id)
                                              .toList());
                                        },
                                        icon: const Icon(
                                            Icons.check_circle_rounded,
                                            size: 16),
                                        label: Text(
                                            en ? 'Mastered!' : 'أتقنته!'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
