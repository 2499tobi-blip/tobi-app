import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../settings/app_preferences.dart';
import 'achievements_and_sudoku.dart';
import 'daily_challenge.dart';
import 'game_card_art.dart';

class OfflineGameDef {
  const OfflineGameDef({
    required this.id,
    required this.title,
    required this.titleEn,
    required this.subtitle,
    required this.subtitleEn,
    required this.category,
    required this.icon,
    required this.color,
    required this.builder,
  });

  final String id;
  final String title;
  final String titleEn;
  final String subtitle;
  final String subtitleEn;
  final String category; // 'strategy' | 'memory' | 'speed'
  final IconData icon;
  final Color color;
  final Widget Function(ValueChanged<int> onHighScore) builder;

  String localizedTitle(bool isEnglish) => isEnglish ? titleEn : title;
  String localizedSubtitle(bool isEnglish) => isEnglish ? subtitleEn : subtitle;
}

class OfflineGamesHubScreen extends StatefulWidget {
  const OfflineGamesHubScreen({
    super.key,
    this.isOffline = false,
    this.embedded = false,
  });

  final bool isOffline;
  final bool embedded;

  @override
  State<OfflineGamesHubScreen> createState() => _OfflineGamesHubScreenState();
}

class _OfflineGamesHubScreenState extends State<OfflineGamesHubScreen> {
  final Map<String, int> _highScores = {};
  String? _openedCategory;

  late final List<OfflineGameDef> _games = [
    OfflineGameDef(
      id: 'xo',
      title: '1. إكس أو (X-O)',
      titleEn: '1. Tic-Tac-Toe (X-O)',
      subtitle: 'تحدَّ ذكاء توبي',
      subtitleEn: 'Challenge Tobi AI',
      category: 'strategy',
      icon: Icons.grid_3x3_rounded,
      color: const Color(0xFF38BDF8),
      builder: (onScore) => _TicTacToeGame(onWinScore: onScore),
    ),
    OfflineGameDef(
      id: 'memory',
      title: '2. تطابق الذاكرة',
      titleEn: '2. Memory Match',
      subtitle: 'اكشف الأزواج المتشابهة',
      subtitleEn: 'Find matching pairs',
      category: 'memory',
      icon: Icons.style_rounded,
      color: const Color(0xFFA78BFA),
      builder: (onScore) => _MemoryMatchGame(onWinScore: onScore),
    ),
    OfflineGameDef(
      id: 'snake',
      title: '3. الثعبان النوبي',
      titleEn: '3. Nubian Snake',
      subtitle: 'اجمع الثمار دون الاصطدام',
      subtitleEn: 'Eat fruit & dodge walls',
      category: 'speed',
      icon: Icons.linear_scale_rounded,
      color: const Color(0xFF4ADE80),
      builder: (onScore) => _SnakeGame(onWinScore: onScore),
    ),
    OfflineGameDef(
      id: '2048',
      title: '4. لعبة 2048',
      titleEn: '4. 2048 Puzzle',
      subtitle: 'ادمج الأرقام للوصول لأعلى رقم',
      subtitleEn: 'Merge tiles to win big',
      category: 'strategy',
      icon: Icons.looks_two_rounded,
      color: const Color(0xFFF5B841),
      builder: (onScore) => _Game2048(onWinScore: onScore),
    ),
    OfflineGameDef(
      id: 'guess',
      title: '5. تخمين الرقم السري',
      titleEn: '5. Secret Number',
      subtitle: 'احزر الرقم من 1 إلى 100',
      subtitleEn: 'Guess 1 to 100 smartly',
      category: 'strategy',
      icon: Icons.pin_rounded,
      color: const Color(0xFF2DD4BF),
      builder: (onScore) => _NumberGuessGame(onWinScore: onScore),
    ),
    OfflineGameDef(
      id: 'scramble',
      title: '6. كلمات مبعثرة',
      titleEn: '6. Word Scramble',
      subtitle: 'رتّب الحروف لاكتشاف الكلمة',
      subtitleEn: 'Unscramble hidden words',
      category: 'memory',
      icon: Icons.spellcheck_rounded,
      color: const Color(0xFFFB7185),
      builder: (onScore) => _WordScrambleGame(onWinScore: onScore),
    ),
    OfflineGameDef(
      id: 'math',
      title: '7. برق الحساب السريع',
      titleEn: '7. Math Blitz',
      subtitle: 'سباق 45 ثانية في الرياضيات',
      subtitleEn: '45s mental math sprint',
      category: 'speed',
      icon: Icons.calculate_rounded,
      color: const Color(0xFF60A5FA),
      builder: (onScore) => _MathBlitzGame(onWinScore: onScore),
    ),
    OfflineGameDef(
      id: 'reaction',
      title: '8. صيد النجوم السريع',
      titleEn: '8. Star Catcher',
      subtitle: 'اقبض على النجمة قبل اختفائها',
      subtitleEn: 'Tap fast stars on time',
      category: 'speed',
      icon: Icons.star_rounded,
      color: const Color(0xFFFBBF24),
      builder: (onScore) => _ReactionTapperGame(onWinScore: onScore),
    ),
    OfflineGameDef(
      id: 'rps',
      title: '9. حجر ورقة مقص',
      titleEn: '9. Rock Paper Scissors',
      subtitle: 'جولات سريعة ضد توبي',
      subtitleEn: 'Quick rounds vs Tobi',
      category: 'strategy',
      icon: Icons.front_hand_rounded,
      color: const Color(0xFFF472B6),
      builder: (onScore) => _RockPaperScissorsGame(onWinScore: onScore),
    ),
    OfflineGameDef(
      id: 'trivia',
      title: '10. مسابقة المعرفة',
      titleEn: '10. Trivia Quiz',
      subtitle: 'أسئلة عن السودان والعلوم',
      subtitleEn: 'Sudan & science trivia',
      category: 'memory',
      icon: Icons.quiz_rounded,
      color: const Color(0xFF34D399),
      builder: (onScore) => _TriviaQuizGame(onWinScore: onScore),
    ),
  ];

  List<OfflineGameDef> get _filteredGames {
    final cat = _openedCategory ?? 'all';
    if (cat == 'all') return _games;
    return _games.where((g) => g.category == cat).toList();
  }

  @override
  void initState() {
    super.initState();
    _loadScores();
  }

