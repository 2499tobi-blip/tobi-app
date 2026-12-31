import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../settings/app_preferences.dart';

/// Deterministic Daily Challenge picker + Sound FX toggle for Offline Arcade.
class ArcadeExtrasBar extends StatefulWidget {
  const ArcadeExtrasBar({
    super.key,
    required this.dailyGameTitle,
    required this.dailyGameIndex,
    required this.highScores,
    required this.onPlayDaily,
  });

  final String dailyGameTitle;
  final int dailyGameIndex;
  final Map<String, int> highScores;
  final VoidCallback onPlayDaily;

  @override
  State<ArcadeExtrasBar> createState() => _ArcadeExtrasBarState();
}

class _ArcadeExtrasBarState extends State<ArcadeExtrasBar> {
  static const _soundKey = 'tobi.arcade.sound-fx';
  bool _soundOn = true;

  @override
  void initState() {
    super.initState();
    _loadSound();
  }

  Future<void> _loadSound() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final val = prefs.getBool(_soundKey);
      if (val != null && mounted) setState(() => _soundOn = val);
    } catch (_) {}
  }

  Future<void> _toggleSound() async {
    final next = !_soundOn;
    setState(() => _soundOn = next);
    if (next) SystemSound.play(SystemSoundType.click);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_soundKey, next);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final totalPts = widget.highScores.values.fold<int>(0, (a, b) => a + b);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: palette.isLight
              ? [
                  const Color(0xFFF59E0B).withValues(alpha: 0.14),
                  Colors.white,
                ]
              : [
                  const Color(0xFFF59E0B).withValues(alpha: 0.20),
                  palette.surface,
                ],
        ),
        border: Border.all(
          color: const Color(0xFFF59E0B).withValues(alpha: 0.45),
        ),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.20),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.emoji_events_rounded,
                    color: Color(0xFFF59E0B), size: 22),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      en
                          ? 'Daily Challenge • Total Best: $totalPts pts'
                          : 'تحدي اليوم • مجموع أفضل نتائجك: $totalPts نقطة',
                      style: const TextStyle(
                        color: Color(0xFFF59E0B),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      widget.dailyGameTitle,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton.outlined(
                tooltip: en ? 'Toggle sound FX' : 'تشغيل/كتم المؤثرات',
                onPressed: _toggleSound,
                icon: Icon(
                  _soundOn
                      ? Icons.volume_up_rounded
                      : Icons.volume_off_rounded,
                  size: 18,
                  color: _soundOn
                      ? const Color(0xFF10B981)
                      : palette.textMuted,
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: widget.onPlayDaily,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFF59E0B),
                  foregroundColor: const Color(0xFF111827),
                ),
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: Text(
                  en ? 'Play Challenge' : 'ابدأ التحدي',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
