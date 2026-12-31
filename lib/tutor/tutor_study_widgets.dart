import 'package:flutter/material.dart';

import '../settings/app_preferences.dart';
import '../ui/glass_chrome.dart';
import 'study_progress.dart';

/// Interactive multiple-choice and true/false assessment card with per-skill
/// weakness reporting, dynamic subject accent coloring, per-question "Explain
/// More", and one-tap Arabic PDF export.
class TutorQuizSection extends StatelessWidget {
  const TutorQuizSection({
    super.key,
    required this.quiz,
    required this.selectedAnswers,
    required this.evaluation,
    required this.evaluating,
    required this.exportingPdf,
    required this.onSelectOption,
    required this.onSubmitQuiz,
    required this.onRetryQuiz,
    required this.onExportPdf,
    this.accentColor = GeminiPalette.blueAccent,
    this.onGenerateMoreQuiz,
    this.onExplainMoreQuestion,
    this.questionExtraExplanations = const {},
    this.loadingQuestionExplainIndex,
  });

  final Map<String, dynamic> quiz;
  final Map<int, int> selectedAnswers;
  final Map<String, dynamic>? evaluation;
  final bool evaluating;
  final bool exportingPdf;
  final Color accentColor;
  final void Function(int questionIndex, int optionIndex) onSelectOption;
  final VoidCallback onSubmitQuiz;
  final VoidCallback onRetryQuiz;
  final VoidCallback onExportPdf;
  final VoidCallback? onGenerateMoreQuiz;
  final void Function(int questionIndex, Map<String, dynamic> question)?
      onExplainMoreQuestion;
  final Map<int, Map<String, dynamic>> questionExtraExplanations;
  final int? loadingQuestionExplainIndex;

