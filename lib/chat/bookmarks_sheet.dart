import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../settings/app_preferences.dart';

class BookmarkEntry {
  const BookmarkEntry({
    required this.id,
    required this.text,
    required this.tag,
    required this.savedAtIso,
  });

  final String id;
  final String text;
  final String tag;
  final String savedAtIso;

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'tag': tag,
        'savedAtIso': savedAtIso,
      };

  factory BookmarkEntry.fromJson(Map<String, dynamic> j) => BookmarkEntry(
        id: '${j['id'] ?? ''}',
        text: '${j['text'] ?? ''}',
        tag: '${j['tag'] ?? 'general'}',
        savedAtIso: '${j['savedAtIso'] ?? ''}',
      );
}

class BookmarksStore {
  BookmarksStore._();
  static const _prefKey = 'tobi.chat.bookmarks.v1';

  static Future<List<BookmarkEntry>> loadAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw) as List;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(BookmarkEntry.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> saveAll(List<BookmarkEntry> items) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefKey,
        jsonEncode(items.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  static Future<BookmarkEntry> add(String text, {String tag = 'saved'}) async {
    final items = await loadAll();
    final entry = BookmarkEntry(
      id: 'bm_${DateTime.now().millisecondsSinceEpoch}',
      text: text.trim(),
      tag: tag,
      savedAtIso: DateTime.now().toIso8601String(),
    );
    await saveAll([entry, ...items.take(199)]);
    return entry;
  }

  static Future<void> remove(String id) async {
    final items = await loadAll();
    await saveAll(items.where((e) => e.id != id).toList());
  }
}

Future<void> showBookmarksSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _BookmarksSheet(),
  );
}

class _BookmarksSheet extends StatefulWidget {
  const _BookmarksSheet();

  @override
  State<_BookmarksSheet> createState() => _BookmarksSheetState();
}

class _BookmarksSheetState extends State<_BookmarksSheet> {
  final _searchCtrl = TextEditingController();
  List<BookmarkEntry> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await BookmarksStore.loadAll();
    if (mounted) {
      setState(() {
        _items = list;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final accent = palette.resolveAccent(const Color(0xFFF59E0B));
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = _items.where((b) {
      if (q.isEmpty) return true;
      return b.text.toLowerCase().contains(q) || b.tag.toLowerCase().contains(q);
    }).toList();

    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: DraggableScrollableSheet(
        initialChildSize: 0.72,
        minChildSize: 0.4,
        maxChildSize: 0.92,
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
                decoration: BoxDecoration(
                  color: palette.hairline,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                child: Row(
                  children: [
                    Icon(Icons.bookmarks_rounded, color: accent),
                    const SizedBox(width: 8),
                    Text(
                      en ? 'Saved Replies & Pins' : 'الإجابات المثبتة والمحفوظات',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    Chip(
                      label: Text('${_items.length}', style: const TextStyle(fontSize: 11.5)),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded, size: 19),
                    hintText: en ? 'Search bookmarks...' : 'ابحث في المحفوظات...',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : filtered.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                en
                                    ? 'Tap the bookmark chip under any AI reply to pin it here.'
                                    : 'اضغط على زر الحفظ أسفل أي إجابة لتثبيتها والرجوع إليها لاحقاً.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: palette.textMuted),
                              ),
                            ),
                          )
                        : ListView.builder(
                            controller: scrollCtrl,
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                            itemCount: filtered.length,
                            itemBuilder: (_, idx) {
                              final item = filtered[idx];
                              return Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.all(13),
                                decoration: BoxDecoration(
                                  color: palette.surfaceHigh,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: palette.hairline),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: accent.withValues(alpha: 0.16),
                                            borderRadius: BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            '#${item.tag}',
                                            style: TextStyle(color: accent, fontSize: 10.5, fontWeight: FontWeight.w700),
                                          ),
                                        ),
                                        const Spacer(),
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          tooltip: en ? 'Copy' : 'نسخ',
                                          onPressed: () {
                                            Clipboard.setData(ClipboardData(text: item.text));
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(content: Text(en ? 'Copied!' : 'تم النسخ!')),
                                            );
                                          },
                                          icon: Icon(Icons.copy_rounded, size: 16, color: palette.textMuted),
                                        ),
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          tooltip: en ? 'Remove' : 'إزالة',
                                          onPressed: () async {
                                            await BookmarksStore.remove(item.id);
                                            _load();
                                          },
                                          icon: const Icon(Icons.delete_outline_rounded, size: 17, color: Color(0xFFF43F5E)),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    SelectableText(
                                      item.text,
                                      style: TextStyle(color: palette.textPrimary, fontSize: 13, height: 1.5),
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
      ),
    );
  }
}
