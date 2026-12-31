import 'package:flutter/material.dart';

import '../features/features_api.dart';
import '../settings/app_preferences.dart';

Future<void> showSmartMemorySheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const SmartMemorySheet(),
  );
}

class SmartMemorySheet extends StatefulWidget {
  const SmartMemorySheet({super.key});

  @override
  State<SmartMemorySheet> createState() => _SmartMemorySheetState();
}

class _SmartMemorySheetState extends State<SmartMemorySheet> {
  final _ctrl = TextEditingController();
  String _category = 'profile';
  bool _loading = true;
  bool _saving = false;
  List<UserMemoryItem> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final list = await FeaturesApi.instance.listMemories();
    if (mounted) {
      setState(() {
        _items = list;
        _loading = false;
      });
    }
  }

  Future<void> _add() async {
    final text = _ctrl.text.trim();
    if (text.length < 2 || _saving) return;
    setState(() => _saving = true);
    final created = await FeaturesApi.instance.addMemory(
      content: text,
      category: _category,
      pinned: true,
    );
    if (mounted) {
      _ctrl.clear();
      setState(() {
        _saving = false;
        if (created != null) _items = [created, ..._items];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppPreferencesController.instance,
      builder: (context, _) {
        final prefs = AppPreferencesController.instance;
        final en = prefs.isEnglish;
        final palette = TobiSurfaceColors.of(prefs.isLightMode);
        final accent = palette.resolveAccent(const Color(0xFF818CF8));
        final cats = [
          ('profile', en ? 'About Me' : 'عني'),
          ('study', en ? 'Study / Major' : 'الدراسة'),
          ('preference', en ? 'Preferences' : 'تفضيلاتي'),
          ('project', en ? 'Projects' : 'مشاريعي'),
        ];

        return Directionality(
          textDirection: en ? TextDirection.ltr : TextDirection.rtl,
          child: Container(
            height: MediaQuery.sizeOf(context).height * 0.82,
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(28)),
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
                        borderRadius: BorderRadius.circular(14),
                        gradient: const LinearGradient(
                          colors: [Color(0xFF6366F1), Color(0xFF38BDF8)],
                        ),
                      ),
                      child: const Icon(Icons.psychology_rounded,
                          color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            en
                                ? 'What Tobi Remembers'
                                : 'ماذا يتذكّر توبي عنك؟',
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            en
                                ? 'Personalized context remembered across chats'
                                : 'معلومات ثابتة يستخدمها توبي تلقائياً في محادثاتك',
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
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final c in cats)
                      ChoiceChip(
                        label: Text(c.$2, style: const TextStyle(fontSize: 12)),
                        selected: _category == c.$1,
                        onSelected: (_) => setState(() => _category = c.$1),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _ctrl,
                        style: TextStyle(color: palette.textPrimary),
                        decoration: InputDecoration(
                          hintText: en
                              ? 'e.g. I study Computer Science, prefer short answers...'
                              : 'مثال: أدرس طب أسنان وأفضّل الشرح المختصر بالأمثلة...',
                        ),
                        onSubmitted: (_) => _add(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _saving ? null : _add,
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                      ),
                      child: _saving
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(en ? 'Save' : 'حفظ'),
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
                                    ? 'No saved memories yet. Add one above!'
                                    : 'لا توجد ذكريات محفوظة بعد — أضف معلومة أعلاه!',
                                style: TextStyle(color: palette.textMuted),
                              ),
                            )
                          : ListView.separated(
                              itemCount: _items.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (_, idx) {
                                final item = _items[idx];
                                return Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: palette.surfaceHigh,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: item.pinned
                                          ? accent.withValues(alpha: 0.55)
                                          : palette.hairline,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        item.pinned
                                            ? Icons.push_pin_rounded
                                            : Icons.memory_rounded,
                                        color: item.pinned
                                            ? accent
                                            : palette.textMuted,
                                        size: 18,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.content,
                                              style: TextStyle(
                                                color: palette.textPrimary,
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              item.category.toUpperCase(),
                                              style: TextStyle(
                                                color: palette.textMuted,
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: en ? 'Pin / Unpin' : 'تثبيت',
                                        onPressed: () async {
                                          await FeaturesApi.instance
                                              .togglePinMemory(
                                                  item.id, !item.pinned);
                                          await _load();
                                        },
                                        icon: Icon(
                                          item.pinned
                                              ? Icons.star_rounded
                                              : Icons.star_outline_rounded,
                                          color: item.pinned
                                              ? const Color(0xFFF59E0B)
                                              : palette.textMuted,
                                          size: 19,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: en ? 'Delete' : 'حذف',
                                        onPressed: () async {
                                          await FeaturesApi.instance
                                              .deleteMemory(item.id);
                                          setState(() {
                                            _items = _items
                                                .where((e) => e.id != item.id)
                                                .toList();
                                          });
                                        },
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          color: Color(0xFFF43F5E),
                                          size: 19,
                                        ),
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
      },
    );
  }
}
