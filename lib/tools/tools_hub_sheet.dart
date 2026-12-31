import 'package:flutter/material.dart';

import '../chat/bookmarks_sheet.dart';
import '../chat/prompt_library_sheet.dart';
import '../games/achievements_and_sudoku.dart';
import '../settings/app_preferences.dart';
import '../tutor/cheatsheet_sheet.dart';
import '../tutor/feynman_sheet.dart';
import '../tutor/graphing_calculator_sheet.dart';
import '../tutor/mindmap_view.dart';
import '../tutor/pomodoro_focus_sheet.dart';
import '../tutor/slide_deck_sheet.dart';
import '../tutor/study_planner_sheet.dart';
import '../ui/motion.dart';
import '../ui/shortcuts_dialog.dart';
import '../ui/system_status_dialog.dart';
import 'cv_builder_sheet.dart';
import 'writing_pad_sheet.dart';

Future<void> showSuperToolsHubSheet(
  BuildContext context, {
  required ValueChanged<String> onUsePromptInChat,
  Future<String?> Function(String tone, String text)? onRewriteTone,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _SuperToolsHubSheet(
      onUsePromptInChat: onUsePromptInChat,
      onRewriteTone: onRewriteTone,
    ),
  );
}

class _ToolEntry {
  const _ToolEntry({
    required this.icon,
    required this.labelAr,
    required this.labelEn,
    required this.hintAr,
    required this.hintEn,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String labelAr;
  final String labelEn;
  final String hintAr;
  final String hintEn;
  final Color color;
  final VoidCallback onTap;

  String label(bool en) => en ? labelEn : labelAr;
  String hint(bool en) => en ? hintEn : hintAr;
}

class _SuperToolsHubSheet extends StatefulWidget {
  const _SuperToolsHubSheet({
    required this.onUsePromptInChat,
    this.onRewriteTone,
  });

  final ValueChanged<String> onUsePromptInChat;
  final Future<String?> Function(String tone, String text)? onRewriteTone;

  @override
  State<_SuperToolsHubSheet> createState() => _SuperToolsHubSheetState();
}

class _SuperToolsHubSheetState extends State<_SuperToolsHubSheet> {
  final _searchCtrl = TextEditingController();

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

    final allTools = [
      _ToolEntry(
        icon: Icons.auto_stories_rounded,
        labelAr: 'مكتبة القوالب',
        labelEn: 'Prompt Library',
        hintAr: 'برومبتات جاهزة',
        hintEn: 'Ready prompts',
        color: const Color(0xFF38BDF8),
        onTap: () => showPromptLibrarySheet(context, onUsePrompt: widget.onUsePromptInChat),
      ),
      _ToolEntry(
        icon: Icons.bookmarks_rounded,
        labelAr: 'المحفوظات',
        labelEn: 'Saved Pins',
        hintAr: 'إجابات مثبّتة',
        hintEn: 'Pinned replies',
        color: const Color(0xFFF59E0B),
        onTap: () => showBookmarksSheet(context),
      ),
      _ToolEntry(
        icon: Icons.account_tree_rounded,
        labelAr: 'خريطة ذهنية',
        labelEn: 'Mind Map',
        hintAr: 'تبسيط الدروس',
        hintEn: 'Visual lessons',
        color: const Color(0xFF10B981),
        onTap: () => showMindMapSheet(context),
      ),
      _ToolEntry(
        icon: Icons.slideshow_rounded,
        labelAr: 'عروض تقديمية',
        labelEn: 'Slide Deck',
        hintAr: 'شرائح فورية',
        hintEn: 'Instant slides',
        color: const Color(0xFF818CF8),
        onTap: () => showSlideDeckSheet(context),
      ),
      _ToolEntry(
        icon: Icons.psychology_rounded,
        labelAr: 'تحدي فاينمان',
        labelEn: 'Feynman Mode',
        hintAr: 'اختبر فهمك',
        hintEn: 'Test mastery',
        color: const Color(0xFFF59E0B),
        onTap: () => showFeynmanSheet(context),
      ),
      _ToolEntry(
        icon: Icons.article_rounded,
        labelAr: 'ورقة مراجعة',
        labelEn: 'A4 Cheat Sheet',
        hintAr: 'ملخص صفحة',
        hintEn: '1-page summary',
        color: const Color(0xFF14B8A6),
        onTap: () => showCheatSheetDialog(context),
      ),
      _ToolEntry(
        icon: Icons.timer_rounded,
        labelAr: 'بومودورو',
        labelEn: 'Pomodoro',
        hintAr: 'تركيز وإنجاز',
        hintEn: 'Focus timer',
        color: const Color(0xFFF43F5E),
        onTap: () => showPomodoroFocusSheet(context),
      ),
      _ToolEntry(
        icon: Icons.show_chart_rounded,
        labelAr: 'حاسبة ورسوم',
        labelEn: 'Graph Calc',
        hintAr: 'رسم الدوال',
        hintEn: 'Plot math',
        color: const Color(0xFF0EA5E9),
        onTap: () => showGraphingCalculatorSheet(context),
      ),
      _ToolEntry(
        icon: Icons.calendar_month_rounded,
        labelAr: 'جدول المذاكرة',
        labelEn: 'Study Planner',
        hintAr: 'خطة أسبوعية',
        hintEn: 'Weekly plan',
        color: const Color(0xFF38BDF8),
        onTap: () => showStudyPlannerSheet(context),
      ),
      _ToolEntry(
        icon: Icons.badge_rounded,
        labelAr: 'مصمم CV',
        labelEn: 'ATS CV Builder',
        hintAr: 'سيرة ذاتية',
        hintEn: 'Resume maker',
        color: const Color(0xFF0EA5E9),
        onTap: () => showCvBuilderSheet(context),
      ),
      _ToolEntry(
        icon: Icons.edit_document,
        labelAr: 'دفتر الكتابة',
        labelEn: 'Writing Pad',
        hintAr: 'حفظ تلقائي',
        hintEn: 'Auto-saved notes',
        color: const Color(0xFF818CF8),
        onTap: () => showWritingPadSheet(context, onRewriteTone: widget.onRewriteTone),
      ),
      _ToolEntry(
        icon: Icons.grid_4x4_rounded,
        labelAr: 'لعبة سودوكو',
        labelEn: 'Sudoku 4×4',
        hintAr: 'استراحة سريعة',
        hintEn: 'Quick puzzle',
        color: const Color(0xFF10B981),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const MiniSudokuScreen()),
        ),
      ),
      _ToolEntry(
        icon: Icons.emoji_events_rounded,
        labelAr: 'الإنجازات',
        labelEn: 'Badges',
        hintAr: 'تقدمك وأوسمتك',
        hintEn: 'Your progress',
        color: const Color(0xFFF59E0B),
        onTap: () => showAchievementsSheet(context),
      ),
      _ToolEntry(
        icon: Icons.keyboard_rounded,
        labelAr: 'الاختصارات',
        labelEn: 'Shortcuts',
        hintAr: 'لوحة المفاتيح',
        hintEn: 'Keyboard keys',
        color: const Color(0xFF64748B),
        onTap: () => showShortcutsDialog(context),
      ),
      _ToolEntry(
        icon: Icons.monitor_heart_rounded,
        labelAr: 'حالة النظام',
        labelEn: 'System Status',
        hintAr: 'فحص الخادم',
        hintEn: 'Live health',
        color: const Color(0xFF10B981),
        onTap: () => showSystemStatusDialog(context),
      ),
    ];

