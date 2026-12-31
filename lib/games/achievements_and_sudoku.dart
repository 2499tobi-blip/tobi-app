import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../settings/app_preferences.dart';

class AchievementBadge {
  const AchievementBadge({
    required this.id,
    required this.titleAr,
    required this.titleEn,
    required this.descAr,
    required this.descEn,
    required this.icon,
    required this.color,
    required this.unlocked,
  });

  final String id;
  final String titleAr;
  final String titleEn;
  final String descAr;
  final String descEn;
  final IconData icon;
  final Color color;
  final bool unlocked;
}

Future<void> showAchievementsSheet(BuildContext context) async {
  final prefs = await SharedPreferences.getInstance();
  final focusMins = prefs.getInt('tobi.pomodoro.minutes.v1') ?? 0;
  final hasPad = (prefs.getString('tobi.writing.pad.v1') ?? '').trim().isNotEmpty;
  final hasSm2 = (prefs.getString('tobi.sm2.cards.v1') ?? '').trim().isNotEmpty;
  final hasPlan = (prefs.getString('tobi.study.planner.v1') ?? '').trim().isNotEmpty;
  final hasBm = (prefs.getString('tobi.chat.bookmarks.v1') ?? '').trim().isNotEmpty;
  final hasPin = (prefs.getString('tobi.app.pin.hash.v1') ?? '').trim().isNotEmpty;

  final badges = [
    AchievementBadge(
      id: 'first_focus',
      titleAr: 'بداية التركيز',
      titleEn: 'Deep Focus Starter',
      descAr: 'أكمل جلسة بومودورو واحدة على الأقل',
      descEn: 'Complete at least one Pomodoro session',
      icon: Icons.timer_rounded,
      color: const Color(0xFFF43F5E),
      unlocked: focusMins > 0,
    ),
    AchievementBadge(
      id: 'writer',
      titleAr: 'كاتب توبي',
      titleEn: 'Tobi Writer',
      descAr: 'دوّن أول ملاحظة في دفتر الكتابة',
      descEn: 'Save a note in the Writing Pad',
      icon: Icons.edit_document,
      color: const Color(0xFF818CF8),
      unlocked: hasPad,
    ),
    AchievementBadge(
      id: 'sm2',
      titleAr: 'بطل التكرار المتباعد',
      titleEn: 'Memory Master',
      descAr: 'راجع بطاقة استذكار بنظام SM-2',
      descEn: 'Review a flashcard using SM-2',
      icon: Icons.style_rounded,
      color: const Color(0xFF38BDF8),
      unlocked: hasSm2,
    ),
    AchievementBadge(
      id: 'planner',
      titleAr: 'مخطط ذكي',
      titleEn: 'Study Strategist',
      descAr: 'أنشئ جدول مذاكرة أسبوعياً',
      descEn: 'Generate a weekly study plan',
      icon: Icons.calendar_month_rounded,
      color: const Color(0xFF10B981),
      unlocked: hasPlan,
    ),
    AchievementBadge(
      id: 'collector',
      titleAr: 'جامع الفوائد',
      titleEn: 'Curator',
      descAr: 'ثبّت أول إجابة في المحفوظات',
      descEn: 'Bookmark an AI answer',
      icon: Icons.bookmarks_rounded,
      color: const Color(0xFFF59E0B),
      unlocked: hasBm,
    ),
    AchievementBadge(
      id: 'guardian',
      titleAr: 'حارس الخصوصية',
      titleEn: 'Privacy Guardian',
      descAr: 'فعّل قفل التطبيق برمز PIN',
      descEn: 'Enable PIN App Lock',
      icon: Icons.lock_rounded,
      color: const Color(0xFF14B8A6),
      unlocked: hasPin,
    ),
  ];

  if (!context.mounted) return;
  final appPrefs = AppPreferencesController.instance;
  final en = appPrefs.isEnglish;
  final palette = TobiSurfaceColors.of(appPrefs.isLightMode);
  final unlockedCount = badges.where((b) => b.unlocked).length;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: Container(
        margin: const EdgeInsets.all(14),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: palette.hairline),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.emoji_events_rounded, color: Color(0xFFF59E0B)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      en ? 'Badges & Achievements' : 'الشارات والإنجازات',
                      style: TextStyle(color: palette.textPrimary, fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                  ),
                  Chip(label: Text('$unlockedCount / ${badges.length}'), visualDensity: VisualDensity.compact),
                ],
              ),
              const SizedBox(height: 12),
              for (final b in badges)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: b.unlocked ? b.color.withValues(alpha: 0.12) : palette.surfaceHigh,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: b.unlocked ? b.color.withValues(alpha: 0.5) : palette.hairline),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: b.unlocked ? b.color.withValues(alpha: 0.22) : palette.chipFill,
                        child: Icon(b.icon, color: b.unlocked ? b.color : palette.textMuted, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(en ? b.titleEn : b.titleAr, style: TextStyle(color: palette.textPrimary, fontWeight: FontWeight.w800, fontSize: 13.5)),
                            Text(en ? b.descEn : b.descAr, style: TextStyle(color: palette.textMuted, fontSize: 11.5)),
                          ],
                        ),
                      ),
                      Icon(b.unlocked ? Icons.verified_rounded : Icons.lock_outline_rounded, color: b.unlocked ? b.color : palette.textMuted, size: 19),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Real interactive 4x4 Sudoku bonus mini-game for the Offline Arcade.
