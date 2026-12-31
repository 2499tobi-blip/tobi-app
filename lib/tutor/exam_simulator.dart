import 'dart:async';

import 'package:flutter/material.dart';

import '../settings/app_preferences.dart';

class ExamSimulatorQuestion {
  const ExamSimulatorQuestion({
    required this.id,
    required this.questionText,
    required this.options,
    required this.correctIndex,
    required this.skillTag,
    required this.explanation,
  });

  final int id;
  final String questionText;
  final List<String> options;
  final int correctIndex;
  final String skillTag;
  final String explanation;
}

Future<void> openExamSimulator(
  BuildContext context, {
  required String title,
  required List<ExamSimulatorQuestion> questions,
  int minutes = 10,
  ValueChanged<Map<int, int>>? onSubmitAnswers,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => ExamSimulatorScreen(
        title: title,
        questions: questions,
        durationMinutes: minutes,
        onSubmitAnswers: onSubmitAnswers,
      ),
    ),
  );
}

class ExamSimulatorScreen extends StatefulWidget {
  const ExamSimulatorScreen({
    super.key,
    required this.title,
    required this.questions,
    this.durationMinutes = 10,
    this.onSubmitAnswers,
  });

  final String title;
  final List<ExamSimulatorQuestion> questions;
  final int durationMinutes;
  final ValueChanged<Map<int, int>>? onSubmitAnswers;

  @override
  State<ExamSimulatorScreen> createState() => _ExamSimulatorScreenState();
}