    final query = _searchCtrl.text.trim().toLowerCase();
    final tools = query.isEmpty
        ? allTools
        : allTools.where((t) {
            return t.labelAr.toLowerCase().contains(query) ||
                t.labelEn.toLowerCase().contains(query) ||
                t.hintAr.toLowerCase().contains(query) ||
                t.hintEn.toLowerCase().contains(query);
          }).toList(growable: false);

    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: DraggableScrollableSheet(
        initialChildSize: 0.76,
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
                    const Icon(Icons.widgets_rounded, color: Color(0xFF38BDF8)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        en ? 'Tobi Super Tools Suite' : 'منصة أدوات توبي المتقدمة',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      en ? '${tools.length} tools' : '${tools.length} أداة',
                      style: TextStyle(
                        color: palette.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: en ? 'Search any tool...' : 'ابحث عن أي أداة...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 19),
                    suffixIcon: query.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() {});
                            },
                          ),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  ),
                ),
              ),
              Expanded(
                child: tools.isEmpty
                    ? Center(
                        child: Text(
                          en ? 'No matching tools found' : 'لا توجد أداة مطابقة للبحث',
                          style: TextStyle(color: palette.textMuted),
                        ),
                      )
                    : GridView.builder(
                        controller: scrollCtrl,
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 22),
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 156,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 1.0,
                        ),
                        itemCount: tools.length,
                        itemBuilder: (_, idx) {
                          final t = tools[idx];
                          final accent = palette.resolveAccent(t.color);
                          return FadeSlideIn(
                            key: ValueKey('tool_${t.labelEn}_$query'),
                            delay: Duration(milliseconds: (idx * 25).clamp(0, 220)),
                            duration: const Duration(milliseconds: 240),
                            offset: const Offset(0, 10),
                            child: PressScale(
                              child: Material(
                                color: palette.surfaceHigh,
                                borderRadius: BorderRadius.circular(18),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(18),
                                  onTap: () {
                                    Navigator.of(context).pop();
                                    t.onTap();
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(color: accent.withValues(alpha: 0.34)),
                                    ),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(10),
                                          decoration: BoxDecoration(
                                            color: accent.withValues(alpha: 0.15),
                                            borderRadius: BorderRadius.circular(13),
                                          ),
                                          child: Icon(t.icon, color: accent, size: 22),
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          t.label(en),
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: palette.textPrimary,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 12,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          t.hint(en),
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: palette.textMuted,
                                            fontSize: 10.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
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