  @override
  Widget build(BuildContext context) {
    final en = AppPreferencesController.instance.isEnglish;
    final questions = (quiz['questions'] as List?)
            ?.whereType<Map<String, dynamic>>()
            .toList() ??
        const <Map<String, dynamic>>[];
    final eval = evaluation;
    final evalResults = (eval?['results'] as List?)
            ?.whereType<Map<String, dynamic>>()
            .toList() ??
        const <Map<String, dynamic>>[];
    final answeredCount = selectedAnswers.length;
    final allAnswered = questions.isNotEmpty && answeredCount >= questions.length;
    final ragSource = '${quiz['rag_source'] ?? ''}'.trim();
    final darkInk =
        accentColor.computeLuminance() > 0.45 ? const Color(0xFF0A192F) : Colors.white;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: GeminiPalette.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.42),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.quiz_rounded,
                      color: accentColor,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${quiz['title_ar'] ?? (en ? 'Interactive Quiz' : 'اختبار تفاعلي')}',
                          style: TextStyle(
                            color: accentColor,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          en
                              ? 'Answered $answeredCount of ${questions.length} questions'
                              : 'تمت الإجابة على $answeredCount من ${questions.length} أسئلة',
                          style: const TextStyle(
                            color: GeminiPalette.textMuted,
                            fontSize: 12.5,
                          ),
                        ),
                        if (ragSource.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: accentColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: accentColor.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Text(
                              en
                                  ? 'Based on file (RAG): $ragSource'
                                  : 'مبني على الملف (RAG): $ragSource',
                              style: TextStyle(
                                color: accentColor,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              FilledButton.tonalIcon(
                onPressed: exportingPdf ? null : onExportPdf,
                style: FilledButton.styleFrom(
                  backgroundColor: accentColor.withValues(alpha: 0.16),
                  foregroundColor: accentColor,
                  side: BorderSide(color: accentColor.withValues(alpha: 0.45)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: exportingPdf
                    ? SizedBox.square(
                        dimension: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: accentColor,
                        ),
                      )
                    : const Icon(Icons.picture_as_pdf_rounded, size: 16),
                label: Text(
                  exportingPdf
                      ? (en ? 'Exporting...' : 'جارٍ التصدير...')
                      : (en ? 'Export Quiz PDF' : 'تصدير الاختبار PDF'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              minHeight: 6,
              value: questions.isEmpty ? 0 : answeredCount / questions.length,
              backgroundColor: const Color(0xFF282A2C),
              valueColor: AlwaysStoppedAnimation<Color>(accentColor),
            ),
          ),
          if (eval != null) ...[
            const SizedBox(height: 14),
            _QuizEvaluationReportCard(evaluation: eval),
          ],
          const SizedBox(height: 14),
          for (int qIdx = 0; qIdx < questions.length; qIdx++)
            _QuizQuestionCard(
              index: qIdx,
              question: questions[qIdx],
              accentColor: accentColor,
              selectedOption: selectedAnswers[qIdx],
              result: qIdx < evalResults.length ? evalResults[qIdx] : null,
              locked: eval != null,
              onSelectOption: (optIdx) => onSelectOption(qIdx, optIdx),
              extraExplanation: questionExtraExplanations[qIdx],
              loadingExtra: loadingQuestionExplainIndex == qIdx,
              onExplainMore: onExplainMoreQuestion == null
                  ? null
                  : () => onExplainMoreQuestion!(qIdx, questions[qIdx]),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              if (eval == null)
                FilledButton.icon(
                  onPressed: (!allAnswered || evaluating) ? null : onSubmitQuiz,
                  style: FilledButton.styleFrom(
                    backgroundColor: accentColor,
                    foregroundColor: darkInk,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                  ),
                  icon: evaluating
                      ? SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: darkInk,
                          ),
                        )
                      : const Icon(Icons.fact_check_rounded),
                  label: Text(
                    evaluating
                        ? (en ? 'Grading answers...' : 'جارٍ تصحيح الإجابات...')
                        : (en
                            ? 'Grade Quiz & View Score'
                            : 'تصحيح الاختبار وعرض النتيجة'),
                  ),
                ),
              OutlinedButton.icon(
                onPressed: onRetryQuiz,
                style: OutlinedButton.styleFrom(
                  foregroundColor: accentColor,
                  side: BorderSide(color: accentColor.withValues(alpha: 0.45)),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(
                  eval == null
                      ? (en ? 'Reset Answers' : 'تصفير الإجابات')
                      : (en ? 'Try Again' : 'إعادة المحاولة'),
                ),
              ),
              if (onGenerateMoreQuiz != null)
                FilledButton.tonalIcon(
                  onPressed: onGenerateMoreQuiz,
                  style: FilledButton.styleFrom(
                    backgroundColor: accentColor.withValues(alpha: 0.14),
                    foregroundColor: accentColor,
                    side: BorderSide(color: accentColor.withValues(alpha: 0.45)),
                  ),
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                  label: Text(
                    en ? 'Extra Quiz (New Questions)' : 'اختبار إضافي (أسئلة جديدة)',
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuizEvaluationReportCard extends StatelessWidget {
  const _QuizEvaluationReportCard({required this.evaluation});

  final Map<String, dynamic> evaluation;

  @override
  Widget build(BuildContext context) {
    final en = AppPreferencesController.instance.isEnglish;
    final score = evaluation['score_percent'] as int? ?? 0;
    final correct = evaluation['correct_count'] as int? ?? 0;
    final total = evaluation['total_questions'] as int? ?? 0;
    final label = '${evaluation['performance_label'] ?? ''}';
    final advice = '${evaluation['advice_ar'] ?? ''}';
    final strongSkills = (evaluation['strong_skills'] as List?)
            ?.map((e) => '$e'.trim())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const <String>[];
    final weakSkills = (evaluation['weak_skills'] as List?)
            ?.map((e) => '$e'.trim())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const <String>[];
    final goodScore = score >= 70;
    final accent = goodScore ? const Color(0xFF81C995) : const Color(0xFFFDE047);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF13222F),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: accent.withValues(alpha: 0.16),
                child: Text(
                  '$score%',
                  style: TextStyle(
                    color: accent,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      en
                          ? 'Final Score: $correct of $total ($score%)'
                          : 'النتيجة النهائية: $correct من $total ($score%)',
                      style: TextStyle(
                        color: accent,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    if (label.isNotEmpty)
                      Text(
                        label,
                        style: const TextStyle(
                          color: Color(0xFFE3E3E3),
                          fontSize: 12.5,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (advice.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              advice,
              style: const TextStyle(
                color: Color(0xFFC4C7C5),
                height: 1.5,
                fontSize: 13.5,
              ),
            ),
          ],
          if (strongSkills.isNotEmpty || weakSkills.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final s in strongSkills)
                  Chip(
                    avatar: const Icon(
                      Icons.check_circle_rounded,
                      color: Color(0xFF81C995),
                      size: 16,
                    ),
                    label: Text(
                      en ? 'Mastered: $s' : 'إتقان: $s',
                      style: const TextStyle(
                        color: Color(0xFF81C995),
                        fontSize: 11.5,
                      ),
                    ),
                    backgroundColor: const Color(0xFF1A2E22),
                    side: BorderSide(
                      color: const Color(0xFF81C995).withValues(alpha: 0.35),
                    ),
                  ),
                for (final w in weakSkills)
                  Chip(
                    avatar: const Icon(
                      Icons.priority_high_rounded,
                      color: Color(0xFFFCA5A5),
                      size: 16,
                    ),
                    label: Text(
                      en ? 'Needs Review: $w' : 'تحتاج مراجعة: $w',
                      style: const TextStyle(
                        color: Color(0xFFFCA5A5),
                        fontSize: 11.5,
                      ),
                    ),
                    backgroundColor: const Color(0xFF2F1D1F),
                    side: BorderSide(
                      color: const Color(0xFFFCA5A5).withValues(alpha: 0.35),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _QuizQuestionCard extends StatelessWidget {
  const _QuizQuestionCard({
    required this.index,
    required this.question,
    required this.accentColor,
    required this.selectedOption,
    required this.result,
    required this.locked,
    required this.onSelectOption,
    this.extraExplanation,
    this.loadingExtra = false,
    this.onExplainMore,
  });

  final int index;
  final Map<String, dynamic> question;
  final Color accentColor;
  final int? selectedOption;
  final Map<String, dynamic>? result;
  final bool locked;
  final ValueChanged<int> onSelectOption;
  final Map<String, dynamic>? extraExplanation;
  final bool loadingExtra;
  final VoidCallback? onExplainMore;

  @override
  Widget build(BuildContext context) {
    final en = AppPreferencesController.instance.isEnglish;
    final options = (question['options'] as List?)
            ?.map((e) => '$e')
            .toList() ??
        const <String>[];
    final expression = '${question['expression'] ?? ''}'.trim();
    final skillTag = '${question['skill_tag'] ?? ''}'.trim();
    final qType = '${question['type'] ?? 'mcq'}' == 'tf'
        ? (en ? 'True / False' : 'صح / خطأ')
        : (en ? 'Multiple Choice' : 'اختيار من متعدد');
    final correctIdx = result?['correct_index'] as int?;
    final explanation = '${result?['explanation_ar'] ?? ''}'.trim();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF282A2C),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF3C4043)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                      border:
                          Border.all(color: accentColor.withValues(alpha: 0.4)),
                    ),
                    child: Text(
                      en
                          ? 'Question ${index + 1} • $qType'
                          : 'سؤال ${index + 1} • $qType',
                      style: TextStyle(
                        color: accentColor,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (skillTag.isNotEmpty)
                    Text(
                      en ? 'Skill: $skillTag' : 'المهارة: $skillTag',
                      style: const TextStyle(
                        color: Color(0xFF9AA0A6),
                        fontSize: 11.5,
                      ),
                    ),
                ],
              ),
              if (onExplainMore != null)
                TextButton.icon(
                  onPressed: loadingExtra ? null : onExplainMore,
                  style: TextButton.styleFrom(
                    foregroundColor: accentColor,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: loadingExtra
                      ? SizedBox.square(
                          dimension: 13,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: accentColor,
                          ),
                        )
                      : const Icon(Icons.help_outline_rounded, size: 15),
                  label: Text(
                    loadingExtra
                        ? (en ? 'Explaining...' : 'جارٍ التوضيح...')
                        : (en ? 'Explain More' : 'اشرح أكثر'),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${question['question_ar'] ?? ''}',
            style: const TextStyle(
              color: Color(0xFFE3E3E3),
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              height: 1.45,
            ),
          ),
          if (expression.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF131314),
                borderRadius: BorderRadius.circular(10),
              ),
              child: SelectableText(
                expression,
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  color: Color(0xFFE3E3E3),
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          for (int optIdx = 0; optIdx < options.length; optIdx++) ...[
            Builder(
              builder: (context) {
                final isChosen = selectedOption == optIdx;
                final isRightAnswer = correctIdx != null && optIdx == correctIdx;
                final isWrongChosen = locked && isChosen && !isRightAnswer;

                Color borderColor = const Color(0xFF3C4043);
                Color bgColor = const Color(0xFF1E1F20);
                IconData leadingIcon = isChosen
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded;
                Color iconColor =
                    isChosen ? accentColor : const Color(0xFF9AA0A6);

                if (locked && isRightAnswer) {
                  borderColor = const Color(0xFF81C995);
                  bgColor = const Color(0xFF1A2E22);
                  leadingIcon = Icons.check_circle_rounded;
                  iconColor = const Color(0xFF81C995);
                } else if (isWrongChosen) {
                  borderColor = const Color(0xFFFCA5A5);
                  bgColor = const Color(0xFF2F1D1F);
                  leadingIcon = Icons.cancel_rounded;
                  iconColor = const Color(0xFFFCA5A5);
                } else if (isChosen) {
                  borderColor = accentColor;
                  bgColor = accentColor.withValues(alpha: 0.14);
                }

                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: locked ? null : () => onSelectOption(optIdx),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: bgColor,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        children: [
                          Icon(leadingIcon, size: 18, color: iconColor),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              options[optIdx],
                              style: const TextStyle(
                                color: Color(0xFFE3E3E3),
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
          if (locked && explanation.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                en ? 'Explanation: $explanation' : 'الشرح: $explanation',
                style: TextStyle(
                  color: accentColor,
                  fontSize: 12.5,
                  height: 1.45,
                ),
              ),
            ),
          ],
          if (extraExplanation != null) ...[
            const SizedBox(height: 8),
            TutorExtraExplanationBox(
              data: extraExplanation!,
              accentColor: accentColor,
            ),
          ],
        ],
      ),
    );
  }
}

/// Interactive flip-card deck for quick recall practice, mastery tracking,
/// dynamic accent theming, and "Explain More" support.
class TutorFlashcardsSection extends StatelessWidget {
  const TutorFlashcardsSection({
    super.key,
    required this.deck,
    required this.currentIndex,
    required this.flipped,
    required this.masteredIndices,
    required this.reviewIndices,
    required this.exportingPdf,
    required this.onToggleFlip,
    required this.onPrevious,
    required this.onNext,
    required this.onMarkMastered,
    required this.onMarkReview,
    required this.onExportPdf,
    this.accentColor = GeminiPalette.blueAccent,
    this.onExplainMoreCard,
    this.cardExtraExplanation,
    this.loadingCardExplain = false,
  });

  final Map<String, dynamic> deck;
  final int currentIndex;
  final bool flipped;
  final Set<int> masteredIndices;
  final Set<int> reviewIndices;
  final bool exportingPdf;
  final Color accentColor;
  final VoidCallback onToggleFlip;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onMarkMastered;
  final VoidCallback onMarkReview;
  final VoidCallback onExportPdf;
  final void Function(int cardIndex, Map<String, dynamic> card)?
      onExplainMoreCard;
  final Map<String, dynamic>? cardExtraExplanation;
  final bool loadingCardExplain;

  @override
  Widget build(BuildContext context) {
    final en = AppPreferencesController.instance.isEnglish;
    final cards = (deck['cards'] as List?)
            ?.whereType<Map<String, dynamic>>()
            .toList() ??
        const <Map<String, dynamic>>[];
    if (cards.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: GeminiPalette.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: GeminiPalette.hairline),
        ),
        child: Text(
          en
              ? 'No flashcards yet — tap "Flashcards" to generate.'
              : 'لا توجد بطاقات استذكار حالياً — اضغط «بطاقات الاستذكار» لإعادة التوليد.',
          style: const TextStyle(color: GeminiPalette.textMuted),
          textAlign: TextAlign.center,
        ),
      );
    }
    final safeIdx = currentIndex.clamp(0, cards.length - 1);
    final card = cards[safeIdx];
    final expression = '${card['expression'] ?? ''}'.trim();
    final isMastered = masteredIndices.contains(safeIdx);
    final needsReview = reviewIndices.contains(safeIdx);
    final ragSource = '${deck['rag_source'] ?? ''}'.trim();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: GeminiPalette.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.42),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.style_rounded,
                      color: accentColor,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${deck['title_ar'] ?? (en ? 'Flashcards' : 'بطاقات الاستذكار')}',
                          style: TextStyle(
                            color: accentColor,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          en
                              ? 'Mastered ${masteredIndices.length} of ${cards.length} • Card ${safeIdx + 1} / ${cards.length}'
                              : 'أتقنت ${masteredIndices.length} من ${cards.length} بطاقة • بطاقة ${safeIdx + 1} / ${cards.length}',
                          style: const TextStyle(
                            color: GeminiPalette.textMuted,
                            fontSize: 12.5,
                          ),
                        ),
                        if (ragSource.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: accentColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: accentColor.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Text(
                              en
                                  ? 'Based on file (RAG): $ragSource'
                                  : 'مبني على الملف (RAG): $ragSource',
                              style: TextStyle(
                                color: accentColor,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              FilledButton.tonalIcon(
                onPressed: exportingPdf ? null : onExportPdf,
                style: FilledButton.styleFrom(
                  backgroundColor: accentColor.withValues(alpha: 0.16),
                  foregroundColor: accentColor,
                  side: BorderSide(color: accentColor.withValues(alpha: 0.45)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: exportingPdf
                    ? SizedBox.square(
                        dimension: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: accentColor,
                        ),
                      )
                    : const Icon(Icons.picture_as_pdf_rounded, size: 16),
                label: Text(
                  exportingPdf
                      ? (en ? 'Exporting...' : 'جارٍ التصدير...')
                      : (en ? 'Export Cards PDF' : 'تصدير البطاقات PDF'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onToggleFlip,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Container(
                key: ValueKey('flashcard_${safeIdx}_$flipped'),
                width: double.infinity,
                constraints: const BoxConstraints(minHeight: 165),
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: flipped
                        ? [
                            accentColor.withValues(alpha: 0.16),
                            const Color(0xFF161A20),
                          ]
                        : const [Color(0xFF282A2C), Color(0xFF1E2228)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isMastered
                        ? const Color(0xFF81C995)
                        : (needsReview
                            ? const Color(0xFFFDE047)
                            : accentColor.withValues(alpha: 0.72)),
                    width: 1.35,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          flipped
                              ? (en
                                  ? 'Back • Answer'
                                  : 'الوجه الخلفي • الإجابة')
                              : (en
                                  ? 'Front • Tap to flip card'
                                  : 'الوجه الأمامي • اضغط لقلب البطاقة'),
                          style: TextStyle(
                            color: flipped
                                ? const Color(0xFF81C995)
                                : accentColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Icon(
                          Icons.touch_app_rounded,
                          size: 16,
                          color: Color(0xFF9AA0A6),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      flipped
                          ? '${card['back_ar'] ?? ''}'
                          : '${card['front_ar'] ?? ''}',
                      style: const TextStyle(
                        color: Color(0xFFE3E3E3),
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        height: 1.5,
                      ),
                    ),
                    if (!flipped && expression.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF131314),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: SelectableText(
                          expression,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            color: accentColor,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                    if (flipped && '${card['tip_ar'] ?? ''}'.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          en
                              ? 'Memory Tip: ${card['tip_ar']}'
                              : 'تلميح الحفظ: ${card['tip_ar']}',
                          style: const TextStyle(
                            color: Color(0xFFC4C7C5),
                            fontSize: 13,
                            height: 1.4,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (onExplainMoreCard != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.tonalIcon(
                onPressed: loadingCardExplain
                    ? null
                    : () => onExplainMoreCard!(safeIdx, card),
                style: FilledButton.styleFrom(
                  backgroundColor: accentColor.withValues(alpha: 0.14),
                  foregroundColor: accentColor,
                  side: BorderSide(color: accentColor.withValues(alpha: 0.4)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
                icon: loadingCardExplain
                    ? SizedBox.square(
                        dimension: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: accentColor,
                        ),
                      )
                    : const Icon(Icons.auto_awesome_rounded, size: 16),
                label: Text(
                  loadingCardExplain
                      ? (en
                          ? 'Preparing deeper explanation...'
                          : 'جارٍ إعداد شرح أعمق...')
                      : (en
                          ? 'Explain This Card More'
                          : 'اشرح هذه البطاقة أكثر'),
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ),
          ],
          if (cardExtraExplanation != null) ...[
            const SizedBox(height: 10),
            TutorExtraExplanationBox(
              data: cardExtraExplanation!,
              accentColor: accentColor,
            ),
          ],
          if (flipped) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: [
                for (final sm in [
                  (0, en ? 'Again (1d)' : 'أعدها (يوم)', const Color(0xFFF43F5E)),
                  (3, en ? 'Hard (2d)' : 'صعبة (يومان)', const Color(0xFFF59E0B)),
                  (4, en ? 'Good (3d)' : 'جيدة (3 أيام)', const Color(0xFF38BDF8)),
                  (5, en ? 'Easy (6d)' : 'سهلة (6 أيام)', const Color(0xFF10B981)),
                ])
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      sm.$2,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: sm.$3,
                      ),
                    ),
                    backgroundColor: sm.$3.withValues(alpha: 0.14),
                    side: BorderSide(color: sm.$3.withValues(alpha: 0.45)),
                    onPressed: () {
                      Sm2Storage.recordReview(
                        '${card['id'] ?? safeIdx}:${('${card['front_ar'] ?? ''}').hashCode}',
                        sm.$1,
                      );
                      if (sm.$1 >= 4) {
                        onMarkMastered();
                      } else {
                        onMarkReview();
                      }
                    },
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: safeIdx > 0 ? onPrevious : null,
                    icon: Icon(
                      en
                          ? Icons.chevron_left_rounded
                          : Icons.chevron_right_rounded,
                    ),
                    label: Text(en ? 'Previous' : 'السابق'),
                  ),
                  OutlinedButton.icon(
                    onPressed: safeIdx + 1 < cards.length ? onNext : null,
                    icon: Icon(
                      en
                          ? Icons.chevron_right_rounded
                          : Icons.chevron_left_rounded,
                    ),
                    label: Text(en ? 'Next' : 'التالي'),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: onMarkReview,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF332917),
                      foregroundColor: const Color(0xFFFDE047),
                    ),
                    icon: const Icon(Icons.replay_rounded, size: 17),
                    label: Text(en ? 'Needs Review' : 'تحتاج مراجعة'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: onMarkMastered,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF1A2E22),
                      foregroundColor: const Color(0xFF81C995),
                    ),
                    icon: const Icon(Icons.check_rounded, size: 17),
                    label: Text(en ? 'Mastered' : 'أتقنتها'),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Reusable inline card displaying a deeper/simpler/example-driven follow-up explanation.
class TutorExtraExplanationBox extends StatelessWidget {
  const TutorExtraExplanationBox({
    super.key,
    required this.data,
    required this.accentColor,
  });

  final Map<String, dynamic> data;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final en = AppPreferencesController.instance.isEnglish;
    final title =
        '${data['title_ar'] ?? (en ? 'Extra Explanation' : 'شرح وتوضيح إضافي')}'
            .trim();
    final explanation = '${data['explanation_ar'] ?? ''}'.trim();
    final points = (data['key_points'] as List?)
            ?.map((e) => '$e'.trim())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const <String>[];
    final extraExample = '${data['extra_example'] ?? ''}'.trim();
    final ragSource = '${data['rag_source'] ?? ''}'.trim();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accentColor.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.lightbulb_rounded, size: 17, color: accentColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: accentColor,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
              ),
              if (ragSource.isNotEmpty)
                Flexible(
                  child: Text(
                    ragSource,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: GeminiPalette.textMuted,
                      fontSize: 10.5,
                    ),
                  ),
                ),
            ],
          ),
          if (explanation.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              explanation,
              style: const TextStyle(
                color: GeminiPalette.textPrimary,
                fontSize: 13.5,
                height: 1.55,
              ),
            ),
          ],
          if (points.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final pt in points)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: accentColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        pt,
                        style: const TextStyle(
                          color: GeminiPalette.textSecondary,
                          fontSize: 12.8,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          if (extraExample.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: GeminiPalette.canvas.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: GeminiPalette.hairline.withValues(alpha: 0.5),
                ),
              ),
              child: Text(
                en ? 'Extra Example: $extraExample' : 'مثال إضافي: $extraExample',
                style: const TextStyle(
                  color: GeminiPalette.textPrimary,
                  fontSize: 12.8,
                  height: 1.45,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
