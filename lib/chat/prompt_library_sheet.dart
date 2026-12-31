import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../settings/app_preferences.dart';

class PromptTemplateItem {
  const PromptTemplateItem({
    required this.id,
    required this.titleAr,
    required this.titleEn,
    required this.category,
    required this.promptAr,
    required this.promptEn,
    this.isCustom = false,
  });

  final String id;
  final String titleAr;
  final String titleEn;
  final String category;
  final String promptAr;
  final String promptEn;
  final bool isCustom;

  String title(bool en) => en ? (titleEn.isNotEmpty ? titleEn : titleAr) : titleAr;
  String prompt(bool en) => en ? (promptEn.isNotEmpty ? promptEn : promptAr) : promptAr;

  Map<String, dynamic> toJson() => {
        'id': id,
        'titleAr': titleAr,
        'titleEn': titleEn,
        'category': category,
        'promptAr': promptAr,
        'promptEn': promptEn,
      };

  factory PromptTemplateItem.fromJson(Map<String, dynamic> j) => PromptTemplateItem(
        id: '${j['id'] ?? ''}',
        titleAr: '${j['titleAr'] ?? ''}',
        titleEn: '${j['titleEn'] ?? ''}',
        category: '${j['category'] ?? 'general'}',
        promptAr: '${j['promptAr'] ?? ''}',
        promptEn: '${j['promptEn'] ?? ''}',
        isCustom: true,
      );
}

const List<PromptTemplateItem> kBuiltinPromptTemplates = [
  PromptTemplateItem(
    id: 'cv',
    titleAr: 'كتابة سيرة ذاتية متوافقة مع ATS',
    titleEn: 'ATS-Friendly CV Draft',
    category: 'career',
    promptAr: 'ساعدني في صياغة سيرة ذاتية احترافية متوافقة مع أنظمة ATS لمسمى وظيفي: [اكتب المسمى] مع خبرة [عدد السنوات] ومهارات [المهارات].',
    promptEn: 'Draft an ATS-friendly resume for the role [Role] with [Years] experience and key skills: [Skills].',
  ),
  PromptTemplateItem(
    id: 'research',
    titleAr: 'هيكل بحث جامعي أكاديمي',
    titleEn: 'Academic Research Outline',
    category: 'study',
    promptAr: 'أعدّ خطة بحث جامعي متكاملة حول: [موضوع البحث] تشمل المقدمة، مشكلة البحث، الأهداف، المنهجية، والمحاور الأساسية.',
    promptEn: 'Create a structured university research outline on [Topic]: introduction, problem statement, objectives, methodology, and chapters.',
  ),
  PromptTemplateItem(
    id: 'project',
    titleAr: 'خطة مشروع أسبوعية قابلة للتنفيذ',
    titleEn: 'Actionable Project Roadmap',
    category: 'work',
    promptAr: 'ضع خطة تنفيذية لمدة 4 أسابيع لمشروع: [اسم المشروع] تتضمن المراحل، الأولويات، المخاطر، ومؤشرات النجاح.',
    promptEn: 'Build a 4-week execution roadmap for [Project], covering milestones, priorities, risks, and KPIs.',
  ),
  PromptTemplateItem(
    id: 'email',
    titleAr: 'بريد إلكتروني رسمي ومختصر',
    titleEn: 'Executive Official Email',
    category: 'work',
    promptAr: 'اكتب بريداً إلكترونياً رسمياً ومهذباً موجّهاً إلى [الجهة/الشخص] بخصوص [الموضوع] مع طلب واضح في الختام.',
    promptEn: 'Write a concise, formal email to [Recipient] regarding [Subject] with a clear call to action.',
  ),
  PromptTemplateItem(
    id: 'debug',
    titleAr: 'تشخيص وإصلاح خطأ برمجي',
    titleEn: 'Debug & Refactor Code',
    category: 'code',
    promptAr: 'حلّل الكود التالي واكتشف سبب الخطأ ثم قدّم النسخة المصحّحة مع شرح السبب وطريقة الوقاية:\n[ألصق الكود هنا]',
    promptEn: 'Analyze this code, diagnose the root cause of the bug, provide a clean fix, and explain how to prevent it:\n[Paste code]',
  ),
  PromptTemplateItem(
    id: 'social',
    titleAr: 'خطة محتوى ومنشورات جذابة',
    titleEn: 'Engaging Social Media Post',
    category: 'content',
    promptAr: 'اكتب 3 أفكار منشورات جذابة حول [المنتج/الفكرة] مع خطاف افتتاحي قوي ونص مختصر ودعوة للتفاعل.',
    promptEn: 'Write 3 engaging post ideas for [Product/Idea], each with a strong hook, crisp body, and call to action.',
  ),
  PromptTemplateItem(
    id: 'meeting',
    titleAr: 'محضر اجتماع واستخلاص المهام',
    titleEn: 'Meeting Minutes & Actions',
    category: 'work',
    promptAr: 'حوّل ملاحظات الاجتماع التالية إلى ملخص منظم يشمل: القرارات، المهام المسندة، والمواعيد النهائية:\n[الملاحظات]',
    promptEn: 'Convert these meeting notes into structured minutes with decisions, assigned owners, and deadlines:\n[Notes]',
  ),
  PromptTemplateItem(
    id: 'exam_prep',
    titleAr: 'مراجعة مكثفة ليلة الامتحان',
    titleEn: 'Exam-Night Rapid Review',
    category: 'study',
    promptAr: 'لخّص موضوع [اسم الدرس] في: أهم 5 مفاهيم، 3 قوانين أساسية، وأكثر 3 أخطاء يقع فيها الطلاب في الامتحان.',
    promptEn: 'Summarize [Topic] into: 5 core concepts, 3 essential rules/formulas, and 3 common exam pitfalls.',
  ),
];