class MiniSudokuScreen extends StatefulWidget {
  const MiniSudokuScreen({super.key, this.onWin});
  final ValueChanged<int>? onWin;

  @override
  State<MiniSudokuScreen> createState() => _MiniSudokuScreenState();
}

class _MiniSudokuScreenState extends State<MiniSudokuScreen> {
  static const List<int> _solution = [1, 2, 3, 4, 3, 4, 1, 2, 2, 1, 4, 3, 4, 3, 2, 1];
  static const List<bool> _fixed = [
    true, false, true, false,
    false, true, false, true,
    true, false, false, true,
    false, true, true, false,
  ];
  late List<int> _board;
  int _selected = 1;
  bool _won = false;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  void _reset() {
    setState(() {
      _board = [for (var i = 0; i < 16; i++) _fixed[i] ? _solution[i] : 0];
      _won = false;
      _selected = _fixed.indexWhere((f) => !f);
    });
  }

  void _place(int num) {
    if (_won || _fixed[_selected]) return;
    setState(() {
      _board[_selected] = num;
      final done = List.generate(16, (i) => _board[i] == _solution[i]).every((ok) => ok);
      if (done) {
        _won = true;
        widget.onWin?.call(100);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final en = AppPreferencesController.instance.isEnglish;
    final palette = TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode);
    const accent = Color(0xFF10B981);

    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        backgroundColor: palette.canvas,
        appBar: AppBar(
          title: Text(en ? 'Sudoku 4×4' : 'سودوكو الذكاء 4×4'),
          actions: [
            IconButton(onPressed: _reset, icon: const Icon(Icons.refresh_rounded)),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_won)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text(
                      en ? '🎉 Solved! +100 pts' : '🎉 أحسنت! حللت اللغز بالكامل (+100 نقطة)',
                      style: const TextStyle(color: accent, fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                  ),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                  ),
                  itemCount: 16,
                  itemBuilder: (_, i) {
                    final isSel = i == _selected;
                    final val = _board[i];
                    final wrong = val != 0 && val != _solution[i];
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: _fixed[i] ? null : () => setState(() => _selected = i),
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: _fixed[i]
                              ? palette.surfaceHigh
                              : (isSel ? accent.withValues(alpha: 0.22) : palette.surface),
                          border: Border.all(
                            color: wrong
                                ? const Color(0xFFF43F5E)
                                : (isSel ? accent : palette.hairline),
                            width: isSel ? 2 : 1,
                          ),
                        ),
                        child: Text(
                          val == 0 ? '' : '$val',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: wrong
                                ? const Color(0xFFF43F5E)
                                : (_fixed[i] ? palette.textPrimary : accent),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final n in [1, 2, 3, 4])
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: FilledButton(
                          onPressed: () => _place(n),
                          style: FilledButton.styleFrom(
                            backgroundColor: accent,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(54, 48),
                          ),
                          child: Text('$n', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
