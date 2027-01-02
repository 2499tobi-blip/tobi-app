import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tobi/tutor/tutor_screen.dart';
import 'package:tobi/voice/voice_catalog.dart';
import 'package:tobi/voice/voice_player.dart';
import 'package:tobi/voice/voice_service.dart';

void main() {
  testWidgets(
      'TutorScreen generates quiz, evaluates weaknesses, flips flashcards, and exports PDF',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(950, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final exportedPayloads = <Map<String, Object?>>[];
    final savedFiles = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: TutorScreen(
          voiceService: _StubVoiceService(),
          voicePlayer: _StubVoicePlayer(),
          onGenerateQuiz: ({
            required subject,
            required topic,
            required level,
            required lessonContext,
          }) async =>
              {
            'subject': subject,
            'level': level,
            'title_ar': 'اختبار المعادلات الخطية',
            'questions': [
              {
                'id': 1,
                'type': 'mcq',
                'skill_tag': 'نقل الحدود',
                'question_ar': 'ما قيمة س في المعادلة التالية؟',
                'expression': '2x + 6 = 14',
                'options': ['2', '4', '6', '8'],
                'correct_index': 1,
                'explanation_ar': 'نطرح 6 ثم نقسم على 2 فيكون الناتج 4.',
              },
              {
                'id': 2,
                'type': 'tf',
                'skill_tag': 'التحقق بالتعويض',
                'question_ar': 'القيمة س = 3 تحقق المعادلة 3x = 9.',
                'expression': '3x = 9',
                'options': ['صحيح', 'خطأ'],
                'correct_index': 0,
                'explanation_ar': 'لأن 3 × 3 يساوي 9 تماماً.',
              },
            ],
          },
          onEvaluateQuiz: ({
            required titleAr,
            required subject,
            required questions,
          }) async =>
              {
            'title_ar': titleAr,
            'total_questions': 2,
            'correct_count': 1,
            'score_percent': 50,
            'performance_label': 'جيد ويحتاج إلى تثبيت إضافي',
            'strong_skills': ['نقل الحدود'],
            'weak_skills': ['التحقق بالتعويض'],
            'advice_ar': 'راجع مهارة التحقق بالتعويض ثم أعد المحاولة.',
            'results': [
              {
                'id': 1,
                'skill_tag': 'نقل الحدود',
                'is_correct': true,
                'selected_index': 1,
                'correct_index': 1,
                'explanation_ar': 'نطرح 6 ثم نقسم على 2 فيكون الناتج 4.',
              },
              {
                'id': 2,
                'skill_tag': 'التحقق بالتعويض',
                'is_correct': false,
                'selected_index': 1,
                'correct_index': 0,
                'explanation_ar': 'لأن 3 × 3 يساوي 9 تماماً.',
              },
            ],
          },
          onGenerateFlashcards: ({
            required subject,
            required topic,
            required level,
            required lessonContext,
          }) async =>
              {
            'title_ar': 'بطاقات مراجعة المعادلات',
            'cards': [
              {
                'id': 1,
                'front_ar': 'ما هي الخطوة الأولى لعزل المتغير؟',
                'expression': 'ax + b = c',
                'back_ar': 'نقل الثابت إلى الطرف الآخر بعكس الإشارة.',
                'tip_ar': 'الجمع يصبح طرحاً عند النقل.',
              },
              {
                'id': 2,
                'front_ar': 'كيف نتخلص من معامل س؟',
                'expression': 'ax = d',
                'back_ar': 'بقسمة الطرفين على المعامل.',
                'tip_ar': 'الضرب يعاكسه القسمة.',
              },
            ],
          },
          onExportPdf: ({
            required title,
            subtitle = '',
            filename = 'tobi_notes',
            sections = const [],
            bodyFallback = '',
          }) async {
            exportedPayloads.add({
              'title': title,
              'filename': filename,
              'sectionsCount': sections.length,
            });
            return Uint8List.fromList([0x25, 0x50, 0x44, 0x46]);
          },
          onSavePdfFile: (fileName, bytes) async {
            savedFiles.add(fileName);
          },
        ),
      ),
    );

    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('مذاكرة ذكية حسب المادة والمسار'));
    await tester.tap(find.text('مذاكرة ذكية حسب المادة والمسار'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('رياضيات'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'حل المعادلات');
    await tester.pump();

    expect(find.text('اختبرني الآن'), findsOneWidget);
    expect(find.text('بطاقات الاستذكار'), findsOneWidget);

    Future<void> tapClean(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tapClean(find.text('اختبرني الآن'));

    expect(find.text('اختبار المعادلات الخطية'), findsOneWidget);
    expect(find.text('تمت الإجابة على 0 من 2 أسئلة'), findsOneWidget);

    await tapClean(find.text('4'));
    await tapClean(find.text('خطأ'));

    expect(find.text('تمت الإجابة على 2 من 2 أسئلة'), findsOneWidget);

    await tapClean(find.text('تصحيح الاختبار وعرض النتيجة'));

    expect(find.text('النتيجة النهائية: 1 من 2 (50%)'), findsOneWidget);
    expect(find.text('إتقان: نقل الحدود'), findsOneWidget);
    expect(find.text('تحتاج مراجعة: التحقق بالتعويض'), findsOneWidget);

    await tapClean(find.text('تصدير الاختبار PDF'));

    expect(savedFiles, contains('tobi_tutor_quiz.pdf'));
    expect(exportedPayloads.last['filename'], 'tobi_tutor_quiz');

    await tapClean(find.text('بطاقات الاستذكار'));

    expect(find.text('بطاقات مراجعة المعادلات'), findsOneWidget);
    expect(find.text('أتقنت 0 من 2 بطاقة • بطاقة 1 / 2'), findsOneWidget);
    expect(find.text('ما هي الخطوة الأولى لعزل المتغير؟'), findsOneWidget);

    await tapClean(find.text('ما هي الخطوة الأولى لعزل المتغير؟'));
    expect(
      find.text('نقل الثابت إلى الطرف الآخر بعكس الإشارة.'),
      findsOneWidget,
    );
    expect(find.textContaining('الجمع يصبح طرحاً عند النقل.'), findsOneWidget);

    await tapClean(find.text('أتقنتها'));

    expect(find.text('أتقنت 1 من 2 بطاقة • بطاقة 2 / 2'), findsOneWidget);
    expect(find.text('كيف نتخلص من معامل س؟'), findsOneWidget);

    await tapClean(find.text('تصدير البطاقات PDF'));

    expect(savedFiles, contains('tobi_tutor_flashcards.pdf'));
    expect(exportedPayloads.last['filename'], 'tobi_tutor_flashcards');
    expect(tester.takeException(), isNull);
  });

  testWidgets('TutorScreen renders cleanly without overflow on mobile and desktop',
      (WidgetTester tester) async {
    for (final size in const [Size(390, 844), Size(1100, 800)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              backgroundColor: const Color(0xFF131314),
              body: TutorScreen(
                key: ValueKey('tutor_${size.width.toInt()}'),
                embedded: true,
                voiceService: _StubVoiceService(),
                voicePlayer: _StubVoicePlayer(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('الأستاذ الخصوصي'), findsOneWidget);
      expect(find.text('المنهج السوداني — المرحلة الثانوية'), findsOneWidget);
      expect(find.text('أسلوب الشرح:'), findsNothing);
      expect(tester.takeException(), isNull,
          reason: 'Unexpected overflow/exception in catalog at $size');

      await tester.ensureVisible(find.text('مذاكرة ذكية حسب المادة والمسار'));
      await tester.tap(find.text('مذاكرة ذكية حسب المادة والمسار'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('رياضيات'));
      await tester.tap(find.text('رياضيات'));
      await tester.pumpAndSettle();

      expect(find.text('أسلوب الشرح:'), findsOneWidget);
      expect(find.text('مختصر وزبدة'), findsOneWidget);
      expect(find.text('مبسّط جداً'), findsOneWidget);
      expect(find.text('إرفاق ملف للمراجعة'), findsOneWidget);
      expect(find.text('اشرح لي خطوة بخطوة'), findsOneWidget);
      expect(find.text('اختبرني الآن'), findsOneWidget);
      expect(find.text('بطاقات الاستذكار'), findsOneWidget);
      expect(tester.takeException(), isNull,
          reason: 'Unexpected overflow/exception in secondary workspace at $size');

      await tester.tap(find.text('المواد'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ثانوي').first);
      await tester.pumpAndSettle();

      await tester.tap(find.text('ابتدائي / أساس'));
      await tester.pumpAndSettle();
      expect(find.text('مادة أخرى (إدخال يدوي)'), findsOneWidget);
      await tester.ensureVisible(find.text('مادة أخرى (إدخال يدوي)'));
      await tester.tap(find.text('مادة أخرى (إدخال يدوي)'));
      await tester.pumpAndSettle();
      expect(find.text('أدخل المادة الدراسية يدوياً (ابتدائي):'), findsOneWidget);
      expect(tester.takeException(), isNull,
          reason: 'Unexpected overflow/exception in primary at $size');

      await tester.tap(find.text('المواد'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('جامعي'));
      await tester.pumpAndSettle();
      expect(find.text('اختر الكلية أو المجال الدراسي'), findsOneWidget);
      await tester.ensureVisible(
        find.text('تصفح أو ابحث في جميع التخصصات'),
      );
      await tester.tap(find.text('تصفح أو ابحث في جميع التخصصات'));
      await tester.pumpAndSettle();
      expect(find.text('جميع تخصصات الجامعة'), findsOneWidget);
      expect(tester.takeException(), isNull,
          reason: 'Unexpected overflow/exception in university at $size');
    }
  });
}

class _StubVoiceService implements VoiceService {
  @override
  Future<Uint8List> synthesize({
    required String text,
    required String voiceId,
    String language = 'auto',
  }) async =>
      Uint8List(0);
}

class _StubVoicePlayer implements VoicePlayer {
  @override
  Future<void> playWavBytes(Uint8List wavBytes,
      {double playbackRate = 1.0}) async {}

  @override
  Future<void> speakFallback({
    required String text,
    required VoiceOption voice,
    double playbackRate = 1.0,
  }) async {}

  @override
  Future<void> stop() async {}

  @override
  void dispose() {}
}
