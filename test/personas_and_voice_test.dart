import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tobi/auth/auth_gateway.dart';
import 'package:tobi/chat/chat_store.dart';
import 'package:tobi/file_tools.dart';
import 'package:tobi/games/offline_games.dart';
import 'package:tobi/live/live_assistant_overlay.dart';
import 'package:tobi/local_api.dart';
import 'package:tobi/main.dart';
import 'package:tobi/platform/app_launcher.dart';
import 'package:tobi/platform/display_rate.dart';
import 'package:tobi/platform/live_capabilities.dart';
import 'package:tobi/profile/profile_sheet.dart';
import 'package:tobi/settings/app_preferences.dart';
import 'package:tobi/settings/font_catalog.dart';
import 'package:tobi/splash/tobi_splash_screen.dart';
import 'package:tobi/theme/theme_studio.dart';
import 'package:tobi/tutor/tutor_screen.dart';
import 'package:tobi/ui/feedback_section.dart';
import 'package:tobi/ui/glass_chrome.dart';
import 'package:tobi/ui/video_timeline_trimmer.dart';
import 'package:tobi/voice/mic_recorder.dart';
import 'package:tobi/voice/voice_catalog.dart';
import 'package:tobi/voice/voice_player.dart';
import 'package:tobi/voice/voice_service.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalApiClient.instance.setServerBaseUrl(null);
  });

  testWidgets('GlassBottomDock glides smoothly across tabs cleanly without overflow',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TobiHomeScreen(
          showCharacter: false,
          chatService: _RecordingPersonaChatService(),
          voiceService: _RecordingVoiceService(),
          voicePlayer: _RecordingVoicePlayer(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(GlassBottomDock), findsOneWidget);
    expect(find.text('مرحباً بك، أنا توبي'), findsOneWidget);

    await tester.tap(find.text('الوسائط'));
    await tester.pumpAndSettle();
    expect(find.text('أدوات الملفات'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('الأستاذ'));
    await tester.pumpAndSettle();
    expect(find.text('المنهج السوداني — المرحلة الثانوية'), findsOneWidget);
    expect(find.text('أسلوب الشرح:'), findsNothing);
    await tester.drag(find.byType(ListView).first, const Offset(0, -260));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مذاكرة ذكية حسب المادة والمسار'));
    await tester.pumpAndSettle();
    expect(find.text('رياضيات'), findsOneWidget);
    await tester.tap(find.text('رياضيات'));
    await tester.pumpAndSettle();
    expect(find.text('أسلوب الشرح:'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('الألعاب'));
    await tester.pumpAndSettle();
    expect(find.text('ألعاب الذكاء والتخطيط'), findsOneWidget);
    expect(find.text('1. إكس أو (X-O)'), findsNothing);
    await tester.tap(find.text('ألعاب الذكاء والتخطيط'));
    await tester.pumpAndSettle();
    expect(find.text('1. إكس أو (X-O)'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('الإعدادات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الإعدادات'));
    await tester.pumpAndSettle();
    expect(find.text('معدل تحديث الشاشة'), findsOneWidget);
    expect(find.textContaining('تلقائي'), findsWidgets);
    expect(find.text('إعدادات الخادم السحابي'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('المحادثة'));
    await tester.pumpAndSettle();
    expect(find.text('مرحباً بك، أنا توبي'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('DisplayRateController adapts automatically to phone hardware capabilities',
      () async {
    final controller = DisplayRateController.instance;
    await controller.applyHardwareProfile(
      minHz: 30.0,
      maxHz: 120.0,
      deviceModel: 'Samsung Galaxy S24',
      supportedRates: const [30.0, 60.0, 120.0],
    );
    expect(controller.minRateHz, 30.0);
    expect(controller.maxRateHz, 120.0);
    expect(controller.isAdaptiveDevice, isTrue);
    expect(controller.rangeSummary, contains('Samsung Galaxy S24'));
    expect(controller.rangeSummary, contains('30 – 120Hz'));

    await controller.applyHardwareProfile(
      minHz: 60.0,
      maxHz: 60.0,
      deviceModel: 'Standard 60Hz Phone',
      supportedRates: const [60.0],
    );
    expect(controller.isAdaptiveDevice, isFalse);
    expect(controller.currentRateHz, 60.0);
    expect(controller.rangeSummary, contains('60Hz حسب نوع الهاتف'));

    await controller.applyHardwareProfile(minHz: 30.0, maxHz: 120.0);
    controller.cancelPendingTimers();
  });

  testWidgets('user can pick multiple AI voices and play reply audio',
      (WidgetTester tester) async {
    final chatService = _RecordingPersonaChatService();
    final voiceService = _RecordingVoiceService();
    final voicePlayer = _RecordingVoicePlayer();

    await tester.pumpWidget(
      MaterialApp(
        home: TobiHomeScreen(
          showCharacter: false,
          chatService: chatService,
          voiceService: voiceService,
          voicePlayer: voicePlayer,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('اختيار صوت الذكاء الاصطناعي (فهد)'));
    await tester.pumpAndSettle();

    expect(find.text('أصوات الذكاء الاصطناعي'), findsOneWidget);
    expect(find.text('سلطان'), findsOneWidget);
    expect(find.text('عبدالله'), findsOneWidget);

    await tester.tap(find.text('عبدالله'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('عائشة'),
      120,
      scrollable: find.descendant(
        of: find.byType(DraggableScrollableSheet),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('عائشة'), findsOneWidget);
    await tester.tap(find.text('نطق الردود تلقائيًا'));
    await tester.pumpAndSettle();

    // Dismiss bottom sheet.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'مرحباً');
    await tester.tap(find.byTooltip('إرسال'));
    await tester.pumpAndSettle();

    expect(voiceService.calls, hasLength(1));
    expect(voiceService.calls.single.voiceId, 'abdullah');
    expect(voicePlayer.playedBytesCalls, 1);

    // Manual listen button falls back cleanly when cloud TTS errors.
    voiceService.shouldThrow = true;
    await tester.tap(find.text('استماع (عبدالله)'));
    await tester.pumpAndSettle();

    expect(voicePlayer.fallbackCalls, 1);
    expect(voicePlayer.lastFallbackVoice?.id, 'abdullah');
  });

  testWidgets('clean glass home shows typing bubble then smooth AI reply without characters',
      (WidgetTester tester) async {
    final completer = Completer<ChatReply>();
    final chatService = _DelayedChatService(completer.future);

    await tester.pumpWidget(
      MaterialApp(
        home: TobiHomeScreen(
          showCharacter: true,
          chatService: chatService,
          voiceService: _RecordingVoiceService(),
          voicePlayer: _RecordingVoicePlayer(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await tester.enterText(find.byType(TextField), 'اشرح لي الذكاء الاصطناعي');
    await tester.tap(find.byTooltip('إرسال'));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('يكتب الرد بالعربية الفصحى...'), findsOneWidget);

    completer.complete(
      const ChatReply(
        translation: 'الذكاء الاصطناعي هو قدرة الأنظمة على التعلم والاستنتاج.',
        emotion: 'friendly',
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('الذكاء الاصطناعي هو قدرة الأنظمة على التعلم والاستنتاج.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('auto-speak plays thinking cue then stops cleanly before answer',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'tobi.auto-speak': true});
    final completer = Completer<ChatReply>();
    final thinkingVoice = _RecordingThinkingVoiceService();
    final voicePlayer = _RecordingVoicePlayer();

    await tester.pumpWidget(
      MaterialApp(
        home: TobiHomeScreen(
          showCharacter: true,
          chatService: _DelayedChatService(completer.future),
          voiceService: thinkingVoice,
          voicePlayer: voicePlayer,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 150));

    await tester.enterText(find.byType(TextField), 'شنو الخطة يا توبي؟');
    await tester.tap(find.byTooltip('إرسال'));
    await tester.pump(const Duration(milliseconds: 120));

    expect(thinkingVoice.thinkingCueVoices, ['fahad']);
    expect(find.text('يكتب الرد بالعربية الفصحى...'), findsOneWidget);

    completer.complete(
      const ChatReply(
        translation: 'بكل سرور، الخطة بسيطة وواضحة.',
        emotion: 'friendly',
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    expect(voicePlayer.stopCalls, greaterThanOrEqualTo(1));
    expect(thinkingVoice.calls.single.text, 'بكل سرور، الخطة بسيطة وواضحة.');
    await tester.pump(const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('microphone listens to voice and transcribes into message composer',
      (WidgetTester tester) async {
    final chatService = _RecordingPersonaChatService();
    final mic = _FakeMicRecorder();
    final stt = _FakeTranscriptionService('كيفنك يا توبي داير أعدل صورة');

    await tester.pumpWidget(
      MaterialApp(
        home: TobiHomeScreen(
          showCharacter: false,
          chatService: chatService,
          voiceService: _RecordingVoiceService(),
          voicePlayer: _RecordingVoicePlayer(),
          micRecorder: mic,
          transcriptionService: stt,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('رفع PDF أو أي ملف للشات'), findsOneWidget);
    expect(find.byTooltip('أدوات الملفات'), findsOneWidget);

    await tester.tap(find.byTooltip('تسجيل الصوت بالمايك'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(mic.isRecording, isTrue);
    expect(find.textContaining('أستمع إليك وأكتب مباشرة'), findsOneWidget);
    expect(find.text('إرسال تلقائي'), findsOneWidget);

    mic.emitLive('مرحباً يا توبي');
    await tester.pump();
    final liveField = tester.widget<TextField>(find.byType(TextField));
    expect(liveField.controller?.text, 'مرحباً يا توبي');

    await tester.tap(find.text('إيقاف وإدراج النص'));
    await tester.pumpAndSettle();

    expect(mic.isRecording, isFalse);
    expect(stt.calls, 1);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller?.text, 'كيفنك يا توبي داير أعدل صورة');

    await tester.tap(find.byTooltip('إرسال'));
    await tester.pumpAndSettle();
    expect(find.text('كيفنك يا توبي داير أعدل صورة'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'full-option live mic streams dialect text while speaking, switches dialect modes, and sends on tap without overflow on 360px phone',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final chatService = _RecordingPersonaChatService();
    final mic = _FakeSnapshotMicRecorder();
    final stt = _FakeLiveTranscriptionService(
      liveResult: 'يا زول داير شرح',
      accurateResult: 'يا زول داير شرح كامل للمشروع',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TobiHomeScreen(
          showCharacter: false,
          chatService: chatService,
          voiceService: _RecordingVoiceService(),
          voicePlayer: _RecordingVoicePlayer(),
          micRecorder: mic,
          transcriptionService: stt,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('تسجيل الصوت بالمايك'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(mic.isRecording, isTrue);
    expect(find.text('كل اللهجات'), findsOneWidget);
    expect(find.text('تلقائي'), findsOneWidget);
    expect(find.text('EN'), findsOneWidget);
    expect(tester.takeException(), isNull);

    mic.emitLevel(0.42);
    mic.growSnapshot(4000);
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pump();

    expect(stt.liveCalls, greaterThanOrEqualTo(1));
    expect(stt.lastLiveLanguage, 'ar');
    final fieldAfterLive = tester.widget<TextField>(find.byType(TextField));
    expect(fieldAfterLive.controller?.text, 'يا زول داير شرح');
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('تلقائي'));
    await tester.pump();
    mic.emitLevel(0.5);
    mic.growSnapshot(4000);
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pump();

    expect(stt.lastLiveLanguage, 'auto');

    await tester.tap(find.byTooltip('إرسال'));
    await tester.pumpAndSettle();

    expect(mic.isRecording, isFalse);
    expect(stt.accurateCalls, 1);
    expect(stt.lastAccurateLanguage, 'auto');
    expect(find.text('يا زول داير شرح كامل للمشروع'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('FileToolsScreen renders studio UI cleanly',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: FileToolsScreen(
          onSendExtractedToChat: (_, __, ___) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('أدوات الملفات'), findsOneWidget);
    expect(find.text('اختيار ملف'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('ChatLaunchAction parses backend open_app payload accurately', () {
    final parsed = ChatLaunchAction.fromJson({
      'type': 'open_app',
      'id': 'youtube',
      'label': 'يوتيوب',
      'target': 'يوتيوب',
      'url': 'https://www.youtube.com',
      'android_packages': ['com.google.android.youtube'],
      'windows_executable': null,
      'supports_local': false,
    });
    expect(parsed.id, 'youtube');
    expect(parsed.label, 'يوتيوب');
    expect(parsed.url, 'https://www.youtube.com');
    expect(parsed.androidPackages, ['com.google.android.youtube']);
    expect(parsed.supportsLocal, isFalse);
  });

  testWidgets('open app command invokes AppLauncher and shows launch button',
      (WidgetTester tester) async {
    final chatService = _ActionPersonaChatService(
      const ChatLaunchAction(
        type: 'open_app',
        id: 'youtube',
        label: 'يوتيوب',
        target: 'يوتيوب',
        url: 'https://www.youtube.com',
        androidPackages: ['com.google.android.youtube'],
      ),
    );
    final launcher = _RecordingAppLauncher();

    await tester.pumpWidget(
      MaterialApp(
        home: TobiHomeScreen(
          showCharacter: false,
          chatService: chatService,
          voiceService: _RecordingVoiceService(),
          voicePlayer: _RecordingVoicePlayer(),
          appLauncher: launcher,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'افتح يوتيوب');
    await tester.tap(find.byTooltip('إرسال'));
    await tester.pumpAndSettle();

    expect(launcher.calls, hasLength(1));
    expect(launcher.calls.single.id, 'youtube');
    expect(find.text('افتح يوتيوب الآن'), findsOneWidget);

    await tester.tap(find.text('افتح يوتيوب الآن'));
    await tester.pumpAndSettle();

    expect(launcher.calls, hasLength(2));
  });

  testWidgets('offline games hub renders 10 offline games and opens a game',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: OfflineGamesHubScreen(isOffline: true),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ألعاب توبي الأوفلاين (10 ألعاب)'), findsOneWidget);
    expect(find.text('جاهز أوفلاين'), findsOneWidget);
    expect(find.text('ألعاب الذكاء والتخطيط'), findsOneWidget);
    expect(find.text('1. إكس أو (X-O)'), findsNothing);

    await tester.tap(find.text('ألعاب الذكاء والتخطيط'));
    await tester.pumpAndSettle();
    expect(find.text('1. إكس أو (X-O)'), findsOneWidget);

    await tester.tap(find.text('الفئات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ألعاب الذاكرة والمعرفة'));
    await tester.pumpAndSettle();
    expect(find.text('10. مسابقة المعرفة'), findsOneWidget);

    await tester.tap(find.text('الفئات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ألعاب الذكاء والتخطيط'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1. إكس أو (X-O)'));
    await tester.pumpAndSettle();
    expect(find.text('1. إكس أو (X-O)'), findsOneWidget);
  });

  testWidgets('theme studio applies presets, patterns, orb and wake toggles',
      (WidgetTester tester) async {
    TobiThemeConfig updated = const TobiThemeConfig();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ThemeCustomizationSheet(
            initialTheme: updated,
            onChanged: (next) => updated = next,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(builtInThemePresets, hasLength(11));
    expect(find.text('سمات جاهزة:'), findsOneWidget);
    await tester.tap(find.text('الذهب النوبي'));
    await tester.pumpAndSettle();
    expect(updated.presetId, 'nubian_gold');

    await tester.scrollUntilVisible(
      find.text('أمواج النيل'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('أمواج النيل'));
    await tester.pumpAndSettle();
    expect(updated.pattern, TobiBackgroundPattern.waves);

    await tester.scrollUntilVisible(
      find.text('دائرة توبي العائمة (Live Chat Orb)'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('دائرة توبي العائمة (Live Chat Orb)'));
    await tester.pumpAndSettle();
    expect(updated.showFloatingOrb, isFalse);

    await tester.tap(
      find.text('الاستماع لكلمة التنبيه (Hey Tobi / يا توبي / Wake up Bixby)'),
    );
    await tester.pumpAndSettle();
    expect(updated.wakeWordEnabled, isTrue);
  });

  testWidgets('tutor screen displays subjects and populates quick topics',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1100, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: TutorScreen(
          voiceService: _RecordingVoiceService(),
          voicePlayer: _RecordingVoicePlayer(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('الأستاذ الخصوصي (رياضيات وإنجليزي)'), findsOneWidget);
    expect(find.text('المنهج السوداني — المرحلة الثانوية'), findsOneWidget);
    expect(find.text('الصف الأول الثانوي'), findsOneWidget);
    await tester.ensureVisible(find.text('مذاكرة ذكية حسب المادة والمسار'));
    await tester.tap(find.text('مذاكرة ذكية حسب المادة والمسار'));
    await tester.pumpAndSettle();
    expect(find.text('عربي'), findsOneWidget);
    expect(find.text('رياضيات'), findsOneWidget);
    expect(find.text('إنجليزي'), findsOneWidget);
    expect(find.text('فيزياء'), findsOneWidget);
    expect(find.text('كيمياء'), findsOneWidget);
    expect(find.text('أحياء'), findsOneWidget);
    expect(find.text('المسار العلمي'), findsOneWidget);
    expect(find.text('المسار الأدبي'), findsOneWidget);
    expect(find.text('حل المعادلة 2x + 6 = 14 خطوة بخطوة'), findsNothing);

    await tester.tap(find.text('رياضيات'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('حل المعادلة 2x + 6 = 14 خطوة بخطوة'));
    await tester.tap(find.text('حل المعادلة 2x + 6 = 14 خطوة بخطوة'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller?.text, 'حل المعادلة 2x + 6 = 14 خطوة بخطوة');

    await tester.tap(find.text('المواد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ثانوي').first);
    await tester.pumpAndSettle();

    // Switch to Primary -> manual subject entry
    await tester.tap(find.text('ابتدائي / أساس'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('مادة أخرى (إدخال يدوي)'));
    await tester.tap(find.text('مادة أخرى (إدخال يدوي)'));
    await tester.pumpAndSettle();
    expect(find.text('أدخل المادة الدراسية يدوياً (ابتدائي):'), findsOneWidget);

    await tester.tap(find.text('المواد'));
    await tester.pumpAndSettle();

    // Switch to University -> tap college -> searchable majors inside
    await tester.tap(find.text('جامعي'));
    await tester.pumpAndSettle();
    expect(find.text('اختر الكلية أو المجال الدراسي'), findsOneWidget);
    await tester.tap(find.text('الطب والصحية'));
    await tester.pumpAndSettle();
    expect(find.text('الطب البشري والجراحة'), findsOneWidget);
    await tester.tap(find.text('الكليات'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('الحاسوب والتقنية'));
    await tester.tap(find.text('الحاسوب والتقنية'));
    await tester.pumpAndSettle();
    expect(find.text('هندسة البرمجيات'), findsOneWidget);
  });

  testWidgets(
      'Sudanese primary curriculum browses grades, subjects, books and links book RAG into workspace on 360px phone',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: TutorScreen(
          voiceService: _RecordingVoiceService(),
          voicePlayer: _RecordingVoicePlayer(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Default Secondary stage renders the Sudanese Secondary grades directly on main view
    expect(find.text('المنهج السوداني — المرحلة الثانوية'), findsOneWidget);
    expect(find.text('الصف الأول الثانوي'), findsOneWidget);
    await tester.ensureVisible(find.text('امتحانات الشهادة الثانوية السودانية'));
    expect(find.text('امتحانات الشهادة الثانوية السودانية'), findsOneWidget);

    await tester.tap(find.text('ابتدائي / أساس'));
    await tester.pumpAndSettle();

    expect(find.text('المنهج السوداني — المرحلة الابتدائية والأساس'),
        findsOneWidget);
    expect(find.text('الصف الأول الابتدائي'), findsOneWidget);
    await tester.ensureVisible(find.text('الصف الثالث المتوسط (تاسع)'));
    expect(find.text('الصف الثالث المتوسط (تاسع)'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('الصف الأول الابتدائي'));
    await tester.tap(find.text('الصف الأول الابتدائي'));
    await tester.pumpAndSettle();

    expect(find.text('مادة اللغة العربية'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('مادة اللغة العربية'));
    await tester.pumpAndSettle();

    expect(find.text('ذاكر مع توبي'), findsWidgets);
    expect(find.text('فتح PDF'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('ذاكر مع توبي').first);
    await tester.pumpAndSettle();

    expect(find.text('فتح الكتاب PDF'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Navigate back up to catalog (Workspace -> Resources -> Subjects -> Grades/Catalog)
    await tester.tap(find.text('المواد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('المواد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الصفوف'));
    await tester.pumpAndSettle();

    // Open Secondary -> الصف الأول الثانوي directly on main Secondary view -> مادة الفيزياء
    await tester.tap(find.text('ثانوي'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('الصف الأول الثانوي'));
    await tester.tap(find.text('الصف الأول الثانوي'));
    await tester.pumpAndSettle();
    expect(find.text('مادة الفيزياء'), findsOneWidget);
    await tester.tap(find.text('مادة الفيزياء'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ذاكر مع توبي').first);
    await tester.pumpAndSettle();
    expect(find.text('فتح الكتاب PDF'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'TobiHomeScreen opens Tobi Live, executes alarms and device scroll controls',
      (WidgetTester tester) async {
    final chatService = _EmotionChatService();
    final live = _FakeLiveCapabilities();

    await tester.pumpWidget(
      MaterialApp(
        home: TobiHomeScreen(
          showCharacter: false,
          chatService: chatService,
          voiceService: _RecordingVoiceService(),
          voicePlayer: _RecordingVoicePlayer(),
          appLauncher: _RecordingAppLauncher(),
          liveCapabilities: live,
        ),
      ),
    );
    await tester.pumpAndSettle();

    const liveTooltip = 'توبي لايف (رؤية الشاشة، تحكم، أغاني، أوامر صوتية)';
    expect(find.byTooltip(liveTooltip), findsOneWidget);
    await tester.tap(find.byTooltip(liveTooltip));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('توبي لايف (Live & Vision)'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'أضبط منبه الساعة 7:30');
    await tester.tap(find.byTooltip('إرسال'));
    await tester.pumpAndSettle();
    expect(live.alarms, hasLength(1));
    expect(live.alarms.single, (7, 30));
    expect(find.text('ضبط منبه 07:30 الآن'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'انزل لتحت');
    await tester.tap(find.byTooltip('إرسال'));
    await tester.pumpAndSettle();
    expect(live.deviceCommands, contains('scroll_down'));

    live.wakeController.add('أضبط منبه الساعة 7:30');
    await tester.pumpAndSettle();
    expect(live.alarms, hasLength(2));
  });

  testWidgets(
      'live assistant dialog triggers screen share, song button, and scroll controls',
      (WidgetTester tester) async {
    final live = _FakeLiveCapabilities();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LiveAssistantDialog(
            live: live,
            micRecorder: _FakeMicRecorder(),
            appLauncher: _RecordingAppLauncher(),
            onSpeakText: (_) async {},
            onExecuteChatCommand: (_) async {},
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('شارك شاشتك مع توبي'), findsOneWidget);
    expect(find.text('تعرّف على الأغنية المشغّلة'), findsOneWidget);
    final downFinder = find.text('التمرير للأسفل');
    await tester.ensureVisible(downFinder);
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tap(downFinder);
    await tester.pump(const Duration(milliseconds: 150));
    expect(live.deviceCommands, contains('scroll_down'));

    final notifFinder = find.text('شريط الإشعارات');
    await tester.ensureVisible(notifFinder);
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tap(notifFinder);
    await tester.pump(const Duration(milliseconds: 150));
    expect(live.deviceCommands, contains('open_notifications'));
  });

  testWidgets(
      'LiveAssistantDialog integrates hands-free Voice Match, alarms, and live countdown timer cards',
      (WidgetTester tester) async {
    final live = _FakeLiveCapabilities();
    var wakeToggledTo = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LiveAssistantDialog(
            live: live,
            micRecorder: _FakeMicRecorder(),
            appLauncher: _RecordingAppLauncher(),
            initialWakeEnabled: false,
            onToggleWakeWord: (enabled) async {
              wakeToggledTo = enabled;
            },
            onSpeakText: (_) async {},
            onExecuteChatCommand: (_) async {},
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('التحدث إلى توبي بدون لمس الجهاز'), findsOneWidget);
    await tester.tap(find.byType(Switch).first);
    await tester.pump(const Duration(milliseconds: 150));
    expect(wakeToggledTo, isTrue);

    final alarmChip = find.text('منبه صلاة الفجر (5:18 ص)');
    await tester.ensureVisible(alarmChip);
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tap(alarmChip);
    await tester.pump(const Duration(milliseconds: 150));

    expect(live.alarms, hasLength(1));
    expect(live.alarms.single, (5, 18));
    expect(find.text('خدمات عامة'), findsOneWidget);
    expect(find.text('الساعة • المنبه'), findsOneWidget);
    expect(find.text('5:18 ص'), findsOneWidget);

    final timerChip = find.text('عد تنازلي 10 دقائق');
    await tester.ensureVisible(timerChip);
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tap(timerChip);
    await tester.pump(const Duration(milliseconds: 150));

    expect(find.text('الساعة • المؤقت'), findsOneWidget);
    expect(find.text('10:00'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text('09:58'), findsOneWidget);
  });

  testWidgets(
      'LiveAssistantDialog renders SudanFalconLiveOrb, streams live mic, opens WhatsApp & messages Hassan cleanly on 360px phone',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final live = _FakeLiveCapabilities();
    final mic = _FakeSnapshotMicRecorder();
    final launcher = _RecordingAppLauncher();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LiveAssistantDialog(
            live: live,
            micRecorder: mic,
            appLauncher: launcher,
            onSpeakText: (_) async {},
            onExecuteChatCommand: (_) async {},
            onTranscribeAudioWithMode: (
              bytes,
              filename, {
              required String language,
              required String mode,
            }) async {
              return mode == 'live' ? 'افتح الواتس' : 'افتح الواتساب';
            },
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    expect(find.byTooltip('أمر صوتي بالمايك بدون كتابة'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 1) Command to message Hassan on WhatsApp executes directly inside Live Mode
    await tester.enterText(
      find.byType(TextField),
      'أرسل رسالة إلى حسن في الواتساب نصها كيفك يا هندسة',
    );
    await tester.tap(find.byTooltip('تنفيذ الأمر'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    expect(launcher.calls, hasLength(1));
    expect(launcher.calls.last.id, 'whatsapp_chat');
    expect(launcher.calls.last.contactName, 'حسن');
    expect(launcher.calls.last.prefillText, 'كيفك يا هندسة');
    expect(find.text('فتح واتساب • حسن الآن'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 2) Live Mic streams partial words and opens WhatsApp on stop
    await tester.tap(find.byTooltip('أمر صوتي بالمايك بدون كتابة'));
    await tester.pump();
    expect(mic.isRecording, isTrue);

    mic.emitLevel(0.5);
    mic.growSnapshot(4200);
    await tester.pump(const Duration(milliseconds: 1450));
    await tester.pump();

    expect(find.text('افتح الواتس'), findsWidgets);

    await tester.tap(find.byTooltip('إيقاف وتنفيذ الأمر الصوتي'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    expect(mic.isRecording, isFalse);
    expect(launcher.calls, hasLength(2));
    expect(launcher.calls.last.id, 'whatsapp');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'TobiHomeScreen Tobi Live stays open on Q&A, speaks reply aloud, and auto-reopens mic for continuous talk',
      (WidgetTester tester) async {
    final chatService = _RecordingPersonaChatService();
    final voiceService = _RecordingVoiceService();
    final voicePlayer = _RecordingVoicePlayer();
    final mic = _FakeSnapshotMicRecorder();

    await tester.pumpWidget(
      MaterialApp(
        home: TobiHomeScreen(
          showCharacter: false,
          chatService: chatService,
          voiceService: voiceService,
          voicePlayer: voicePlayer,
          appLauncher: _RecordingAppLauncher(),
          liveCapabilities: _FakeLiveCapabilities(),
          micRecorder: mic,
          transcriptionService:
              _FakeTranscriptionService('كيف الجو اليوم في الخرطوم؟'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open Tobi Live (note main chat _autoSpeak defaults to false)
    await tester.tap(
        find.byTooltip('توبي لايف (رؤية الشاشة، تحكم، أغاني، أوامر صوتية)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('توبي لايف (Live & Vision)'), findsOneWidget);

    // Animated frame CustomPaint runs continuously inside Tobi Live without errors
    await tester.pump(const Duration(milliseconds: 180));
    expect(
      find.descendant(
        of: find.byType(LiveAssistantDialog),
        matching: find.byType(CustomPaint),
      ),
      findsWidgets,
    );

    // Start speaking via Live Mic
    await tester.tap(find.byTooltip('أمر صوتي بالمايك بدون كتابة'));
    await tester.pump();
    expect(mic.isRecording, isTrue);

    // Finish turn -> Tobi stays inside Live, answers, speaks aloud, then auto-reopens mic
    await tester.tap(find.byTooltip('إيقاف وتنفيذ الأمر الصوتي'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 150));

    // Must remain INSIDE Tobi Live with ephemeral session badge, and persist: false
    expect(find.text('توبي لايف (Live & Vision)'), findsOneWidget);
    expect(find.text('محادثة لايف مؤقتة • تختفي عند الخروج'), findsOneWidget);
    expect(find.textContaining('كيف الجو اليوم في الخرطوم؟'), findsWidgets);
    expect(find.text('رد من توبي'), findsWidgets);
    expect(chatService.lastPersist, isFalse);
    expect(chatService.lastChatId, isNull);
    // Reply is spoken aloud automatically even when main autoSpeak is off!
    expect(voicePlayer.playedBytesCalls, greaterThanOrEqualTo(1));

    // After 300ms delay in continuous mode, mic automatically starts listening again
    await tester.pump(const Duration(milliseconds: 450));
    expect(mic.isRecording, isTrue);

    // Closing Tobi Live must completely clear Live messages and leave regular chat clean!
    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pumpAndSettle();
    expect(find.text('توبي لايف (Live & Vision)'), findsNothing);
    expect(find.textContaining('كيف الجو اليوم في الخرطوم؟'), findsNothing);
    expect(find.text('رد من توبي'), findsNothing);

    // Reopening Tobi Live starts a completely fresh empty Live session
    await tester.tap(
        find.byTooltip('توبي لايف (رؤية الشاشة، تحكم، أغاني، أوامر صوتية)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('محادثة لايف مؤقتة • تختفي عند الخروج'), findsNothing);
    expect(find.text('رد من توبي'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'server settings tile is hidden from user while LocalApiClient keeps cloud config',
      (WidgetTester tester) async {
    final api = LocalApiClient.instance;
    expect(api.baseUrl, LocalApiClient.defaultLocalBaseUrl);

    await expectLater(
      () => api.setServerBaseUrl('ftp://invalid'),
      throwsA(isA<LocalApiException>()),
    );
    await api.setServerBaseUrl(LocalApiClient.defaultCloudBaseUrl);
    expect(api.baseUrl, LocalApiClient.defaultCloudBaseUrl);
    expect(api.isCloudServer, isTrue);

    await tester.pumpWidget(
      MaterialApp(
        home: TobiHomeScreen(
          showCharacter: false,
          chatService: _RecordingPersonaChatService(),
          voiceService: _RecordingVoiceService(),
          voicePlayer: _RecordingVoicePlayer(),
          appLauncher: _RecordingAppLauncher(),
          liveCapabilities: _FakeLiveCapabilities(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Open navigation menu').first);
    await tester.pumpAndSettle();
    expect(find.text('إعدادات الخادم السحابي'), findsNothing);
    expect(find.text('الخادم: سحابي (بدون لابتوب)'), findsNothing);
  });

  testWidgets(
      'TobiSplashScreen animates 5s on fast connection and up to 7s on slow net',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TobiSplashScreen(
          connectivityProbe: () async => true,
          child: const Scaffold(body: Text('MAIN_READY')),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('MAIN_READY'), findsNothing);
    expect(find.text('متصل وجاهز للبدء!'), findsNothing);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text('MAIN_READY'), findsNothing);

    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pumpAndSettle();
    expect(find.text('MAIN_READY'), findsOneWidget);

    final slowCompleter = Completer<bool>();
    await tester.pumpWidget(
      MaterialApp(
        home: TobiSplashScreen(
          key: UniqueKey(),
          connectivityProbe: () => slowCompleter.future,
          child: const Scaffold(body: Text('MAIN_SLOW_READY')),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 5200));
    expect(find.text('MAIN_SLOW_READY'), findsNothing);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('MAIN_SLOW_READY'), findsOneWidget);
  });

  testWidgets(
      'TobiAuthGatewayScreen sweeps curved gradient wave between login, register, and guest cleanly',
      (WidgetTester tester) async {
    var enteredGuest = false;
    await tester.pumpWidget(
      MaterialApp(
        home: TobiAuthGatewayScreen(
          onContinueAsGuest: () => enteredGuest = true,
          onAuthenticated: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Initial login view matching video Frame 1.
    expect(find.text('أهلاً بك!'), findsOneWidget);
    expect(find.text('تسجيل حساب'), findsOneWidget);
    expect(find.text('تسجيل الدخول'), findsNWidgets(2));
    expect(find.text('نسيت كلمة المرور؟'), findsOneWidget);
    expect(find.text('الدخول كضيف'), findsOneWidget);

    // Tap "تسجيل حساب" -> wave sweeps to Registration view.
    await tester.tap(find.text('تسجيل حساب'));
    await tester.pumpAndSettle();
    expect(find.text('مرحباً بعودتك!'), findsOneWidget);
    expect(find.text('إنشاء حساب'), findsOneWidget);
    expect(find.text('إنشاء الحساب والدخول'), findsOneWidget);

    // Tap "تسجيل الدخول" on bottom/right banner -> wave sweeps back to Login view.
    await tester.tap(find.text('تسجيل الدخول'));
    await tester.pumpAndSettle();
    expect(find.text('أهلاً بك!'), findsOneWidget);

    await tester.tap(find.text('الدخول كضيف'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 280));
    expect(find.text('مرحباً بك كضيف'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(enteredGuest, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'wide viewport renders collapsible AiGlassSidebar and toggles without overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(home: TobiHomeScreen(showCharacter: false)),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(AiGlassSidebar), findsOneWidget);
    expect(find.byTooltip('توسيع القائمة'), findsOneWidget);

    await tester.tap(find.byTooltip('توسيع القائمة'));
    await tester.pumpAndSettle();

    expect(find.text('اسأل توبي لايف...'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AiGlassSidebar),
        matching: find.text('رفع PDF أو ملف'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(AiGlassSidebar),
        matching: find.text('تعديل الصور'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(AiGlassSidebar),
        matching: find.text('تعديل الفيديوهات'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(AiGlassSidebar),
        matching: find.text('غرفة مشروع مشتركة'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(AiGlassSidebar),
        matching: find.textContaining('الأصوات'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(AiGlassSidebar),
        matching: find.text('تعليقات المستخدم'),
      ),
      findsOneWidget,
    );
    expect(find.byTooltip('تصغير القائمة'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('الإعدادات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الإعدادات'));
    await tester.pumpAndSettle();
    expect(find.text('المظهر والوضع'), findsOneWidget);
    expect(find.text('اللغة'), findsOneWidget);
    expect(find.text('معدل تحديث الشاشة'), findsOneWidget);
    expect(find.text('اختيار الصوت'), findsOneWidget);
    expect(find.text('إعدادات الخادم السحابي'), findsNothing);

    // Tap to expand Refresh Rate section
    await tester.tap(find.text('معدل تحديث الشاشة'));
    await tester.pumpAndSettle();
    expect(find.text('تلقائي (حسب الهاتف)'), findsOneWidget);
    expect(find.text('60 Hz'), findsOneWidget);
    expect(find.text('120 Hz'), findsOneWidget);

    await tester.tap(find.text('60 Hz'));
    await tester.pumpAndSettle();
    expect(DisplayRateController.instance.currentRateHz, 60.0);
    await tester.tap(find.text('تلقائي (حسب الهاتف)'));
    await tester.pumpAndSettle();
    expect(DisplayRateController.instance.isAutoMode, isTrue);

    // Tap to expand Voice Selection section
    await tester.tap(find.text('اختيار الصوت'));
    await tester.pumpAndSettle();
    expect(find.text('نطق الردود تلقائيًا'), findsOneWidget);

    // Tap to expand Appearance section and switch to Light Mode, then back to Dark
    await tester.ensureVisible(find.text('المظهر والوضع'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('المظهر والوضع'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('واضح ومشرق للنهار'));
    await tester.tap(find.text('واضح ومشرق للنهار'));
    await tester.pumpAndSettle();
    expect(find.text('فاتح'), findsOneWidget);

    // Switch back to Dark Mode
    await tester.tap(find.text('مريح للعين وأنيق ليلاً'));
    await tester.pumpAndSettle();

    // Tap to expand Language section and switch to English, then back to Arabic
    await tester.ensureVisible(find.text('اللغة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اللغة'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Left-to-right interface (LTR)'));
    await tester.tap(find.text('Left-to-right interface (LTR)'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsWidgets);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);

    // Switch back to Arabic so subsequent tests remain in Arabic
    await tester.tap(find.text('واجهة من اليمين لليسار (RTL)'));
    await tester.pumpAndSettle();
    expect(find.text('الإعدادات'), findsWidgets);

    await tester.tap(find.byTooltip('تصغير القائمة'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('توسيع القائمة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'TobiProfileSheet shows logged-in email, updates username, and changes custom avatar',
      (WidgetTester tester) async {
    const initialUser = LocalUser(
      uid: 'u-123',
      isAnonymous: false,
      email: 'grad.project@example.com',
      displayName: 'خالد',
    );
    String? savedUsername;
    String? uploadedFilename;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TobiProfileSheet(
            user: initialUser,
            onSwitchAccount: () {},
            onSignOut: () async {},
            onSaveUsername: (nextName) async {
              savedUsername = nextName;
              return LocalUser(
                uid: 'u-123',
                isAnonymous: false,
                email: 'grad.project@example.com',
                displayName: nextName,
              );
            },
            onPickAvatar: () async => (
              filename: 'avatar.png',
              bytes: Uint8List.fromList([
                137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82,
                0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137, 0, 0,
                0, 10, 73, 68, 65, 84, 120, 156, 99, 0, 1, 0, 0, 5, 0, 1, 13,
                10, 45, 180, 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130,
              ]),
            ),
            onUploadAvatar: (filename, bytes) async {
              uploadedFilename = filename;
              return LocalUser(
                uid: 'u-123',
                isAnonymous: false,
                email: 'grad.project@example.com',
                displayName: savedUsername ?? 'خالد',
                avatarData: 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGMAAQAABQABDQottAAAAABJRU5ErkJggg==',
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('grad.project@example.com'), findsOneWidget);
    expect(find.text('خالد'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), 'خالد المطور');
    await tester.tap(find.text('حفظ اسم المستخدم'));
    await tester.pumpAndSettle();
    expect(savedUsername, 'خالد المطور');
    expect(find.text('تم حفظ اسم المستخدم بنجاح.'), findsOneWidget);

    await tester.tap(find.text('تغيير صورة البروفايل'));
    await tester.pumpAndSettle();
    expect(uploadedFilename, 'avatar.png');
    expect(find.text('تم تحديث صورة البروفايل بنجاح.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'direct Photo and Video editing modal opens preloaded without switching sidebar tab',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final pngBytes = Uint8List.fromList([
      137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1,
      0, 0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137, 0, 0, 0, 10, 73, 68, 65, 84,
      120, 156, 99, 0, 1, 0, 0, 5, 0, 1, 13, 10, 45, 180, 0, 0, 0, 0, 73, 69,
      78, 68, 174, 66, 96, 130,
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: TobiHomeScreen(
          showCharacter: false,
          onPickDirectMedia: (isVideo) async => PlatformFile(
            name: isVideo ? 'clip.mp4' : 'portrait.png',
            size: pngBytes.length,
            bytes: pngBytes,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('مرحباً بك، أنا توبي'), findsOneWidget);

    // Open side drawer to launch Photo editing directly from navigation menu.
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();

    await tester.tap(find.text('تعديل الصور').last);
    await tester.pumpAndSettle();

    // Direct modal opened immediately on top of Chat, without jumping to sidebar studio page.
    expect(find.text('تعديل الصورة مباشرة'), findsOneWidget);
    expect(find.text('portrait.png'), findsOneWidget);
    expect(find.text('عدّل بالذكاء الاصطناعي (اكتب طلبك بالعربية الفصحى)'), findsOneWidget);
    expect(find.text('أدوات الملفات'), findsNothing);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    // Still right inside Chat workspace after closing modal.
    expect(find.text('مرحباً بك، أنا توبي'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'guest profile button opens in-app TobiAuthGatewayScreen matching outside login UI',
      (WidgetTester tester) async {
    var kickedToRootGateway = false;
    await tester.pumpWidget(
      MaterialApp(
        home: TobiHomeScreen(
          showCharacter: false,
          onSwitchAccountRequested: () => kickedToRootGateway = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('الحساب وتسجيل الدخول'));
    await tester.pumpAndSettle();

    // Opens the exact outside TobiAuthGatewayScreen directly without intermediate bottom sheet.
    expect(kickedToRootGateway, isFalse);
    expect(find.byType(TobiAuthGatewayScreen), findsOneWidget);
    expect(find.text('أنت تتصفح التطبيق حالياً بحساب ضيف'), findsNothing);
    expect(find.text('تسجيل الدخول'), findsWidgets);
    expect(find.text('تسجيل حساب'), findsOneWidget);
    expect(find.text('الدخول كضيف'), findsOneWidget);

    await tester.tap(find.text('تسجيل حساب'));
    await tester.pumpAndSettle();
    expect(find.text('إنشاء حساب'), findsOneWidget);
    expect(find.text('إنشاء الحساب والدخول'), findsOneWidget);

    await tester.tap(find.byTooltip('رجوع'));
    await tester.pumpAndSettle();
    expect(find.text('مرحباً بك، أنا توبي'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'SidebarFeedbackField submits user comment cleanly at end of sidebar',
      (WidgetTester tester) async {
    String? submittedComment;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 260,
            child: SidebarFeedbackField(
              compact: false,
              onSubmitFeedback: (comment) async {
                submittedComment = comment;
                return null;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('تعليقات المستخدم'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'التصميم ممتاز وسهل جداً');
    await tester.tap(find.byTooltip('إرسال التعليق'));
    await tester.pumpAndSettle();

    expect(submittedComment, 'التصميم ممتاز وسهل جداً');
    expect(find.text('تم إرسال تعليقك، شكراً لك!'), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    expect(find.text('تم إرسال تعليقك، شكراً لك!'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'SidebarFeedbackField offers direct WhatsApp and Email launch links',
      (WidgetTester tester) async {
    final openedUrls = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 260,
            child: SidebarFeedbackField(
              compact: false,
              onSubmitFeedback: (comment) async => FeedbackSubmitResult(
                comment: comment,
                savedToServer: true,
                emailSent: false,
                whatsappSent: false,
                whatsappUrl: 'https://wa.me/249909520542?text=hello',
                mailtoUrl: 'mailto:2499tobi@gmail.com?subject=sub&body=hello',
              ),
              onOpenUrl: (url) async {
                openedUrls.add(url);
                return true;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'أرسلها للواتساب والإيميل');
    await tester.tap(find.byTooltip('إرسال التعليق'));
    await tester.pumpAndSettle();

    expect(find.text('واتساب'), findsOneWidget);
    expect(find.text('الإيميل'), findsOneWidget);

    await tester.tap(find.text('واتساب'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الإيميل'));
    await tester.pumpAndSettle();

    expect(openedUrls, [
      'https://wa.me/249909520542?text=hello',
      'mailto:2499tobi@gmail.com?subject=sub&body=hello',
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'SettingsFeedbackHub shows الشكوى والتقييم with 5 stars, logo letter card, and no public reviews list',
      (WidgetTester tester) async {
    int? submittedRating;
    String? submittedCategory;
    String? submittedComment;
    final sharedWhatsApp = <String>[];
    final sharedEmails = <String>[];
    final sampleCardBytes = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: GeminiPalette.canvas,
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: SettingsFeedbackHub(
              onSubmitFeedback: (
                comment, {
                rating,
                category,
                cardImageBase64,
              }) async {
                submittedComment = comment;
                submittedRating = rating;
                submittedCategory = category;
                return FeedbackSubmitResult(
                  comment: comment,
                  savedToServer: true,
                  emailSent: false,
                  whatsappSent: false,
                  whatsappUrl: 'https://wa.me/249909520542?text=rate4',
                  mailtoUrl: 'mailto:2499tobi@gmail.com?subject=s&body=rate4',
                  officialLetterText: 'خطاب رسمي $comment',
                  emailSubject: 'خطاب رسمي توبي',
                  cardImageBytes: sampleCardBytes,
                  rating: rating,
                  category: category ?? 'rating',
                );
              },
              onShareWhatsApp: ({
                required phone,
                required text,
                imageBytes,
                fallbackUrl,
              }) async {
                sharedWhatsApp.add('$phone:${imageBytes?.length}:$text');
                return const ShareChannelOutcome(
                  launched: true,
                  imageAttached: true,
                );
              },
              onShareEmail: ({
                required email,
                required subject,
                text = '',
                imageBytes,
                fallbackUrl,
              }) async {
                sharedEmails.add('$email:${imageBytes?.length}:$subject');
                return const ShareChannelOutcome(
                  launched: true,
                  imageAttached: true,
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('الشكوى والتقييم'), findsOneWidget);
    expect(find.text('2499tobi@gmail.com • +249909520542'), findsOneWidget);
    expect(find.text('تقييم 5 نجمات'), findsNothing);
    expect(find.text('تقييم 4 نجمات'), findsNothing);
    expect(find.text('الخطاب الرسمي وشعار التطبيق:'), findsNothing);
    expect(find.text('تعليقات المستخدمين'), findsNothing);

    await tester.tap(find.byTooltip('معاينة الخطاب الرسمي'));
    await tester.pumpAndSettle();
    expect(find.text('الخطاب الرسمي وشعار التطبيق:'), findsOneWidget);
    expect(find.text('تطبيق توبي الرسمي • TOBI AI'), findsOneWidget);

    await tester.tap(find.text('شكوى'));
    await tester.pumpAndSettle();

    final shortNote = 'رسالة قصيرة';
    await tester.enterText(find.byType(TextField), shortNote);
    await tester.pumpAndSettle();
    final shortCardSize = tester.getSize(find.byType(RepaintBoundary).last);

    final longNote =
        'رسالة شكوى طويلة جداً تحتوي على عدة أسطر\nالسطر الثاني من الملاحظة الطويلة لإثبات توسع البطاقة بالكامل\nالسطر الثالث\nالسطر الرابع';
    await tester.enterText(find.byType(TextField), longNote);
    await tester.pumpAndSettle();
    final longCardSize = tester.getSize(find.byType(RepaintBoundary).last);

    expect(longCardSize.height, greaterThan(shortCardSize.height + 30));
    expect(find.text('«$longNote»'), findsOneWidget);

    final submitFinder = find.text('إرسال الشكوى والتقييم');
    await tester.ensureVisible(submitFinder);
    await tester.pumpAndSettle();
    await tester.tap(submitFinder);
    await tester.pumpAndSettle();

    expect(submittedComment, longNote);
    expect(submittedRating, 5);
    expect(submittedCategory, 'complaint');
    // Composer clears while the official letter card still displays the submitted multi-line message (and no public reviews list).
    expect(tester.widget<TextField>(find.byType(TextField)).controller?.text, isEmpty);
    expect(find.text('«$longNote»'), findsOneWidget);
    expect(find.text('تعليقات المستخدمين'), findsNothing);

    final waFinder = find.text('إرسال عبر واتساب');
    await tester.ensureVisible(waFinder);
    await tester.pumpAndSettle();
    await tester.tap(waFinder);
    await tester.pumpAndSettle();
    expect(sharedWhatsApp, ['249909520542:8:خطاب رسمي $longNote']);

    final emailFinder = find.text('إرسال بالإيميل');
    await tester.ensureVisible(emailFinder);
    await tester.pumpAndSettle();
    await tester.tap(emailFinder);
    await tester.pumpAndSettle();
    expect(sharedEmails, ['2499tobi@gmail.com:8:خطاب رسمي توبي']);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'TobiAuthGatewayScreen executes 6-digit registration OTP and forgot-password reset flows',
      (WidgetTester tester) async {
    var otpRequestedFor = '';
    var registeredWithOtp = '';
    var resetRequestedFor = '';
    var resetConfirmedCode = '';
    var authenticatedCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: TobiAuthGatewayScreen(
          initialMode: AuthEntryMode.createAccount,
          onContinueAsGuest: () {},
          onAuthenticated: () => authenticatedCount += 1,
          onSendOtp: (email, {purpose = 'register'}) async {
            otpRequestedFor = '$email:$purpose';
            return {'sent': true};
          },
          onRegisterAccount: (email, password, {displayName = '', otpCode}) async {
            registeredWithOtp = '$email:${otpCode ?? ""}';
          },
          onRequestPasswordReset: (email) async {
            resetRequestedFor = email;
            return {'sent': true};
          },
          onConfirmPasswordReset: ({
            required email,
            required code,
            required newPassword,
          }) async {
            resetConfirmedCode = '$email:$code:$newPassword';
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Registration step 1: name, email, password -> sends 6-digit OTP
    final regFields = find.byType(TextFormField);
    await tester.enterText(regFields.at(0), 'سارة أحمد');
    await tester.enterText(regFields.at(1), 'sara@example.com');
    await tester.enterText(regFields.at(2), 'password123');
    await tester.tap(find.text('إنشاء الحساب والدخول'));
    await tester.pumpAndSettle();

    expect(otpRequestedFor, 'sara@example.com:register');
    expect(find.text('تأكيد الرمز وإنشاء الحساب'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).last, '482910');
    await tester.tap(find.text('تأكيد الرمز وإنشاء الحساب'));
    await tester.pumpAndSettle();

    expect(registeredWithOtp, 'sara@example.com:482910');
    expect(authenticatedCount, 1);

    // Switch to Login view and test interactive Forgot Password dialog
    await tester.tap(find.text('تسجيل الدخول').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('نسيت كلمة المرور؟'));
    await tester.pumpAndSettle();

    expect(find.text('استعادة كلمة المرور'), findsOneWidget);
    await tester.tap(find.text('إرسال رمز التحقق'));
    await tester.pumpAndSettle();

    expect(resetRequestedFor, 'sara@example.com');
    expect(find.text('تأكيد وتحديث كلمة المرور'), findsOneWidget);

    final dialogFields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(dialogFields.at(1), '654321');
    await tester.enterText(dialogFields.at(2), 'newpass-8899');
    await tester.tap(find.text('تأكيد وتحديث كلمة المرور'));
    await tester.pumpAndSettle();

    expect(resetConfirmedCode, 'sara@example.com:654321:newpass-8899');
    expect(authenticatedCount, 2);
  });

  testWidgets(
      'TobiProfileSheet security panel changes password and manages active sessions',
      (WidgetTester tester) async {
    var changedCurrent = '';
    var revokedOtherCalled = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TobiProfileSheet(
            user: const LocalUser(
              uid: 'u-sec',
              isAnonymous: false,
              email: 'ali@example.com',
              displayName: 'علي',
            ),
            onSwitchAccount: () {},
            onSignOut: () async {},
            onListSessions: () async => const [
              AuthSessionInfo(
                id: 'sess-cur',
                userAgent: 'Chrome Windows',
                createdAt: 1000,
                expiresAt: 999999,
                isCurrent: true,
              ),
              AuthSessionInfo(
                id: 'sess-phone',
                userAgent: 'Android Phone',
                createdAt: 900,
                expiresAt: 999999,
                isCurrent: false,
              ),
            ],
            onChangePassword: ({
              required currentPassword,
              required newPassword,
              revokeOtherSessions = false,
            }) async {
              changedCurrent = '$currentPassword->$newPassword:$revokeOtherSessions';
              return {'updated': true};
            },
            onRevokeSessions: ({keepCurrent = false, sessionId}) async {
              if (keepCurrent) revokedOtherCalled = true;
              return 1;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('تغيير كلمة المرور وأمان الحساب'), findsOneWidget);
    expect(find.text('2 جلسة'), findsOneWidget);

    await tester.tap(find.text('تغيير كلمة المرور وأمان الحساب'));
    await tester.pumpAndSettle();

    expect(find.text('Chrome Windows'), findsOneWidget);
    expect(find.text('Android Phone'), findsOneWidget);
    expect(find.text('الجهاز الحالي'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'كلمة المرور الحالية'),
      'oldpass123',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'كلمة المرور الجديدة (8 أحرف فأكثر)'),
      'newpass456',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'تأكيد كلمة المرور الجديدة'),
      'newpass456',
    );
    final updatePwBtn = find.text('تحديث كلمة المرور');
    await tester.ensureVisible(updatePwBtn);
    await tester.pumpAndSettle();
    await tester.tap(updatePwBtn);
    await tester.pumpAndSettle();

    expect(changedCurrent, 'oldpass123->newpass456:true');

    final revokeOthersBtn = find.text('إغلاق الأجهزة الأخرى');
    await tester.ensureVisible(revokeOthersBtn);
    await tester.pumpAndSettle();
    await tester.tap(revokeOthersBtn);
    await tester.pumpAndSettle();
    expect(revokedOtherCalled, isTrue);
  });

  testWidgets(
      'VideoTimelineTrimmer renders filmstrip preview player and syncs trim range',
      (WidgetTester tester) async {
    var lastStart = 0.0;
    var lastEnd = 10.0;
    final samplePng = Uint8List.fromList([
      137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1,
      0, 0, 0, 1, 8, 2, 0, 0, 0, 144, 119, 83, 222, 0, 0, 0, 12, 73, 68, 65,
      84, 8, 215, 99, 248, 15, 0, 1, 1, 1, 0, 24, 221, 141, 176, 0, 0, 0, 0,
      73, 69, 78, 68, 174, 66, 96, 130,
    ]);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: VideoTimelineTrimmer(
              videoName: 'demo_clip.mp4',
              totalDuration: 20.0,
              trimStart: 2.0,
              trimEnd: 12.0,
              frames: [
                VideoStripFrame(time: 0.0, bytes: samplePng),
                VideoStripFrame(time: 10.0, bytes: samplePng),
                VideoStripFrame(time: 20.0, bytes: samplePng),
              ],
              onRangeChanged: (s, e) {
                lastStart = s;
                lastEnd = e;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('معاينة الفيديو وشريط القص المرئي'), findsOneWidget);
    expect(find.text('البداية: 2.0 ث'), findsOneWidget);
    expect(find.text('النهاية: 12.0 ث'), findsOneWidget);

    await tester.tap(find.byTooltip('تشغيل معاينة القص'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byTooltip('إيقاف المعاينة'), findsOneWidget);

    final rangeSlider = tester.widget<RangeSlider>(find.byType(RangeSlider));
    rangeSlider.onChanged!(const RangeValues(4.0, 16.0));
    expect(lastStart, 4.0);
    expect(lastEnd, 16.0);
  });

  testWidgets('Chat message and conversation show PDF export actions cleanly',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TobiHomeScreen(
          showCharacter: false,
          chatService: _RecordingPersonaChatService(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'اشرح المعادلة');
    await tester.tap(find.byTooltip('إرسال'));
    await tester.pumpAndSettle();

    expect(find.text('تصدير المحادثة PDF'), findsOneWidget);
    expect(find.text('تصدير PDF'), findsOneWidget);
  });

  testWidgets('Settings App Fonts expands 9 AR + 9 EN fonts and EN mode switches all tabs cleanly',
      (WidgetTester tester) async {
    final prefs = AppPreferencesController.instance;
    await prefs.setLanguageCode('ar');
    await prefs.setArabicFontFamily(TobiFontCatalog.defaultArabicFontFamily);
    await prefs.setEnglishFontFamily(TobiFontCatalog.defaultEnglishFontFamily);

    expect(TobiFontCatalog.arabicFonts.length, 9);
    expect(TobiFontCatalog.englishFonts.length, 9);

    await tester.pumpWidget(
      MaterialApp(
        home: TobiHomeScreen(
          showCharacter: false,
          chatService: _RecordingPersonaChatService(),
          voiceService: _RecordingVoiceService(),
          voicePlayer: _RecordingVoicePlayer(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open Settings tab
    await tester.ensureVisible(find.text('الإعدادات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الإعدادات'));
    await tester.pumpAndSettle();

    // Expand App Fonts section and confirm 9 Arabic + 9 English fonts are shown
    await tester.tap(find.text('خطوط التطبيق'));
    await tester.pumpAndSettle();
    expect(find.text('الخطوط العربية (9 خطوط)'), findsOneWidget);
    expect(find.text('الخطوط الإنجليزية (9 خطوط)'), findsOneWidget);

    await tester.ensureVisible(find.text('تجوال (Tajawal)'));
    await tester.tap(find.text('تجوال (Tajawal)'));
    await tester.pumpAndSettle();
    expect(prefs.arabicFontFamily, 'Tajawal');
    expect(prefs.activeFontFamily, 'Tajawal');

    // Switch language to English and verify full UI switches cleanly to EN LTR
    await prefs.setLanguageCode('en');
    await tester.pumpAndSettle();

    expect(find.text('App Fonts'), findsOneWidget);
    expect(find.text('Arabic Fonts (9)'), findsOneWidget);
    expect(find.text('English Fonts (9)'), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);

    await tester.ensureVisible(find.text('Poppins'));
    await tester.tap(find.text('Poppins'));
    await tester.pumpAndSettle();
    expect(prefs.englishFontFamily, 'Poppins');
    expect(prefs.activeFontFamily, 'Poppins');

    // Verify all other tabs render in English
    await tester.tap(find.text('Tutor'));
    await tester.pumpAndSettle();
    expect(find.text('Secondary'), findsOneWidget);
    expect(find.text('University'), findsOneWidget);
    expect(find.text('Sudanese Curriculum — Secondary'), findsOneWidget);
    expect(find.text('1st Secondary'), findsNothing);
    expect(find.text('الصف الأول الثانوي'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Games'));
    await tester.pumpAndSettle();
    expect(find.text('Strategy'), findsOneWidget);
    await tester.tap(find.text('Strategy'));
    await tester.pumpAndSettle();
    expect(find.text('1. Tic-Tac-Toe (X-O)'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Media'));
    await tester.pumpAndSettle();
    expect(find.text('File Tools'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Chat'));
    await tester.pumpAndSettle();
    expect(find.text("Welcome, I'm Tobi"), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Reset defaults for isolation
    await prefs.setLanguageCode('ar');
    await prefs.setArabicFontFamily(TobiFontCatalog.defaultArabicFontFamily);
    await prefs.setEnglishFontFamily(TobiFontCatalog.defaultEnglishFontFamily);
  });
}

class _DelayedChatService implements PersonaChatService {
  _DelayedChatService(this._future);

  final Future<ChatReply> _future;

  @override
  Future<ChatReply> sendMessage({
    String? chatId,
    required String text,
    required bool persist,
    required String translationLanguage,
    List<ChatHistoryMessage> history = const [],
  }) =>
      _future;

  @override
  Future<ChatReply> sendPersonaMessage({
    String? chatId,
    required String text,
    required bool persist,
    required String translationLanguage,
    List<ChatHistoryMessage> history = const [],
    String? characterId,
    String? characterName,
    String? characterPrompt,
  }) =>
      _future;
}

class _RecordingPersonaChatService implements PersonaChatService {
  String? lastCharacterId;
  String? lastCharacterName;
  String? lastCharacterPrompt;
  bool? lastPersist;
  String? lastChatId;
  List<ChatHistoryMessage> lastHistory = const [];

  @override
  Future<ChatReply> sendMessage({
    String? chatId,
    required String text,
    required bool persist,
    required String translationLanguage,
    List<ChatHistoryMessage> history = const [],
  }) =>
      sendPersonaMessage(
        chatId: chatId,
        text: text,
        persist: persist,
        translationLanguage: translationLanguage,
        history: history,
      );

  @override
  Future<ChatReply> sendPersonaMessage({
    String? chatId,
    required String text,
    required bool persist,
    required String translationLanguage,
    List<ChatHistoryMessage> history = const [],
    String? characterId,
    String? characterName,
    String? characterPrompt,
  }) async {
    lastCharacterId = characterId;
    lastCharacterName = characterName;
    lastCharacterPrompt = characterPrompt;
    lastPersist = persist;
    lastChatId = chatId;
    lastHistory = history;
    return ChatReply(
      translation: 'رد من ${characterName ?? "توبي"}',
      emotion: 'friendly',
    );
  }
}

class _RecordingVoiceService implements VoiceService {
  final List<({String text, String voiceId})> calls = [];
  bool shouldThrow = false;

  @override
  Future<Uint8List> synthesize({
    required String text,
    required String voiceId,
    String language = 'auto',
  }) async {
    calls.add((text: text, voiceId: voiceId));
    if (shouldThrow) {
      throw Exception('TTS unavailable');
    }
    return Uint8List.fromList([82, 73, 70, 70]);
  }
}

class _RecordingThinkingVoiceService extends _RecordingVoiceService
    implements ThinkingVoiceService {
  final List<String> thinkingCueVoices = [];

  @override
  Future<Uint8List> synthesizeThinkingCue({required String voiceId}) async {
    thinkingCueVoices.add(voiceId);
    return Uint8List.fromList([82, 73, 70, 70]);
  }
}

class _RecordingVoicePlayer implements VoicePlayer {
  int playedBytesCalls = 0;
  int fallbackCalls = 0;
  int stopCalls = 0;
  VoiceOption? lastFallbackVoice;

  @override
  Future<void> playWavBytes(
    Uint8List wavBytes, {
    double playbackRate = 1.0,
  }) async {
    playedBytesCalls += 1;
  }

  @override
  Future<void> speakFallback({
    required String text,
    required VoiceOption voice,
    double playbackRate = 1.0,
  }) async {
    fallbackCalls += 1;
    lastFallbackVoice = voice;
  }

  @override
  Future<void> stop() async {
    stopCalls += 1;
  }

  @override
  void dispose() {}
}

class _FakeMicRecorder implements MicRecorder {
  bool _recording = false;
  final _liveController = StreamController<String>.broadcast();

  @override
  bool get isRecording => _recording;

  @override
  Stream<double> get levelStream => const Stream.empty();

  @override
  Stream<String> get liveTranscriptStream => _liveController.stream;

  void emitLive(String text) {
    _liveController.add(text);
  }

  @override
  Future<void> startRecording({String languageHint = 'ar'}) async {
    _recording = true;
  }

  @override
  Future<RecordedAudio?> stopRecording() async {
    _recording = false;
    return RecordedAudio(
      bytes: Uint8List.fromList([1, 2, 3, 4]),
      filename: 'voice_note.webm',
    );
  }

  @override
  Future<void> cancelRecording() async {
    _recording = false;
  }

  @override
  void dispose() {
    unawaited(_liveController.close());
  }
}

class _FakeTranscriptionService implements TranscriptionService {
  _FakeTranscriptionService(this.result);

  final String result;
  int calls = 0;

  @override
  Future<String> transcribe({
    required Uint8List audioBytes,
    required String filename,
    String language = 'ar',
  }) async {
    calls += 1;
    return result;
  }
}

class _FakeSnapshotMicRecorder implements SnapshotMicRecorder {
  bool _recording = false;
  int _snapshotSize = 0;
  final _levelController = StreamController<double>.broadcast();
  final _liveController = StreamController<String>.broadcast();

  @override
  bool get isRecording => _recording;

  @override
  Stream<double> get levelStream => _levelController.stream;

  @override
  Stream<String> get liveTranscriptStream => _liveController.stream;

  void emitLevel(double level) {
    _levelController.add(level);
  }

  void growSnapshot(int deltaBytes) {
    _snapshotSize += deltaBytes;
  }

  @override
  Future<void> startRecording({String languageHint = 'ar'}) async {
    _recording = true;
    _snapshotSize = 0;
  }

  @override
  Future<RecordedAudio?> snapshotAudio() async {
    if (!_recording || _snapshotSize <= 0) return null;
    return RecordedAudio(
      bytes: Uint8List(_snapshotSize),
      filename: 'live_chunk.webm',
    );
  }

  @override
  Future<RecordedAudio?> stopRecording() async {
    _recording = false;
    return RecordedAudio(
      bytes: Uint8List(_snapshotSize > 0 ? _snapshotSize : 4000),
      filename: 'voice_note.webm',
    );
  }

  @override
  Future<void> cancelRecording() async {
    _recording = false;
  }

  @override
  void dispose() {
    unawaited(_levelController.close());
    unawaited(_liveController.close());
  }
}

class _FakeLiveTranscriptionService implements LiveTranscriptionService {
  _FakeLiveTranscriptionService({
    required this.liveResult,
    required this.accurateResult,
  });

  final String liveResult;
  final String accurateResult;
  int liveCalls = 0;
  int accurateCalls = 0;
  String? lastLiveLanguage;
  String? lastAccurateLanguage;

  @override
  Future<String> transcribe({
    required Uint8List audioBytes,
    required String filename,
    String language = 'ar',
  }) {
    return transcribeWithMode(
      audioBytes: audioBytes,
      filename: filename,
      language: language,
      mode: 'accurate',
    );
  }

  @override
  Future<String> transcribeWithMode({
    required Uint8List audioBytes,
    required String filename,
    String language = 'ar',
    String mode = 'accurate',
  }) async {
    if (mode == 'live') {
      liveCalls += 1;
      lastLiveLanguage = language;
      return liveResult;
    }
    accurateCalls += 1;
    lastAccurateLanguage = language;
    return accurateResult;
  }
}

class _ActionPersonaChatService implements PersonaChatService {
  _ActionPersonaChatService(this.action);

  final ChatLaunchAction action;

  @override
  Future<ChatReply> sendMessage({
    String? chatId,
    required String text,
    required bool persist,
    required String translationLanguage,
    List<ChatHistoryMessage> history = const [],
  }) =>
      sendPersonaMessage(
        chatId: chatId,
        text: text,
        persist: persist,
        translationLanguage: translationLanguage,
        history: history,
      );

  @override
  Future<ChatReply> sendPersonaMessage({
    String? chatId,
    required String text,
    required bool persist,
    required String translationLanguage,
    List<ChatHistoryMessage> history = const [],
    String? characterId,
    String? characterName,
    String? characterPrompt,
  }) async {
    return ChatReply(
      translation: 'أبشر يا زول! جهّزت ليك فتح ${action.label} طوالي.',
      emotion: 'helpful',
      action: action,
    );
  }
}

class _RecordingAppLauncher implements AppLauncher {
  final List<ChatLaunchAction> calls = [];
  final List<String> externalUrls = [];

  @override
  Future<AppLaunchOutcome> launch(ChatLaunchAction action) async {
    calls.add(action);
    return AppLaunchOutcome(
      launched: true,
      message: 'تم فتح ${action.label}.',
    );
  }

  @override
  Future<bool> openExternalUrl(String url) async {
    externalUrls.add(url);
    return true;
  }

  @override
  Future<ShareChannelOutcome> shareToWhatsApp({
    required String phone,
    required String text,
    Uint8List? imageBytes,
    String? fallbackUrl,
  }) async {
    externalUrls.add(fallbackUrl ?? 'https://wa.me/$phone');
    return ShareChannelOutcome(
      launched: true,
      imageAttached: imageBytes != null && imageBytes.isNotEmpty,
    );
  }

  @override
  Future<ShareChannelOutcome> shareToEmail({
    required String email,
    required String subject,
    required String text,
    Uint8List? imageBytes,
    String? fallbackUrl,
  }) async {
    externalUrls.add(fallbackUrl ?? 'mailto:$email');
    return ShareChannelOutcome(
      launched: true,
      imageAttached: imageBytes != null && imageBytes.isNotEmpty,
    );
  }
}

class _EmotionChatService implements PersonaChatService {
  @override
  Future<ChatReply> sendMessage({
    String? chatId,
    required String text,
    required bool persist,
    required String translationLanguage,
    List<ChatHistoryMessage> history = const [],
  }) =>
      sendPersonaMessage(
        chatId: chatId,
        text: text,
        persist: persist,
        translationLanguage: translationLanguage,
        history: history,
      );

  @override
  Future<ChatReply> sendPersonaMessage({
    String? chatId,
    required String text,
    required bool persist,
    required String translationLanguage,
    List<ChatHistoryMessage> history = const [],
    String? characterId,
    String? characterName,
    String? characterPrompt,
  }) async {
    if (text.contains('منبه')) {
      return const ChatReply(
        translation: 'أبشر! ضبطت ليك المنبه على الساعة 07:30.',
        emotion: 'helpful',
        affectionScore: 92,
        sentiment: 'neutral',
        action: ChatLaunchAction(
          type: 'set_alarm',
          id: 'alarm',
          label: 'ضبط منبه 07:30',
          target: '07:30',
          hour: 7,
          minute: 30,
        ),
      );
    }
    if (text.contains('انزل')) {
      return const ChatReply(
        translation: 'حاضر يا زول، بنزل الشاشة لتحت طوالي.',
        emotion: 'helpful',
        affectionScore: 92,
        sentiment: 'neutral',
        action: ChatLaunchAction(
          type: 'device_control',
          id: 'device_control',
          label: 'انزل لتحت',
          target: 'انزل لتحت',
          command: 'scroll_down',
        ),
      );
    }
    return const ChatReply(
      translation: 'تسلم يا زول يا ذوق، فرحتني شديد!',
      emotion: 'loving',
      affectionScore: 92,
      sentiment: 'warm',
    );
  }
}

class _FakeLiveCapabilities implements LiveCapabilities {
  final StreamController<String> wakeController =
      StreamController<String>.broadcast();
  final List<(int, int)> alarms = [];
  final List<int> timers = [];
  final List<String> deviceCommands = [];
  bool _sharing = false;
  bool _wake = false;

  @override
  bool get isScreenSharing => _sharing;

  @override
  bool get isWakeListening => _wake;

  @override
  Stream<String> get wakeCommandStream => wakeController.stream;

  @override
  Future<bool> startScreenShare() async {
    _sharing = true;
    return true;
  }

  @override
  Future<void> stopScreenShare() async {
    _sharing = false;
  }

  @override
  Future<ScreenSnapshot?> captureScreenSnapshot() async =>
      const ScreenSnapshot(screenText: 'تجربة شاشة توبي');

  @override
  Future<bool> startWakeWordListener() async {
    _wake = true;
    return true;
  }

  @override
  Future<void> stopWakeWordListener() async {
    _wake = false;
  }

  @override
  Future<DeviceCommandResult> executeDeviceControl(String command) async {
    deviceCommands.add(command);
    return DeviceCommandResult(success: true, message: 'تم: $command');
  }

  @override
  Future<DeviceCommandResult> setAlarm({
    required int hour,
    required int minute,
    String label = 'منبه توبي',
  }) async {
    alarms.add((hour, minute));
    return DeviceCommandResult(
      success: true,
      message: 'تم ضبط المنبه $hour:$minute',
    );
  }

  @override
  Future<DeviceCommandResult> setTimer({
    required int seconds,
    String label = 'مؤقت توبي',
  }) async {
    timers.add(seconds);
    return DeviceCommandResult(
      success: true,
      message: 'تم ضبط المؤقت $seconds ثانية',
    );
  }

  @override
  Future<bool> openOverlayPermissionsIfNeeded() async => true;

  @override
  Future<bool> openAccessibilitySettings() async => true;

  @override
  Future<void> setNativeOverlayOrb(bool enabled) async {}

  @override
  void dispose() {
    unawaited(wakeController.close());
  }
}
