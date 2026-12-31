import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/features_api.dart';
import '../settings/app_preferences.dart';

/// Real SM-2 Spaced Repetition algorithm persisted locally per card key.
class Sm2CardState {
  const Sm2CardState({
    this.repetitions = 0,
    this.intervalDays = 1,
    this.easeFactor = 2.5,
    this.dueEpochMs = 0,
  });

  final int repetitions;
  final int intervalDays;
  final double easeFactor;
  final int dueEpochMs;

  Sm2CardState review(int quality) {
    // quality: 0 (Again), 3 (Hard), 4 (Good), 5 (Easy)
    var reps = repetitions;
    var interval = intervalDays;
    var ef = easeFactor;
    if (quality < 3) {
      reps = 0;
      interval = 1;
    } else {
      if (reps == 0) {
        interval = 1;
      } else if (reps == 1) {
        interval = quality >= 5 ? 6 : 3;
      } else {
        interval = math.max(2, (interval * ef * (quality == 3 ? 0.85 : quality == 5 ? 1.25 : 1.0)).round());
      }
      reps += 1;
    }
    ef = math.max(1.3, ef + (0.1 - (5 - quality) * (0.08 + (5 - quality) * 0.02)));
    final nextDue = DateTime.now().add(Duration(days: interval)).millisecondsSinceEpoch;
    return Sm2CardState(
      repetitions: reps,
      intervalDays: interval,
      easeFactor: ef,
      dueEpochMs: nextDue,
    );
  }

  Map<String, dynamic> toJson() => {
        'r': repetitions,
        'i': intervalDays,
        'e': easeFactor,
        'd': dueEpochMs,
      };

  factory Sm2CardState.fromJson(Map<String, dynamic> j) => Sm2CardState(
        repetitions: (j['r'] as num?)?.toInt() ?? 0,
        intervalDays: (j['i'] as num?)?.toInt() ?? 1,
        easeFactor: (j['e'] as num?)?.toDouble() ?? 2.5,
        dueEpochMs: (j['d'] as num?)?.toInt() ?? 0,
      );
}

class Sm2Storage {
  Sm2Storage._();
  static const _prefKey = 'tobi.sm2.cards.v1';

  static Future<Map<String, Sm2CardState>> loadAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map(
        (k, v) => MapEntry(k, Sm2CardState.fromJson(v as Map<String, dynamic>)),
      );
    } catch (_) {
      return {};
    }
  }

  static Future<Sm2CardState> recordReview(String cardKey, int quality) async {
    final all = await loadAll();
    final current = all[cardKey] ?? const Sm2CardState();
    final next = current.review(quality);
    all[cardKey] = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefKey,
        jsonEncode(all.map((k, v) => MapEntry(k, v.toJson()))),
      );
    } catch (_) {}
    // Award XP & sync streak with backend
    FeaturesApi.instance.logStudyActivity(
      xpGain: quality >= 4 ? 12 : 6,
      cardsReviewed: 1,
    );
    return next;
  }
}

class StudyProgressBar extends StatelessWidget {
  const StudyProgressBar({
    super.key,
    required this.stats,
    required this.accent,
    required this.onOpenMistakeVault,
  });

  final StudyStatsData? stats;
  final Color accent;
  final VoidCallback onOpenMistakeVault;

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final data = stats;
    final streak = data?.streakDays ?? 0;
    final xp = data?.xp ?? 0;
    final level = data?.level ?? 1;
    final mistakes = data?.openMistakes ?? 0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: palette.surface,
        border: Border.all(color: palette.hairline),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _MiniBadge(
                icon: Icons.local_fire_department_rounded,
                color: const Color(0xFFF97316),
                label: en ? '$streak day streak' : 'سلسلة $streak أيام',
              ),
              _MiniBadge(
                icon: Icons.bolt_rounded,
                color: const Color(0xFFF59E0B),
                label: en ? 'Lvl $level • $xp XP' : 'مستوى $level • $xp XP',
              ),
              _MiniBadge(
                icon: Icons.style_rounded,
                color: accent,
                label: en
                    ? '${data?.cardsReviewed ?? 0} cards'
                    : '${data?.cardsReviewed ?? 0} بطاقة',
              ),
            ],
          ),
          ActionChip(
            avatar: Icon(
              Icons.bookmark_remove_rounded,
              size: 15,
              color: mistakes > 0
                  ? const Color(0xFFF43F5E)
                  : const Color(0xFF10B981),
            ),
            label: Text(
              en ? 'Mistake Vault ($mistakes)' : 'بنك أخطائي ($mistakes)',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: palette.textPrimary,
              ),
            ),
            backgroundColor: mistakes > 0
                ? const Color(0xFFF43F5E).withValues(alpha: 0.12)
                : palette.chipFill,
            side: BorderSide(
              color: mistakes > 0
                  ? const Color(0xFFF43F5E).withValues(alpha: 0.45)
                  : palette.hairline,
            ),
            onPressed: onOpenMistakeVault,
          ),
        ],
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  const _MiniBadge({
    required this.icon,
    required this.color,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
