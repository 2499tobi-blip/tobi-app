import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../settings/app_preferences.dart';

Future<void> showLiveVoiceModeSheet(
  BuildContext context, {
  required Future<String?> Function() onListenOnce,
  required Future<String> Function(String userText) onAskTobi,
  required Future<void> Function(String replyText) onSpeakReply,
  required VoidCallback onStopAudio,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => LiveVoiceModeSheet(
      onListenOnce: onListenOnce,
      onAskTobi: onAskTobi,
      onSpeakReply: onSpeakReply,
      onStopAudio: onStopAudio,
    ),
  );
}

class LiveVoiceModeSheet extends StatefulWidget {
  const LiveVoiceModeSheet({
    super.key,
    required this.onListenOnce,
    required this.onAskTobi,
    required this.onSpeakReply,
    required this.onStopAudio,
  });

  final Future<String?> Function() onListenOnce;
  final Future<String> Function(String userText) onAskTobi;
  final Future<void> Function(String replyText) onSpeakReply;
  final VoidCallback onStopAudio;

  @override
  State<LiveVoiceModeSheet> createState() => _LiveVoiceModeSheetState();
}

class _LiveVoiceModeSheetState extends State<LiveVoiceModeSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _orbCtrl;
  String _phase = 'idle'; // idle | listening | thinking | speaking
  String _caption = '';
  bool _loopActive = false;

  @override
  void initState() {
    super.initState();
    _orbCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _loopActive = false;
    widget.onStopAudio();
    _orbCtrl.dispose();
    super.dispose();
  }

  Future<void> _toggleConversation() async {
    if (_loopActive || _phase != 'idle') {
      _loopActive = false;
      widget.onStopAudio();
      if (mounted) setState(() => _phase = 'idle');
      return;
    }
    _loopActive = true;
    await _runTurn();
  }

  Future<void> _runTurn() async {
    final en = AppPreferencesController.instance.isEnglish;
    if (!mounted || !_loopActive) return;
    setState(() {
      _phase = 'listening';
      _caption = en ? 'Listening to you...' : 'أستمع إليك الآن...';
    });
    final heard = await widget.onListenOnce();
    if (!mounted || !_loopActive) return;
    if (heard == null || heard.trim().isEmpty) {
      setState(() {
        _phase = 'idle';
        _loopActive = false;
        _caption = en
            ? 'No speech detected. Tap the orb to speak again.'
            : 'لم ألتقط صوتاً واضحاً — اضغط على الكرة للتحدث مجدداً.';
      });
      return;
    }
    setState(() {
      _phase = 'thinking';
      _caption = heard;
    });
    final reply = await widget.onAskTobi(heard);
    if (!mounted || !_loopActive) return;
    setState(() {
      _phase = 'speaking';
      _caption = reply;
    });
    await widget.onSpeakReply(reply);
    if (!mounted) return;
    setState(() => _phase = 'idle');
    _loopActive = false;
  }

  @override
  Widget build(BuildContext context) {
    final en = AppPreferencesController.instance.isEnglish;
    final phaseColor = switch (_phase) {
      'listening' => const Color(0xFF10B981),
      'thinking' => const Color(0xFF818CF8),
      'speaking' => const Color(0xFF38BDF8),
      _ => const Color(0xFF0EA5E9),
    };
    final phaseLabel = switch (_phase) {
      'listening' => (en ? 'Listening' : 'أستمع إليك'),
      'thinking' => (en ? 'Thinking...' : 'أفكّر في الإجابة...'),
      'speaking' => (en ? 'Speaking' : 'أتحدث معك'),
      _ => (en ? 'Tap orb to talk' : 'اضغط الكرة للتحدث مع توبي'),
    };

    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: AnimatedBuilder(
        animation: _orbCtrl,
        builder: (context, child) => Container(
          height: MediaQuery.sizeOf(context).height * 0.86,
          margin: const EdgeInsets.fromLTRB(4, 2, 4, 4),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                const Color(0xFF060B18),
                phaseColor.withValues(alpha: 0.14),
                const Color(0xFF050811),
              ],
            ),
            borderRadius: BorderRadius.circular(30),
          ),
          child: CustomPaint(
            foregroundPainter: _VoiceSheetFramePainter(
              progress: _orbCtrl.value,
              phaseColor: phaseColor,
              active: _phase != 'idle',
            ),
            child: child,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  en ? 'Live Voice Mode' : 'الوضع الصوتي الحواري',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                IconButton.filledTonal(
                  onPressed: () => Navigator.of(context).pop(),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.10),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const Spacer(),
            GestureDetector(
              onTap: _toggleConversation,
              child: AnimatedBuilder(
                animation: _orbCtrl,
                builder: (context, _) {
                  final v = _orbCtrl.value;
                  final active = _phase != 'idle';
                  final pulse = active ? 1.0 + v * 0.18 : 1.0 + v * 0.05;
                  return SizedBox(
                    width: 240,
                    height: 240,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        for (var r = 3; r >= 1; r--)
                          Container(
                            width: 110.0 + r * 36.0 * pulse,
                            height: 110.0 + r * 36.0 * pulse,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: phaseColor.withValues(
                                  alpha: (active ? 0.38 : 0.18) / r,
                                ),
                                width: active ? 2.2 : 1.2,
                              ),
                            ),
                          ),
                        Transform.scale(
                          scale: 0.96 + math.sin(v * math.pi) * (active ? 0.1 : 0.03),
                          child: Container(
                            width: 132,
                            height: 132,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  Colors.white.withValues(alpha: 0.92),
                                  phaseColor,
                                  phaseColor.withValues(alpha: 0.45),
                                ],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: phaseColor.withValues(
                                      alpha: active ? 0.65 : 0.35),
                                  blurRadius: active ? 46 : 26,
                                  spreadRadius: active ? 8 : 2,
                                ),
                              ],
                            ),
                            child: Icon(
                              _phase == 'listening'
                                  ? Icons.mic_rounded
                                  : _phase == 'speaking'
                                      ? Icons.graphic_eq_rounded
                                      : _phase == 'thinking'
                                          ? Icons.auto_awesome_rounded
                                          : Icons.record_voice_over_rounded,
                              size: 46,
                              color: const Color(0xFF041428),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 22),
            Text(
              phaseLabel,
              style: TextStyle(
                color: phaseColor,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460, maxHeight: 140),
              child: SingleChildScrollView(
                child: Text(
                  _caption.isEmpty
                      ? (en
                          ? 'Speak naturally in Arabic or English — Tobi listens and answers aloud.'
                          : 'تحدّث بعفوية بالعربية أو الإنجليزية — سيستمع توبي ويجيبك بصوته.')
                      : _caption,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 14.5,
                    height: 1.6,
                  ),
                ),
              ),
            ),
            const Spacer(),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: _toggleConversation,
                  style: FilledButton.styleFrom(
                    backgroundColor: _phase == 'idle'
                        ? phaseColor
                        : const Color(0xFFF43F5E),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 26, vertical: 14),
                  ),
                  icon: Icon(
                    _phase == 'idle' ? Icons.mic_rounded : Icons.stop_rounded,
                  ),
                  label: Text(
                    _phase == 'idle'
                        ? (en ? 'Start Speaking' : 'ابدأ التحدث')
                        : (en ? 'Stop' : 'إيقاف'),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ),
        ),
      ),
    );
  }
}