  Future<void> _loadScores() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        for (final g in _games) {
          final v = prefs.getInt('tobi.game.best.${g.id}');
          if (v != null) _highScores[g.id] = v;
        }
      });
    } catch (_) {}
  }

  Future<void> _saveBest(String id, int score) async {
    final prev = _highScores[id] ?? 0;
    if (score <= prev) return;
    if (mounted) setState(() => _highScores[id] = score);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('tobi.game.best.$id', score);
    } catch (_) {}
  }

  void _openGame(OfflineGameDef game) {
    final prefs = AppPreferencesController.instance;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Directionality(
          textDirection: prefs.textDirection,
          child: Scaffold(
            backgroundColor: palette.canvas,
            appBar: AppBar(
              backgroundColor: palette.canvas,
              foregroundColor: palette.textPrimary,
              surfaceTintColor: Colors.transparent,
              title: Text(game.localizedTitle(prefs.isEnglish)),
            ),
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: game.builder((s) => _saveBest(game.id, s)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    return AnimatedBuilder(
      animation: prefs,
      builder: (context, _) {
        final en = prefs.isEnglish;
        final palette = TobiSurfaceColors.of(prefs.isLightMode);
        final games = _filteredGames;
        final accent = palette.resolveAccent(
          widget.isOffline
              ? const Color(0xFFF59E0B)
              : const Color(0xFF38BDF8),
        );
        final isRtl = Directionality.of(context) == TextDirection.rtl;

        final categoryDefs = [
          (
            id: 'daily',
            title: en ? 'Daily Challenge & Sudoku 4×4' : 'التحدي اليومي وسودوكو 4×4',
            sub: en ? 'Daily puzzle, Sudoku & badges' : 'تحدي اليوم، سودوكو، والإنجازات',
            icon: Icons.emoji_events_rounded,
            color: const Color(0xFFF59E0B),
          ),
          (
            id: 'strategy',
            title: en ? 'Strategy' : 'ألعاب الذكاء والتخطيط',
            sub: en ? 'X-O, 2048, Sudoku, RPS' : 'إكس أو (X-O)، 2048، سودوكو، حجر ورقة مقص',
            icon: Icons.psychology_rounded,
            color: const Color(0xFF38BDF8),
          ),
          (
            id: 'memory',
            title: en ? 'Memory & Quiz' : 'ألعاب الذاكرة والمعرفة',
            sub: en ? 'Memory Match, Number Challenge, Trivia' : 'تطابق الذاكرة، الأرقام، مسابقة المعرفة',
            icon: Icons.auto_awesome_rounded,
            color: const Color(0xFFA78BFA),
          ),
          (
            id: 'speed',
            title: en ? 'Speed & Reflex' : 'ألعاب السرعة والتحدي',
            sub: en ? 'Nubian Snake, Star Catcher, Nile Paint' : 'الثعبان النوبي، صائد النجوم، تلوين النيل',
            icon: Icons.bolt_rounded,
            color: const Color(0xFF4ADE80),
          ),
          (
            id: 'all',
            title: en ? 'All Games (10)' : 'عرض جميع الألعاب (10)',
            sub: en ? 'Browse every offline game' : 'تصفح كل الألعاب المتاحة أوفلاين',
            icon: Icons.apps_rounded,
            color: const Color(0xFFF472B6),
          ),
        ];

        final activeCategoryMeta = _openedCategory == null
            ? null
            : categoryDefs.firstWhere(
                (c) => c.id == _openedCategory,
                orElse: () => categoryDefs.last,
              );

        final content = SafeArea(
          top: !widget.embedded,
          bottom: !widget.embedded,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 920),
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
                  widget.embedded ? 104 : 24,
                ),
                children: [
                  if (_openedCategory == null) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (widget.embedded) ...[
                                Text(
                                  en
                                      ? 'Tobi Offline Arcade (10 Games)'
                                      : 'ألعاب توبي الأوفلاين (10 ألعاب)',
                                  style: TextStyle(
                                    color: palette.textPrimary,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 3),
                              ],
                              Text(
                                en
                                    ? 'Tap a category to open games inside'
                                    : 'اختر أي قسم لعرض ألعابه بالداخل',
                                style: TextStyle(
                                  color: palette.textMuted,
                                  fontSize: 12.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (widget.isOffline)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: accent.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Text(
                              en ? 'Offline Ready' : 'جاهز أوفلاين',
                              style: TextStyle(
                                color: accent,
                                fontSize: 11.2,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    for (final cat in categoryDefs) ...[
                      _GamesHubTile(
                        icon: cat.icon,
                        accent: palette.resolveAccent(cat.color),
                        title: cat.title,
                        subtitle: cat.sub,
                        palette: palette,
                        isRtl: isRtl,
                        onTap: () => setState(() => _openedCategory = cat.id),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ] else ...[
                    Row(
                      children: [
                        TextButton.icon(
                          onPressed: () =>
                              setState(() => _openedCategory = null),
                          icon: Icon(
                            isRtl
                                ? Icons.arrow_forward_rounded
                                : Icons.arrow_back_rounded,
                            size: 18,
                          ),
                          label: Text(en ? 'Categories' : 'الفئات'),
                          style: TextButton.styleFrom(
                            foregroundColor: accent,
                            backgroundColor: accent.withValues(alpha: 0.12),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            activeCategoryMeta?.title ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (_openedCategory == 'daily') ...[
                      Builder(
                        builder: (context) {
                          final now = DateTime.now();
                          final daySeed =
                              now.year * 1000 + now.month * 40 + now.day;
                          final dailyIdx = daySeed % _games.length;
                          final dailyGame = _games[dailyIdx];
                          return ArcadeExtrasBar(
                            dailyGameTitle: dailyGame.localizedTitle(en),
                            dailyGameIndex: dailyIdx,
                            highScores: _highScores,
                            onPlayDaily: () => _openGame(dailyGame),
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      _GamesHubTile(
                        icon: Icons.grid_4x4_rounded,
                        accent: const Color(0xFF10B981),
                        title: en ? 'Sudoku 4×4' : 'سودوكو 4×4',
                        subtitle: en
                            ? 'Quick 4×4 logic grid puzzle'
                            : 'ألغاز الأرقام السريعة بدون إنترنت',
                        palette: palette,
                        isRtl: isRtl,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const MiniSudokuScreen(),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      _GamesHubTile(
                        icon: Icons.emoji_events_rounded,
                        accent: const Color(0xFFF59E0B),
                        title: en ? 'Badges' : 'الإنجازات',
                        subtitle: en
                            ? 'View your arcade trophies & milestones'
                            : 'عرض أوسمة الإنجاز ونقاط الألعاب',
                        palette: palette,
                        isRtl: isRtl,
                        onTap: () => showAchievementsSheet(context),
                      ),
                    ] else
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 260,
                          mainAxisSpacing: 14,
                          crossAxisSpacing: 14,
                          mainAxisExtent: 174,
                        ),
                        itemCount: games.length,
                        itemBuilder: (context, index) {
                          final g = games[index];
                          return _ArcadeGameCard(
                            key: ValueKey('game_${g.id}_$_openedCategory'),
                            game: g,
                            index: index,
                            bestScore: _highScores[g.id],
                            isEnglish: en,
                            palette: palette,
                            onTap: () => _openGame(g),
                          );
                        },
                      ),
                  ],
                ],
              ),
            ),
          ),
        );
        if (widget.embedded) return content;
        return Directionality(
          textDirection: prefs.textDirection,
          child: Scaffold(
            backgroundColor: palette.canvas,
            appBar: AppBar(
              backgroundColor: palette.canvas,
              foregroundColor: palette.textPrimary,
              surfaceTintColor: Colors.transparent,
              title: Text(
                en
                    ? 'Tobi Offline Arcade (10 Games)'
                    : 'ألعاب توبي الأوفلاين (10 ألعاب)',
              ),
            ),
            body: content,
          ),
        );
      },
    );
  }
}

class _GamesHubTile extends StatelessWidget {
  const _GamesHubTile({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
    required this.palette,
    required this.isRtl,
    required this.onTap,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final TobiSurfaceColors palette;
  final bool isRtl;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: palette.hairline.withValues(alpha: 0.72),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: accent.withValues(alpha: 0.3)),
                ),
                child: Icon(icon, color: accent, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textMuted,
                        fontSize: 11.8,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                isRtl
                    ? Icons.chevron_left_rounded
                    : Icons.chevron_right_rounded,
                color: palette.textMuted,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ArcadeGameCard extends StatefulWidget {
  const _ArcadeGameCard({
    super.key,
    required this.game,
    required this.index,
    required this.bestScore,
    required this.isEnglish,
    required this.palette,
    required this.onTap,
  });

  final OfflineGameDef game;
  final int index;
  final int? bestScore;
  final bool isEnglish;
  final TobiSurfaceColors palette;
  final VoidCallback onTap;

  @override
  State<_ArcadeGameCard> createState() => _ArcadeGameCardState();
}

class _ArcadeGameCardState extends State<_ArcadeGameCard> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final g = widget.game;
    final palette = widget.palette;
    final accent = palette.resolveAccent(g.color);
    final delayMs = (widget.index * 45).clamp(0, 320);

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 360 + delayMs),
      curve: Curves.easeOutBack,
      builder: (context, anim, child) {
        final safeOpacity = anim.clamp(0.0, 1.0);
        return Opacity(
          opacity: safeOpacity,
          child: Transform.translate(
            offset: Offset(0, 18 * (1.0 - anim)),
            child: child,
          ),
        );
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _pressed ? 0.96 : (_hovered ? 1.025 : 1.0),
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 210),
              curve: Curves.easeOutCubic,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: palette.isLight
                      ? [
                          accent.withValues(alpha: _hovered ? 0.16 : 0.09),
                          Colors.white,
                          Colors.white,
                        ]
                      : [
                          g.color.withValues(alpha: _hovered ? 0.22 : 0.12),
                          const Color(0xFF1A1C22),
                          const Color(0xFF15161B),
                        ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: _hovered
                      ? accent.withValues(alpha: 0.85)
                      : accent.withValues(alpha: palette.isLight ? 0.26 : 0.24),
                  width: _hovered ? 1.5 : 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: _hovered
                        ? accent.withValues(alpha: palette.isLight ? 0.22 : 0.26)
                        : Colors.black.withValues(alpha: palette.isLight ? 0.05 : 0.22),
                    blurRadius: _hovered ? 22 : 12,
                    offset: Offset(0, _hovered ? 8 : 4),
                  ),
                ],
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: GameCardArtPainter(
                        gameId: g.id,
                        color: accent,
                        isLight: palette.isLight,
                        hovered: _hovered,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(15),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: accent.withValues(
                                  alpha: palette.isLight ? 0.16 : 0.22,
                                ),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: accent.withValues(alpha: 0.42),
                                ),
                              ),
                              child: Icon(g.icon, color: accent, size: 22),
                            ),
                            const Spacer(),
                            if (widget.bestScore != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF5B841)
                                      .withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: const Color(0xFFF5B841)
                                        .withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.emoji_events_rounded,
                                      size: 12,
                                      color: Color(0xFFF5B841),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      widget.isEnglish
                                          ? 'Best: ${widget.bestScore}'
                                          : 'أعلى: ${widget.bestScore}',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: palette.isLight
                                            ? const Color(0xFFB45309)
                                            : const Color(0xFFFDE047),
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                        const Spacer(),
                        Text(
                          g.localizedTitle(widget.isEnglish),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontWeight: FontWeight.w800,
                            fontSize: 14.5,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          g.localizedSubtitle(widget.isEnglish),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.textMuted,
                            fontSize: 11.8,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Flexible(
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: _hovered
                                      ? accent
                                      : accent.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        widget.isEnglish ? 'Play' : 'العب الآن',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: _hovered
                                              ? (accent.computeLuminance() > 0.45
                                                  ? const Color(0xFF0A192F)
                                                  : Colors.white)
                                              : accent,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(
                                        widget.isEnglish
                                            ? Icons.arrow_forward_rounded
                                            : Icons.arrow_back_rounded,
                                        size: 13,
                                        color: _hovered
                                            ? (accent.computeLuminance() > 0.45
                                                ? const Color(0xFF0A192F)
                                                : Colors.white)
                                            : accent,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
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
    );
  }
}

// 1. Tic-Tac-Toe
class _TicTacToeGame extends StatefulWidget {
  const _TicTacToeGame({required this.onWinScore});
  final ValueChanged<int> onWinScore;

  @override
  State<_TicTacToeGame> createState() => _TicTacToeGameState();
}

class _TicTacToeGameState extends State<_TicTacToeGame> {
  bool get _en => AppPreferencesController.instance.isEnglish;
  final List<String> _board = List.filled(9, '');
  int _wins = 0;
  String _statusKey = 'turn';
  bool _finished = false;

  String get _status => switch (_statusKey) {
        'win' => _en ? 'Awesome! You beat Tobi!' : 'أحسنت! لقد تغلّبت على توبي!',
        'draw' => _en ? 'Nice draw!' : 'تعادل ظريف!',
        'lose' => _en
            ? 'Tobi won this round — try again!'
            : 'فاز توبي هذه المرة، حاول مرة أخرى!',
        _ => _en ? 'Your turn (You are X)' : 'دورك يا بطل (أنت X)',
      };

  static const _lines = [
    [0, 1, 2],
    [3, 4, 5],
    [6, 7, 8],
    [0, 3, 6],
    [1, 4, 7],
    [2, 5, 8],
    [0, 4, 8],
    [2, 4, 6],
  ];

  String? _winner() {
    for (final line in _lines) {
      final a = _board[line[0]];
      if (a.isNotEmpty && a == _board[line[1]] && a == _board[line[2]]) {
        return a;
      }
    }
    return null;
  }

  void _tapCell(int idx) {
    if (_finished || _board[idx].isNotEmpty) return;
    setState(() {
      _board[idx] = 'X';
      final w = _winner();
      if (w == 'X') {
        _wins += 10;
        widget.onWinScore(_wins);
        _statusKey = 'win';
        _finished = true;
        return;
      }
      if (!_board.contains('')) {
        _statusKey = 'draw';
        _finished = true;
        return;
      }
      final aiMove = _pickAiMove();
      _board[aiMove] = 'O';
      final w2 = _winner();
      if (w2 == 'O') {
        _statusKey = 'lose';
        _finished = true;
      } else if (!_board.contains('')) {
        _statusKey = 'draw';
        _finished = true;
      }
    });
  }

  int _pickAiMove() {
    for (final mark in ['O', 'X']) {
      for (final line in _lines) {
        final vals = line.map((i) => _board[i]).toList();
        if (vals.where((v) => v == mark).length == 2 && vals.contains('')) {
          return line[vals.indexOf('')];
        }
      }
    }
    if (_board[4].isEmpty) return 4;
    final empty = [for (var i = 0; i < 9; i++) if (_board[i].isEmpty) i];
    return empty[math.Random().nextInt(empty.length)];
  }

  void _reset() {
    setState(() {
      _board.fillRange(0, 9, '');
      _finished = false;
      _statusKey = 'turn';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          _en ? 'Score: $_wins  •  $_status' : 'النقاط: $_wins  •  $_status',
          style: const TextStyle(color: Color(0xFFF5B841), fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: 1,
              child: GridView.builder(
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                ),
                itemCount: 9,
                itemBuilder: (_, i) => InkWell(
                  onTap: () => _tapCell(i),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF13203A),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      _board[i],
                      style: TextStyle(
                        fontSize: 42,
                        fontWeight: FontWeight.w800,
                        color: _board[i] == 'X'
                            ? const Color(0xFF38BDF8)
                            : const Color(0xFFF5B841),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: _reset,
          icon: const Icon(Icons.refresh_rounded),
          label: Text(_en ? 'New Round' : 'جولة جديدة'),
        ),
      ],
    );
  }
}

// 2. Memory Match
class _MemoryMatchGame extends StatefulWidget {
  const _MemoryMatchGame({required this.onWinScore});
  final ValueChanged<int> onWinScore;

  @override
  State<_MemoryMatchGame> createState() => _MemoryMatchGameState();
}

class _MemoryMatchGameState extends State<_MemoryMatchGame> {
  static const _icons = ['🌴', '🦁', '⭐', '💎', '🚀', '🎵', '🔥', '☕'];
  late List<String> _cards;
  final Set<int> _matched = {};
  final List<int> _flipped = [];
  int _moves = 0;
  bool _lock = false;

  @override
  void initState() {
    super.initState();
    _initDeck();
  }

  void _initDeck() {
    _cards = [..._icons, ..._icons]..shuffle();
    _matched.clear();
    _flipped.clear();
    _moves = 0;
    _lock = false;
  }

  void _tapCard(int i) {
    if (_lock || _matched.contains(i) || _flipped.contains(i)) return;
    setState(() {
      _flipped.add(i);
      if (_flipped.length == 2) {
        _moves += 1;
        final a = _flipped[0];
        final b = _flipped[1];
        if (_cards[a] == _cards[b]) {
          _matched..add(a)..add(b);
          _flipped.clear();
          if (_matched.length == _cards.length) {
            final score = math.max(10, 100 - _moves * 3);
            widget.onWinScore(score);
          }
        } else {
          _lock = true;
          Future.delayed(const Duration(milliseconds: 650), () {
            if (!mounted) return;
            setState(() {
              _flipped.clear();
              _lock = false;
            });
          });
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final en = AppPreferencesController.instance.isEnglish;
    final won = _matched.length == _cards.length;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          won
              ? (en
                  ? 'Awesome! Finished in $_moves moves!'
                  : 'عاش يا بطل! كملت في $_moves محاولة!')
              : (en
                  ? 'Moves: $_moves  •  Pairs: ${_matched.length ~/ 2}/8'
                  : 'المحاولات: $_moves  •  الأزواج: ${_matched.length ~/ 2}/8'),
          style: const TextStyle(color: Color(0xFFA78BFA), fontSize: 15, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: 1,
              child: GridView.builder(
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                ),
                itemCount: 16,
                itemBuilder: (_, i) {
                  final visible = _matched.contains(i) || _flipped.contains(i);
                  return InkWell(
                    onTap: () => _tapCard(i),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      decoration: BoxDecoration(
                        color: visible ? const Color(0xFF1F2F4F) : const Color(0xFF111B2E),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _matched.contains(i)
                              ? const Color(0xFF4ADE80)
                              : Colors.white.withValues(alpha: 0.14),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(visible ? _cards[i] : '؟', style: const TextStyle(fontSize: 28)),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () => setState(_initDeck),
          icon: const Icon(Icons.refresh_rounded),
          label: Text(en ? 'Shuffle Cards' : 'إعادة خلط البطاقات'),
        ),
      ],
    );
  }
}

// 3. Snake Game
class _SnakeGame extends StatefulWidget {
  const _SnakeGame({required this.onWinScore});
  final ValueChanged<int> onWinScore;

  @override
  State<_SnakeGame> createState() => _SnakeGameState();
}

class _SnakeGameState extends State<_SnakeGame> {
  static const _grid = 14;
  List<PointInt> _snake = const [PointInt(7, 7), PointInt(6, 7), PointInt(5, 7)];
  PointInt _dir = const PointInt(1, 0);
  PointInt _food = const PointInt(10, 7);
  Timer? _timer;
  bool _alive = true;
  bool _running = false;
  int _score = 0;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startOrRestart() {
    _timer?.cancel();
    setState(() {
      _snake = [const PointInt(7, 7), const PointInt(6, 7), const PointInt(5, 7)];
      _dir = const PointInt(1, 0);
      _food = const PointInt(10, 7);
      _score = 0;
      _alive = true;
      _running = true;
    });
    _timer = Timer.periodic(const Duration(milliseconds: 210), (_) => _tick());
  }

  void _tick() {
    if (!mounted || !_alive || !_running) return;
    final head = _snake.first;
    final next = PointInt(head.x + _dir.x, head.y + _dir.y);
    if (next.x < 0 || next.x >= _grid || next.y < 0 || next.y >= _grid || _snake.contains(next)) {
      _timer?.cancel();
      widget.onWinScore(_score);
      setState(() {
        _alive = false;
        _running = false;
      });
      return;
    }
    setState(() {
      _snake = [next, ..._snake];
      if (next == _food) {
        _score += 10;
        widget.onWinScore(_score);
        final rnd = math.Random();
        var candidate = PointInt(rnd.nextInt(_grid), rnd.nextInt(_grid));
        while (_snake.contains(candidate)) {
          candidate = PointInt(rnd.nextInt(_grid), rnd.nextInt(_grid));
        }
        _food = candidate;
      } else {
        _snake.removeLast();
      }
    });
  }

  void _setDir(int dx, int dy) {
    if (_dir.x == -dx && _dir.y == -dy) return;
    _dir = PointInt(dx, dy);
  }

  @override
  Widget build(BuildContext context) {
    final en = AppPreferencesController.instance.isEnglish;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          _alive
              ? (en ? 'Score: $_score' : 'النقاط: $_score')
              : (en
                  ? 'Game Over! Score: $_score'
                  : 'انتهت اللعبة! نقاطك: $_score'),
          style: const TextStyle(color: Color(0xFF4ADE80), fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: 1,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFF0D1628),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFF4ADE80).withValues(alpha: 0.45)),
                ),
                child: GridView.builder(
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: _grid,
                    mainAxisSpacing: 2,
                    crossAxisSpacing: 2,
                  ),
                  itemCount: _grid * _grid,
                  itemBuilder: (_, idx) {
                    final pt = PointInt(idx % _grid, idx ~/ _grid);
                    final isHead = _snake.first == pt;
                    final isBody = !isHead && _snake.contains(pt);
                    final isFood = _food == pt;
                    return Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: isHead
                            ? const Color(0xFF4ADE80)
                            : isBody
                                ? const Color(0xFF15803D)
                                : isFood
                                    ? const Color(0xFFF5B841)
                                    : const Color(0xFF13203A),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton.filledTonal(onPressed: () => _setDir(1, 0), icon: const Icon(Icons.arrow_forward_rounded)),
            IconButton.filledTonal(onPressed: () => _setDir(0, -1), icon: const Icon(Icons.arrow_upward_rounded)),
            IconButton.filledTonal(onPressed: () => _setDir(0, 1), icon: const Icon(Icons.arrow_downward_rounded)),
            IconButton.filledTonal(onPressed: () => _setDir(-1, 0), icon: const Icon(Icons.arrow_back_rounded)),
            const SizedBox(width: 12),
            FilledButton.icon(
              onPressed: _startOrRestart,
              icon: Icon(_running ? Icons.refresh_rounded : Icons.play_arrow_rounded),
              label: Text(_running
                  ? (en ? 'Restart' : 'إعادة')
                  : (en ? 'Start' : 'ابدأ')),
            ),
          ],
        ),
      ],
    );
  }
}

class PointInt {
  const PointInt(this.x, this.y);
  final int x;
  final int y;

  @override
  bool operator ==(Object other) => other is PointInt && x == other.x && y == other.y;

  @override
  int get hashCode => Object.hash(x, y);
}

// 4. 2048
class _Game2048 extends StatefulWidget {
  const _Game2048({required this.onWinScore});
  final ValueChanged<int> onWinScore;

  @override
  State<_Game2048> createState() => _Game2048State();
}

class _Game2048State extends State<_Game2048> {
  late List<List<int>> _grid;
  int _score = 0;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  void _reset() {
    _grid = List.generate(4, (_) => List.filled(4, 0));
    _score = 0;
    _spawn();
    _spawn();
  }

  void _spawn() {
    final empties = <(int, int)>[];
    for (var r = 0; r < 4; r++) {
      for (var c = 0; c < 4; c++) {
        if (_grid[r][c] == 0) empties.add((r, c));
      }
    }
    if (empties.isEmpty) return;
    final pick = empties[math.Random().nextInt(empties.length)];
    _grid[pick.$1][pick.$2] = math.Random().nextInt(10) == 0 ? 4 : 2;
  }

  List<int> _slideRow(List<int> row) {
    final nonZero = row.where((e) => e != 0).toList();
    final out = <int>[];
    var i = 0;
    while (i < nonZero.length) {
      if (i + 1 < nonZero.length && nonZero[i] == nonZero[i + 1]) {
        final merged = nonZero[i] * 2;
        out.add(merged);
        _score += merged;
        i += 2;
      } else {
        out.add(nonZero[i]);
        i += 1;
      }
    }
    while (out.length < 4) {
      out.add(0);
    }
    return out;
  }

  void _move(String dir) {
    final before = _grid.map((r) => [...r]).toList();
    setState(() {
      if (dir == 'left') {
        for (var r = 0; r < 4; r++) {
          _grid[r] = _slideRow(_grid[r]);
        }
      } else if (dir == 'right') {
        for (var r = 0; r < 4; r++) {
          _grid[r] = _slideRow(_grid[r].reversed.toList()).reversed.toList();
        }
      } else if (dir == 'up') {
        for (var c = 0; c < 4; c++) {
          final col = _slideRow([for (var r = 0; r < 4; r++) _grid[r][c]]);
          for (var r = 0; r < 4; r++) {
            _grid[r][c] = col[r];
          }
        }
      } else {
        for (var c = 0; c < 4; c++) {
          final col = _slideRow([for (var r = 3; r >= 0; r--) _grid[r][c]]).reversed.toList();
          for (var r = 0; r < 4; r++) {
            _grid[r][c] = col[r];
          }
        }
      }
      var changed = false;
      for (var r = 0; r < 4; r++) {
        for (var c = 0; c < 4; c++) {
          if (before[r][c] != _grid[r][c]) changed = true;
        }
      }
      if (changed) {
        _spawn();
        widget.onWinScore(_score);
      }
    });
  }

  Color _tileColor(int v) => switch (v) {
        0 => const Color(0xFF13203A),
        2 => const Color(0xFF1E3A5F),
        4 => const Color(0xFF254E7A),
        8 => const Color(0xFFD97706),
        16 => const Color(0xFFEA580C),
        32 => const Color(0xFFDC2626),
        64 => const Color(0xFFBE185D),
        _ => const Color(0xFFF5B841),
      };

  @override
  Widget build(BuildContext context) {
    final en = AppPreferencesController.instance.isEnglish;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(en ? 'Score: $_score' : 'النقاط: $_score', style: const TextStyle(color: Color(0xFFF5B841), fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: 1,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: GridView.builder(
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                  ),
                  itemCount: 16,
                  itemBuilder: (_, idx) {
                    final val = _grid[idx ~/ 4][idx % 4];
                    return Container(
                      decoration: BoxDecoration(
                        color: _tileColor(val),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        val == 0 ? '' : '$val',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 22),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton.filledTonal(onPressed: () => _move('left'), icon: const Icon(Icons.arrow_back_rounded)),
              IconButton.filledTonal(onPressed: () => _move('up'), icon: const Icon(Icons.arrow_upward_rounded)),
              IconButton.filledTonal(onPressed: () => _move('down'), icon: const Icon(Icons.arrow_downward_rounded)),
              IconButton.filledTonal(onPressed: () => _move('right'), icon: const Icon(Icons.arrow_forward_rounded)),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: () => setState(_reset),
                icon: const Icon(Icons.refresh_rounded),
                label: Text(en ? 'New' : 'جديد'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// 5. Number Guess
class _NumberGuessGame extends StatefulWidget {
  const _NumberGuessGame({required this.onWinScore});
  final ValueChanged<int> onWinScore;

  @override
  State<_NumberGuessGame> createState() => _NumberGuessGameState();
}

class _NumberGuessGameState extends State<_NumberGuessGame> {
  bool get _en => AppPreferencesController.instance.isEnglish;
  final _ctrl = TextEditingController();
  late int _secret;
  int _tries = 0;
  String _hint = '';
  bool _won = false;

  @override
  void initState() {
    super.initState();
    _secret = math.Random().nextInt(100) + 1;
    _hint = _en
        ? 'I picked a number between 1 and 100 — take a guess!'
        : 'خمنت رقم بين 1 و 100 — ورينا شطارتك!';
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _check() {
    final g = int.tryParse(_ctrl.text.trim());
    if (g == null || g < 1 || g > 100) {
      setState(() => _hint = _en
          ? 'Enter a valid number from 1 to 100.'
          : 'أدخل رقم صحيح من 1 إلى 100.');
      return;
    }
    setState(() {
      _tries += 1;
      if (g == _secret) {
        _won = true;
        final score = math.max(10, 120 - _tries * 10);
        widget.onWinScore(score);
        _hint = _en
            ? 'Correct! The number was $_secret — solved in $_tries tries!'
            : 'أيوة! الرقم فعلاً $_secret وحليتها في $_tries محاولات!';
      } else if (g < _secret) {
        _hint = (_secret - g <= 5)
            ? (_en ? 'So close! Go just a bit higher.' : 'قريييب شديد! أعلى حبة بسيطة.')
            : (_en ? 'Try higher.' : 'أعلى من كده شوية.');
      } else {
        _hint = (g - _secret <= 5)
            ? (_en ? 'So close! Go just a bit lower.' : 'قريييب شديد! أقل حبة بسيطة.')
            : (_en ? 'Try lower.' : 'أصغر من كده شوية.');
      }
      _ctrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(_hint, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF2DD4BF), fontSize: 17, fontWeight: FontWeight.w700)),
        const SizedBox(height: 18),
        TextField(
          controller: _ctrl,
          keyboardType: TextInputType.number,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            labelText: _en ? 'Enter your guess (1 - 100)' : 'اكتب تخمينك (1 - 100)',
          ),
          onSubmitted: (_) => _check(),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FilledButton(
              onPressed: _won ? null : _check,
              child: Text(_en ? 'Guess' : 'تخمين'),
            ),
            const SizedBox(width: 10),
            OutlinedButton(
              onPressed: () => setState(() {
                _secret = math.Random().nextInt(100) + 1;
                _tries = 0;
                _won = false;
                _hint = _en
                    ? 'New secret number from 1 to 100!'
                    : 'بدأنا رقم جديد من 1 لـ 100!';
              }),
              child: Text(_en ? 'New Number' : 'رقم جديد'),
            ),
          ],
        ),
      ],
    );
  }
}

// 6. Word Scramble
class _WordScrambleGame extends StatefulWidget {
  const _WordScrambleGame({required this.onWinScore});
  final ValueChanged<int> onWinScore;

  @override
  State<_WordScrambleGame> createState() => _WordScrambleGameState();
}

class _WordScrambleGameState extends State<_WordScrambleGame> {
  bool get _en => AppPreferencesController.instance.isEnglish;
  static const _bankAr = [
    ('الخرطوم', 'عاصمة السودان الجميلة'),
    ('النيل', 'أطول نهر يمر بالسودان'),
    ('مروي', 'حضارة الأهرامات السودانية'),
    ('كركدي', 'مشروب سوداني أحمر مشهور'),
    ('امدرمان', 'مدينة التراث والسوق العريق'),
    ('الصحراء', 'تمتد في شمال البلاد'),
    ('الذهب', 'معدن ثمين في أرض السودان'),
    ('توبي', 'مساعدك العربي الذكي'),
  ];
  static const _bankEn = [
    ('KHARTOUM', 'Capital city of Sudan'),
    ('NILE', 'Longest river flowing through Sudan'),
    ('MEROE', 'Ancient kingdom of Sudanese pyramids'),
    ('PLANET', 'Celestial body orbiting a star'),
    ('GALAXY', 'Huge system of stars and dust'),
    ('PYTHON', 'Popular programming language'),
    ('CIPHER', 'Secret code or encryption method'),
    ('TOBI', 'Your smart AI assistant'),
  ];
  List<(String, String)> get _bank => _en ? _bankEn : _bankAr;
  final _ctrl = TextEditingController();
  int _idx = 0;
  int _score = 0;
  String _scrambled = '';
  String _feedback = '';

  @override
  void initState() {
    super.initState();
    _loadWord();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _loadWord() {
    final chars = _bank[_idx].$1.split('')..shuffle();
    _scrambled = chars.join(' - ');
    _ctrl.clear();
  }

  void _check() {
    final guess = _ctrl.text.trim().toLowerCase();
    if (guess == _bank[_idx].$1.toLowerCase()) {
      setState(() {
        _score += 15;
        widget.onWinScore(_score);
        _feedback = _en ? 'Correct! +15 points' : 'صح عليك يا بطل! +15 نقطة';
        _idx = (_idx + 1) % _bank.length;
        _loadWord();
      });
    } else {
      setState(() => _feedback = _en
          ? 'Not quite — check the hint and try again!'
          : 'لسه ما ظبطت، شوف التلميح وحاول تاني!');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(_en ? 'Score: $_score' : 'النقاط: $_score', style: const TextStyle(color: Color(0xFFFB7185), fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: const Color(0xFF13203A), borderRadius: BorderRadius.circular(18)),
          child: Text(_scrambled, style: const TextStyle(color: Color(0xFFF8FAFC), fontSize: 22, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 8),
        Text(_en ? 'Hint: ${_bank[_idx].$2}' : 'تلميح: ${_bank[_idx].$2}', style: const TextStyle(color: Color(0xFF94A3B8))),
        const SizedBox(height: 14),
        TextField(
          controller: _ctrl,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            labelText: _en ? 'Type the unscrambled word' : 'اكتب الكلمة المرتبة',
          ),
          onSubmitted: (_) => _check(),
        ),
        const SizedBox(height: 10),
        if (_feedback.isNotEmpty) Text(_feedback, style: const TextStyle(color: Color(0xFFF5B841))),
        const SizedBox(height: 10),
        FilledButton(onPressed: _check, child: Text(_en ? 'Check' : 'تحقق')),
      ],
    );
  }
}

// 7. Math Blitz
class _MathBlitzGame extends StatefulWidget {
  const _MathBlitzGame({required this.onWinScore});
  final ValueChanged<int> onWinScore;

  @override
  State<_MathBlitzGame> createState() => _MathBlitzGameState();
}

class _MathBlitzGameState extends State<_MathBlitzGame> {
  final _rnd = math.Random();
  Timer? _timer;
  int _secondsLeft = 45;
  int _score = 0;
  bool _active = false;
  String _eq = '';
  int _ans = 0;
  List<int> _choices = const [];

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _start() {
    _timer?.cancel();
    setState(() {
      _secondsLeft = 45;
      _score = 0;
      _active = true;
    });
    _nextProblem();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_secondsLeft <= 1) {
        _timer?.cancel();
        widget.onWinScore(_score);
        setState(() {
          _secondsLeft = 0;
          _active = false;
        });
      } else {
        setState(() => _secondsLeft -= 1);
      }
    });
  }

  void _nextProblem() {
    final a = _rnd.nextInt(15) + 2;
    final b = _rnd.nextInt(12) + 2;
    final op = _rnd.nextInt(3);
    if (op == 0) {
      _eq = '$a + $b = ؟';
      _ans = a + b;
    } else if (op == 1) {
      final hi = math.max(a, b);
      final lo = math.min(a, b);
      _eq = '$hi - $lo = ؟';
      _ans = hi - lo;
    } else {
      final m1 = _rnd.nextInt(9) + 2;
      final m2 = _rnd.nextInt(9) + 2;
      _eq = '$m1 × $m2 = ؟';
      _ans = m1 * m2;
    }
    final opts = <int>{_ans};
    while (opts.length < 4) {
      opts.add(math.max(0, _ans + _rnd.nextInt(11) - 5));
    }
    _choices = opts.toList()..shuffle();
  }

  void _pick(int v) {
    if (!_active) return;
    setState(() {
      if (v == _ans) {
        _score += 10;
        widget.onWinScore(_score);
      } else {
        _score = math.max(0, _score - 3);
      }
      _nextProblem();
    });
  }

  @override
  Widget build(BuildContext context) {
    final en = AppPreferencesController.instance.isEnglish;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          en
              ? 'Time: ${_secondsLeft}s  •  Score: $_score'
              : 'الوقت: $_secondsLeft ث  •  النقاط: $_score',
          style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 18),
        if (!_active)
          FilledButton.icon(
            onPressed: _start,
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(_score > 0
                ? (en
                    ? 'Time up! Score $_score — Play Again'
                    : 'انتهت! النتيجة $_score - العب تاني')
                : (en
                    ? 'Start 45s Challenge'
                    : 'ابدأ تحدي الـ 45 ثانية')),
          )
        else ...[
          Text(_eq, textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800)),
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final c in _choices)
                SizedBox(
                  width: 110,
                  height: 54,
                  child: FilledButton.tonal(
                    onPressed: () => _pick(c),
                    child: Text('$c', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

// 8. Reaction Tapper
class _ReactionTapperGame extends StatefulWidget {
  const _ReactionTapperGame({required this.onWinScore});
  final ValueChanged<int> onWinScore;

  @override
  State<_ReactionTapperGame> createState() => _ReactionTapperGameState();
}

class _ReactionTapperGameState extends State<_ReactionTapperGame> {
  final _rnd = math.Random();
  Timer? _timer;
  int _activeIndex = -1;
  int _seconds = 25;
  int _score = 0;
  bool _running = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _start() {
    _timer?.cancel();
    setState(() {
      _score = 0;
      _seconds = 25;
      _running = true;
      _activeIndex = _rnd.nextInt(12);
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_seconds <= 1) {
        _timer?.cancel();
        widget.onWinScore(_score);
        setState(() {
          _seconds = 0;
          _running = false;
          _activeIndex = -1;
        });
      } else {
        setState(() {
          _seconds -= 1;
          _activeIndex = _rnd.nextInt(12);
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final en = AppPreferencesController.instance.isEnglish;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          en
              ? 'Time: ${_seconds}s  •  Stars: $_score'
              : 'الوقت: $_seconds ث  •  النجوم: $_score',
          style: const TextStyle(color: Color(0xFFFBBF24), fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 14),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
          ),
          itemCount: 12,
          itemBuilder: (_, i) {
            final hot = i == _activeIndex;
            return InkWell(
              onTap: () {
                if (!_running || !hot) return;
                setState(() {
                  _score += 5;
                  widget.onWinScore(_score);
                  _activeIndex = _rnd.nextInt(12);
                });
              },
              borderRadius: BorderRadius.circular(14),
              child: Container(
                decoration: BoxDecoration(
                  color: hot ? const Color(0xFFF5B841) : const Color(0xFF13203A),
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: Icon(
                  hot ? Icons.star_rounded : Icons.circle_outlined,
                  color: hot ? const Color(0xFF070B14) : const Color(0xFF334155),
                  size: 32,
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _running ? null : _start,
          child: Text(_running
              ? (en ? 'Catch the golden star!' : 'اصطاد النجمة الذهبية!')
              : (en ? 'Start Catching' : 'ابدأ الصيد')),
        ),
      ],
    );
  }
}

// 9. Rock Paper Scissors
class _RockPaperScissorsGame extends StatefulWidget {
  const _RockPaperScissorsGame({required this.onWinScore});
  final ValueChanged<int> onWinScore;

  @override
  State<_RockPaperScissorsGame> createState() => _RockPaperScissorsGameState();
}

class _RockPaperScissorsGameState extends State<_RockPaperScissorsGame> {
  bool get _en => AppPreferencesController.instance.isEnglish;
  static const _choicesAr = [('✊', 'حجر'), ('✋', 'ورقة'), ('✌️', 'مقص')];
  static const _choicesEn = [('✊', 'Rock'), ('✋', 'Paper'), ('✌️', 'Scissors')];
  List<(String, String)> get _choices => _en ? _choicesEn : _choicesAr;
  int _score = 0;
  String _result = '';

  @override
  void initState() {
    super.initState();
    _result = _en
        ? 'Pick your move to challenge Tobi!'
        : 'اختار حركتك لتتحدى توبي!';
  }

  void _play(int userIdx) {
    final aiIdx = math.Random().nextInt(3);
    final aiLabel = _choices[aiIdx].$2;
    setState(() {
      if (userIdx == aiIdx) {
        _result = _en
            ? 'Draw! Tobi also picked $aiLabel.'
            : 'تعادل! توبي برضو اختار $aiLabel.';
      } else if ((userIdx == 0 && aiIdx == 2) || (userIdx == 1 && aiIdx == 0) || (userIdx == 2 && aiIdx == 1)) {
        _score += 10;
        widget.onWinScore(_score);
        _result = _en
            ? 'You win! Tobi picked $aiLabel (+10)'
            : 'مبروك يا بطل! توبي اختار $aiLabel وأنت كسبت +10';
      } else {
        _result = _en
            ? 'Tobi picked $aiLabel and won this round!'
            : 'توبي اختار $aiLabel وغلبك المرة دي!';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(_en ? 'Score: $_score' : 'نقاطك: $_score', style: const TextStyle(color: Color(0xFFF472B6), fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 16),
        Text(_result, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 16)),
        const SizedBox(height: 22),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < 3; i++) ...[
              FilledButton.tonal(
                onPressed: () => _play(i),
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18)),
                child: Column(
                  children: [
                    Text(_choices[i].$1, style: const TextStyle(fontSize: 30)),
                    const SizedBox(height: 4),
                    Text(_choices[i].$2),
                  ],
                ),
              ),
              if (i < 2) const SizedBox(width: 12),
            ],
          ],
        ),
      ],
    );
  }
}

// 10. Offline Trivia Quiz
class _TriviaQuizGame extends StatefulWidget {
  const _TriviaQuizGame({required this.onWinScore});
  final ValueChanged<int> onWinScore;

  @override
  State<_TriviaQuizGame> createState() => _TriviaQuizGameState();
}

class _TriviaQuizGameState extends State<_TriviaQuizGame> {
  bool get _en => AppPreferencesController.instance.isEnglish;
  static const _questionsAr = [
    ('أين يلتقي النيل الأبيض بالنيل الأزرق؟', ['الخرطوم', 'بورتسودان', 'كسلا', 'عطبرة'], 0),
    ('ما هي أشهر مدينة سودانية بالأهرامات النوبية؟', ['البجراوية (مروي)', 'الدمازين', 'كوستي', 'القضارف'], 0),
    ('ما هو الكوكب الأقرب إلى الشمس؟', ['الزهرة', 'عطارد', 'المريخ', 'الأرض'], 1),
    ('كم عدد أضلاع الشكل السداسي؟', ['5', '6', '7', '8'], 1),
    ('ما هو الجبل الشهير في شرق السودان بكسلا؟', ['جبل التاكا', 'جبل مرة', 'جبل البركل', 'جبل الأولياء'], 0),
    ('أي غاز تتنفسه النباتات لعملية البناء الضوئي؟', ['الأكسجين', 'ثاني أكسيد الكربون', 'النيتروجين', 'الهيدروجين'], 1),
  ];
  static const _questionsEn = [
    ('Where do the White Nile and Blue Nile meet?', ['Khartoum', 'Port Sudan', 'Kassala', 'Atbara'], 0),
    ('Which Sudanese city is famous for Nubian pyramids?', ['Meroe', 'Damazin', 'Kosti', 'Gedaref'], 0),
    ('Which planet is closest to the Sun?', ['Venus', 'Mercury', 'Mars', 'Earth'], 1),
    ('How many sides does a hexagon have?', ['5', '6', '7', '8'], 1),
    ('Which famous mountain lies in Kassala, eastern Sudan?', ['Jabal Taka', 'Jabal Marra', 'Jabal Barkal', 'Jabal Aulia'], 0),
    ('Which gas do plants absorb for photosynthesis?', ['Oxygen', 'Carbon dioxide', 'Nitrogen', 'Hydrogen'], 1),
  ];
  List<(String, List<String>, int)> get _questions => _en ? _questionsEn : _questionsAr;

  int _idx = 0;
  int _score = 0;
  String _feedback = '';

  void _answer(int optIdx) {
    final q = _questions[_idx];
    setState(() {
      if (optIdx == q.$3) {
        _score += 20;
        widget.onWinScore(_score);
        _feedback = _en ? 'Brilliant! Correct +20' : 'صح عليك يا عبقري! +20';
      } else {
        _feedback = _en
            ? 'Correct answer: ${q.$2[q.$3]}'
            : 'الإجابة الصحيحة هي: ${q.$2[q.$3]}';
      }
      _idx = (_idx + 1) % _questions.length;
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = _questions[_idx];
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _en
              ? 'Question ${_idx + 1}/${_questions.length}  •  Score: $_score'
              : 'السؤال ${_idx + 1}/${_questions.length}  •  النقاط: $_score',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFF34D399), fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: const Color(0xFF13203A), borderRadius: BorderRadius.circular(18)),
          child: Text(q.$1, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(height: 14),
        for (var i = 0; i < q.$2.length; i++) ...[
          FilledButton.tonal(
            onPressed: () => _answer(i),
            child: Text(q.$2[i]),
          ),
          const SizedBox(height: 8),
        ],
        if (_feedback.isNotEmpty)
          Text(_feedback, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFF5B841), fontWeight: FontWeight.w600)),
      ],
    );
  }
}
