import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../settings/app_preferences.dart';

Future<void> showPomodoroFocusSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const PomodoroFocusSheet(),
  );
}

class PomodoroFocusSheet extends StatefulWidget {
  const PomodoroFocusSheet({super.key});

  @override
  State<PomodoroFocusSheet> createState() => _PomodoroFocusSheetState();
}

class _PomodoroFocusSheetState extends State<PomodoroFocusSheet> {
  static const _statsKey = 'tobi.pomodoro.minutes.v1';
  Timer? _timer;
  int _workMins = 25;
  int _breakMins = 5;
  bool _isBreak = false;
  bool _running = false;
  int _remainingSec = 25 * 60;
  int _totalFocusMins = 0;

  @override
  void initState() {
    super.initState();
    _loadTotal();
  }

  Future<void> _loadTotal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final val = prefs.getInt(_statsKey) ?? 0;
      if (mounted) setState(() => _totalFocusMins = val);
    } catch (_) {}
  }

  Future<void> _addFocusMinutes(int mins) async {
    final next = _totalFocusMins + mins;
    setState(() => _totalFocusMins = next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_statsKey, next);
    } catch (_) {}
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _selectPreset(int work, int brk) {
    _timer?.cancel();
    setState(() {
      _workMins = work;
      _breakMins = brk;
      _isBreak = false;
      _running = false;
      _remainingSec = work * 60;
    });
  }

  void _toggleRun() {
    if (_running) {
      _timer?.cancel();
      setState(() => _running = false);
      return;
    }
    setState(() => _running = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_remainingSec <= 1) {
        _timer?.cancel();
        SystemSound.play(SystemSoundType.alert);
        if (!_isBreak) {
          _addFocusMinutes(_workMins);
        }
        setState(() {
          _isBreak = !_isBreak;
          _remainingSec = (_isBreak ? _breakMins : _workMins) * 60;
          _running = false;
        });
      } else {
        setState(() => _remainingSec--);
      }
    });
  }

  void _reset() {
    _timer?.cancel();
    setState(() {
      _running = false;
      _remainingSec = (_isBreak ? _breakMins : _workMins) * 60;
    });
  }

  String _fmt(int s) {
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final sec = (s % 60).toString().padLeft(2, '0');
    return '$m:$sec';
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final accent = _isBreak ? const Color(0xFF10B981) : const Color(0xFFF43F5E);
    final totalSec = (_isBreak ? _breakMins : _workMins) * 60;
    final progress = 1.0 - (_remainingSec / totalSec).clamp(0.0, 1.0);

    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: Container(
        margin: const EdgeInsets.all(14),
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: accent.withValues(alpha: 0.45)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(Icons.timer_rounded, color: accent),
                const SizedBox(width: 8),
                Text(
                  en ? 'Smart Pomodoro Focus Timer' : 'مؤقّت بومودورو الذكي للتركيز',
                  style: TextStyle(color: palette.textPrimary, fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const Spacer(),
                Chip(
                  label: Text(
                    en ? '$_totalFocusMins min' : '$_totalFocusMins د تركيز',
                    style: TextStyle(color: accent, fontWeight: FontWeight.w700, fontSize: 11),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                for (final p in [(15, 3, '15/3'), (25, 5, '25/5'), (50, 10, '50/10')])
                  ChoiceChip(
                    label: Text(p.$3),
                    selected: _workMins == p.$1,
                    onSelected: (_) => _selectPreset(p.$1, p.$2),
                  ),
              ],
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: 176,
              height: 176,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 10,
                    backgroundColor: palette.chipFill,
                    color: accent,
                    strokeCap: StrokeCap.round,
                  ),
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _fmt(_remainingSec),
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 38,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          _isBreak
                              ? (en ? 'Short Break' : 'استراحة قصيرة')
                              : (en ? 'Deep Focus' : 'جلسة تركيز'),
                          style: TextStyle(color: accent, fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: _reset,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(en ? 'Reset' : 'إعادة'),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  onPressed: _toggleRun,
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  ),
                  icon: Icon(_running ? Icons.pause_rounded : Icons.play_arrow_rounded),
                  label: Text(_running ? (en ? 'Pause' : 'إيقاف مؤقت') : (en ? 'Start Focus' : 'ابدأ التركيز')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
