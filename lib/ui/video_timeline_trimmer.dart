import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../settings/app_preferences.dart';

class VideoStripFrame {
  const VideoStripFrame({required this.time, required this.bytes});

  final double time;
  final Uint8List bytes;
}

/// Integrated video frame preview player paired with a visual filmstrip
/// timeline RangeSlider for picking trim start and end seconds.
class VideoTimelineTrimmer extends StatefulWidget {
  const VideoTimelineTrimmer({
    super.key,
    required this.videoName,
    required this.totalDuration,
    required this.trimStart,
    required this.trimEnd,
    required this.onRangeChanged,
    this.frames = const [],
    this.loading = false,
    this.metaLabel,
  });

  final String videoName;
  final double totalDuration;
  final double trimStart;
  final double trimEnd;
  final void Function(double start, double end) onRangeChanged;
  final List<VideoStripFrame> frames;
  final bool loading;
  final String? metaLabel;

  @override
  State<VideoTimelineTrimmer> createState() => _VideoTimelineTrimmerState();
}

class _VideoTimelineTrimmerState extends State<VideoTimelineTrimmer> {
  double _playhead = 0.0;
  bool _playing = false;
  Timer? _playTimer;

  double get _safeTotal => math.max(1.0, widget.totalDuration);
  double get _safeStart => widget.trimStart.clamp(0.0, _safeTotal - 0.5);
  double get _safeEnd => widget.trimEnd.clamp(_safeStart + 0.5, _safeTotal);

  @override
  void initState() {
    super.initState();
    _playhead = _safeStart;
  }

