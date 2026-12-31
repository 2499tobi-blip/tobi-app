import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tobi/chat/slash_commands.dart';
import 'package:tobi/games/daily_challenge.dart';
import 'package:tobi/tutor/exam_simulator.dart';
import 'package:tobi/tutor/study_progress.dart';
import 'package:tobi/ui/before_after_slider.dart';
import 'package:tobi/ui/command_palette.dart';

final Uint8List _tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+X2ZkAAAAASUVORK5CYII=',
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('filterSlashCommands filters Arabic and English commands', () {
    expect(filterSlashCommands('hello'), isEmpty);
    expect(filterSlashCommands('/'), hasLength(kSlashCommands.length));
    expect(filterSlashCommands('/لخص').first.commandEn, '/summarize');
    expect(filterSlashCommands('/quiz').first.commandAr, '/اختبرني');
    expect(filterSlashCommands('/quiz extra text'), isEmpty);
  });

  test('Sm2CardState calculates spaced repetition intervals accurately', () {
    const fresh = Sm2CardState();
    final firstGood = fresh.review(4);
    expect(firstGood.repetitions, 1);
    expect(firstGood.intervalDays, 1);

    final secondEasy = firstGood.review(5);
    expect(secondEasy.repetitions, 2);
    expect(secondEasy.intervalDays, 6);

    final lapsed = secondEasy.review(0);
    expect(lapsed.repetitions, 0);
    expect(lapsed.intervalDays, 1);
  });

  testWidgets('CommandPalette filters and executes actions', (tester) async {
    var ran = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showTobiCommandPalette(
                context,
                actions: [
                  CommandPaletteAction(
                    id: 'memory',
                    titleAr: 'ذاكرة توبي الذكية',
                    titleEn: 'Smart Memory',
                    icon: Icons.psychology_rounded,
                    onRun: () => ran = true,
                  ),
                  CommandPaletteAction(
                    id: 'games',
                    titleAr: 'الألعاب الأوفلاين',
                    titleEn: 'Offline Games',
                    icon: Icons.sports_esports_rounded,
                    onRun: () {},
                  ),
                ],
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Smart');
    await tester.pumpAndSettle();
    expect(find.textContaining('ذاكرة توبي الذكية'), findsOneWidget);
    expect(find.textContaining('الألعاب الأوفلاين'), findsNothing);

    await tester.tap(find.textContaining('ذاكرة توبي الذكية'));
    await tester.pumpAndSettle();
    expect(ran, isTrue);
  });

  testWidgets('BeforeAfterImageSlider renders and handles drag', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: BeforeAfterImageSlider(
              beforeBytes: _tinyPng,
              afterBytes: _tinyPng,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(BeforeAfterImageSlider), findsOneWidget);
    await tester.drag(find.byType(BeforeAfterImageSlider), const Offset(80, 0));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('ArcadeExtrasBar shows total score and launches daily game', (tester) async {
    var played = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ArcadeExtrasBar(
            dailyGameTitle: 'Snake',
            dailyGameIndex: 2,
            highScores: const {'snake': 40, '2048': 60},
            onPlayDaily: () => played = true,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('100'), findsOneWidget);
    await tester.tap(find.byType(FilledButton).first);
    await tester.pump();
    expect(played, isTrue);
  });

  testWidgets('ExamSimulatorScreen selects, flags, and submits answers', (tester) async {
    Map<int, int>? submitted;
    await tester.pumpWidget(
      MaterialApp(
        home: ExamSimulatorScreen(
          title: 'Math Test',
          durationMinutes: 5,
          questions: const [
            ExamSimulatorQuestion(
              id: 0,
              questionText: '2 + 2 = ?',
              options: ['3', '4', '5'],
              correctIndex: 1,
              skillTag: 'Arithmetic',
              explanation: '2 plus 2 equals 4.',
            ),
          ],
          onSubmitAnswers: (ans) => submitted = ans,
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('4'));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.outlined_flag_rounded));
    await tester.pump();
    expect(find.byIcon(Icons.flag_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.done_all_rounded));
    await tester.pumpAndSettle();
    expect(submitted?[0], 1);
  });
}
