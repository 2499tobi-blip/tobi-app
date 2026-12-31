import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tobi/chat/share_chat_dialog.dart';
import 'package:tobi/features/features_api.dart';
import 'package:tobi/main.dart';
import 'package:tobi/ui/glass_chrome.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('SharedChatInfo extracts token from URLs, room query, and raw code', () {
    expect(
      SharedChatInfo.extractToken('https://tobi-api-0m9s.onrender.com/s/AbC_12-x'),
      'AbC_12-x',
    );
    expect(
      SharedChatInfo.extractToken('https://2499tobi-blip.github.io/tobi-app/?room=room99_Z'),
      'room99_Z',
    );
    expect(SharedChatInfo.extractToken('  room77_ok  '), 'room77_ok');
    expect(SharedChatInfo.extractToken('not a valid token!'), isNull);
  });

  test('SharedChatInfo parses collaborative room JSON including QR matrix', () {
    final info = SharedChatInfo.fromJson({
      'id': 's1',
      'token': 'tok1234',
      'title': 'مشروع التخرج',
      'share_url': 'https://tobi-api-0m9s.onrender.com/s/tok1234',
      'qr_png_url': 'https://tobi-api-0m9s.onrender.com/s/tok1234/qr.png',
      'qr_svg_url': 'https://tobi-api-0m9s.onrender.com/s/tok1234/qr.svg',
      'allow_continue': true,
      'owner_name': 'أحمد',
      'participants': ['أحمد', 'سارة'],
      'qr_matrix': [
        [true, false, true],
        [false, true, false],
        [true, false, true],
      ],
      'messages': [
        {
          'id': 'm1',
          'role': 'user',
          'content': 'مرحبا',
          'sender_name': 'أحمد',
          'sender_role': 'owner',
        },
        {
          'id': 'm2',
          'role': 'assistant',
          'content': 'أهلاً بكما!',
          'sender_name': 'Tobi • AI',
          'reply_to_name': 'أحمد',
        },
      ],
    });

    expect(info.token, 'tok1234');
    expect(info.ownerName, 'أحمد');
    expect(info.participants, ['أحمد', 'سارة']);
    expect(info.allowContinue, isTrue);
    expect(info.qrMatrix.length, 3);
    expect(info.messages.length, 2);
    expect(info.messages[1].replyToName, 'أحمد');
  });

  testWidgets('TobiQrCodeView renders CustomPaint directly when qrMatrix is provided', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: TobiQrCodeView(
              matrix: [
                [true, false, true],
                [false, true, false],
                [true, true, false],
              ],
              fallbackPngUrl: '',
              size: 160,
            ),
          ),
        ),
      ),
    );

    expect(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is TobiQrPainter,
      ),
      findsOneWidget,
    );
  });

  testWidgets('mobile 360px home is clean, drawer holds tools, and bottom dock includes Team tab', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(home: TobiHomeScreen(showCharacter: false)),
    );
    await tester.pumpAndSettle();

    expect(find.text('مرحباً بك، أنا توبي'), findsOneWidget);
    expect(find.text('رفع PDF أو ملف'), findsNothing);
    expect(find.text('تعديل الصور'), findsNothing);
    expect(find.text('تعديل الفيديوهات'), findsNothing);
    expect(find.text('جرّب أن تسأل'), findsNothing);
    expect(find.byType(GlassBottomDock), findsOneWidget);
    expect(find.text('الغرفة'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    expect(find.text('غرفة مشروع مشتركة'), findsOneWidget);
    expect(find.text('رفع PDF أو ملف'), findsOneWidget);
    expect(find.text('تعديل الصور'), findsOneWidget);
    expect(find.text('تعديل الفيديوهات'), findsOneWidget);

    await tester.tap(find.byTooltip('إغلاق القائمة'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('الغرفة'));
    await tester.pumpAndSettle();
    expect(find.text('غرفة العمل المشتركة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
