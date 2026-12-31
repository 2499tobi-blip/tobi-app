import 'package:flutter/material.dart';

import '../features/features_api.dart';
import '../settings/app_preferences.dart';

class AudioOverviewCard extends StatefulWidget {
  const AudioOverviewCard({
    super.key,
    required this.overview,
    required this.accent,
    this.onPlaySegment,
  });

  final AudioOverviewData overview;
  final Color accent;
  final Future<void> Function(AudioOverviewSegment segment)? onPlaySegment;

  @override
  State<AudioOverviewCard> createState() => _AudioOverviewCardState();
}

class _AudioOverviewCardState extends State<AudioOverviewCard> {
  int _activeIdx = -1;
  bool _playingAll = false;

  Future<void> _playAll() async {
    final play = widget.onPlaySegment;
    if (play == null) return;
    if (_playingAll) {
      setState(() {
        _playingAll = false;
        _activeIdx = -1;
      });
      return;
    }
    setState(() => _playingAll = true);
    for (var i = 0; i < widget.overview.segments.length; i++) {
      if (!mounted || !_playingAll) break;
      setState(() => _activeIdx = i);
      await play(widget.overview.segments[i]);
    }
    if (mounted) {
      setState(() {
        _playingAll = false;
        _activeIdx = -1;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final accent = palette.resolveAccent(widget.accent);

    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [
            accent.withValues(alpha: palette.isLight ? 0.12 : 0.18),
            palette.surface,
          ],
        ),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [accent, const Color(0xFF818CF8)],
                  ),
                ),
                child: const Icon(Icons.podcasts_rounded,
                    color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.overview.title,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      widget.overview.durationLabel,
                      style: TextStyle(color: palette.textMuted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              if (widget.onPlaySegment != null)
                FilledButton.icon(
                  onPressed: _playAll,
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                  ),
                  icon: Icon(
                    _playingAll
                        ? Icons.stop_rounded
                        : Icons.play_arrow_rounded,
                    size: 18,
                  ),
                  label: Text(
                    _playingAll
                        ? (en ? 'Stop' : 'إيقاف')
                        : (en ? 'Play Podcast' : 'تشغيل الحلقة'),
                  ),
                ),
            ],
          ),
          if (widget.overview.summary.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              widget.overview.summary,
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 12.5,
                height: 1.5,
              ),
            ),
          ],
          const SizedBox(height: 12),
          for (var i = 0; i < widget.overview.segments.length; i++) ...[
            Builder(
              builder: (_) {
                final seg = widget.overview.segments[i];
                final isExpert = seg.speaker == 'expert';
                final active = i == _activeIdx;
                final tone = isExpert
                    ? const Color(0xFF818CF8)
                    : const Color(0xFF38BDF8);
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: active
                        ? tone.withValues(alpha: 0.2)
                        : palette.surfaceHigh,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: active ? tone : palette.hairline,
                      width: active ? 1.5 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            isExpert ? Icons.school_rounded : Icons.mic_rounded,
                            size: 14,
                            color: tone,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            seg.speakerName,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: tone,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        seg.text,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 13,
                          height: 1.55,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