class _ExamSimulatorScreenState extends State<ExamSimulatorScreen> {
  late int _remainingSeconds = widget.durationMinutes * 60;
  Timer? _timer;
  int _currentIndex = 0;
  final Map<int, int> _answers = {};
  final Set<int> _flagged = {};
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _submitted) return;
      if (_remainingSeconds <= 1) {
        _submitExam();
      } else {
        setState(() => _remainingSeconds--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _submitExam() {
    if (_submitted) return;
    _timer?.cancel();
    setState(() => _submitted = true);
    widget.onSubmitAnswers?.call(Map<int, int>.from(_answers));
  }

  String _fmtTimer(int sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final accent = palette.resolveAccent(const Color(0xFF38BDF8));
    final q = widget.questions[_currentIndex];
    final isUrgent = _remainingSeconds < 60;

    final correctCount = widget.questions
        .where((item) => _answers[item.id] == item.correctIndex)
        .length;
    final scorePct = widget.questions.isEmpty
        ? 0
        : ((correctCount / widget.questions.length) * 100).round();

    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        backgroundColor: palette.canvas,
        appBar: AppBar(
          backgroundColor: palette.surface,
          surfaceTintColor: Colors.transparent,
          title: Text(
            widget.title,
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          actions: [
            Container(
              margin: const EdgeInsetsDirectional.only(end: 14),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: (isUrgent
                        ? const Color(0xFFF43F5E)
                        : const Color(0xFF10B981))
                    .withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: isUrgent
                      ? const Color(0xFFF43F5E)
                      : const Color(0xFF10B981),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.timer_rounded,
                    size: 16,
                    color: isUrgent
                        ? const Color(0xFFF43F5E)
                        : const Color(0xFF10B981),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    _fmtTimer(_remainingSeconds),
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: isUrgent
                          ? const Color(0xFFF43F5E)
                          : const Color(0xFF10B981),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: _submitted
                  ? _buildResults(palette, accent, en, correctCount, scorePct)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Question navigator grid
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (var i = 0; i < widget.questions.length; i++)
                              InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => setState(() => _currentIndex = i),
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    color: i == _currentIndex
                                        ? accent
                                        : _flagged.contains(widget.questions[i].id)
                                            ? const Color(0xFFF59E0B)
                                                .withValues(alpha: 0.25)
                                            : _answers.containsKey(
                                                    widget.questions[i].id)
                                                ? const Color(0xFF10B981)
                                                    .withValues(alpha: 0.22)
                                                : palette.surface,
                                    border: Border.all(
                                      color: i == _currentIndex
                                          ? accent
                                          : _flagged.contains(
                                                  widget.questions[i].id)
                                              ? const Color(0xFFF59E0B)
                                              : palette.hairline,
                                    ),
                                  ),
                                  child: Text(
                                    '${i + 1}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.5,
                                      color: i == _currentIndex
                                          ? Colors.white
                                          : palette.textPrimary,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: palette.surface,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: palette.hairline),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Chip(
                                    label: Text(
                                      q.skillTag.isEmpty
                                          ? (en
                                              ? 'Question ${_currentIndex + 1}'
                                              : 'سؤال ${_currentIndex + 1}')
                                          : q.skillTag,
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                  ),
                                  IconButton.outlined(
                                    tooltip: en
                                        ? 'Flag for review'
                                        : 'وضع علامة للمراجعة',
                                    onPressed: () {
                                      setState(() {
                                        if (_flagged.contains(q.id)) {
                                          _flagged.remove(q.id);
                                        } else {
                                          _flagged.add(q.id);
                                        }
                                      });
                                    },
                                    icon: Icon(
                                      _flagged.contains(q.id)
                                          ? Icons.flag_rounded
                                          : Icons.outlined_flag_rounded,
                                      color: _flagged.contains(q.id)
                                          ? const Color(0xFFF59E0B)
                                          : palette.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                q.questionText,
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  height: 1.55,
                                ),
                              ),
                              const SizedBox(height: 16),
                              for (var oi = 0; oi < q.options.length; oi++) ...[
                                const SizedBox(height: 8),
                                InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () =>
                                      setState(() => _answers[q.id] = oi),
                                  child: Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(14),
                                      color: _answers[q.id] == oi
                                          ? accent.withValues(alpha: 0.16)
                                          : palette.surfaceHigh,
                                      border: Border.all(
                                        color: _answers[q.id] == oi
                                            ? accent
                                            : palette.hairline,
                                        width: _answers[q.id] == oi ? 1.6 : 1,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          _answers[q.id] == oi
                                              ? Icons.radio_button_checked_rounded
                                              : Icons.radio_button_off_rounded,
                                          color: _answers[q.id] == oi
                                              ? accent
                                              : palette.textMuted,
                                          size: 20,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            q.options[oi],
                                            style: TextStyle(
                                              color: palette.textPrimary,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            if (_currentIndex > 0)
                              OutlinedButton.icon(
                                onPressed: () =>
                                    setState(() => _currentIndex--),
                                icon: const Icon(Icons.chevron_left_rounded),
                                label: Text(en ? 'Previous' : 'السابق'),
                              ),
                            const Spacer(),
                            if (_currentIndex < widget.questions.length - 1)
                              FilledButton.icon(
                                onPressed: () =>
                                    setState(() => _currentIndex++),
                                style: FilledButton.styleFrom(
                                  backgroundColor: accent,
                                  foregroundColor: Colors.white,
                                ),
                                icon: const Icon(Icons.chevron_right_rounded),
                                label: Text(en ? 'Next' : 'التالي'),
                              )
                            else
                              FilledButton.icon(
                                onPressed: _submitExam,
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF10B981),
                                  foregroundColor: Colors.white,
                                ),
                                icon: const Icon(Icons.done_all_rounded),
                                label: Text(en
                                    ? 'Submit Exam'
                                    : 'إنهاء وتسليم الامتحان'),
                              ),
                          ],
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResults(
    TobiSurfaceColors palette,
    Color accent,
    bool en,
    int correctCount,
    int scorePct,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              colors: [
                (scorePct >= 70
                        ? const Color(0xFF10B981)
                        : const Color(0xFFF59E0B))
                    .withValues(alpha: 0.2),
                palette.surface,
              ],
            ),
            border: Border.all(color: palette.hairline),
          ),
          child: Column(
            children: [
              Text(
                '$scorePct%',
                style: TextStyle(
                  fontSize: 44,
                  fontWeight: FontWeight.w900,
                  color: scorePct >= 70
                      ? const Color(0xFF10B981)
                      : const Color(0xFFF59E0B),
                ),
              ),
              Text(
                en
                    ? 'You answered $correctCount of ${widget.questions.length} correctly'
                    : 'أجبت بشكل صحيح على $correctCount من ${widget.questions.length} سؤال',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                ),
                child: Text(en ? 'Back to Tutor' : 'العودة للأستاذ'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        for (final item in widget.questions) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _answers[item.id] == item.correctIndex
                    ? const Color(0xFF10B981).withValues(alpha: 0.5)
                    : const Color(0xFFF43F5E).withValues(alpha: 0.5),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.questionText,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  en
                      ? 'Correct: ${item.options[item.correctIndex]}'
                      : 'الإجابة الصحيحة: ${item.options[item.correctIndex]}',
                  style: const TextStyle(
                    color: Color(0xFF10B981),
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
                if (item.explanation.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    item.explanation,
                    style: TextStyle(color: palette.textMuted, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}
