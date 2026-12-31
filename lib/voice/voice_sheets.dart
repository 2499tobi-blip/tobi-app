import 'package:flutter/material.dart';

import '../settings/app_preferences.dart';
import 'voice_catalog.dart';

Future<void> showVoiceSettingsSheet({
  required BuildContext context,
  required String selectedVoiceId,
  required bool autoSpeak,
  required double playbackRate,
  required String? previewingVoiceId,
  required ValueChanged<String> onSelectVoice,
  required ValueChanged<bool> onToggleAutoSpeak,
  required ValueChanged<double> onChangeRate,
  required Future<void> Function(VoiceOption voice) onPreviewVoice,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => AnimatedBuilder(
      animation: AppPreferencesController.instance,
      builder: (context, _) {
        final prefs = AppPreferencesController.instance;
        final palette = TobiSurfaceColors.of(prefs.isLightMode);
        return Directionality(
          textDirection: prefs.textDirection,
          child: DraggableScrollableSheet(
            initialChildSize: 0.80,
            minChildSize: 0.5,
            maxChildSize: 0.94,
            expand: false,
            builder: (context, scrollController) => Material(
              color: palette.surface,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(28)),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 44,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: palette.textMuted.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(100),
                    ),
                  ),
                  Expanded(
                    child: VoiceSettingsPanel(
                      embedded: false,
                      scrollController: scrollController,
                      selectedVoiceId: selectedVoiceId,
                      autoSpeak: autoSpeak,
                      playbackRate: playbackRate,
                      previewingVoiceId: previewingVoiceId,
                      onSelectVoice: onSelectVoice,
                      onToggleAutoSpeak: onToggleAutoSpeak,
                      onChangeRate: onChangeRate,
                      onPreviewVoice: onPreviewVoice,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

class VoiceSettingsPanel extends StatefulWidget {
  const VoiceSettingsPanel({
    super.key,
    required this.selectedVoiceId,
    required this.autoSpeak,
    required this.playbackRate,
    required this.previewingVoiceId,
    required this.onSelectVoice,
    required this.onToggleAutoSpeak,
    required this.onChangeRate,
    required this.onPreviewVoice,
    this.embedded = true,
    this.scrollController,
  });

  final String selectedVoiceId;
  final bool autoSpeak;
  final double playbackRate;
  final String? previewingVoiceId;
  final ValueChanged<String> onSelectVoice;
  final ValueChanged<bool> onToggleAutoSpeak;
  final ValueChanged<double> onChangeRate;
  final Future<void> Function(VoiceOption voice) onPreviewVoice;
  final bool embedded;
  final ScrollController? scrollController;

  @override
  State<VoiceSettingsPanel> createState() => _VoiceSettingsPanelState();
}

class _VoiceSettingsPanelState extends State<VoiceSettingsPanel> {
  late String _voiceId = widget.selectedVoiceId;
  late bool _autoSpeak = widget.autoSpeak;
  late double _rate = widget.playbackRate;
  late String? _previewId = widget.previewingVoiceId;
  String _filter = 'all'; // all | ar | en | male | female

  @override
  void didUpdateWidget(covariant VoiceSettingsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedVoiceId != widget.selectedVoiceId) {
      _voiceId = widget.selectedVoiceId;
    }
    if (oldWidget.autoSpeak != widget.autoSpeak) {
      _autoSpeak = widget.autoSpeak;
    }
    if (oldWidget.playbackRate != widget.playbackRate) {
      _rate = widget.playbackRate;
    }
    if (oldWidget.previewingVoiceId != widget.previewingVoiceId) {
      _previewId = widget.previewingVoiceId;
    }
  }

  List<VoiceOption> get _filteredVoices => builtInVoices.where((v) {
        return switch (_filter) {
          'ar' => v.language == 'ar',
          'en' => v.language != 'ar',
          'male' => v.gender == VoiceGender.male,
          'female' => v.gender == VoiceGender.female,
          _ => true,
        };
      }).toList(growable: false);

  Widget _buildHeader(
    BuildContext context,
    TobiSurfaceColors palette,
    bool en,
  ) {
    final accent =
        palette.isLight ? const Color(0xFF0284C7) : const Color(0xFF38BDF8);
    final filterItems = [
      ('all', en ? 'All' : 'الكل'),
      ('ar', en ? 'Arabic' : 'العربية'),
      ('en', 'English'),
      ('male', en ? 'Male' : 'رجالي'),
      ('female', en ? 'Female' : 'نسائي'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              colors: palette.isLight
                  ? [
                      const Color(0xFFEC4899).withValues(alpha: 0.10),
                      const Color(0xFF38BDF8).withValues(alpha: 0.10),
                    ]
                  : [
                      const Color(0xFFEC4899).withValues(alpha: 0.16),
                      const Color(0xFF0284C7).withValues(alpha: 0.16),
                    ],
            ),
            border: Border.all(
              color: palette.hairline.withValues(alpha: 0.8),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      gradient: const LinearGradient(
                        colors: [Color(0xFFEC4899), Color(0xFF6366F1)],
                      ),
                    ),
                    child: const Icon(
                      Icons.graphic_eq_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.embedded
                          ? (en ? 'Voice Selection' : 'اختيار الصوت')
                          : (en ? 'AI Voices' : 'أصوات الذكاء الاصطناعي'),
                      style:
                          Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: palette.textPrimary,
                              ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  dense: true,
                  value: _autoSpeak,
                  activeTrackColor: accent,
                  activeThumbColor: Colors.white,
                  title: Text(
                    en ? 'Auto-speak replies' : 'نطق الردود تلقائيًا',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  onChanged: (value) {
                    setState(() => _autoSpeak = value);
                    widget.onToggleAutoSpeak(value);
                  },
                ),
              ),
              Row(
                children: [
                  Text(
                    en ? 'Speech speed:' : 'سرعة الصوت:',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [0.85, 1.0, 1.15, 1.3].map((rate) {
                        final isSelected = (_rate - rate).abs() < 0.01;
                        return ChoiceChip(
                          label: Text('${rate}x'),
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          showCheckmark: false,
                          selected: isSelected,
                          selectedColor: accent.withValues(alpha: 0.22),
                          backgroundColor: palette.surface,
                          side: BorderSide(
                            color: isSelected ? accent : palette.hairline,
                          ),
                          labelStyle: TextStyle(
                            color: isSelected ? accent : palette.textSecondary,
                            fontWeight: FontWeight.w700,
                            fontSize: 11.5,
                          ),
                          onSelected: (_) {
                            setState(() => _rate = rate);
                            widget.onChangeRate(rate);
                          },
                        );
                      }).toList(growable: false),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final f in filterItems)
              FilterChip(
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                label: Text(
                  f.$2,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: _filter == f.$1 ? accent : palette.textSecondary,
                  ),
                ),
                selected: _filter == f.$1,
                showCheckmark: false,
                backgroundColor: palette.chipFill,
                selectedColor: accent.withValues(alpha: 0.16),
                side: BorderSide(
                  color: _filter == f.$1 ? accent : palette.hairline,
                ),
                onSelected: (_) => setState(() => _filter = f.$1),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildVoiceCard(
    VoiceOption voice,
    TobiSurfaceColors palette,
    bool en,
  ) {
    final selected = voice.id == _voiceId;
    final previewing = voice.id == _previewId;
    final isFemale = voice.gender == VoiceGender.female;
    final tone = isFemale ? const Color(0xFFEC4899) : const Color(0xFF38BDF8);
    final resolvedTone = palette.resolveAccent(tone);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: selected
            ? LinearGradient(
                colors: [
                  resolvedTone.withValues(alpha: palette.isLight ? 0.14 : 0.22),
                  palette.surfaceHigh,
                ],
              )
            : null,
        color: selected ? null : palette.surfaceHigh,
        border: Border.all(
          color: selected ? resolvedTone : palette.hairline,
          width: selected ? 1.6 : 1.0,
        ),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: resolvedTone.withValues(alpha: 0.20),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () {
            setState(() => _voiceId = voice.id);
            widget.onSelectVoice(voice.id);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: resolvedTone.withValues(alpha: 0.18),
                    border: Border.all(
                      color: resolvedTone.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Icon(
                    isFemale
                        ? Icons.record_voice_over_rounded
                        : Icons.graphic_eq_rounded,
                    color: resolvedTone,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 7,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            voice.localizedName(en),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                              color: selected
                                  ? resolvedTone
                                  : palette.textPrimary,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: palette.chipFill,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: palette.hairline),
                            ),
                            child: Text(
                              voice.language == 'ar'
                                  ? (en ? 'Arabic' : 'العربية الفصحى')
                                  : 'English',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: palette.textSecondary,
                              ),
                            ),
                          ),
                          if (selected)
                            Icon(
                              Icons.check_circle_rounded,
                              size: 15,
                              color: resolvedTone,
                            ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        voice.localizedDescription(en),
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: en ? 'Preview voice' : 'جرّب الصوت',
                  style: IconButton.styleFrom(
                    backgroundColor: resolvedTone.withValues(alpha: 0.16),
                    foregroundColor: resolvedTone,
                  ),
                  onPressed: () async {
                    setState(() => _previewId = voice.id);
                    try {
                      await widget.onPreviewVoice(voice);
                    } finally {
                      if (mounted) {
                        setState(() => _previewId = null);
                      }
                    }
                  },
                  icon: previewing
                      ? SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: resolvedTone,
                          ),
                        )
                      : const Icon(Icons.play_arrow_rounded),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppPreferencesController.instance,
      builder: (context, _) {
        final prefs = AppPreferencesController.instance;
        final en = prefs.isEnglish;
        final palette = TobiSurfaceColors.of(prefs.isLightMode);
        final voices = _filteredVoices;

        if (widget.embedded) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(context, palette, en),
              const SizedBox(height: 12),
              for (var i = 0; i < voices.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                _buildVoiceCard(voices[i], palette, en),
              ],
            ],
          );
        }

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
              child: _buildHeader(context, palette, en),
            ),
            Divider(height: 1, color: palette.hairline),
            Expanded(
              child: ListView.separated(
                controller: widget.scrollController,
                padding: const EdgeInsets.all(16),
                itemCount: voices.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, index) =>
                    _buildVoiceCard(voices[index], palette, en),
              ),
            ),
          ],
        );
      },
    );
  }
}
