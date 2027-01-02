import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../features/features_api.dart';
import '../local_api.dart';
import '../platform/app_launcher.dart';
import '../platform/file_saver.dart';
import '../settings/app_preferences.dart';
import '../ui/glass_chrome.dart';
import '../voice/voice_catalog.dart';
import '../voice/voice_player.dart';
import '../voice/voice_service.dart';
import 'audio_overview_card.dart';
import 'cheatsheet_sheet.dart';
import 'exam_simulator.dart';
import 'feynman_sheet.dart';
import 'graphing_calculator_sheet.dart';
import 'mindmap_view.dart';
import 'mistake_vault_sheet.dart';
import 'pomodoro_focus_sheet.dart';
import 'slide_deck_sheet.dart';
import 'study_planner_sheet.dart';
import 'sudan_curriculum.dart';
import 'tutor_catalog.dart';
import 'tutor_study_widgets.dart';

typedef TutorExportPdfCallback = Future<Uint8List> Function({
  required String title,
  String subtitle,
  String filename,
  List<Map<String, String>> sections,
  String bodyFallback,
});

typedef TutorQuizRequestCallback = Future<Map<String, dynamic>> Function({
  required String subject,
  required String topic,
  required String level,
  required String lessonContext,
});

typedef TutorQuizEvaluateCallback = Future<Map<String, dynamic>> Function({
  required String titleAr,
  required String subject,
  required List<Map<String, dynamic>> questions,
});

typedef TutorFlashcardsCallback = Future<Map<String, dynamic>> Function({
  required String subject,
  required String topic,
  required String level,
  required String lessonContext,
});

typedef TutorSavePdfFileCallback = Future<void> Function(
  String fileName,
  Uint8List bytes,
);

class TutorScreen extends StatefulWidget {
  const TutorScreen({
    super.key,
    this.voiceService = const LocalVoiceService(),
    this.voicePlayer,
    this.embedded = false,
    this.onExportPdf,
    this.onSavePdfFile,
    this.onGenerateQuiz,
    this.onEvaluateQuiz,
    this.onGenerateFlashcards,
  });

  final VoiceService voiceService;
  final VoicePlayer? voicePlayer;
  final bool embedded;
  final TutorExportPdfCallback? onExportPdf;
  final TutorSavePdfFileCallback? onSavePdfFile;
  final TutorQuizRequestCallback? onGenerateQuiz;
  final TutorQuizEvaluateCallback? onEvaluateQuiz;
  final TutorFlashcardsCallback? onGenerateFlashcards;

  @override
  State<TutorScreen> createState() => _TutorScreenState();
}

enum _TutorView {
  catalog,
  collegeMajors,
  secondaryCurriculum,
  primaryGradeSubjects,
  primarySubjectResources,
  workspace,
}

class _TutorScreenState extends State<TutorScreen> {
  final _topicController = TextEditingController();
  final _topicFocusNode = FocusNode();
  final _primarySubjectController = TextEditingController(text: 'الرياضيات');
  final _majorSearchController = TextEditingController();
  final _customMajorController = TextEditingController();
  final _answerController = TextEditingController();

  final _lessonKey = GlobalKey();
  final _quizKey = GlobalKey();
  final _flashcardsKey = GlobalKey();

  late final VoicePlayer _player;
  late final bool _ownsPlayer;
  bool _topicFocused = false;

  // Stage ('beginner' = primary, 'intermediate' = secondary, 'advanced' = university)
  String _level = 'intermediate';
  _TutorView _view = _TutorView.catalog;
  String _secondaryTrack = 'all'; // 'all' | 'scientific' | 'literary'
  String _secondarySubjectId = 'math';
  String _selectedFacultyId = 'all';
  String _selectedMajorId = 'cs';
  bool _useManualPrimary = false;
  SudanPrimaryCurriculum? _sudanCurriculum;
  bool _loadingCurriculum = false;
  int _selectedPrimaryGrade = 1;
  String _selectedCurriculumStage = 'primary';
  String _selectedPrimarySubjectId = '';
  String _primaryResourceKindFilter = 'all';
  final _primarySearchController = TextEditingController();
  final _secondarySearchController = TextEditingController();
  CurriculumResourceItem? _activeCurriculumItem;
  String _explainStyle = 'step_by_step';
  int _quizQuestionCount = 10;
  int _flashcardCount = 8;

  // RAG state + chunked progress (#10)
  bool _uploadingRag = false;
  double _ragUploadProgress = 0.0;
  String _ragUploadLabel = '';
  bool _ragUploadCancelled = false;
  List<Map<String, dynamic>> _ragDocuments = const [];
  Map<String, dynamic>? _activeRagDoc;

  // Tutor Pro state (#6, #8, #9)
  StudyStatsData? _studyStats;
  bool _loadingPodcast = false;
  AudioOverviewData? _audioOverview;

  // "Explain more" follow-up states
  bool _loadingLessonExtra = false;
  Map<String, dynamic>? _lessonExtraExplanation;
  int? _loadingQuestionExplainIndex;
  Map<int, Map<String, dynamic>> _questionExtraExplanations = {};
  bool _loadingCardExplain = false;
  Map<int, Map<String, dynamic>> _cardExtraExplanations = {};

  bool _loading = false;
  bool _checking = false;
  bool _showSolution = false;
  bool _exportingPdf = false;
  bool _loadingQuiz = false;
  bool _evaluatingQuiz = false;
  bool _loadingFlashcards = false;

  Map<String, dynamic>? _lesson;
  Map<String, dynamic>? _quiz;
  Map<int, int> _quizAnswers = <int, int>{};
  Map<String, dynamic>? _quizEvaluation;
  Map<String, dynamic>? _flashcardDeck;
  int _flashcardIndex = 0;
  bool _flashcardFlipped = false;
  Set<int> _masteredCards = <int>{};
  Set<int> _reviewCards = <int>{};
  String? _gradeFeedback;
  bool? _gradeCorrect;

  @override
  void initState() {
    super.initState();
    _ownsPlayer = widget.voicePlayer == null;
    _player = widget.voicePlayer ?? createPlatformVoicePlayer();
    _topicFocusNode.addListener(_handleTopicFocus);
    _topicController.addListener(_handleTextChange);
    _primarySubjectController.addListener(_handleTextChange);
    _majorSearchController.addListener(_handleTextChange);
    _customMajorController.addListener(_handleTextChange);
    _primarySearchController.addListener(_handleTextChange);
    _secondarySearchController.addListener(_handleTextChange);
    _sudanCurriculum = SudanPrimaryCurriculumStore.instance.loadSync();
    if (widget.onGenerateQuiz == null && widget.onGenerateFlashcards == null) {
      _loadSudanPrimaryCurriculum();
      _loadRagDocuments();
      _refreshStudyStats();
    }
  }

