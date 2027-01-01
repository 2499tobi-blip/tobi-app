// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tobi/chat/chat_store.dart';
import 'package:tobi/local_api.dart';
import 'package:tobi/main.dart';
import 'package:tobi/ui/glass_chrome.dart';

void main() {
  testWidgets('home screen renders clean glass UI without characters',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: TobiHomeScreen()),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('مرحباً بك، أنا توبي'), findsOneWidget);
    expect(find.text('مساحة عملك الذكية المتكاملة'), findsNothing);
    expect(find.text('تعديل الصور'), findsNothing);
    expect(find.text('تعديل الفيديوهات'), findsNothing);
    expect(find.text('تعديل صور وفيديو'), findsNothing);
    expect(find.byType(GlassBottomDock), findsOneWidget);
    expect(find.text('الغرفة'), findsOneWidget);
    expect(find.text('إضافة شخصية'), findsNothing);
    expect(find.text('الشخصيات'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('guest can open chat without an account',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: TobiHomeScreen(showCharacter: false)),
    );

    expect(find.text('مرحباً بك، أنا توبي'), findsOneWidget);
    expect(find.text('اكتب أو تحدّث مع توبي بالعربية الفصحى...'), findsOneWidget);
    expect(find.byTooltip('الحساب وتسجيل الدخول'), findsOneWidget);
    expect(find.byTooltip('تسجيل الدخول بفيسبوك'), findsNothing);
    expect(find.text('تسجيل الخروج'), findsNothing);
  });

  testWidgets('guest can open file tools', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: TobiHomeScreen(showCharacter: false)),
    );

    await tester.tap(find.byTooltip('أدوات الملفات'));
    await tester.pumpAndSettle();

    expect(find.text('أدوات الملفات'), findsOneWidget);
    expect(find.text('اختيار ملف'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('guest displays the reply returned by ChatService',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TobiHomeScreen(
          showCharacter: false,
          chatService: _FakeChatService(),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'مرحبا');
    await tester.tap(find.byTooltip('إرسال'));
    await tester.pumpAndSettle();

    expect(find.text('مرحبا'), findsOneWidget);
    expect(find.text('رد تجريبي من خدمة Tobi'), findsOneWidget);
  });

  testWidgets(
      'guest sees a clear error when the local backend is not configured',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TobiHomeScreen(
          showCharacter: false,
          chatService: _UnconfiguredLocalChatService(),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'مرحبا');
    await tester.tap(find.byTooltip('إرسال'));
    await tester.pumpAndSettle();

    expect(
      find.text('عنوان الخادم المحلي غير مضبوط عند تشغيل التطبيق.'),
      findsOneWidget,
    );
  });

  testWidgets('guest sees a clear error when local Ollama is unavailable',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TobiHomeScreen(
          showCharacter: false,
          chatService: _UnavailableOllamaChatService(),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'مرحبا');
    await tester.tap(find.byTooltip('إرسال'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'خادم Tobi متصل، لكن Ollama غير متاح. ثبّته وشغّله، ثم نزّل نموذج llama3.2.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('guest sees setup instructions when Groq key is missing',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TobiHomeScreen(
          showCharacter: false,
          chatService: _MissingGroqKeyChatService(),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'مرحبا');
    await tester.tap(find.byTooltip('إرسال'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'أنشئ مفتاح Groq من console.groq.com/keys، وضعه في ملف local_backend/.env باسم GROQ_API_KEY، ثم أعد تشغيل الخادم.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('account menu handles long email without overflow',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: AccountMenuPanel(
                email: 'very.long.account.address@example-university.edu',
                onSwitchAccount: () {},
                onSignOut: () {},
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('تبديل الحساب'), findsOneWidget);
    expect(find.text('تسجيل الخروج'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('email form switches mode and keeps entered email',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: SignInScreen()));
    await tester.pumpAndSettle();

    expect(find.text('أهلاً بك!'), findsOneWidget);
    expect(find.text('تسجيل حساب'), findsOneWidget);
    expect(find.text('الدخول كضيف'), findsOneWidget);

    await tester.enterText(
        find.byType(TextFormField).first, 'user@example.com');
    await tester.tap(find.text('تسجيل حساب'));
    await tester.pumpAndSettle();

    expect(find.text('user@example.com'), findsOneWidget);
    expect(find.text('إنشاء الحساب والدخول'), findsOneWidget);
    expect(find.byTooltip('إظهار كلمة المرور'), findsOneWidget);

    await tester.tap(find.byTooltip('إظهار كلمة المرور'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('إخفاء كلمة المرور'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _FakeChatService implements ChatService {
  @override
  Future<ChatReply> sendMessage({
    String? chatId,
    required String text,
    required bool persist,
    required String translationLanguage,
    List<ChatHistoryMessage> history = const [],
  }) async =>
      const ChatReply(
        translation: 'رد تجريبي من خدمة Tobi',
        emotion: 'happy',
      );
}

class _UnconfiguredLocalChatService implements ChatService {
  @override
  Future<ChatReply> sendMessage({
    String? chatId,
    required String text,
    required bool persist,
    required String translationLanguage,
    List<ChatHistoryMessage> history = const [],
  }) async {
    throw const LocalApiException(
      'not-configured',
      'Local backend URL is not configured.',
    );
  }
}

class _UnavailableOllamaChatService implements ChatService {
  @override
  Future<ChatReply> sendMessage({
    String? chatId,
    required String text,
    required bool persist,
    required String translationLanguage,
    List<ChatHistoryMessage> history = const [],
  }) async {
    throw const LocalApiException(
      'unavailable',
      'Cannot connect to local Ollama',
      statusCode: 503,
    );
  }
}

class _MissingGroqKeyChatService implements ChatService {
  @override
  Future<ChatReply> sendMessage({
    String? chatId,
    required String text,
    required bool persist,
    required String translationLanguage,
    List<ChatHistoryMessage> history = const [],
  }) async {
    throw const LocalApiException(
      'unavailable',
      'GROQ_API_KEY is not configured in the Tobi backend environment.',
      statusCode: 503,
    );
  }
}