class PromptLibraryStore {
  PromptLibraryStore._();
  static const _prefKey = 'tobi.prompt.library.v1';

  static Future<List<PromptTemplateItem>> loadCustom() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      if (raw == null || raw.isEmpty) return const [];
      final list = jsonDecode(raw) as List;
      return list
          .whereType<Map<String, dynamic>>()
          .map(PromptTemplateItem.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> saveCustom(List<PromptTemplateItem> items) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefKey,
        jsonEncode(items.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }
}

Future<void> showPromptLibrarySheet(
  BuildContext context, {
  required ValueChanged<String> onUsePrompt,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _PromptLibrarySheet(onUsePrompt: onUsePrompt),
  );
}

class _PromptLibrarySheet extends StatefulWidget {
  const _PromptLibrarySheet({required this.onUsePrompt});
  final ValueChanged<String> onUsePrompt;

  @override
  State<_PromptLibrarySheet> createState() => _PromptLibrarySheetState();
}

class _PromptLibrarySheetState extends State<_PromptLibrarySheet> {
  final _searchCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  final _promptCtrl = TextEditingController();
  List<PromptTemplateItem> _custom = [];
  String _category = 'all';
  bool _adding = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await PromptLibraryStore.loadCustom();
    if (mounted) setState(() => _custom = items);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _titleCtrl.dispose();
    _promptCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveNew() async {
    final t = _titleCtrl.text.trim();
    final p = _promptCtrl.text.trim();
    if (t.isEmpty || p.isEmpty) return;
    final next = [
      PromptTemplateItem(
        id: 'c_${DateTime.now().millisecondsSinceEpoch}',
        titleAr: t,
        titleEn: t,
        category: 'custom',
        promptAr: p,
        promptEn: p,
        isCustom: true,
      ),
      ..._custom,
    ];
    setState(() {
      _custom = next;
      _titleCtrl.clear();
      _promptCtrl.clear();
      _adding = false;
    });
    await PromptLibraryStore.saveCustom(next);
  }

  Future<void> _deleteCustom(String id) async {
    final next = _custom.where((e) => e.id != id).toList();
    setState(() => _custom = next);
    await PromptLibraryStore.saveCustom(next);
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final accent = palette.resolveAccent(const Color(0xFF38BDF8));
    final q = _searchCtrl.text.trim().toLowerCase();
    final all = [..._custom, ...kBuiltinPromptTemplates];
    final filtered = all.where((item) {
      if (_category != 'all' && item.category != _category) return false;
      if (q.isEmpty) return true;
      return item.titleAr.toLowerCase().contains(q) ||
          item.titleEn.toLowerCase().contains(q) ||
          item.promptAr.toLowerCase().contains(q) ||
          item.promptEn.toLowerCase().contains(q);
    }).toList();

    final cats = [
      ('all', en ? 'All' : 'الكل'),
      ('study', en ? 'Study' : 'دراسة'),
      ('work', en ? 'Work' : 'عمل'),
      ('code', en ? 'Code' : 'برمجة'),
      ('career', en ? 'Career' : 'وظائف'),
      ('content', en ? 'Content' : 'محتوى'),
      ('custom', en ? 'Mine' : 'قوالبي'),
    ];

    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: DraggableScrollableSheet(
        initialChildSize: 0.78,
        minChildSize: 0.45,
        maxChildSize: 0.94,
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
                    Icon(Icons.auto_stories_rounded, color: accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        en ? 'Prompt Library' : 'مكتبة القوالب والبرومبتات',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => setState(() => _adding = !_adding),
                      icon: Icon(_adding ? Icons.close_rounded : Icons.add_rounded, size: 17),
                      label: Text(en ? (_adding ? 'Cancel' : 'New') : (_adding ? 'إلغاء' : 'قالب جديد')),
                    ),
                  ],
                ),
              ),
              if (_adding)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.surfaceHigh,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: accent.withValues(alpha: 0.4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _titleCtrl,
                          decoration: InputDecoration(
                            hintText: en ? 'Template title...' : 'عنوان القالب...',
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _promptCtrl,
                          maxLines: 3,
                          decoration: InputDecoration(
                            hintText: en ? 'Write reusable prompt...' : 'اكتب نص القالب الجاهز...',
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        FilledButton(
                          onPressed: _saveNew,
                          style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white),
                          child: Text(en ? 'Save Template' : 'حفظ القالب'),
                        ),
                      ],
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded, size: 19),
                    hintText: en ? 'Search templates...' : 'ابحث في القوالب...',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final c in cats)
                      ChoiceChip(
                        label: Text(c.$2, style: const TextStyle(fontSize: 11.5)),
                        selected: _category == c.$1,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => setState(() => _category = c.$1),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.builder(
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
                              Expanded(
                                child: Text(
                                  item.title(en),
                                  style: TextStyle(
                                    color: palette.textPrimary,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                              if (item.isCustom)
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => _deleteCustom(item.id),
                                  icon: const Icon(Icons.delete_outline_rounded, size: 17, color: Color(0xFFF43F5E)),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            item.prompt(en),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: palette.textMuted, fontSize: 12, height: 1.45),
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: FilledButton.tonalIcon(
                              onPressed: () {
                                Navigator.of(context).pop();
                                widget.onUsePrompt(item.prompt(en));
                              },
                              icon: const Icon(Icons.north_east_rounded, size: 15),
                              label: Text(en ? 'Use Prompt' : 'استخدام القالب', style: const TextStyle(fontSize: 12)),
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
      ),
    );
  }
}