  Future<void> _loadSudanPrimaryCurriculum() async {
    if (_loadingCurriculum) return;
    _loadingCurriculum = true;
    try {
      final loaded = await SudanPrimaryCurriculumStore.instance.load();
      if (mounted) {
        setState(() {
          _sudanCurriculum = loaded;
          _loadingCurriculum = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loadingCurriculum = false);
      }
    }
  }

  Future<void> _openCurriculumPdf(CurriculumResourceItem item) async {
    final url = SudanPrimaryCurriculumStore.instance.resolvePdfUrl(item);
    final ok = await createPlatformAppLauncher().openExternalUrl(url);
    if (!ok && mounted) {
      _toast(_en
          ? 'Could not open PDF link in browser.'
          : 'تعذر فتح رابط ملف PDF في المتصفح.');
    }
  }

  void _studyCurriculumItem(CurriculumResourceItem item) {
    final en = _en;
    setState(() {
      _useManualPrimary = false;
      _activeCurriculumItem = item;
      _selectedCurriculumStage = item.stage;
      if (item.stage == 'secondary') {
        _level = 'intermediate';
        final matchingSecondary = TutorCatalog.secondarySubjects.where(
          (s) => s.id == item.subjectId,
        );
        if (matchingSecondary.isNotEmpty) {
          _secondarySubjectId = matchingSecondary.first.id;
        }
      } else {
        _level = 'beginner';
        _primarySubjectController.text =
            '${item.subjectLabel} — ${item.gradeLabel}';
      }
      if (item.hasRag) {
        _activeRagDoc = {
          'doc_id': item.ragDocId,
          'filename': item.title,
          'format': 'pdf',
          'chunk_count': item.chunkCount,
        };
      }
      if (_topicController.text.trim().isEmpty) {
        final prompt = en
            ? 'Explain the key lessons from ${item.title}'
            : 'اشرح لي أهم دروس ${item.title}';
        _topicController.text = prompt;
        _topicController.selection =
            TextSelection.collapsed(offset: prompt.length);
      }
      _view = _TutorView.workspace;
    });
  }

  Future<void> _loadRagDocuments() async {
    try {
      final res = await LocalApiClient.instance.request(
        'GET',
        '/tutor/rag/documents',
      );
      final docs = (res['documents'] as List?)
              ?.whereType<Map<String, dynamic>>()
              .toList() ??
          const <Map<String, dynamic>>[];
      if (mounted) {
        setState(() => _ragDocuments = docs);
      }
    } catch (_) {
      // Ignore silently when running offline or in widget tests.
    }
  }

  Future<void> _pickAndUploadRagDocument() async {
    if (_uploadingRag) return;
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;
      final file = picked.files.first;
      const maxRagBytes = 100 * 1024 * 1024;
      if (file.size > maxRagBytes) {
        _toast(_en
            ? 'File size exceeds the maximum allowed limit (100 MB).'
            : 'حجم الملف يتجاوز الحد المسموح به (100 ميجابايت).');
        return;
      }
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        _toast(_en
            ? 'Could not read the selected file data.'
            : 'تعذر قراءة بيانات الملف المختار.');
        return;
      }
      if (bytes.length > maxRagBytes) {
        _toast(_en
            ? 'File size exceeds the maximum allowed limit (100 MB).'
            : 'حجم الملف يتجاوز الحد المسموح به (100 ميجابايت).');
        return;
      }
      setState(() {
        _uploadingRag = true;
        _ragUploadProgress = 0.0;
        _ragUploadCancelled = false;
        _ragUploadLabel = _en ? 'Preparing upload...' : 'جارٍ تجهيز الرفع...';
      });
      Map<String, dynamic>? doc;
      if (bytes.length > 2 * 1024 * 1024) {
        doc = await FeaturesApi.instance.uploadRagChunked(
          filename: file.name,
          bytes: bytes,
          isCancelled: () => _ragUploadCancelled,
          onProgress: (progress, sent, total, mbPerSec) {
            if (!mounted) return;
            final sentMb = (sent / (1024 * 1024)).toStringAsFixed(1);
            final totalMb = (total / (1024 * 1024)).toStringAsFixed(1);
            setState(() {
              _ragUploadProgress = progress.clamp(0.0, 1.0);
              _ragUploadLabel =
                  '${(progress * 100).round()}% • $sentMb / $totalMb MB • ${mbPerSec.toStringAsFixed(1)} MB/s';
            });
          },
        );
      } else {
        final streamed = await LocalApiClient.instance.uploadFile(
          '/tutor/rag/upload',
          filename: file.name,
          bytes: bytes,
          timeout: const Duration(minutes: 4),
        );
        final bodyText = utf8.decode(streamed.bodyBytes);
        final decoded = jsonDecode(bodyText);
        if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
          final detail = decoded is Map ? '${decoded['detail'] ?? ''}' : '';
          _toast(detail.isNotEmpty ? detail : 'تعذر فهرسة الملف للمراجعة.');
          return;
        }
        doc = decoded is Map<String, dynamic>
            ? decoded['document'] as Map<String, dynamic>?
            : null;
      }
      if (doc != null && mounted) {
        final uploaded = doc;
        setState(() {
          _activeRagDoc = uploaded;
          _ragDocuments = [
            uploaded,
            ..._ragDocuments.where((d) => d['doc_id'] != uploaded['doc_id']),
          ];
          if (_topicController.text.trim().isEmpty) {
            final q =
                'اشرح وأعدّ امتحاناً شاملاً من ملف «${uploaded['filename'] ?? ''}»';
            _topicController.text = q;
            _topicController.selection =
                TextSelection.collapsed(offset: q.length);
          }
        });
        _toast(
          'تمت فهرسة الملف بنجاح (${uploaded['chunk_count'] ?? 0} مقطع) — يمكنك الآن طلب الشرح أو الامتحان أو البطاقات منه.',
        );
      }
    } on LocalApiException catch (e) {
      _toast(e.message);
    } catch (e) {
      _toast('تعذر رفع الملف أو معالجته: $e');
    } finally {
      if (mounted) {
        setState(() {
          _uploadingRag = false;
          _ragUploadProgress = 0.0;
          _ragUploadLabel = '';
        });
      }
    }
  }

  Future<void> _refreshStudyStats() async {
    final s = await FeaturesApi.instance.fetchStudyStats();
    if (mounted && s != null) setState(() => _studyStats = s);
  }

  Future<void> _generatePodcastOverview() async {
    if (_loadingPodcast) return;
    final topic = _effectiveStudyTopic(allowAutoFill: true);
    setState(() => _loadingPodcast = true);
    try {
      final res = await FeaturesApi.instance.generateAudioOverview(
        topic: topic,
        subjectLabel: _effectiveSubjectLabel,
        lessonContext: _currentLessonContext(),
        ragDocId: '${_activeRagDoc?['doc_id'] ?? ''}',
        language: _en ? 'en' : 'ar',
      );
      if (mounted && res != null) {
        setState(() => _audioOverview = res);
      } else {
        _toast(_en
            ? 'Could not generate podcast overview right now.'
            : 'تعذر توليد البودكاست الصوتي حالياً.');
      }
    } finally {
      if (mounted) setState(() => _loadingPodcast = false);
    }
  }

  void _launchExamSimulator() {
    final quiz = _quiz;
    if (quiz == null) return;
    final rawQs = (quiz['questions'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    if (rawQs.isEmpty) return;
    final simQs = <ExamSimulatorQuestion>[];
    for (var i = 0; i < rawQs.length; i++) {
      final q = rawQs[i];
      simQs.add(
        ExamSimulatorQuestion(
          id: i,
          questionText: '${q['question_ar'] ?? ''}',
          options: (q['options'] as List? ?? const []).map((e) => '$e').toList(),
          correctIndex: (q['correct_index'] as num?)?.toInt() ?? 0,
          skillTag: '${q['skill_tag'] ?? ''}',
          explanation: '${q['explanation_ar'] ?? ''}',
        ),
      );
    }
    openExamSimulator(
      context,
      title: '${quiz['title_ar'] ?? (_en ? 'Exam Simulator' : 'محاكي الامتحان')}',
      questions: simQs,
      minutes: (simQs.length * 1.5).ceil().clamp(5, 30),
      onSubmitAnswers: (ans) {
        setState(() {
          _quizAnswers = ans;
        });
        _evaluateQuiz();
        _refreshStudyStats();
      },
    );
  }

  Future<void> _deleteRagDoc(Map<String, dynamic> doc) async {
    final docId = '${doc['doc_id'] ?? ''}';
    if (docId.isEmpty) return;
    try {
      await LocalApiClient.instance
          .request('DELETE', '/tutor/rag/documents/$docId');
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _ragDocuments =
          _ragDocuments.where((d) => '${d['doc_id']}' != docId).toList();
      if ('${_activeRagDoc?['doc_id']}' == docId) {
        _activeRagDoc = null;
      }
    });
  }

  Future<Map<String, dynamic>?> _requestExplainMore({
    required String targetText,
    required String currentExplanation,
    required String mode,
  }) async {
    try {
      return await LocalApiClient.instance.request(
        'POST',
        '/tutor/explain-more',
        body: {
          'subject': _effectiveBackendSubject,
          'subject_label': _effectiveSubjectLabel,
          'stage': _effectiveStageName,
          'major': _level == 'advanced' ? _effectiveSubjectLabel : '',
          'level': _level,
          'target_text': targetText,
          'current_explanation': currentExplanation,
          'mode': mode,
          'rag_doc_id': '${_activeRagDoc?['doc_id'] ?? ''}',
        },
      );
    } on LocalApiException catch (e) {
      _toast(e.message);
      return null;
    } catch (e) {
      _toast('تعذر جلب شرح إضافي: $e');
      return null;
    }
  }

  Future<void> _explainMoreLesson(String mode) async {
    final lesson = _lesson;
    if (lesson == null || _loadingLessonExtra) return;
    setState(() => _loadingLessonExtra = true);
    final res = await _requestExplainMore(
      targetText: '${lesson['title_ar'] ?? _effectiveStudyTopic()}',
      currentExplanation: _currentLessonContext(),
      mode: mode,
    );
    if (mounted) {
      setState(() {
        _loadingLessonExtra = false;
        if (res != null) _lessonExtraExplanation = res;
      });
    }
  }

  Future<void> _explainMoreQuestion(
    int qIdx,
    Map<String, dynamic> question,
  ) async {
    if (_loadingQuestionExplainIndex != null) return;
    setState(() => _loadingQuestionExplainIndex = qIdx);
    final opts = (question['options'] as List?)?.join(' | ') ?? '';
    final res = await _requestExplainMore(
      targetText:
          '${question['question_ar'] ?? ''}\nالخيارات: $opts\n${question['expression'] ?? ''}',
      currentExplanation: '${question['explanation_ar'] ?? ''}',
      mode: 'simpler',
    );
    if (mounted) {
      setState(() {
        _loadingQuestionExplainIndex = null;
        if (res != null) _questionExtraExplanations[qIdx] = res;
      });
    }
  }

  Future<void> _explainMoreCard(
    int cardIdx,
    Map<String, dynamic> card,
  ) async {
    if (_loadingCardExplain) return;
    setState(() => _loadingCardExplain = true);
    final res = await _requestExplainMore(
      targetText: '${card['front_ar'] ?? ''}\n${card['expression'] ?? ''}',
      currentExplanation: '${card['back_ar'] ?? ''}\n${card['tip_ar'] ?? ''}',
      mode: 'simpler',
    );
    if (mounted) {
      setState(() {
        _loadingCardExplain = false;
        if (res != null) _cardExtraExplanations[cardIdx] = res;
      });
    }
  }

  void _handleTopicFocus() {
    if (!mounted) return;
    setState(() => _topicFocused = _topicFocusNode.hasFocus);
  }

  void _handleTextChange() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    _topicFocusNode.removeListener(_handleTopicFocus);
    _topicFocusNode.dispose();
    _topicController.removeListener(_handleTextChange);
    _primarySubjectController.removeListener(_handleTextChange);
    _majorSearchController.removeListener(_handleTextChange);
    _customMajorController.removeListener(_handleTextChange);
    _primarySearchController.removeListener(_handleTextChange);
    _secondarySearchController.removeListener(_handleTextChange);
    _topicController.dispose();
    _primarySubjectController.dispose();
    _majorSearchController.dispose();
    _customMajorController.dispose();
    _primarySearchController.dispose();
    _secondarySearchController.dispose();
    _answerController.dispose();
    if (_ownsPlayer) _player.dispose();
    super.dispose();
  }

  bool get _en => AppPreferencesController.instance.isEnglish;

  TutorSubjectItem get _activeSecondarySubject {
    final allowed = TutorCatalog.secondarySubjectsForTrack(_secondaryTrack);
    return allowed.firstWhere(
      (s) => s.id == _secondarySubjectId,
      orElse: () => allowed.first,
    );
  }

  UniversityMajorItem get _activeMajor {
    return TutorCatalog.universityMajors.firstWhere(
      (m) => m.id == _selectedMajorId,
      orElse: () => TutorCatalog.universityMajors.first,
    );
  }

  String _mapSubjectIdOrLabel(String value) {
    final v = value.toLowerCase();
    if (v == 'math' || v.contains('رياضيات')) return 'math';
    if (v == 'english' || v.contains('إنجليز') || v.contains('انجليز')) {
      return 'english';
    }
    if (v == 'physics' ||
        v == 'chemistry' ||
        v == 'biology' ||
        v == 'science' ||
        v.contains('علوم') ||
        v.contains('فيزياء') ||
        v.contains('كيمياء') ||
        v.contains('أحياء')) {
      return 'science';
    }
    if (v == 'cs' ||
        v == 'ict' ||
        v == 'coding' ||
        v.contains('برمج') ||
        v.contains('حاسوب')) {
      return 'coding';
    }
    return 'general';
  }

  String get _effectiveBackendSubject {
    if (_level == 'beginner') {
      return _mapSubjectIdOrLabel(_primarySubjectController.text.trim());
    }
    if (_level == 'advanced') {
      final custom = _customMajorController.text.trim();
      if (custom.isNotEmpty) return 'general';
      return _activeMajor.backendSubject;
    }
    if (_activeCurriculumItem != null &&
        _activeCurriculumItem!.stage == 'secondary') {
      return _mapSubjectIdOrLabel(_activeCurriculumItem!.subjectId);
    }
    return _mapSubjectIdOrLabel(_activeSecondarySubject.id);
  }

  String get _effectiveSubjectLabel {
    if (_level == 'beginner') {
      final manual = _primarySubjectController.text.trim();
      if (manual.isEmpty) return _en ? 'Primary Subject' : 'مادة ابتدائية';
      return TutorCatalog.primarySuggestionLabel(manual, _en);
    }
    if (_level == 'advanced') {
      final custom = _customMajorController.text.trim();
      return custom.isNotEmpty
          ? custom
          : TutorCatalog.majorLabel(_activeMajor, _en);
    }
    if (_activeCurriculumItem != null &&
        _activeCurriculumItem!.stage == 'secondary') {
      return '${_activeCurriculumItem!.subjectLabel} — ${_activeCurriculumItem!.gradeLabel}';
    }
    return TutorCatalog.subjectLabel(_activeSecondarySubject, _en);
  }

  String get _effectiveStageName => TutorCatalog.stageFullName(_level, _en);

  String get _effectiveTrackName {
    if (_level != 'intermediate') return '';
    return switch (_secondaryTrack) {
      'scientific' => _en ? 'Scientific Track' : 'المسار العلمي',
      'literary' => _en ? 'Literary Track' : 'المسار الأدبي',
      _ => _en ? 'All (Scientific & Literary)' : 'شامل (علمي وأدبي)',
    };
  }

  Color get _activeAccent {
    if (_level == 'beginner') return const Color(0xFFFDD663);
    if (_level == 'advanced') {
      if (_customMajorController.text.trim().isNotEmpty) {
        return GeminiPalette.blueAccent;
      }
      return _activeMajor.accent;
    }
    return _activeSecondarySubject.accent;
  }

  String get _activeHint {
    if (_level == 'beginner') {
      final label = _effectiveSubjectLabel;
      return _en
          ? 'Type a question or simple lesson in "$label"...'
          : 'اكتب سؤالاً أو درساً بسيطاً في مادة «$label»...';
    }
    if (_level == 'advanced') {
      final major = _effectiveSubjectLabel;
      return _en
          ? 'Type a university concept or problem in "$major"...'
          : 'اكتب المفهوم الجامعي أو المسألة في تخصص «$major»...';
    }
    return TutorCatalog.subjectHint(_activeSecondarySubject, _en);
  }

  List<String> get _activeQuickTopics {
    if (_level == 'beginner') {
      final cur = _activeCurriculumItem;
      if (cur != null && cur.topics.isNotEmpty) {
        return cur.topics;
      }
      final label = _effectiveSubjectLabel;
      if (_en) {
        return [
          'Simple overview of $label basics for primary school',
          'Easy practice exercises in $label',
        ];
      }
      if (label.contains('رياضيات')) {
        return const [
          'جدول الضرب بطريقة سهلة وممتعة',
          'جمع وطرح الكسور البسيطة بالرسم',
          'الفرق بين المحيط والمساحة للمربع والمستطيل',
        ];
      }
      if (label.contains('إنجليز') || label.contains('انجليز')) {
        return const [
          'تعلم أسماء الألوان والأيام بالإنجليزية مع النطق',
          'كيف أعرّف بنفسي بالإنجليزية في 3 جمل بسيطة',
        ];
      }
      if (label.contains('عربي') || label.contains('لغت')) {
        return const [
          'أقسام الكلام: الاسم والفعل والحرف بأمثلة سهلة',
          'الفرق بين التاء المربوطة والمفتوحة والهاء',
        ];
      }
      return [
        'شرح مبسّط لأساسيات مادة $label للصف الابتدائي',
        'تمارين مراجعة سهلة في مادة $label',
      ];
    }
    if (_level == 'advanced') {
      final custom = _customMajorController.text.trim();
      if (custom.isNotEmpty) {
        return _en
            ? [
                'Summary of $custom fundamentals for university beginners',
                'Key terms and concepts in $custom',
              ]
            : [
                'ملخص أساسيات تخصص $custom للمبتدئين في الجامعة',
                'أهم المصطلحات والمفاهيم في تخصص $custom',
              ];
      }
      return TutorCatalog.majorQuickTopics(_activeMajor, _en);
    }
    return TutorCatalog.subjectQuickTopics(_activeSecondarySubject, _en);
  }

  void _scrollToSection(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = key.currentContext;
      if (ctx != null && mounted) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
          alignment: 0.08,
        );
      }
    });
  }

  String _effectiveStudyTopic({bool allowAutoFill = false}) {
    final typed = _topicController.text.trim();
    if (typed.isNotEmpty) return typed;
    final fromLesson = '${_lesson?['title_ar'] ?? ''}'.trim();
    if (fromLesson.isNotEmpty) return fromLesson;
    if (allowAutoFill) {
      final fallback = _activeQuickTopics.isNotEmpty
          ? _activeQuickTopics.first
          : 'مراجعة شاملة في $_effectiveSubjectLabel';
      _topicController.text = fallback;
      _topicController.selection =
          TextSelection.collapsed(offset: fallback.length);
      return fallback;
    }
    return '';
  }

  Map<String, Object?> _studyPayloadContext(String topic) => {
        'subject': _effectiveBackendSubject,
        'subject_label': _effectiveSubjectLabel,
        'stage': _effectiveStageName,
        'track': _effectiveTrackName,
        'major': _level == 'advanced' ? _effectiveSubjectLabel : '',
        'topic': topic,
        'level': _level,
        'rag_doc_id': '${_activeRagDoc?['doc_id'] ?? ''}',
      };

  Future<void> _fetchLesson() async {
    final topic = _effectiveStudyTopic(allowAutoFill: _activeRagDoc != null);
    if (topic.isEmpty) {
      _toast('اكتب المسألة أو الدرس الذي تريد تعلّمه أولاً أو أرفق ملفاً للمراجعة.');
      return;
    }
    setState(() {
      _loading = true;
      _lesson = null;
      _lessonExtraExplanation = null;
      _gradeFeedback = null;
      _gradeCorrect = null;
      _showSolution = false;
      _answerController.clear();
    });
    _scrollToSection(_lessonKey);
    try {
      final res = await LocalApiClient.instance.request(
        'POST',
        '/tutor/lesson',
        body: {
          ..._studyPayloadContext(topic),
          'explain_style': _explainStyle,
        },
      );
      if (mounted) {
        setState(() => _lesson = res);
        _scrollToSection(_lessonKey);
      }
    } on LocalApiException catch (e) {
      _toast(e.message);
    } catch (e) {
      _toast('تعذر تحضير الدرس: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _checkPracticeAnswer() async {
    final lesson = _lesson;
    final student = _answerController.text.trim();
    if (lesson == null || student.isEmpty) return;
    setState(() => _checking = true);
    try {
      final res = await LocalApiClient.instance.request(
        'POST',
        '/tutor/check',
        body: {
          'question': lesson['practice_question'] ?? '',
          'correct_answer': lesson['correct_answer'] ?? '',
          'student_answer': student,
          'subject': _effectiveBackendSubject,
        },
      );
      if (mounted) {
        setState(() {
          _gradeCorrect = res['is_correct'] == true;
          _gradeFeedback = res['feedback_sd'] as String? ?? 'تم التحقق!';
        });
      }
    } on LocalApiException catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _speakEnglishPhrase(String english) async {
    final voice = findVoiceById('autumn');
    try {
      final bytes = await widget.voiceService.synthesize(
        text: english,
        voiceId: voice.id,
        language: 'en',
      );
      await _player.playWavBytes(bytes, playbackRate: 0.92);
    } catch (_) {
      await _player.speakFallback(
        text: english,
        voice: voice,
        playbackRate: 0.9,
      );
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String _currentLessonContext() {
    final lesson = _lesson;
    if (lesson == null) return '';
    final buffer = StringBuffer();
    final title = '${lesson['title_ar'] ?? ''}'.trim();
    final intro = '${lesson['intro_sd'] ?? ''}'.trim();
    if (title.isNotEmpty) buffer.writeln('الدرس: $title');
    if (intro.isNotEmpty) buffer.writeln(intro);
    final steps = (lesson['steps'] as List?)
            ?.whereType<Map<String, dynamic>>()
            .toList() ??
        const [];
    for (final s in steps) {
      buffer.writeln(
        '- ${s['heading'] ?? ''}: ${s['expression'] ?? ''} | ${s['explanation_sd'] ?? ''}',
      );
    }
    return buffer.toString().trim();
  }

  Future<void> _fetchQuiz() async {
    final topic = _effectiveStudyTopic(allowAutoFill: true);
    setState(() {
      _loadingQuiz = true;
      _quiz = null;
      _quizAnswers = <int, int>{};
      _quizEvaluation = null;
      _questionExtraExplanations = {};
      _loadingQuestionExplainIndex = null;
    });
    _scrollToSection(_quizKey);
    try {
      final ctx = _currentLessonContext();
      final res = widget.onGenerateQuiz != null
          ? await widget.onGenerateQuiz!(
              subject: _effectiveBackendSubject,
              topic: topic,
              level: _level,
              lessonContext: ctx,
            )
          : await LocalApiClient.instance.request(
              'POST',
              '/tutor/quiz',
              body: {
                ..._studyPayloadContext(topic),
                'lesson_context': ctx,
                'question_count': _quizQuestionCount,
              },
            );
      if (mounted) {
        setState(() => _quiz = res);
        _scrollToSection(_quizKey);
      }
    } on LocalApiException catch (e) {
      _toast(e.message);
    } catch (e) {
      _toast('تعذر إنشاء الاختبار التفاعلي: $e');
    } finally {
      if (mounted) setState(() => _loadingQuiz = false);
    }
  }

  Future<void> _evaluateQuiz() async {
    final quiz = _quiz;
    if (quiz == null || _evaluatingQuiz) return;
    final questions = (quiz['questions'] as List?)
            ?.whereType<Map<String, dynamic>>()
            .toList() ??
        const [];
    if (questions.isEmpty) return;

    setState(() => _evaluatingQuiz = true);
    final payloadQuestions = <Map<String, dynamic>>[
      for (int i = 0; i < questions.length; i++)
        {
          'id': questions[i]['id'] ?? (i + 1),
          'skill_tag': '${questions[i]['skill_tag'] ?? 'المفهوم الأساسي'}',
          'question_ar': '${questions[i]['question_ar'] ?? ''}',
          'options': (questions[i]['options'] as List?)
                  ?.map((e) => '$e')
                  .toList() ??
              const <String>[],
          'correct_index': questions[i]['correct_index'] ?? 0,
          'selected_index': _quizAnswers[i] ?? -1,
          'explanation_ar': '${questions[i]['explanation_ar'] ?? ''}',
        },
    ];
    final titleAr = '${quiz['title_ar'] ?? 'اختبار تفاعلي'}';
    try {
      final res = widget.onEvaluateQuiz != null
          ? await widget.onEvaluateQuiz!(
              titleAr: titleAr,
              subject: _effectiveBackendSubject,
              questions: payloadQuestions,
            )
          : await LocalApiClient.instance.request(
              'POST',
              '/tutor/quiz/evaluate',
              body: {
                'title_ar': titleAr,
                'subject': _effectiveBackendSubject,
                'questions': payloadQuestions,
              },
            );
      if (mounted) {
        setState(() => _quizEvaluation = res);
        _scrollToSection(_quizKey);
      }
    } on LocalApiException catch (e) {
      _toast(e.message);
    } catch (_) {
      if (mounted) {
        setState(() {
          _quizEvaluation =
              _evaluateQuizOfflineFallback(titleAr, payloadQuestions);
        });
      }
    } finally {
      if (mounted) setState(() => _evaluatingQuiz = false);
    }
  }

  Map<String, dynamic> _evaluateQuizOfflineFallback(
    String titleAr,
    List<Map<String, dynamic>> questions,
  ) {
    int correct = 0;
    final weakSkills = <String>{};
    final strongSkills = <String>{};
    final results = <Map<String, dynamic>>[];
    final stats = <String, List<int>>{};
    for (final q in questions) {
      final tag = '${q['skill_tag'] ?? 'المفهوم الأساسي'}';
      final bucket = stats.putIfAbsent(tag, () => [0, 0]);
      bucket[0] += 1;
      final sel = q['selected_index'] as int? ?? -1;
      final right = q['correct_index'] as int? ?? 0;
      final isRight = sel == right;
      if (isRight) {
        correct += 1;
        bucket[1] += 1;
      }
      results.add({
        'id': q['id'],
        'skill_tag': tag,
        'is_correct': isRight,
        'selected_index': sel,
        'correct_index': right,
        'explanation_ar': q['explanation_ar'] ?? '',
      });
    }
    stats.forEach((tag, counts) {
      if (counts[1] < counts[0]) {
        weakSkills.add(tag);
      } else {
        strongSkills.add(tag);
      }
    });
    final total = questions.length;
    final percent = total == 0 ? 0 : ((correct / total) * 100).round();
    return {
      'title_ar': titleAr,
      'total_questions': total,
      'correct_count': correct,
      'score_percent': percent,
      'performance_label': percent >= 85
          ? 'ممتاز واستيعاب متقن'
          : (percent >= 50 ? 'جيد' : 'يحتاج مراجعة'),
      'strong_skills': strongSkills.toList(),
      'weak_skills': weakSkills.toList(),
      'advice_ar': weakSkills.isEmpty
          ? 'أداء ممتاز! أتقنت جميع المهارات في هذا الاختبار.'
          : 'تحتاج المهارات التالية إلى مزيد من المراجعة: ${weakSkills.join('، ')}.',
      'results': results,
    };
  }

  Future<void> _fetchFlashcards() async {
    final topic = _effectiveStudyTopic(allowAutoFill: true);
    setState(() {
      _loadingFlashcards = true;
      _flashcardDeck = null;
      _flashcardIndex = 0;
      _flashcardFlipped = false;
      _masteredCards = <int>{};
      _reviewCards = <int>{};
      _cardExtraExplanations = {};
      _loadingCardExplain = false;
    });
    _scrollToSection(_flashcardsKey);
    try {
      final ctx = _currentLessonContext();
      final res = widget.onGenerateFlashcards != null
          ? await widget.onGenerateFlashcards!(
              subject: _effectiveBackendSubject,
              topic: topic,
              level: _level,
              lessonContext: ctx,
            )
          : await LocalApiClient.instance.request(
              'POST',
              '/tutor/flashcards',
              body: {
                ..._studyPayloadContext(topic),
                'lesson_context': ctx,
                'card_count': _flashcardCount,
              },
            );
      final cards = (res['cards'] as List?)
              ?.whereType<Map<String, dynamic>>()
              .toList() ??
          const <Map<String, dynamic>>[];
      if (cards.isEmpty) {
        _toast('لم تصل بطاقات كافية من الخادم — حاول مرة أخرى.');
        return;
      }
      if (mounted) {
        setState(() => _flashcardDeck = res);
        _scrollToSection(_flashcardsKey);
      }
    } on LocalApiException catch (e) {
      _toast(e.message);
    } catch (e) {
      _toast('تعذر إنشاء بطاقات الاستذكار: $e');
    } finally {
      if (mounted) setState(() => _loadingFlashcards = false);
    }
  }

  Future<void> _saveExportedPdf({
    required String title,
    required String subtitle,
    required String filename,
    required List<Map<String, String>> sections,
    required String bodyFallback,
    required String successMessage,
  }) async {
    if (_exportingPdf) return;
    setState(() => _exportingPdf = true);
    try {
      final exporter =
          widget.onExportPdf ?? LocalApiClient.instance.exportFormattedPdf;
      final bytes = await exporter(
        title: title,
        subtitle: subtitle,
        filename: filename,
        sections: sections,
        bodyFallback: bodyFallback,
      );
      if (bytes.isEmpty) {
        _toast('وصل ملف PDF فارغ من الخادم — حاول مرة أخرى.');
        return;
      }
      if (widget.onSavePdfFile != null) {
        await widget.onSavePdfFile!('$filename.pdf', bytes);
        if (mounted) _toast(successMessage);
      } else {
        final saved = await saveBinaryFile(
          fileName: '$filename.pdf',
          bytes: bytes,
          mimeType: 'application/pdf',
        );
        if (mounted) {
          _toast(
            saved
                ? successMessage
                : 'تم إلغاء حفظ ملف PDF أو تعذر التنزيل من المتصفح.',
          );
        }
      }
    } on LocalApiException catch (e) {
      _toast(e.message);
    } catch (e) {
      _toast('تعذر تصدير ملف PDF الآن: $e');
    } finally {
      if (mounted) setState(() => _exportingPdf = false);
    }
  }

  Future<void> _exportQuizPdf() async {
    final quiz = _quiz;
    if (quiz == null) return;
    final questions = (quiz['questions'] as List?)
            ?.whereType<Map<String, dynamic>>()
            .toList() ??
        const [];
    final eval = _quizEvaluation;
    final sections = <Map<String, String>>[
      if (eval != null)
        {
          'heading':
              'تقرير النتيجة ونقاط الضعف (${eval['correct_count'] ?? 0} / ${eval['total_questions'] ?? questions.length} — ${eval['score_percent'] ?? 0}%)',
          'expression': '',
          'body': '${eval['performance_label'] ?? ''}\n${eval['advice_ar'] ?? ''}',
        },
      for (int i = 0; i < questions.length; i++)
        () {
          final q = questions[i];
          final opts = (q['options'] as List?)?.map((e) => '$e').toList() ??
              const <String>[];
          final cIdx = q['correct_index'] as int? ?? 0;
          final sIdx = _quizAnswers[i];
          final correctText =
              (cIdx >= 0 && cIdx < opts.length) ? opts[cIdx] : '';
          final chosenText = (sIdx != null && sIdx >= 0 && sIdx < opts.length)
              ? opts[sIdx]
              : 'لم تُحدَّد إجابة';
          return {
            'heading':
                'السؤال ${i + 1} (${q['skill_tag'] ?? ''}): ${q['question_ar'] ?? ''}',
            'expression': '${q['expression'] ?? ''}'.trim(),
            'body': [
              'الخيارات: ${opts.join(' | ')}',
              if (sIdx != null) 'إجابتك: $chosenText',
              'الإجابة الصحيحة: $correctText',
              if ('${q['explanation_ar'] ?? ''}'.trim().isNotEmpty)
                'الشرح: ${q['explanation_ar']}',
            ].join('\n'),
          };
        }(),
    ];
    await _saveExportedPdf(
      title: '${quiz['title_ar'] ?? 'اختبار توبي التفاعلي'}',
      subtitle:
          '$_effectiveStageName • $_effectiveSubjectLabel (تطبيق توبي الرسمي • TOBI AI)',
      filename: 'tobi_tutor_quiz',
      sections: sections,
      bodyFallback: '${quiz['title_ar'] ?? ''}',
      successMessage: 'تم تنزيل الاختبار والإجابات وتقرير المهارات بصيغة PDF.',
    );
  }

  Future<void> _exportFlashcardsPdf() async {
    final deck = _flashcardDeck;
    if (deck == null) return;
    final cards = (deck['cards'] as List?)
            ?.whereType<Map<String, dynamic>>()
            .toList() ??
        const [];
    final sections = <Map<String, String>>[
      for (int i = 0; i < cards.length; i++)
        {
          'heading': 'البطاقة ${i + 1}: ${cards[i]['front_ar'] ?? ''}',
          'expression': '${cards[i]['expression'] ?? ''}'.trim(),
          'body': [
            'الإجابة: ${cards[i]['back_ar'] ?? ''}',
            if ('${cards[i]['tip_ar'] ?? ''}'.trim().isNotEmpty)
              'تلميح الحفظ: ${cards[i]['tip_ar']}',
          ].join('\n'),
        },
    ];
    await _saveExportedPdf(
      title: '${deck['title_ar'] ?? 'بطاقات الاستذكار'}',
      subtitle:
          '$_effectiveStageName • $_effectiveSubjectLabel (تطبيق توبي الرسمي • TOBI AI)',
      filename: 'tobi_tutor_flashcards',
      sections: sections,
      bodyFallback: '${deck['title_ar'] ?? ''}',
      successMessage: 'تم تنزيل بطاقات الاستذكار بصيغة PDF بنجاح.',
    );
  }

  Future<void> _exportLessonPdf() async {
    final lesson = _lesson;
    if (lesson == null) return;
    final title = '${lesson['title_ar'] ?? 'شرح الأستاذ الخصوصي'}'.trim();
    final intro = '${lesson['intro_sd'] ?? ''}'.trim();
    final steps = (lesson['steps'] as List?)
            ?.whereType<Map<String, dynamic>>()
            .toList() ??
        const [];
    final phrases = (lesson['english_phrases'] as List?)
            ?.whereType<Map<String, dynamic>>()
            .toList() ??
        const [];
    final sections = <Map<String, String>>[
      if (intro.isNotEmpty)
        {'heading': 'مقدمة الدرس', 'expression': '', 'body': intro},
      for (final step in steps)
        {
          'heading':
              'الخطوة ${step['step_number'] ?? ''}: ${step['heading'] ?? ''}',
          'expression': '${step['expression'] ?? ''}'.trim(),
          'body': '${step['explanation_sd'] ?? ''}'.trim(),
        },
      if (phrases.isNotEmpty)
        {
          'heading': 'المصطلحات والنطق بالإنجليزية',
          'expression': '',
          'body': phrases
              .map((p) =>
                  '• ${p['english'] ?? ''} — ${p['arabic_meaning'] ?? ''} (${p['pronunciation_hint'] ?? ''})')
              .join('\n'),
        },
      if ('${lesson['practice_question'] ?? ''}'.trim().isNotEmpty)
        {
          'heading': 'تمرين تطبيقي للمراجعة',
          'expression': '',
          'body':
              'السؤال: ${lesson['practice_question']}\nالحل النموذجي: ${lesson['correct_answer'] ?? ''}',
        },
    ];
    await _saveExportedPdf(
      title: title.isEmpty ? 'درس توبي الخصوصي' : title,
      subtitle:
          '$_effectiveStageName • $_effectiveSubjectLabel (تطبيق توبي الرسمي • TOBI AI)',
      filename: 'tobi_tutor_lesson',
      sections: sections,
      bodyFallback: intro,
      successMessage: 'تم تنزيل الدرس وخطوات الحل كملف PDF منسّق بنجاح.',
    );
  }

  Widget _buildHeader() {
    final accent = _activeAccent;
    final en = AppPreferencesController.instance.isEnglish;
    return Row(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: LinearGradient(
              colors: [
                accent.withValues(alpha: 0.24),
                accent.withValues(alpha: 0.08),
              ],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            border: Border.all(color: accent.withValues(alpha: 0.35)),
          ),
          child: Icon(Icons.auto_stories_rounded, color: accent, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                en ? 'Private Tutor' : 'الأستاذ الخصوصي',
                style: const TextStyle(
                  color: GeminiPalette.textPrimary,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '$_effectiveStageName • $_effectiveSubjectLabel',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: accent.withValues(alpha: 0.9),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStageSegmentedBar() {
    final accent = _activeAccent;
    final en = AppPreferencesController.instance.isEnglish;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: GeminiPalette.canvas,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: GeminiPalette.hairline.withValues(alpha: 0.72),
        ),
      ),
      child: Row(
        children: [
          for (final stage in TutorCatalog.stageLevels)
            Expanded(
              child: _SegmentPillButton(
                label: TutorCatalog.stageLabel(stage.$1, en),
                icon: stage.$3,
                selected: _level == stage.$1,
                accent: accent,
                onTap: () => setState(() {
                  _level = stage.$1;
                  _view = _TutorView.catalog;
                }),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPrimaryManualSubjectInput() {
    final accent = _activeAccent;
    final en = _en;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.edit_rounded, size: 16, color: accent),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                en
                    ? 'Enter school subject manually (Primary):'
                    : 'أدخل المادة الدراسية يدوياً (ابتدائي):',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: GeminiPalette.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _primarySubjectController,
          style: const TextStyle(
            color: GeminiPalette.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            hintText: en
                ? 'e.g. Arabic, Islamic Studies, Social Studies, Math...'
                : 'مثلاً: لغتي، تربية إسلامية، اجتماعيات، رياضيات...',
            hintStyle: const TextStyle(
              color: GeminiPalette.textMuted,
              fontSize: 13,
            ),
            prefixIcon: Icon(Icons.menu_book_rounded, color: accent, size: 19),
            suffixIcon: _primarySubjectController.text.isNotEmpty
                ? IconButton(
                    tooltip: en ? 'Clear subject name' : 'مسح اسم المادة',
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: GeminiPalette.textMuted,
                    ),
                    onPressed: () => _primarySubjectController.clear(),
                  )
                : null,
            filled: true,
            fillColor: GeminiPalette.canvas,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: GeminiPalette.hairline.withValues(alpha: 0.75),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: GeminiPalette.hairline.withValues(alpha: 0.75),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: accent, width: 1.3),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final s in TutorCatalog.primarySubjectSuggestions)
              _MiniSelectPill(
                label: TutorCatalog.primarySuggestionLabel(s, en),
                selected: _primarySubjectController.text.trim() == s,
                accent: accent,
                onTap: () => setState(() {
                  _primarySubjectController.text = s;
                  _primarySubjectController.selection =
                      TextSelection.collapsed(offset: s.length);
                }),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildRagPanel() {
    final en = _en;
    final accent = _activeAccent;
    final active = _activeRagDoc;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: active != null ? 0.09 : 0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accent.withValues(alpha: active != null ? 0.45 : 0.22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.auto_stories_rounded, size: 16, color: accent),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      active != null
                          ? (en
                              ? 'Active Study File (RAG): ${active['filename']}'
                              : 'ملف المراجعة النشط (RAG): ${active['filename']}')
                          : (en
                              ? 'Ask or quiz from your file (RAG • PDF & any format up to 100 MB)'
                              : 'اسأل أو امتحن من ملفك (RAG • PDF وأي صيغة حتى 100 ميجابايت)'),
                      style: TextStyle(
                        color: active != null
                            ? accent
                            : GeminiPalette.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              FilledButton.tonalIcon(
                onPressed: _uploadingRag ? null : _pickAndUploadRagDocument,
                style: FilledButton.styleFrom(
                  backgroundColor: accent.withValues(alpha: 0.16),
                  foregroundColor: accent,
                  side: BorderSide(color: accent.withValues(alpha: 0.45)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  minimumSize: const Size(0, 34),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                icon: _uploadingRag
                    ? SizedBox.square(
                        dimension: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: accent,
                        ),
                      )
                    : const Icon(Icons.upload_file_rounded, size: 16),
                label: Text(
                  _uploadingRag
                      ? (en ? 'Indexing...' : 'جارٍ الفهرسة...')
                      : (en ? 'Attach Study File' : 'إرفاق ملف للمراجعة'),
                  style: const TextStyle(
                    fontSize: 11.8,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (_uploadingRag && _ragUploadProgress > 0) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: _ragUploadProgress,
                minHeight: 7,
                backgroundColor: GeminiPalette.canvas,
                color: accent,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _ragUploadLabel,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _ragUploadCancelled = true),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFF43F5E),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Text(en ? 'Cancel' : 'إلغاء'),
                ),
              ],
            ),
          ],
          if (active != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: GeminiPalette.canvas,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: accent.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    en
                        ? '${'${active['format'] ?? 'FILE'}'.toUpperCase()} • ${active['chunk_count'] ?? 0} indexed chunks'
                        : '${'${active['format'] ?? 'FILE'}'.toUpperCase()} • ${active['chunk_count'] ?? 0} مقطع مفهرس',
                    style: TextStyle(
                      color: accent,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => setState(() => _activeRagDoc = null),
                  style: TextButton.styleFrom(
                    foregroundColor: GeminiPalette.textMuted,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.close_rounded, size: 15),
                  label: Text(
                    en ? 'Clear' : 'إزالة التحديد',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ] else if (_ragDocuments.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final doc in _ragDocuments.take(5))
                  InputChip(
                    label: Text(
                      '${doc['filename'] ?? 'ملف'}',
                      style: const TextStyle(
                        fontSize: 11.2,
                        color: GeminiPalette.textSecondary,
                      ),
                    ),
                    avatar: Icon(
                      Icons.description_rounded,
                      size: 14,
                      color: accent,
                    ),
                    backgroundColor: GeminiPalette.canvas,
                    side: BorderSide(
                      color: GeminiPalette.hairline.withValues(alpha: 0.7),
                    ),
                    onPressed: () => setState(() => _activeRagDoc = doc),
                    onDeleted: () => _deleteRagDoc(doc),
                    deleteIconColor: GeminiPalette.textMuted,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildExplainStylesBar() {
    final en = _en;
    final accent = _activeAccent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.tune_rounded, size: 14.5, color: accent),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                en ? 'Explanation Style:' : 'أسلوب الشرح:',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: GeminiPalette.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final style in TutorCatalog.explainStyles)
              _MiniSelectPill(
                label: TutorCatalog.explainStyleLabel(style.$1, en),
                icon: style.$4,
                selected: _explainStyle == style.$1,
                accent: accent,
                onTap: () => setState(() => _explainStyle = style.$1),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildStudyCountsBar() {
    final en = _en;
    final accent = _activeAccent;
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Wrap(
          spacing: 5,
          runSpacing: 5,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              en ? 'Quiz Questions:' : 'أسئلة الاختبار:',
              style: const TextStyle(
                color: GeminiPalette.textMuted,
                fontSize: 11.8,
                fontWeight: FontWeight.w600,
              ),
            ),
            for (final count in TutorCatalog.quizCounts)
              _CountChip(
                label: '$count',
                selected: _quizQuestionCount == count,
                accent: accent,
                onTap: () => setState(() => _quizQuestionCount = count),
              ),
          ],
        ),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              en ? 'Flashcards:' : 'بطاقات الاستذكار:',
              style: const TextStyle(
                color: GeminiPalette.textMuted,
                fontSize: 11.8,
                fontWeight: FontWeight.w600,
              ),
            ),
            for (final count in TutorCatalog.flashcardCounts)
              _CountChip(
                label: '$count',
                selected: _flashcardCount == count,
                accent: accent,
                onTap: () => setState(() => _flashcardCount = count),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildComposerCard() {
    final accent = _activeAccent;
    final hasText = _topicController.text.isNotEmpty;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        color: GeminiPalette.canvas,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _topicFocused
              ? accent.withValues(alpha: 0.85)
              : GeminiPalette.hairline.withValues(alpha: 0.85),
          width: _topicFocused ? 1.4 : 1.0,
        ),
        boxShadow: _topicFocused
            ? [
                BoxShadow(
                  color: accent.withValues(alpha: 0.14),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Stack(
        children: [
          TextField(
            controller: _topicController,
            focusNode: _topicFocusNode,
            style: const TextStyle(
              color: GeminiPalette.textPrimary,
              fontSize: 14.5,
              height: 1.5,
            ),
            minLines: 2,
            maxLines: 4,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) {
              if (!_loading) _fetchLesson();
            },
            decoration: InputDecoration(
              hintText: _activeHint,
              hintStyle: const TextStyle(
                color: GeminiPalette.textMuted,
                fontSize: 13.5,
              ),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              contentPadding: EdgeInsetsDirectional.fromSTEB(
                16,
                14,
                hasText ? 44 : 16,
                14,
              ),
            ),
          ),
          if (hasText)
            PositionedDirectional(
              top: 6,
              end: 6,
              child: IconButton(
                tooltip: _en ? 'Clear text' : 'مسح النص',
                onPressed: () {
                  _topicController.clear();
                  _topicFocusNode.requestFocus();
                },
                icon: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: GeminiPalette.textMuted,
                ),
                style: IconButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  backgroundColor:
                      GeminiPalette.surfaceHigh.withValues(alpha: 0.9),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildActionBar() {
    final accent = _activeAccent;
    final en = AppPreferencesController.instance.isEnglish;
    final darkInk =
        accent.computeLuminance() > 0.45 ? const Color(0xFF0A192F) : Colors.white;
    final activeStyle = TutorCatalog.explainStyles.firstWhere(
      (s) => s.$1 == _explainStyle,
      orElse: () => TutorCatalog.explainStyles.first,
    );
    Widget buttonLabel(String text, {double fontSize = 13, bool bold = false}) =>
        Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
            fontSize: fontSize,
          ),
        );

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 560;
        final hPad = wide ? 14.0 : 10.0;
        final secondaryFont = wide ? 13.0 : 12.2;

        final explainBtn = FilledButton.icon(
          onPressed: _loading ? null : _fetchLesson,
          style: FilledButton.styleFrom(
            backgroundColor: accent,
            foregroundColor: darkInk,
            minimumSize: const Size(0, 46),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          icon: _loading
              ? SizedBox.square(
                  dimension: 17,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: darkInk,
                  ),
                )
              : const Icon(Icons.auto_awesome_rounded, size: 18),
          label: buttonLabel(
            _loading
                ? (en ? 'Preparing lesson...' : 'جارٍ تحضير الشرح...')
                : TutorCatalog.explainStyleActionLabel(activeStyle.$1, en),
            fontSize: 13.5,
            bold: true,
          ),
        );

        final quizBtn = FilledButton.tonalIcon(
          onPressed: _loadingQuiz ? null : _fetchQuiz,
          style: FilledButton.styleFrom(
            backgroundColor: accent.withValues(alpha: 0.2),
            foregroundColor: accent,
            side: BorderSide(color: accent.withValues(alpha: 0.55)),
            minimumSize: const Size(0, 44),
            padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 10),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          icon: _loadingQuiz
              ? SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: accent,
                  ),
                )
              : const Icon(Icons.quiz_rounded, size: 17),
          label: buttonLabel(
            _loadingQuiz
                ? (en ? 'Creating quiz...' : 'جارٍ الإعداد...')
                : (en ? 'Quiz Me Now' : 'اختبرني الآن'),
            fontSize: secondaryFont,
          ),
        );

        final cardsBtn = OutlinedButton.icon(
          onPressed: _loadingFlashcards ? null : _fetchFlashcards,
          style: OutlinedButton.styleFrom(
            backgroundColor: accent.withValues(alpha: 0.09),
            foregroundColor: accent,
            side: BorderSide(color: accent.withValues(alpha: 0.45)),
            minimumSize: const Size(0, 44),
            padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 10),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          icon: _loadingFlashcards
              ? SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: accent,
                  ),
                )
              : const Icon(Icons.style_rounded, size: 17),
          label: buttonLabel(
            _loadingFlashcards
                ? (en ? 'Preparing...' : 'جارٍ التحضير...')
                : (en ? 'Flashcards' : 'بطاقات الاستذكار'),
            fontSize: secondaryFont,
          ),
        );

        if (wide) {
          return Row(
            children: [
              Expanded(flex: 5, child: explainBtn),
              const SizedBox(width: 10),
              Expanded(flex: 4, child: quizBtn),
              const SizedBox(width: 10),
              Expanded(flex: 4, child: cardsBtn),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            explainBtn,
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: quizBtn),
                const SizedBox(width: 8),
                Expanded(child: cardsBtn),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildQuickTopics() {
    final topics = _activeQuickTopics;
    if (topics.isEmpty) return const SizedBox.shrink();
    final en = _en;
    final accent = _activeAccent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.lightbulb_outline_rounded,
              size: 15,
              color: GeminiPalette.textMuted,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                en
                    ? 'Quick examples — tap to try'
                    : 'أمثلة سريعة — اضغط للتجربة',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: GeminiPalette.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final q in topics)
              Material(
                color: GeminiPalette.surfaceHigh.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    setState(() => _topicController.text = q);
                    _topicController.selection =
                        TextSelection.collapsed(offset: q.length);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: GeminiPalette.hairline.withValues(alpha: 0.65),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.north_west_rounded,
                          size: 13.5,
                          color: accent.withValues(alpha: 0.9),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            q,
                            style: const TextStyle(
                              fontSize: 12,
                              color: GeminiPalette.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildResultJumpBar() {
    final hasAny = _lesson != null || _quiz != null || _flashcardDeck != null;
    if (!hasAny) return const SizedBox.shrink();
    final en = _en;
    final accent = _activeAccent;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (_lesson != null)
          _MiniSelectPill(
            label: en ? 'Explained Lesson' : 'الدرس المشروح',
            icon: Icons.menu_book_rounded,
            selected: true,
            accent: accent,
            onTap: () => _scrollToSection(_lessonKey),
          ),
        if (_quiz != null)
          _MiniSelectPill(
            label: en ? 'Interactive Quiz' : 'الاختبار التفاعلي',
            icon: Icons.quiz_rounded,
            selected: true,
            accent: accent,
            onTap: () => _scrollToSection(_quizKey),
          ),
        if (_flashcardDeck != null)
          _MiniSelectPill(
            label: en ? 'Flashcards' : 'بطاقات الاستذكار',
            icon: Icons.style_rounded,
            selected: true,
            accent: accent,
            onTap: () => _scrollToSection(_flashcardsKey),
          ),
      ],
    );
  }

  Widget _buildLoadingCard(String title, String subtitle) {
    final accent = _activeAccent;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: GeminiPalette.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2.4, color: accent),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: accent,
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: GeminiPalette.textMuted,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppPreferencesController.instance,
      builder: (context, _) {
        final en = AppPreferencesController.instance.isEnglish;
        final lesson = _lesson;
        final steps = (lesson?['steps'] as List?)
                ?.whereType<Map<String, dynamic>>()
                .toList() ??
            const [];
        final phrases = (lesson?['english_phrases'] as List?)
                ?.whereType<Map<String, dynamic>>()
                .toList() ??
            const [];
        final accent = _activeAccent;

        final content = _buildTutorContent(context, en, lesson, steps, phrases, accent);
        if (widget.embedded) return content;
        return Directionality(
          textDirection: en ? TextDirection.ltr : TextDirection.rtl,
          child: Scaffold(
            backgroundColor: GeminiPalette.canvas,
            appBar: AppBar(
              backgroundColor: GeminiPalette.canvas,
              surfaceTintColor: Colors.transparent,
              title: Text(en ? 'Private Tutor' : 'الأستاذ الخصوصي (رياضيات وإنجليزي)'),
            ),
            body: content,
          ),
        );
      },
    );
  }

  Widget _buildTutorContent(
    BuildContext context,
    bool en,
    Map<String, dynamic>? lesson,
    List<Map<String, dynamic>> steps,
    List<Map<String, dynamic>> phrases,
    Color accent,
  ) {
    return SafeArea(
      top: !widget.embedded,
      bottom: !widget.embedded,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: switch (_view) {
              _TutorView.workspace => _buildTutorWorkspaceView(
                  context, en, lesson, steps, phrases, accent),
              _TutorView.collegeMajors => _buildCollegeMajorsView(en, accent),
              _TutorView.secondaryCurriculum =>
                _buildSecondaryCurriculumView(en, accent),
              _TutorView.primaryGradeSubjects =>
                _buildPrimaryGradeSubjectsView(en, accent),
              _TutorView.primarySubjectResources =>
                _buildPrimarySubjectResourcesView(en, accent),
              _TutorView.catalog => _buildTutorCatalogHub(context, en, accent),
            },
          ),
        ),
      ),
    );
  }

  Widget _buildTutorCatalogHub(
    BuildContext context,
    bool en,
    Color accent,
  ) {
    final faculties = TutorCatalog.universityFaculties
        .where((f) => f.id != 'all')
        .toList(growable: false);
    final subjects = TutorCatalog.secondarySubjectsForTrack(_secondaryTrack);

    return ListView(
      key: const ValueKey('tutor_catalog_hub'),
      padding: EdgeInsets.fromLTRB(
        18,
        widget.embedded ? 16 : 14,
        18,
        widget.embedded ? 104 : 28,
      ),
      children: [
        if (widget.embedded) ...[
          _buildHeader(),
          const SizedBox(height: 14),
        ],
        _buildStageSegmentedBar(),
        const SizedBox(height: 14),
        if (_level == 'advanced') ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              en ? 'Choose Your College / Field' : 'اختر الكلية أو المجال الدراسي',
              style: const TextStyle(
                color: GeminiPalette.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          for (final fac in faculties) ...[
            _TutorNavTile(
              icon: fac.icon,
              accent: fac.accent,
              title: TutorCatalog.facultyLabel(fac, en),
              subtitle: en
                  ? '${TutorCatalog.filterUniversityMajors(facultyId: fac.id, query: '', english: en).length} majors'
                  : '${TutorCatalog.filterUniversityMajors(facultyId: fac.id, query: '', english: en).length} تخصصات — اضغط للفتح',
              onTap: () => setState(() {
                _selectedFacultyId = fac.id;
                _majorSearchController.clear();
                _view = _TutorView.collegeMajors;
              }),
            ),
            const SizedBox(height: 8),
          ],
          _TutorNavTile(
            icon: Icons.apps_rounded,
            accent: accent,
            title: en ? 'Search All University Majors' : 'تصفح أو ابحث في جميع التخصصات',
            subtitle: en
                ? '${TutorCatalog.universityMajors.length} majors catalog'
                : '${TutorCatalog.universityMajors.length} تخصصاً جامعياً',
            onTap: () => setState(() {
              _selectedFacultyId = 'all';
              _majorSearchController.clear();
              _view = _TutorView.collegeMajors;
            }),
          ),
        ] else if (_level == 'intermediate') ...[
          if ((_sudanCurriculum?.secondaryGrades ?? const []).isNotEmpty) ...[
            _TutorNavTile(
              icon: Icons.auto_stories_rounded,
              accent: const Color(0xFFA78BFA),
              title: en
                  ? 'Sudanese Curriculum — Secondary'
                  : 'المنهج السوداني — المرحلة الثانوية',
              subtitle: en
                  ? '${_sudanCurriculum!.secondaryGrades.length} sections • ${_sudanCurriculum!.secondaryTotalItems} books, exams & Certificate'
                  : '${_sudanCurriculum!.secondaryGrades.length} صفوف • ${_sudanCurriculum!.secondaryTotalItems} كتاباً وامتحاناً (${_sudanCurriculum!.secondaryIndexedRagCount} جاهز للمذاكرة)',
              onTap: () => setState(() {
                _selectedCurriculumStage = 'secondary';
                _view = _TutorView.secondaryCurriculum;
              }),
            ),
            const SizedBox(height: 10),
          ],
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final tr in TutorCatalog.secondaryTracks) ...[
                  _MiniSelectPill(
                    label: TutorCatalog.trackLabel(tr.$1, en),
                    icon: tr.$3,
                    selected: _secondaryTrack == tr.$1,
                    accent: accent,
                    onTap: () => setState(() => _secondaryTrack = tr.$1),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (final sub in subjects) ...[
            _TutorNavTile(
              icon: sub.icon,
              accent: sub.accent,
              title: TutorCatalog.subjectLabel(sub, en),
              subtitle: en ? 'Tap to study & quiz' : 'اضغط لفتح الشرح والاختبار',
              onTap: () => setState(() {
                _activeCurriculumItem = null;
                _secondarySubjectId = sub.id;
                _view = _TutorView.workspace;
              }),
            ),
            const SizedBox(height: 8),
          ],
        ] else ...[
          ..._buildSudanPrimaryCatalogItems(en, accent),
        ],
        const SizedBox(height: 12),
        Divider(height: 1, color: GeminiPalette.hairline.withValues(alpha: 0.45)),
        const SizedBox(height: 12),
        _TutorNavTile(
          icon: Icons.upload_file_rounded,
          accent: const Color(0xFF38BDF8),
          title: en ? 'Study From Your File (PDF • RAG)' : 'المذاكرة من ملفك (PDF • RAG)',
          subtitle: _activeRagDoc != null
              ? '${_activeRagDoc!['filename']}'
              : (en ? 'Upload PDF or notes up to 100 MB' : 'ارفع ملفاً للأسئلة والاختبار عليه'),
          onTap: () => setState(() => _view = _TutorView.workspace),
        ),
        const SizedBox(height: 8),
        _TutorNavTile(
          icon: Icons.auto_awesome_mosaic_rounded,
          accent: const Color(0xFFA78BFA),
          title: en ? 'Advanced Study Tools (7)' : 'أدوات الدراسة المتقدمة (7 أدوات)',
          subtitle: en ? 'Mind Map, Slides, Feynman, Pomodoro...' : 'خريطة ذهنية، عروض، فاينمان، بومودورو...',
          onTap: () => _openProToolsSheet(context, en, accent),
        ),
        const SizedBox(height: 8),
        _TutorNavTile(
          icon: Icons.emoji_events_rounded,
          accent: const Color(0xFFF59E0B),
          title: en ? 'Progress & Mistake Vault' : 'تقدمك وبنك الأخطاء',
          subtitle: _studyStats != null
              ? (en
                  ? '${_studyStats!.xp} XP • ${_studyStats!.streakDays}d streak'
                  : '${_studyStats!.xp} XP • سلسلة ${_studyStats!.streakDays} يوم')
              : (en ? 'Review saved mistakes & XP' : 'مراجعة الأخطاء ونقاط الخبرة'),
          onTap: () async {
            await showMistakeVaultSheet(context);
            _refreshStudyStats();
          },
        ),
      ],
    );
  }

  List<Widget> _buildStageCurriculumCatalogSection({
    required bool en,
    required Color accent,
    required String stage,
    required String bannerTitle,
    required String searchHint,
    required String gridTitle,
    required TextEditingController searchController,
    required List<CurriculumGradeGroup> grades,
    required int totalItems,
    required int indexedRagCount,
  }) {
    final query = searchController.text.trim();
    final cur = _sudanCurriculum;
    final searchResults = cur != null && query.isNotEmpty
        ? cur.searchStage(stage, query)
        : const <CurriculumResourceItem>[];
    final isSec = stage == 'secondary';
    final bannerColor =
        isSec ? const Color(0xFFA78BFA) : const Color(0xFF38BDF8);

    return [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              bannerColor.withValues(alpha: 0.16),
              accent.withValues(alpha: 0.08),
            ],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: bannerColor.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: bannerColor.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(
                isSec ? Icons.menu_book_rounded : Icons.school_rounded,
                color: bannerColor,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bannerTitle,
                    style: const TextStyle(
                      color: GeminiPalette.textPrimary,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    grades.isNotEmpty && totalItems > 0
                        ? (en
                            ? '${grades.length} sections • $totalItems books, exams & summaries'
                            : '${grades.length} صفوف • $totalItems كتاباً وامتحاناً وملخصاً ($indexedRagCount جاهز للمذاكرة الذكية)')
                        : (en
                            ? 'Loading Sudanese curriculum library...'
                            : 'جارٍ تحميل مكتبة المنهج السوداني...'),
                    style: const TextStyle(
                      color: GeminiPalette.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: searchController,
        style: const TextStyle(color: GeminiPalette.textPrimary, fontSize: 13.5),
        decoration: InputDecoration(
          hintText: searchHint,
          prefixIcon: const Icon(Icons.search_rounded, size: 19),
          suffixIcon: query.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () => searchController.clear(),
                )
              : null,
          filled: true,
          fillColor: GeminiPalette.surface,
        ),
      ),
      const SizedBox(height: 12),
      if (query.isNotEmpty) ...[
        if (searchResults.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              en
                  ? 'No matching books or exams found.'
                  : 'لا توجد نتائج مطابقة لهذا البحث.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: GeminiPalette.textSecondary),
            ),
          )
        else
          for (final item in searchResults.take(25)) ...[
            _buildCurriculumResourceCard(item, en),
            const SizedBox(height: 8),
          ],
      ] else if (grades.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            gridTitle,
            style: const TextStyle(
              color: GeminiPalette.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        for (var i = 0; i < grades.length; i += 2) ...[
          Row(
            children: [
              Expanded(
                child: _buildPrimaryGradeCard(grades[i], en, stage: stage),
              ),
              const SizedBox(width: 8),
              if (i + 1 < grades.length)
                Expanded(
                  child:
                      _buildPrimaryGradeCard(grades[i + 1], en, stage: stage),
                )
              else
                const Spacer(),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ] else if (!isSec) ...[
        for (final s in TutorCatalog.primarySubjectSuggestions) ...[
          _TutorNavTile(
            icon: Icons.menu_book_rounded,
            accent: accent,
            title: TutorCatalog.primarySuggestionLabel(s, en),
            subtitle:
                en ? 'Primary study session' : 'اضغط لبدء المذاكرة والتمارين',
            onTap: () => setState(() {
              _useManualPrimary = false;
              _activeCurriculumItem = null;
              _primarySubjectController.text = s;
              _view = _TutorView.workspace;
            }),
          ),
          const SizedBox(height: 8),
        ],
      ],
    ];
  }

  List<Widget> _buildSudanSecondaryCatalogItems(bool en, Color accent) {
    final cur = _sudanCurriculum;
    final secGrades = cur?.secondaryGrades ?? const <CurriculumGradeGroup>[];
    if (secGrades.isEmpty) {
      return const [];
    }
    return _buildStageCurriculumCatalogSection(
      en: en,
      accent: accent,
      stage: 'secondary',
      bannerTitle: en
          ? 'Sudanese Curriculum — Secondary'
          : 'المنهج السوداني — المرحلة الثانوية',
      searchHint: en
          ? 'Search secondary books, exams, or Sudanese Certificate...'
          : 'ابحث في كتب وامتحانات الثانوي والشهادة السودانية...',
      gridTitle: en
          ? 'Choose Secondary Class / Certificate'
          : 'اختر الصف الثانوي أو الشهادة السودانية',
      searchController: _secondarySearchController,
      grades: secGrades,
      totalItems: cur?.secondaryTotalItems ?? 0,
      indexedRagCount: cur?.secondaryIndexedRagCount ?? 0,
    );
  }

  List<Widget> _buildSudanPrimaryCatalogItems(bool en, Color accent) {
    final cur = _sudanCurriculum;
    return [
      ..._buildStageCurriculumCatalogSection(
        en: en,
        accent: accent,
        stage: 'primary',
        bannerTitle: en
            ? 'Sudanese Curriculum — Primary & Basic'
            : 'المنهج السوداني — المرحلة الابتدائية والأساس',
        searchHint: en
            ? 'Search basic/primary books, middle grades, or exams...'
            : 'ابحث في كتب وامتحانات الابتدائي والمتوسط (الأساس)...',
        gridTitle: en
            ? 'Choose Primary / Basic Grade'
            : 'اختر الصف (ابتدائي / أساس)',
        searchController: _primarySearchController,
        grades: cur?.grades ?? const <CurriculumGradeGroup>[],
        totalItems: cur?.totalItems ?? 0,
        indexedRagCount: cur?.indexedRagCount ?? 0,
      ),
      const SizedBox(height: 4),
      _TutorNavTile(
        icon: Icons.edit_rounded,
        accent: const Color(0xFF38BDF8),
        title: en ? 'Other Subject (Type Manually)' : 'مادة أخرى (إدخال يدوي)',
        subtitle: en ? 'Write any subject name inside' : 'أدخل اسم المادة بالداخل',
        onTap: () => setState(() {
          _useManualPrimary = true;
          _activeCurriculumItem = null;
          _primarySubjectController.clear();
          _view = _TutorView.workspace;
        }),
      ),
    ];
  }

  Color _gradeAccent(int grade) => switch (grade) {
        1 => const Color(0xFF38BDF8),
        2 => const Color(0xFF34D399),
        3 => const Color(0xFFFBBF24),
        4 => const Color(0xFFFB923C),
        5 => const Color(0xFFA78BFA),
        6 => const Color(0xFFF472B6),
        7 => const Color(0xFF22D3EE),
        8 => const Color(0xFF4ADE80),
        9 => const Color(0xFF818CF8),
        10 => const Color(0xFF38BDF8),
        11 => const Color(0xFFA78BFA),
        12 => const Color(0xFF34D399),
        13 => const Color(0xFFF59E0B),
        _ => const Color(0xFFF43F5E),
      };

  Widget _buildPrimaryGradeCard(
    CurriculumGradeGroup g,
    bool en, {
    String stage = 'primary',
  }) {
    final color = _gradeAccent(g.grade);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => setState(() {
          _selectedCurriculumStage = stage;
          _selectedPrimaryGrade = g.grade;
          _view = _TutorView.primaryGradeSubjects;
        }),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: GeminiPalette.surface.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: color.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.class_rounded, size: 18, color: color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      g.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: GeminiPalette.textPrimary,
                        fontSize: 12.2,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      en
                          ? '${g.subjects.length} subj • ${g.totalItems} files'
                          : '${g.subjects.length} مواد • ${g.totalItems} ملفات',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: GeminiPalette.textMuted,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSecondaryCurriculumView(bool en, Color accent) {
    return ListView(
      key: const ValueKey('secondary_curriculum_view'),
      padding: EdgeInsets.fromLTRB(
        18,
        widget.embedded ? 14 : 14,
        18,
        widget.embedded ? 104 : 28,
      ),
      children: [
        Row(
          children: [
            FilledButton.tonalIcon(
              onPressed: () => setState(() => _view = _TutorView.catalog),
              style: FilledButton.styleFrom(
                backgroundColor: GeminiPalette.surfaceHigh,
                foregroundColor: GeminiPalette.textPrimary,
                visualDensity: VisualDensity.compact,
              ),
              icon: Icon(
                en ? Icons.arrow_back_rounded : Icons.arrow_forward_rounded,
                size: 17,
              ),
              label: Text(en ? 'Secondary' : 'ثانوي'),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                en
                    ? 'Sudanese Secondary Library'
                    : 'مكتبة المنهج السوداني — ثانوي',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFFA78BFA),
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ..._buildSudanSecondaryCatalogItems(en, accent),
      ],
    );
  }

  Widget _buildPrimaryGradeSubjectsView(bool en, Color accent) {
    final grade = _sudanCurriculum?.gradeForStage(
          _selectedCurriculumStage,
          _selectedPrimaryGrade,
        ) ??
        _sudanCurriculum?.gradeByNumber(_selectedPrimaryGrade);
    if (grade == null) {
      return _buildTutorCatalogHub(context, en, accent);
    }
    return ListView(
      key: ValueKey('primary_grade_${grade.grade}'),
      padding: EdgeInsets.fromLTRB(
        18,
        widget.embedded ? 14 : 14,
        18,
        widget.embedded ? 104 : 28,
      ),
      children: [
        Row(
          children: [
            FilledButton.tonalIcon(
              onPressed: () => setState(() => _view =
                  _selectedCurriculumStage == 'secondary'
                      ? _TutorView.secondaryCurriculum
                      : _TutorView.catalog),
              style: FilledButton.styleFrom(
                backgroundColor: GeminiPalette.surfaceHigh,
                foregroundColor: GeminiPalette.textPrimary,
                visualDensity: VisualDensity.compact,
              ),
              icon: Icon(
                en ? Icons.arrow_back_rounded : Icons.arrow_forward_rounded,
                size: 17,
              ),
              label: Text(en ? 'Grades' : 'الصفوف'),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                grade.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _gradeAccent(grade.grade),
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (final sub in grade.subjects) ...[
          _TutorNavTile(
            icon: sub.icon,
            accent: sub.accent,
            title: sub.label,
            subtitle: _subjectCountsSubtitle(sub, en),
            onTap: () => setState(() {
              _selectedPrimarySubjectId = sub.id;
              _primaryResourceKindFilter = 'all';
              _view = _TutorView.primarySubjectResources;
            }),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  String _subjectCountsSubtitle(CurriculumSubjectGroup sub, bool en) {
    final parts = <String>[];
    if (sub.bookCount > 0) {
      parts.add(en ? '${sub.bookCount} books' : '${sub.bookCount} كتب');
    }
    if (sub.solutionCount > 0) {
      parts.add(
          en ? '${sub.solutionCount} solved' : '${sub.solutionCount} حلول');
    }
    if (sub.examCount > 0) {
      parts.add(en ? '${sub.examCount} exams' : '${sub.examCount} امتحانات');
    }
    if (sub.summaryCount > 0) {
      parts.add(en
          ? '${sub.summaryCount} summaries'
          : '${sub.summaryCount} ملخصات/أوراق');
    }
    if (parts.isEmpty) {
      return en ? '${sub.items.length} files' : '${sub.items.length} ملفات';
    }
    return parts.join(' • ');
  }

  Widget _buildPrimarySubjectResourcesView(bool en, Color accent) {
    final grade = _sudanCurriculum?.gradeForStage(
          _selectedCurriculumStage,
          _selectedPrimaryGrade,
        ) ??
        _sudanCurriculum?.gradeByNumber(_selectedPrimaryGrade);
    CurriculumSubjectGroup? subject;
    if (grade != null) {
      for (final s in grade.subjects) {
        if (s.id == _selectedPrimarySubjectId) {
          subject = s;
          break;
        }
      }
    }
    if (grade == null || subject == null) {
      return _buildPrimaryGradeSubjectsView(en, accent);
    }
    final activeSubject = subject;
    final items = _primaryResourceKindFilter == 'all'
        ? activeSubject.items
        : activeSubject.items
            .where((it) => it.kind == _primaryResourceKindFilter)
            .toList(growable: false);

    final availableKinds = <(String, String)>[
      ('all', en ? 'All (${activeSubject.items.length})' : 'الكل (${activeSubject.items.length})'),
      if (activeSubject.bookCount > 0)
        ('book', en ? 'Textbooks (${activeSubject.bookCount})' : 'الكتب (${activeSubject.bookCount})'),
      if (activeSubject.solutionCount > 0)
        ('solution', en ? 'Solutions (${activeSubject.solutionCount})' : 'الحلول (${activeSubject.solutionCount})'),
      if (activeSubject.examCount > 0)
        ('exam', en ? 'Exams (${activeSubject.examCount})' : 'الامتحانات (${activeSubject.examCount})'),
      if (activeSubject.summaryCount > 0)
        ('summary', en ? 'Summaries (${activeSubject.summaryCount})' : 'الملخصات (${activeSubject.summaryCount})'),
    ];

    return ListView(
      key: ValueKey('primary_res_${grade.grade}_${activeSubject.id}'),
      padding: EdgeInsets.fromLTRB(
        18,
        widget.embedded ? 14 : 14,
        18,
        widget.embedded ? 104 : 28,
      ),
      children: [
        Row(
          children: [
            FilledButton.tonalIcon(
              onPressed: () =>
                  setState(() => _view = _TutorView.primaryGradeSubjects),
              style: FilledButton.styleFrom(
                backgroundColor: GeminiPalette.surfaceHigh,
                foregroundColor: GeminiPalette.textPrimary,
                visualDensity: VisualDensity.compact,
              ),
              icon: Icon(
                en ? Icons.arrow_back_rounded : Icons.arrow_forward_rounded,
                size: 17,
              ),
              label: Text(en ? 'Subjects' : 'المواد'),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${activeSubject.label} • ${grade.label}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: activeSubject.accent,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => setState(() {
            _useManualPrimary = false;
            _activeCurriculumItem = null;
            _primarySubjectController.text =
                '${activeSubject.label} — ${grade.label}';
            _view = _TutorView.workspace;
          }),
          icon: const Icon(Icons.auto_awesome_rounded, size: 18),
          label: Text(en
              ? 'General Study Session in ${activeSubject.label}'
              : 'مذاكرة عامة مع توبي في ${activeSubject.label}'),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final k in availableKinds)
              ChoiceChip(
                label: Text(k.$2, style: const TextStyle(fontSize: 11.5)),
                selected: _primaryResourceKindFilter == k.$1,
                selectedColor: activeSubject.accent.withValues(alpha: 0.25),
                visualDensity: VisualDensity.compact,
                onSelected: (_) =>
                    setState(() => _primaryResourceKindFilter = k.$1),
              ),
          ],
        ),
        const SizedBox(height: 12),
        for (final item in items) ...[
          _buildCurriculumResourceCard(item, en),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _buildCurriculumResourceCard(CurriculumResourceItem item, bool en) {
    final metaParts = <String>[
      if (item.pages > 0) (en ? '${item.pages} pages' : '${item.pages} صفحة'),
      if (item.sizeMb > 0) '${item.sizeMb.toStringAsFixed(1)} MB',
    ];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: GeminiPalette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: item.kindAccent.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: item.kindAccent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(item.kindIcon, size: 13, color: item.kindAccent),
                    const SizedBox(width: 4),
                    Text(
                      item.kindLabel(en),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: item.kindAccent,
                      ),
                    ),
                  ],
                ),
              ),
              if (item.hasRag)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF064E3B),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: const Color(0xFF34D399).withValues(alpha: 0.6),
                    ),
                  ),
                  child: Text(
                    en ? 'RAG Ready' : 'RAG جاهز',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF6EE7B7),
                    ),
                  ),
                ),
              if (metaParts.isNotEmpty)
                Text(
                  metaParts.join(' • '),
                  style: const TextStyle(
                    fontSize: 11,
                    color: GeminiPalette.textMuted,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            item.title,
            style: const TextStyle(
              color: GeminiPalette.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
              height: 1.4,
            ),
          ),
          if (item.gradeLabel.isNotEmpty &&
              (_primarySearchController.text.trim().isNotEmpty ||
                  _secondarySearchController.text.trim().isNotEmpty)) ...[
            const SizedBox(height: 4),
            Text(
              '${item.gradeLabel} • ${item.subjectLabel}',
              style: const TextStyle(
                color: GeminiPalette.textSecondary,
                fontSize: 11.5,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: () => _studyCurriculumItem(item),
                style: FilledButton.styleFrom(
                  backgroundColor: item.kindAccent.withValues(alpha: 0.2),
                  foregroundColor: GeminiPalette.textPrimary,
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                label: Text(en ? 'Study with Tobi' : 'ذاكر مع توبي'),
              ),
              OutlinedButton.icon(
                onPressed: () => _openCurriculumPdf(item),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                label: Text(en ? 'Open PDF' : 'فتح PDF'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCollegeMajorsView(bool en, Color accent) {
    final filtered = TutorCatalog.filterUniversityMajors(
      facultyId: _selectedFacultyId,
      query: _majorSearchController.text,
      english: en,
    );
    final facultyTitle = _selectedFacultyId == 'all'
        ? (en ? 'All University Majors' : 'جميع تخصصات الجامعة')
        : TutorCatalog.facultyLabelById(_selectedFacultyId, en);

    return ListView(
      key: ValueKey('college_$_selectedFacultyId'),
      padding: EdgeInsets.fromLTRB(
        18,
        widget.embedded ? 14 : 14,
        18,
        widget.embedded ? 104 : 28,
      ),
      children: [
        Row(
          children: [
            FilledButton.tonalIcon(
              onPressed: () => setState(() => _view = _TutorView.catalog),
              style: FilledButton.styleFrom(
                backgroundColor: GeminiPalette.surfaceHigh,
                foregroundColor: GeminiPalette.textPrimary,
                visualDensity: VisualDensity.compact,
              ),
              icon: Icon(
                en ? Icons.arrow_back_rounded : Icons.arrow_forward_rounded,
                size: 17,
              ),
              label: Text(en ? 'Colleges' : 'الكليات'),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                facultyTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: accent,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _majorSearchController,
          style: const TextStyle(color: GeminiPalette.textPrimary, fontSize: 13.5),
          decoration: InputDecoration(
            hintText: en
                ? 'Search major...'
                : 'ابحث عن تخصصك داخل $facultyTitle...',
            prefixIcon: const Icon(Icons.search_rounded, size: 19),
            filled: true,
            fillColor: GeminiPalette.surface,
          ),
        ),
        const SizedBox(height: 12),
        for (final major in filtered) ...[
          _TutorNavTile(
            icon: major.icon,
            accent: major.accent,
            title: TutorCatalog.majorLabel(major, en),
            subtitle: TutorCatalog.facultyLabelById(major.facultyId, en),
            onTap: () => setState(() {
              _selectedMajorId = major.id;
              _selectedFacultyId = major.facultyId;
              _customMajorController.clear();
              _view = _TutorView.workspace;
            }),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 6),
        TextField(
          controller: _customMajorController,
          style: const TextStyle(color: GeminiPalette.textPrimary, fontSize: 13),
          decoration: InputDecoration(
            hintText: en
                ? 'Other major? Type & press Enter...'
                : 'تخصص غير موجود؟ اكتبه هنا واضغط إدخال...',
            prefixIcon: const Icon(Icons.add_circle_outline_rounded, size: 18),
            suffixIcon: _customMajorController.text.trim().isNotEmpty
                ? IconButton(
                    icon: Icon(Icons.arrow_forward_rounded, color: accent),
                    onPressed: () => setState(() => _view = _TutorView.workspace),
                  )
                : null,
            filled: true,
            fillColor: GeminiPalette.surface,
          ),
          onSubmitted: (val) {
            if (val.trim().isNotEmpty) {
              setState(() => _view = _TutorView.workspace);
            }
          },
        ),
      ],
    );
  }

  Future<void> _openProToolsSheet(
    BuildContext context,
    bool en,
    Color accent,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: GeminiPalette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Directionality(
        textDirection: en ? TextDirection.ltr : TextDirection.rtl,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    en ? 'Advanced Study Tools' : 'أدوات الدراسة المتقدمة',
                    style: const TextStyle(
                      color: GeminiPalette.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ActionChip(
                        avatar: const Icon(Icons.account_tree_rounded, size: 16, color: Color(0xFF10B981)),
                        label: Text(en ? 'Mind Map' : 'خريطة ذهنية'),
                        onPressed: () {
                          Navigator.pop(ctx);
                          showMindMapSheet(
                            context,
                            initialTopic: _topicController.text.trim(),
                            lessonContext: _currentLessonContext(),
                            ragDocId: '${_activeRagDoc?['doc_id'] ?? ''}',
                          );
                        },
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.slideshow_rounded, size: 16, color: Color(0xFF818CF8)),
                        label: Text(en ? 'Slide Deck' : 'عرض تقديمي'),
                        onPressed: () {
                          Navigator.pop(ctx);
                          showSlideDeckSheet(
                            context,
                            initialTopic: _topicController.text.trim(),
                            lessonContext: _currentLessonContext(),
                            ragDocId: '${_activeRagDoc?['doc_id'] ?? ''}',
                          );
                        },
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.psychology_rounded, size: 16, color: Color(0xFFF59E0B)),
                        label: Text(en ? 'Feynman' : 'شرح فاينمان'),
                        onPressed: () {
                          Navigator.pop(ctx);
                          showFeynmanSheet(
                            context,
                            initialTopic: _topicController.text.trim(),
                          );
                        },
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.article_rounded, size: 16, color: Color(0xFF14B8A6)),
                        label: Text(en ? 'Cheat Sheet' : 'ورقة مراجعة'),
                        onPressed: () {
                          Navigator.pop(ctx);
                          showCheatSheetDialog(
                            context,
                            initialTopic: _topicController.text.trim(),
                            lessonContext: _currentLessonContext(),
                            ragDocId: '${_activeRagDoc?['doc_id'] ?? ''}',
                          );
                        },
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.timer_rounded, size: 16, color: Color(0xFFF43F5E)),
                        label: Text(en ? 'Pomodoro' : 'بومودورو'),
                        onPressed: () {
                          Navigator.pop(ctx);
                          showPomodoroFocusSheet(context);
                        },
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.show_chart_rounded, size: 16, color: Color(0xFF0EA5E9)),
                        label: Text(en ? 'Graph Calc' : 'حاسبة ورسوم'),
                        onPressed: () {
                          Navigator.pop(ctx);
                          showGraphingCalculatorSheet(context);
                        },
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.calendar_month_rounded, size: 16, color: Color(0xFF38BDF8)),
                        label: Text(en ? 'Study Plan' : 'جدول المذاكرة'),
                        onPressed: () {
                          Navigator.pop(ctx);
                          showStudyPlannerSheet(context);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTutorWorkspaceView(
    BuildContext context,
    bool en,
    Map<String, dynamic>? lesson,
    List<Map<String, dynamic>> steps,
    List<Map<String, dynamic>> phrases,
    Color accent,
  ) {
    return ListView(
      key: ValueKey('tutor_workspace_$_effectiveSubjectLabel'),
      padding: EdgeInsets.fromLTRB(
        18,
        widget.embedded ? 14 : 14,
        18,
        widget.embedded ? 104 : 28,
      ),
      children: [
        Row(
          children: [
            FilledButton.tonalIcon(
              onPressed: () => setState(() {
                if (_level == 'advanced') {
                  _view = _TutorView.collegeMajors;
                } else if (_activeCurriculumItem != null) {
                  _view = _TutorView.primarySubjectResources;
                } else {
                  _view = _TutorView.catalog;
                }
              }),
              style: FilledButton.styleFrom(
                backgroundColor: GeminiPalette.surfaceHigh,
                foregroundColor: GeminiPalette.textPrimary,
                visualDensity: VisualDensity.compact,
              ),
              icon: Icon(
                en ? Icons.arrow_back_rounded : Icons.arrow_forward_rounded,
                size: 17,
              ),
              label: Text(
                _level == 'advanced'
                    ? (en ? 'Majors' : 'التخصصات')
                    : (en ? 'Subjects' : 'المواد'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '$_effectiveStageName • $_effectiveSubjectLabel',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: accent,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton(
              tooltip: en ? 'Advanced study tools' : 'أدوات الدراسة المتقدمة',
              onPressed: () => _openProToolsSheet(context, en, accent),
              icon: Icon(Icons.auto_awesome_mosaic_rounded, color: accent),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                accent.withValues(alpha: 0.06),
                GeminiPalette.surface,
                GeminiPalette.surface,
              ],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: GeminiPalette.hairline.withValues(alpha: 0.72),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_level == 'beginner' || _level == 'intermediate') ...[
                if (_activeCurriculumItem != null) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Chip(
                        avatar: Icon(
                          Icons.menu_book_rounded,
                          size: 16,
                          color: _activeCurriculumItem!.kindAccent,
                        ),
                        label: Text(
                          _activeCurriculumItem!.title,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ActionChip(
                        avatar: const Icon(
                          Icons.picture_as_pdf_rounded,
                          size: 16,
                          color: Color(0xFFF43F5E),
                        ),
                        label: Text(en ? 'Open Book PDF' : 'فتح الكتاب PDF'),
                        onPressed: () =>
                            _openCurriculumPdf(_activeCurriculumItem!),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
              ],
              if (_level == 'beginner' && _useManualPrimary) ...[
                _buildPrimaryManualSubjectInput(),
                const SizedBox(height: 12),
              ],
              _buildComposerCard(),
              const SizedBox(height: 10),
              _buildExplainStylesBar(),
              const SizedBox(height: 12),
              _buildRagPanel(),
              const SizedBox(height: 10),
              _buildStudyCountsBar(),
              const SizedBox(height: 12),
              _buildActionBar(),
              const SizedBox(height: 14),
              Divider(
                height: 1,
                color: GeminiPalette.hairline.withValues(alpha: 0.45),
              ),
              const SizedBox(height: 12),
              _buildQuickTopics(),
            ],
          ),
        ),
              if (_lesson != null || _quiz != null || _flashcardDeck != null) ...[
                const SizedBox(height: 14),
                _buildResultJumpBar(),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (_quiz != null)
                    FilledButton.tonalIcon(
                      onPressed: _launchExamSimulator,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981).withValues(alpha: 0.16),
                        foregroundColor: const Color(0xFF10B981),
                      ),
                      icon: const Icon(Icons.timer_rounded, size: 17),
                      label: Text(
                        en ? 'Launch Exam Simulator' : 'محاكي الامتحان (مؤقت)',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  FilledButton.tonalIcon(
                    onPressed: _loadingPodcast ? null : _generatePodcastOverview,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF818CF8).withValues(alpha: 0.16),
                      foregroundColor: const Color(0xFF818CF8),
                    ),
                    icon: _loadingPodcast
                        ? const SizedBox.square(
                            dimension: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.podcasts_rounded, size: 17),
                    label: Text(
                      _loadingPodcast
                          ? (en ? 'Creating Podcast...' : 'جارٍ إعداد البودكاست...')
                          : (en ? 'Audio Overview (Podcast)' : 'بودكاست صوتي للدرس'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              if (_audioOverview != null)
                AudioOverviewCard(
                  overview: _audioOverview!,
                  accent: accent,
                  onPlaySegment: (seg) async {
                    final voice = findVoiceById(
                      seg.speaker == 'expert' ? 'fahad' : 'lulwa',
                    );
                    try {
                      final b = await widget.voiceService.synthesize(
                        text: seg.text,
                        voiceId: voice.id,
                        language: _en ? 'en' : 'ar',
                      );
                      await _player.playWavBytes(b, playbackRate: 1.0);
                    } catch (_) {
                      await _player.speakFallback(
                        text: seg.text,
                        voice: voice,
                        playbackRate: 1.0,
                      );
                    }
                  },
                ),
              if (_loading) ...[
                const SizedBox(height: 16),
                KeyedSubtree(
                  key: _lessonKey,
                  child: _buildLoadingCard(
                    en
                        ? 'Preparing your lesson step by step...'
                        : 'الأستاذ يحضّر الشرح خطوة بخطوة...',
                    en
                        ? 'Tailoring the lesson for $_effectiveSubjectLabel ($_effectiveStageName).'
                        : 'يتم إعداد الدرس المناسب لمادة $_effectiveSubjectLabel ($_effectiveStageName).',
                  ),
                ),
              ] else if (lesson != null) ...[
                const SizedBox(height: 16),
                Container(
                  key: _lessonKey,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: GeminiPalette.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: GeminiPalette.hairline.withValues(alpha: 0.72),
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
                                  color: accent.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  Icons.menu_book_rounded,
                                  color: accent,
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  '${lesson['title_ar'] ?? ''}',
                                  style: TextStyle(
                                    color: accent,
                                    fontSize: 17.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              FilledButton.tonalIcon(
                                onPressed: _loadingQuiz ? null : _fetchQuiz,
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF173A2C),
                                  foregroundColor: GeminiPalette.green,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                icon: const Icon(Icons.quiz_rounded, size: 16),
                                label: Text(en
                                    ? 'Quiz Me on Lesson'
                                    : 'اختبرني على الدرس'),
                              ),
                              FilledButton.tonalIcon(
                                onPressed:
                                    _exportingPdf ? null : _exportLessonPdf,
                                style: FilledButton.styleFrom(
                                  backgroundColor: GeminiPalette.activePill,
                                  foregroundColor: GeminiPalette.activePillInk,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                icon: _exportingPdf
                                    ? const SizedBox.square(
                                        dimension: 15,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      )
                                    : const Icon(
                                        Icons.picture_as_pdf_rounded,
                                        size: 16,
                                      ),
                                label: Text(
                                  _exportingPdf
                                      ? (en ? 'Exporting...' : 'جارٍ التصدير...')
                                      : (en
                                          ? 'Export Lesson PDF'
                                          : 'تصدير الدرس PDF'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${lesson['intro_sd'] ?? ''}',
                        style: const TextStyle(
                          color: GeminiPalette.textPrimary,
                          fontSize: 14.5,
                          height: 1.55,
                        ),
                      ),
                      const SizedBox(height: 14),
                      for (final step in steps) ...[
                        Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: GeminiPalette.surfaceHigh
                                .withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color:
                                  GeminiPalette.hairline.withValues(alpha: 0.55),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 26,
                                    height: 26,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: accent.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    child: Text(
                                      '${step['step_number'] ?? ''}',
                                      style: TextStyle(
                                        color: accent,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      en
                                          ? 'Step ${step['step_number'] ?? ''}: ${step['heading'] ?? ''}'
                                          : 'الخطوة ${step['step_number'] ?? ''}: ${step['heading'] ?? ''}',
                                      style: const TextStyle(
                                        color: GeminiPalette.activePillInk,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if ('${step['expression'] ?? ''}'.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: GeminiPalette.canvas,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: GeminiPalette.hairline
                                          .withValues(alpha: 0.5),
                                    ),
                                  ),
                                  child: SelectableText(
                                    '${step['expression']}',
                                    textDirection: TextDirection.ltr,
                                    style: const TextStyle(
                                      color: GeminiPalette.textPrimary,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Text(
                                '${step['explanation_sd'] ?? ''}',
                                style: const TextStyle(
                                  color: GeminiPalette.textSecondary,
                                  height: 1.55,
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (phrases.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          en
                              ? 'English Terms & Pronunciation:'
                              : 'النطق والمصطلحات بالإنجليزي:',
                          style: const TextStyle(
                            color: GeminiPalette.blueAccent,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final p in phrases)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            decoration: BoxDecoration(
                              color: GeminiPalette.surfaceHigh
                                  .withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: GeminiPalette.hairline
                                    .withValues(alpha: 0.55),
                              ),
                            ),
                            child: ListTile(
                              title: Text(
                                '${p['english'] ?? ''}',
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(
                                  color: GeminiPalette.textPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                en
                                    ? '${p['arabic_meaning'] ?? ''} • Pronunciation: ${p['pronunciation_hint'] ?? ''}'
                                    : '${p['arabic_meaning'] ?? ''} • النطق: ${p['pronunciation_hint'] ?? ''}',
                                style: const TextStyle(
                                  color: GeminiPalette.textMuted,
                                  fontSize: 12.5,
                                ),
                              ),
                              trailing: IconButton.filledTonal(
                                tooltip: en
                                    ? 'Listen to pronunciation'
                                    : 'اسمع النطق الصحيح',
                                style: IconButton.styleFrom(
                                  backgroundColor: GeminiPalette.activePill,
                                  foregroundColor: GeminiPalette.activePillInk,
                                ),
                                icon: const Icon(Icons.volume_up_rounded,
                                    size: 18),
                                onPressed: () =>
                                    _speakEnglishPhrase('${p['english'] ?? ''}'),
                              ),
                            ),
                          ),
                      ],
                      if ('${lesson['practice_question'] ?? ''}'.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Divider(
                          color: GeminiPalette.hairline.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Icon(Icons.edit_note_rounded,
                                size: 18, color: accent),
                            const SizedBox(width: 6),
                            Text(
                              en
                                  ? 'Quick Practice Exercise:'
                                  : 'تمرين تطبيقي سريع:',
                              style: TextStyle(
                                color: accent,
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${lesson['practice_question']}',
                          style: const TextStyle(
                            color: GeminiPalette.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _answerController,
                          style: const TextStyle(
                            color: GeminiPalette.textPrimary,
                          ),
                          decoration: InputDecoration(
                            hintText: en
                                ? 'Write your answer here...'
                                : 'اكتب حلك هنا...',
                            helperText: en
                                ? 'Hint: ${lesson['hint_sd'] ?? ''}'
                                : 'تلميح: ${lesson['hint_sd'] ?? ''}',
                            filled: true,
                            fillColor: GeminiPalette.canvas,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(
                                color: GeminiPalette.hairline
                                    .withValues(alpha: 0.7),
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(
                                color: GeminiPalette.hairline
                                    .withValues(alpha: 0.7),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              onPressed:
                                  _checking ? null : _checkPracticeAnswer,
                              style: FilledButton.styleFrom(
                                backgroundColor: accent,
                                foregroundColor: const Color(0xFF0A192F),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              icon: const Icon(
                                  Icons.check_circle_outline_rounded,
                                  size: 18),
                              label: Text(_checking
                                  ? (en
                                      ? 'Checking your answer...'
                                      : 'جارٍ مراجعة إجابتك...')
                                  : (en ? 'Check Answer' : 'تحقق من الإجابة')),
                            ),
                            OutlinedButton(
                              onPressed: () =>
                                  setState(() => _showSolution = !_showSolution),
                              style: OutlinedButton.styleFrom(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: Text(_showSolution
                                  ? (en ? 'Hide Solution' : 'إخفاء الحل')
                                  : (en
                                      ? 'Show Model Solution'
                                      : 'إظهار الحل النموذجي')),
                            ),
                          ],
                        ),
                        if (_showSolution)
                          Container(
                            margin: const EdgeInsets.only(top: 10),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1A2E22),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: GeminiPalette.green
                                    .withValues(alpha: 0.35),
                              ),
                            ),
                            child: Text(
                              en
                                  ? 'Model Solution: ${lesson['correct_answer'] ?? ''}'
                                  : 'الحل النموذجي: ${lesson['correct_answer'] ?? ''}',
                              style: const TextStyle(
                                color: GeminiPalette.green,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        if (_gradeFeedback != null)
                          Container(
                            margin: const EdgeInsets.only(top: 10),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: _gradeCorrect == true
                                  ? const Color(0xFF1A2E22)
                                  : const Color(0xFF17273C),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: (_gradeCorrect == true
                                        ? GeminiPalette.green
                                        : GeminiPalette.blueAccent)
                                    .withValues(alpha: 0.35),
                              ),
                            ),
                            child: Text(
                              _gradeFeedback!,
                              style: TextStyle(
                                color: _gradeCorrect == true
                                    ? GeminiPalette.green
                                    : GeminiPalette.blueAccent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                        if ('${lesson['rag_source'] ?? ''}'.trim().isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: accent.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                en
                                    ? 'Based on file (RAG): ${lesson['rag_source']}'
                                    : 'مبني على الملف (RAG): ${lesson['rag_source']}',
                                style: TextStyle(
                                  color: accent,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      const SizedBox(height: 14),
                      Divider(
                        color: GeminiPalette.hairline.withValues(alpha: 0.45),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Icon(Icons.help_outline_rounded,
                              size: 16, color: accent),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              en
                                  ? 'Still unclear? Request more explanation:'
                                  : 'لم تفهم نقطة معيّنة؟ اطلب شرحاً أكثر:',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: GeminiPalette.textSecondary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final mode in TutorCatalog.explainMoreModes)
                            FilledButton.tonalIcon(
                              onPressed: _loadingLessonExtra
                                  ? null
                                  : () => _explainMoreLesson(mode.$1),
                              style: FilledButton.styleFrom(
                                backgroundColor:
                                    accent.withValues(alpha: 0.12),
                                foregroundColor: accent,
                                side: BorderSide(
                                  color: accent.withValues(alpha: 0.38),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                ),
                                minimumSize: const Size(0, 34),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              icon: Icon(mode.$3, size: 15),
                              label: Text(
                                TutorCatalog.explainMoreModeLabel(mode.$1, en),
                                style: const TextStyle(fontSize: 11.8),
                              ),
                            ),
                        ],
                      ),
                      if (_loadingLessonExtra)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Row(
                            children: [
                              SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: accent,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                en
                                    ? 'Preparing clearer explanation...'
                                    : 'جارٍ تجهيز شرح أوضح...',
                                style: TextStyle(color: accent, fontSize: 12.5),
                              ),
                            ],
                          ),
                        )
                      else if (_lessonExtraExplanation != null) ...[
                        const SizedBox(height: 10),
                        TutorExtraExplanationBox(
                          data: _lessonExtraExplanation!,
                          accentColor: accent,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              if (_loadingQuiz) ...[
                const SizedBox(height: 16),
                KeyedSubtree(
                  key: _quizKey,
                  child: _buildLoadingCard(
                    en
                        ? 'Preparing a $_quizQuestionCount-question quiz...'
                        : 'جارٍ إعداد اختبار من $_quizQuestionCount سؤالاً...',
                    _activeRagDoc != null
                        ? (en
                            ? 'Questions are generated directly from "${_activeRagDoc!['filename']}" (RAG).'
                            : 'الأسئلة تُستخرج مباشرة من ملف «${_activeRagDoc!['filename']}» (RAG).')
                        : (en
                            ? 'Questions tailored to $_effectiveSubjectLabel ($_effectiveStageName).'
                            : 'الأسئلة مصممة خصيصاً لمادة $_effectiveSubjectLabel ($_effectiveStageName).'),
                  ),
                ),
              ] else if (_quiz != null) ...[
                const SizedBox(height: 16),
                KeyedSubtree(
                  key: _quizKey,
                  child: TutorQuizSection(
                    quiz: _quiz!,
                    accentColor: accent,
                    selectedAnswers: _quizAnswers,
                    evaluation: _quizEvaluation,
                    evaluating: _evaluatingQuiz,
                    exportingPdf: _exportingPdf,
                    onSelectOption: (qIdx, optIdx) => setState(
                      () => _quizAnswers[qIdx] = optIdx,
                    ),
                    onSubmitQuiz: _evaluateQuiz,
                    onRetryQuiz: () => setState(() {
                      _quizAnswers = <int, int>{};
                      _quizEvaluation = null;
                    }),
                    onGenerateMoreQuiz: _loadingQuiz ? null : _fetchQuiz,
                    onExportPdf: _exportQuizPdf,
                    onExplainMoreQuestion: _explainMoreQuestion,
                    questionExtraExplanations: _questionExtraExplanations,
                    loadingQuestionExplainIndex: _loadingQuestionExplainIndex,
                  ),
                ),
              ],
              if (_loadingFlashcards) ...[
                const SizedBox(height: 16),
                KeyedSubtree(
                  key: _flashcardsKey,
                  child: _buildLoadingCard(
                    en
                        ? 'Preparing $_flashcardCount flashcards...'
                        : 'جارٍ تحضير $_flashcardCount بطاقات استذكار...',
                    _activeRagDoc != null
                        ? (en
                            ? 'Cards are extracted directly from "${_activeRagDoc!['filename']}" (RAG).'
                            : 'البطاقات تُستخرج مباشرة من ملف «${_activeRagDoc!['filename']}» (RAG).')
                        : (en
                            ? 'Focused review flashcards for $_effectiveSubjectLabel.'
                            : 'بطاقات مراجعة مركّزة لمادة $_effectiveSubjectLabel.'),
                  ),
                ),
              ] else if (_flashcardDeck != null) ...[
                const SizedBox(height: 16),
                KeyedSubtree(
                  key: _flashcardsKey,
                  child: TutorFlashcardsSection(
                    deck: _flashcardDeck!,
                    accentColor: accent,
                    currentIndex: _flashcardIndex,
                    flipped: _flashcardFlipped,
                    masteredIndices: _masteredCards,
                    reviewIndices: _reviewCards,
                    exportingPdf: _exportingPdf,
                    onToggleFlip: () => setState(
                      () => _flashcardFlipped = !_flashcardFlipped,
                    ),
                    onPrevious: () => setState(() {
                      if (_flashcardIndex > 0) {
                        _flashcardIndex -= 1;
                        _flashcardFlipped = false;
                      }
                    }),
                    onNext: () => setState(() {
                      final cards = (_flashcardDeck?['cards'] as List?) ??
                          const <Object?>[];
                      if (_flashcardIndex + 1 < cards.length) {
                        _flashcardIndex += 1;
                        _flashcardFlipped = false;
                      }
                    }),
                    onMarkMastered: () => setState(() {
                      _reviewCards.remove(_flashcardIndex);
                      _masteredCards.add(_flashcardIndex);
                      final cards = (_flashcardDeck?['cards'] as List?) ??
                          const <Object?>[];
                      if (_flashcardIndex + 1 < cards.length) {
                        _flashcardIndex += 1;
                        _flashcardFlipped = false;
                      }
                    }),
                    onMarkReview: () => setState(() {
                      _masteredCards.remove(_flashcardIndex);
                      _reviewCards.add(_flashcardIndex);
                      final cards = (_flashcardDeck?['cards'] as List?) ??
                          const <Object?>[];
                      if (_flashcardIndex + 1 < cards.length) {
                        _flashcardIndex += 1;
                        _flashcardFlipped = false;
                      }
                    }),
                    onExportPdf: _exportFlashcardsPdf,
                    onExplainMoreCard: _explainMoreCard,
                    cardExtraExplanation:
                        _cardExtraExplanations[_flashcardIndex],
                    loadingCardExplain: _loadingCardExplain,
                  ),
                ),
              ],
            ],
    );
  }
}

class _SegmentPillButton extends StatelessWidget {
  const _SegmentPillButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: 0.18)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
            border: selected
                ? Border.all(color: accent.withValues(alpha: 0.48))
                : Border.all(color: Colors.transparent),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected ? accent : GeminiPalette.textMuted,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? accent : GeminiPalette.textMuted,
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TutorNavTile extends StatelessWidget {
  const _TutorNavTile({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: GeminiPalette.surface.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: GeminiPalette.hairline.withValues(alpha: 0.55),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: accent.withValues(alpha: 0.28)),
                ),
                child: Icon(icon, size: 20, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: GeminiPalette.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: GeminiPalette.textMuted,
                        fontSize: 11.8,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                isRtl
                    ? Icons.chevron_left_rounded
                    : Icons.chevron_right_rounded,
                size: 20,
                color: GeminiPalette.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniSelectPill extends StatelessWidget {
  const _MiniSelectPill({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: 0.16)
                : GeminiPalette.surfaceHigh.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? accent.withValues(alpha: 0.65)
                  : GeminiPalette.hairline.withValues(alpha: 0.55),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 13.5,
                  color: selected ? accent : GeminiPalette.textMuted,
                ),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TextStyle(
                  color: selected ? accent : GeminiPalette.textSecondary,
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CountChip extends StatelessWidget {
  const _CountChip({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.2)
              : GeminiPalette.canvas,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected
                ? accent.withValues(alpha: 0.7)
                : GeminiPalette.hairline.withValues(alpha: 0.6),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? accent : GeminiPalette.textMuted,
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