  @override
  void didUpdateWidget(covariant VideoTimelineTrimmer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoName != widget.videoName ||
        oldWidget.totalDuration != widget.totalDuration) {
      _stopPlayback();
      _playhead = _safeStart;
    } else if (_playhead < _safeStart || _playhead > _safeEnd) {
      _playhead = _playhead.clamp(_safeStart, _safeEnd);
    }
  }

  @override
  void dispose() {
    _playTimer?.cancel();
    super.dispose();
  }

  void _stopPlayback() {
    _playTimer?.cancel();
    _playTimer = null;
    if (_playing && mounted) {
      setState(() => _playing = false);
    } else {
      _playing = false;
    }
  }

  void _togglePlay() {
    if (_playing) {
      _stopPlayback();
      return;
    }
    setState(() {
      _playing = true;
      if (_playhead < _safeStart || _playhead >= _safeEnd) {
        _playhead = _safeStart;
      }
    });
    _playTimer?.cancel();
    _playTimer = Timer.periodic(const Duration(milliseconds: 220), (_) {
      if (!mounted) return;
      setState(() {
        final step = math.max(0.22, (_safeEnd - _safeStart) / 24.0);
        final next = _playhead + step;
        _playhead = next >= _safeEnd ? _safeStart : next;
      });
    });
  }

  VideoStripFrame? _frameAt(double seconds) {
    if (widget.frames.isEmpty) return null;
    var best = widget.frames.first;
    var bestDiff = (best.time - seconds).abs();
    for (final f in widget.frames) {
      final diff = (f.time - seconds).abs();
      if (diff < bestDiff) {
        best = f;
        bestDiff = diff;
      }
    }
    return best;
  }

  String _fmtSec(double s) {
    final total = math.max(0.0, s);
    final mins = (total ~/ 60).toString().padLeft(2, '0');
    final rem = total % 60;
    final whole = rem.floor().toString().padLeft(2, '0');
    final tenths = ((rem - rem.floor()) * 10).floor();
    return '$mins:$whole.$tenths';
  }

  @override
  Widget build(BuildContext context) {
    final activeFrame = _frameAt(_playhead);
    final selectedDur = math.max(0.5, _safeEnd - _safeStart);

    return AnimatedBuilder(
      animation: AppPreferencesController.instance,
      builder: (context, _) {
        final prefs = AppPreferencesController.instance;
        final en = prefs.isEnglish;
        final palette = TobiSurfaceColors.of(prefs.isLightMode);
        final teal = palette.resolveAccent(const Color(0xFF2DD4BF));
        return Directionality(
          textDirection: en ? TextDirection.ltr : TextDirection.rtl,
          child: Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: teal.withValues(alpha: 0.42),
              ),
              boxShadow: [
                BoxShadow(
                  color: teal.withValues(alpha: palette.isLight ? 0.08 : 0.14),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.cut_rounded,
                      size: 18,
                      color: teal,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        en
                            ? 'Video Preview & Visual Trim Strip'
                            : 'معاينة الفيديو وشريط القص المرئي',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                if (widget.metaLabel != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A2742),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      widget.metaLabel!,
                      style: const TextStyle(
                        color: Color(0xFF2DD4BF),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            // Embedded 16:9 visual preview frame player
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Container(color: const Color(0xFF0B0E14)),
                    if (activeFrame != null)
                      Image.memory(
                        activeFrame.bytes,
                        fit: BoxFit.contain,
                        gaplessPlayback: true,
                      )
                    else
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (widget.loading)
                            const CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Color(0xFF2DD4BF),
                            )
                          else
                            const Icon(
                              Icons.video_library_rounded,
                              size: 40,
                              color: Color(0xFF64748B),
                            ),
                          const SizedBox(height: 8),
                          Text(
                            widget.loading
                                ? (en
                                    ? 'Preparing video frame preview...'
                                    : 'جارٍ تحضير معاينة إطارات الفيديو...')
                                : widget.videoName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF94A3B8),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    // Top time & selection pill
                    Positioned(
                      top: 8,
                      left: 10,
                      right: 10,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${_fmtSec(_playhead)} / ${_fmtSec(_safeTotal)}',
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFF042B3E)
                                  .withValues(alpha: 0.88),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                  color: const Color(0xFF2DD4BF)
                                      .withValues(alpha: 0.55)),
                            ),
                            child: Text(
                              en
                                  ? 'Selected: ${selectedDur.toStringAsFixed(1)}s'
                                  : 'المدة المحددة: ${selectedDur.toStringAsFixed(1)} ث',
                              style: const TextStyle(
                                color: Color(0xFF2DD4BF),
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Center Play / Pause toggle overlay
                    Center(
                      child: Material(
                        color: Colors.black.withValues(alpha: 0.58),
                        shape: const CircleBorder(),
                        child: IconButton(
                          tooltip: _playing
                              ? (en ? 'Pause preview' : 'إيقاف المعاينة')
                              : (en ? 'Play trim preview' : 'تشغيل معاينة القص'),
                          iconSize: 34,
                          color: Colors.white,
                          onPressed: _togglePlay,
                          icon: Icon(
                            _playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Visual filmstrip track behind the RangeSlider
            Directionality(
              textDirection: TextDirection.ltr,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 44,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: widget.frames.isNotEmpty
                                ? [
                                    for (final f in widget.frames)
                                      Expanded(
                                        child: Image.memory(
                                          f.bytes,
                                          fit: BoxFit.cover,
                                          gaplessPlayback: true,
                                        ),
                                      ),
                                  ]
                                : [
                                    for (var i = 0; i < 8; i++)
                                      Expanded(
                                        child: Container(
                                          margin:
                                              const EdgeInsets.only(right: 1),
                                          color: i.isEven
                                              ? const Color(0xFF222834)
                                              : const Color(0xFF1A1F29),
                                        ),
                                      ),
                                  ],
                          ),
                          // Dim unselected outer portions to highlight chosen segment
                          LayoutBuilder(
                            builder: (context, box) {
                              final w = box.maxWidth;
                              final leftW = (_safeStart / _safeTotal) * w;
                              final rightW =
                                  ((_safeTotal - _safeEnd) / _safeTotal) * w;
                              final playX =
                                  ((_playhead / _safeTotal) * w).clamp(0.0, w - 2);
                              return Stack(
                                children: [
                                  if (leftW > 0)
                                    Positioned(
                                      left: 0,
                                      top: 0,
                                      bottom: 0,
                                      width: leftW,
                                      child: Container(
                                        color: Colors.black
                                            .withValues(alpha: 0.62),
                                      ),
                                    ),
                                  if (rightW > 0)
                                    Positioned(
                                      right: 0,
                                      top: 0,
                                      bottom: 0,
                                      width: rightW,
                                      child: Container(
                                        color: Colors.black
                                            .withValues(alpha: 0.62),
                                      ),
                                    ),
                                  Positioned(
                                    left: playX,
                                    top: 0,
                                    bottom: 0,
                                    width: 2.5,
                                    child:
                                        Container(color: const Color(0xFF2DD4BF)),
                                  ),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  RangeSlider(
                    values: RangeValues(_safeStart, _safeEnd),
                    min: 0.0,
                    max: _safeTotal,
                    activeColor: const Color(0xFF2DD4BF),
                    inactiveColor: const Color(0xFF334155),
                    labels: RangeLabels(
                      _fmtSec(_safeStart),
                      _fmtSec(_safeEnd),
                    ),
                    onChanged: (values) {
                      final nextStart = values.start;
                      final nextEnd =
                          math.max(values.start + 0.5, values.end);
                      setState(() {
                        _playhead = nextStart;
                      });
                      widget.onRangeChanged(
                        double.parse(nextStart.toStringAsFixed(1)),
                        double.parse(
                          nextEnd.clamp(0.5, _safeTotal).toStringAsFixed(1),
                        ),
                      );
                    },
                  ),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 2.5,
                      thumbShape:
                          const RoundSliderThumbShape(enabledThumbRadius: 6),
                    ),
                    child: Slider(
                      value: _playhead.clamp(0.0, _safeTotal),
                      min: 0.0,
                      max: _safeTotal,
                      activeColor: const Color(0xFFA8C7FA),
                      inactiveColor: const Color(0xFF282E3A),
                      onChanged: (val) => setState(() => _playhead = val),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  en
                      ? 'Start: ${_safeStart.toStringAsFixed(1)}s'
                      : 'البداية: ${_safeStart.toStringAsFixed(1)} ث',
                  style: const TextStyle(
                    color: Color(0xFFA8C7FA),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  en
                      ? 'Playhead: ${_playhead.toStringAsFixed(1)}s'
                      : 'موضع المعاينة: ${_playhead.toStringAsFixed(1)} ث',
                  style: const TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 11.5,
                  ),
                ),
                Text(
                  en
                      ? 'End: ${_safeEnd.toStringAsFixed(1)}s'
                      : 'النهاية: ${_safeEnd.toStringAsFixed(1)} ث',
                  style: const TextStyle(
                    color: Color(0xFF2DD4BF),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
      },
    );
  }
}
