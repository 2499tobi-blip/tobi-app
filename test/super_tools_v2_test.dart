import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tobi/chat/bookmarks_sheet.dart';
import 'package:tobi/chat/chart_diagram_card.dart';
import 'package:tobi/chat/code_sandbox_sheet.dart';
import 'package:tobi/games/achievements_and_sudoku.dart';
import 'package:tobi/settings/app_lock_dialog.dart';
import 'package:tobi/tutor/graphing_calculator_sheet.dart';
import 'package:tobi/tutor/pomodoro_focus_sheet.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('evalMathExpr evaluates scientific math safely', () {
    expect(evalMathExpr('2 + 3 * 4'), 14);
    expect(evalMathExpr('x^2 - 1', x: 3), 8);
    expect(evalMathExpr('sqrt(9) + abs(-5)'), 8);
    expect(evalMathExpr('sin(0)'), 0);
  });

  test('extractCodeBlocks and extractChartDataFromText parse AI outputs', () {
    const md = '```python\nprint("hi")\n```\n\n| Item | Score |\n|---|---|\n| Math | 90 |\n| Physics | 85 |';
    final blocks = extractCodeBlocks(md);
    expect(blocks, hasLength(1));
    expect(blocks.first.language, 'python');
    final chart = extractChartDataFromText(md);
    expect(chart, hasLength(2));
    expect(chart.first.value, 90);
  });

  test('BookmarksStore persists and removes entries', () async {
    final entry = await BookmarksStore.add('Important answer', tag: 'study');
    final list = await BookmarksStore.loadAll();
    expect(list.length, 1);
    expect(list.first.text, 'Important answer');
    await BookmarksStore.remove(entry.id);
    expect(await BookmarksStore.loadAll(), isEmpty);
  });

  test('AppLockController hashes and verifies PIN', () async {
    expect(await AppLockController.hasPin(), isFalse);
    await AppLockController.setPin('4829');
    expect(await AppLockController.hasPin(), isTrue);
    expect(await AppLockController.verifyPin('4829'), isTrue);
    expect(await AppLockController.verifyPin('0000'), isFalse);
  });

  testWidgets('MiniSudokuScreen renders 4x4 grid and places numbers', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MiniSudokuScreen()));
    await tester.pump();
    expect(find.byType(GridView), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '2'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('PomodoroFocusSheet switches timer presets cleanly', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: PomodoroFocusSheet())));
    await tester.pump();
    expect(find.text('25:00'), findsOneWidget);
    await tester.tap(find.text('50/10'));
    await tester.pump();
    expect(find.text('50:00'), findsOneWidget);
  });
}
