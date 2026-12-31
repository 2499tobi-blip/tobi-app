import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tobi/main.dart';
import 'package:tobi/tools/tools_hub_sheet.dart';
import 'package:tobi/ui/motion.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('FadeSlideIn, PressScale, and TypingDots animate cleanly', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              FadeSlideIn(
                delay: Duration(milliseconds: 50),
                duration: Duration(milliseconds: 120),
                child: Text('Hello Motion'),
              ),
              PressScale(child: Text('Tap Me')),
              TypingDots(color: Colors.blue),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.text('Hello Motion'), findsOneWidget);
    expect(find.text('Tap Me'), findsOneWidget);
    expect(find.byType(TypingDots), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Composer shows More menu, switches Live Voice <-> Enhance on typing, and fills suggestion', (tester) async {
    await tester.pumpWidget(const TobiApp(showSplash: false, home: TobiHomeScreen()));
    await tester.pumpAndSettle();

    expect(find.text('المزيد'), findsOneWidget);
    expect(find.byTooltip('وضع الصوت المباشر التفاعلي'), findsOneWidget);

    await tester.ensureVisible(find.text('لخّص لي نصاً طويلاً في 5 نقاط'));
    await tester.tap(find.text('لخّص لي نصاً طويلاً في 5 نقاط'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('تحسين السؤال بالذكاء الاصطناعي'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SuperToolsHub filters tools via search bar', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showSuperToolsHubSheet(
                context,
                onUsePromptInChat: (_) {},
              ),
              child: const Text('Open Hub'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open Hub'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'بومودورو');
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(GridView),
        matching: find.text('بومودورو'),
      ),
      findsOneWidget,
    );
    expect(find.text('لعبة سودوكو'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
