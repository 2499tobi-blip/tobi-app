import 'package:flutter/material.dart';

import '../settings/app_preferences.dart';

class SlashCommandOption {
  const SlashCommandOption({
    required this.commandAr,
    required this.commandEn,
    required this.labelAr,
    required this.labelEn,
    required this.promptAr,
    required this.promptEn,
    required this.icon,
  });

  final String commandAr;
  final String commandEn;
  final String labelAr;
  final String labelEn;
  final String promptAr;
  final String promptEn;
  final IconData icon;

  String command(bool en) => en ? commandEn : commandAr;
  String label(bool en) => en ? labelEn : labelAr;
  String prompt(bool en) => en ? promptEn : promptAr;
}

const List<SlashCommandOption> kSlashCommands = [
  SlashCommandOption(
    commandAr: '/لخص',
    commandEn: '/summarize',
    labelAr: 'تلخيص سريع في نقاط واضحة',
    labelEn: 'Crisp bullet summary',
    promptAr: 'لخّص النص التالي في نقاط مختصرة وواضحة:\n',
    promptEn: 'Summarize the following into clear bullet points:\n',
    icon: Icons.summarize_rounded,
  ),
  SlashCommandOption(
    commandAr: '/اختبرني',
    commandEn: '/quiz',
    labelAr: 'توليد أسئلة اختبار سريعة',
    labelEn: 'Generate quick quiz questions',
    promptAr: 'اصنع لي 5 أسئلة اختيار من متعدد مع الإجابات حول:\n',
    promptEn: 'Create 5 multiple-choice quiz questions with answers about:\n',
    icon: Icons.quiz_rounded,
  ),
  SlashCommandOption(
    commandAr: '/ترجم',
    commandEn: '/translate',
    labelAr: 'ترجمة احترافية عربية ⇄ إنجليزية',
    labelEn: 'Translate Arabic ⇄ English',
    promptAr: 'ترجم النص التالي ترجمة احترافية دقيقة:\n',
    promptEn: 'Translate the following accurately and naturally:\n',
    icon: Icons.translate_rounded,
  ),
  SlashCommandOption(
    commandAr: '/صحح',
    commandEn: '/fix',
    labelAr: 'تصحيح الإملاء والصياغة',
    labelEn: 'Proofread & polish grammar',
    promptAr: 'صحّح الأخطاء الإملائية والنحوية وحسّن صياغة النص التالي:\n',
    promptEn: 'Proofread, fix grammar, and polish this text:\n',
    icon: Icons.spellcheck_rounded,
  ),
  SlashCommandOption(
    commandAr: '/كود',
    commandEn: '/code',
    labelAr: 'كتابة أو مراجعة كود برمجي',
    labelEn: 'Write or debug clean code',
    promptAr: 'اكتب كوداً نظيفاً ومنظماً مع شرح مبسط للخطوات:\n',
    promptEn: 'Write clean, well-structured code with brief explanation for:\n',
    icon: Icons.code_rounded,
  ),
  SlashCommandOption(
    commandAr: '/ايميل',
    commandEn: '/email',
    labelAr: 'صياغة بريد إلكتروني رسمي',
    labelEn: 'Draft a professional email',
    promptAr: 'صُغ بريداً إلكترونياً رسمياً ومختصراً بخصوص:\n',
    promptEn: 'Draft a concise, professional email about:\n',
    icon: Icons.email_rounded,
  ),
  SlashCommandOption(
    commandAr: '/بسيط',
    commandEn: '/eli5',
    labelAr: 'شرح مبسط جداً مع مثال يومي',
    labelEn: 'Explain simply with analogy',
    promptAr: 'اشرح الفكرة التالية بأسلوب مبسّط جداً مع مثال من الحياة اليومية:\n',
    promptEn: 'Explain this very simply using an everyday analogy:\n',
    icon: Icons.lightbulb_rounded,
  ),
  SlashCommandOption(
    commandAr: '/جدول',
    commandEn: '/table',
    labelAr: 'مقارنة مرتبة في جدول',
    labelEn: 'Structured comparison table',
    promptAr: 'اعرض مقارنة منظمة في جدول واضح بين:\n',
    promptEn: 'Create a structured comparison table for:\n',
    icon: Icons.table_chart_rounded,
  ),
];

List<SlashCommandOption> filterSlashCommands(String input) {
  final trimmed = input.trimLeft();
  if (!trimmed.startsWith('/')) return const [];
  if (trimmed.contains(' ') || trimmed.contains('\n')) return const [];
  final q = trimmed.toLowerCase();
  return kSlashCommands.where((c) {
    return c.commandAr.toLowerCase().contains(q) ||
        c.commandEn.toLowerCase().contains(q) ||
        c.labelAr.toLowerCase().contains(q) ||
        c.labelEn.toLowerCase().contains(q);
  }).toList(growable: false);
}

class SlashCommandPopup extends StatelessWidget {
  const SlashCommandPopup({
    super.key,
    required this.commands,
    required this.onSelect,
  });

  final List<SlashCommandOption> commands;
  final ValueChanged<SlashCommandOption> onSelect;

  @override
  Widget build(BuildContext context) {
    if (commands.isEmpty) return const SizedBox.shrink();
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final accent = palette.resolveAccent(const Color(0xFF38BDF8));

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      constraints: const BoxConstraints(maxHeight: 220),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: palette.isLight ? 0.08 : 0.35),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ListView.separated(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 6),
          itemCount: commands.length,
          separatorBuilder: (_, __) => Divider(height: 1, color: palette.hairline),
          itemBuilder: (_, idx) {
            final cmd = commands[idx];
            return ListTile(
              dense: true,
              leading: Icon(cmd.icon, color: accent, size: 19),
              title: Text(
                cmd.command(en),
                style: TextStyle(
                  color: accent,
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                ),
              ),
              subtitle: Text(
                cmd.label(en),
                style: TextStyle(color: palette.textMuted, fontSize: 11.5),
              ),
              onTap: () => onSelect(cmd),
            );
          },
        ),
      ),
    );
  }
}