class _VoiceSheetFramePainter extends CustomPainter {
  const _VoiceSheetFramePainter({
    required this.progress,
    required this.phaseColor,
    required this.active,
  });

  final double progress;
  final Color phaseColor;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final rect = Offset.zero & size;
    final outer = RRect.fromRectAndRadius(
      rect.deflate(1.5),
      const Radius.circular(29),
    );
    final angle = progress * math.pi * 2;
    final pulse = 0.5 + 0.5 * math.sin(angle);
    final colors = [
      const Color(0xFF007A33),
      phaseColor,
      const Color(0xFF34D399),
      const Color(0xFF38BDF8),
      const Color(0xFFFDE68A),
      const Color(0xFFD21034),
      const Color(0xFF007A33),
    ];

    final haloPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = (active ? 8.5 : 6.0) + pulse * 2.5
      ..shader = SweepGradient(
        transform: GradientRotation(angle),
        colors: colors
            .map((c) => c.withValues(alpha: (active ? 0.28 : 0.17) + 0.10 * pulse))
            .toList(growable: false),
      ).createShader(rect);
    canvas.drawRRect(outer, haloPaint);

    final edgePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = active ? 2.8 : 2.1
      ..shader = SweepGradient(
        transform: GradientRotation(angle),
        colors: colors
            .map((c) => c.withValues(alpha: active ? 0.94 : 0.78))
            .toList(growable: false),
      ).createShader(rect);
    canvas.drawRRect(outer, edgePaint);
  }

  @override
  bool shouldRepaint(covariant _VoiceSheetFramePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.phaseColor != phaseColor ||
      oldDelegate.active != active;
}
