import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../settings/app_preferences.dart';

class StudyPlanTask {
  StudyPlanTask({
    required this.id,
    required this.subject,
    required this.dayLabel,
    required this.minutes,
    this.done = false,
  });

  final String id;
  final String subject;
  final String dayLabel;
  final int minutes;
  bool done;

  Map<String, dynamic> toJson() => {
        'id': id,
        'subject': subject,
        'day': dayLabel,
        'mins': minutes,
        'done': done,
      };

  factory StudyPlanTask.fromJson(Map<String, dynamic> j) => StudyPlanTask(
        id: '${j['id'] ?? ''}',
        subject: '${j['subject'] ?? ''}',
        dayLabel: '${j['day'] ?? ''}',
        minutes: (j['mins'] as num?)?.toInt() ?? 45,
        done: j['done'] == true,
      );
}

Future<void> showStudyPlannerSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _StudyPlannerSheet(),
  );
}

class _StudyPlannerSheet extends StatefulWidget {
  const _StudyPlannerSheet();

  @override
  State<_StudyPlannerSheet> createState() => _StudyPlannerSheetState();
}

class _StudyPlannerSheetState extends State<_StudyPlannerSheet> {
  static const _prefKey = 'tobi.study.planner.v1';
  final _subjectsCtrl = TextEditingController();
  int _dailyHours = 2;
  List<StudyPlanTask> _tasks = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _subjectsCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      if (raw != null && raw.isNotEmpty && mounted) {
        setState(() {
          _tasks = (jsonDecode(raw) as List)
              .whereType<Map<String, dynamic>>()
              .map(StudyPlanTask.fromJson)
              .toList();
        });
      }
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, jsonEncode(_tasks.map((t) => t.toJson()).toList()));
    } catch (_) {}
  }

  void _buildWeeklyPlan() {
    final en = AppPreferencesController.instance.isEnglish;
    final subjects = _subjectsCtrl.text
        .split(RegExp(r'[,،\n]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (subjects.isEmpty) return;
    final days = en
        ? ['Sat', 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri']
        : ['السبت', 'الأحد', 'الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة'];
    final slotMins = ((_dailyHours * 60) ~/ 2).clamp(25, 90);
    final generated = <StudyPlanTask>[];
    for (var d = 0; d < days.length; d++) {
      final s1 = subjects[(d * 2) % subjects.length];
      final s2 = subjects[(d * 2 + 1) % subjects.length];
      generated.add(StudyPlanTask(id: 't_${d}_1', subject: s1, dayLabel: days[d], minutes: slotMins));
      if (subjects.length > 1) {
        generated.add(StudyPlanTask(id: 't_${d}_2', subject: s2, dayLabel: days[d], minutes: slotMins));
      }
    }
    setState(() => _tasks = generated);
    _save();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final accent = palette.resolveAccent(const Color(0xFF38BDF8));
    final doneCount = _tasks.where((t) => t.done).length;
    final pct = _tasks.isEmpty ? 0.0 : doneCount / _tasks.length;

    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: DraggableScrollableSheet(
        initialChildSize: 0.84,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        expand: false,
        builder: (_, scrollCtrl) => Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: palette.hairline),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(width: 42, height: 4, decoration: BoxDecoration(color: palette.hairline, borderRadius: BorderRadius.circular(99))),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                child: Row(
                  children: [
                    Icon(Icons.calendar_month_rounded, color: accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        en ? 'Weekly Study Planner' : 'باني جدول المذاكرة الأسبوعي',
                        style: TextStyle(color: palette.textPrimary, fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (_tasks.isNotEmpty)
                      Text('${(pct * 100).round()}%', style: TextStyle(color: accent, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Column(
                  children: [
                    TextField(
                      controller: _subjectsCtrl,
                      decoration: InputDecoration(
                        hintText: en ? 'Subjects separated by comma (Math, Physics...)' : 'المواد مفصولة بفاصلة (رياضيات، فيزياء، أحياء...)',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(en ? 'Daily: $_dailyHours h' : 'يومياً: $_dailyHours س', style: TextStyle(color: palette.textMuted, fontSize: 12.5)),
                        Expanded(
                          child: Slider(
                            value: _dailyHours.toDouble(),
                            min: 1,
                            max: 6,
                            divisions: 5,
                            onChanged: (v) => setState(() => _dailyHours = v.round()),
                          ),
                        ),
                        FilledButton(
                          onPressed: _buildWeeklyPlan,
                          style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white),
                          child: Text(en ? 'Generate' : 'توليد الجدول'),
                        ),
                      ],
                    ),
                    if (_tasks.isNotEmpty)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(value: pct, minHeight: 7, color: accent, backgroundColor: palette.chipFill),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.builder(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                  itemCount: _tasks.length,
                  itemBuilder: (_, idx) {
                    final t = _tasks[idx];
                    return CheckboxListTile(
                      value: t.done,
                      onChanged: (v) {
                        setState(() => t.done = v == true);
                        _save();
                      },
                      title: Text(
                        t.subject,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontWeight: FontWeight.w700,
                          decoration: t.done ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      subtitle: Text('${t.dayLabel} • ${t.minutes} ${en ? 'min' : 'دقيقة'}', style: TextStyle(color: palette.textMuted, fontSize: 12)),
                      activeColor: accent,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
