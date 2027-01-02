import 'dart:convert';

import 'package:flutter/material.dart';

import '../local_api.dart';
import 'sudan_primary_catalog_data.dart';

class CurriculumResourceItem {
  const CurriculumResourceItem({
    required this.id,
    required this.ragDocId,
    this.stage = 'primary',
    required this.grade,
    required this.gradeLabel,
    required this.subjectId,
    required this.subjectLabel,
    required this.kind,
    required this.title,
    required this.pages,
    required this.sizeMb,
    required this.hasRag,
    required this.chunkCount,
    required this.topics,
    required this.previewUrl,
    required this.downloadUrl,
    required this.sourceUrl,
  });

  final String id;
  final String ragDocId;
  /// 'primary' (Basic/Primary 1-9) | 'secondary' (Secondary 10-14)
  final String stage;
  final int grade;
  final String gradeLabel;
  final String subjectId;
  final String subjectLabel;
  /// 'book' | 'solution' | 'exam' | 'summary'
  final String kind;
  final String title;
  final int pages;
  final double sizeMb;
  final bool hasRag;
  final int chunkCount;
  final List<String> topics;
  final String previewUrl;
  final String downloadUrl;
  final String sourceUrl;

  factory CurriculumResourceItem.fromJson(Map<String, dynamic> json) {
    final rawTopics = json['topics'];
    final gradeVal = (json['grade'] as num?)?.toInt() ?? 1;
    final rawStage = '${json['stage'] ?? ''}'.trim();
    return CurriculumResourceItem(
      id: '${json['id'] ?? ''}',
      ragDocId: '${json['rag_doc_id'] ?? ''}',
      stage: rawStage.isNotEmpty
          ? rawStage
          : (gradeVal >= 10 ? 'secondary' : 'primary'),
      grade: gradeVal,
      gradeLabel: '${json['grade_label'] ?? ''}',
      subjectId: '${json['subject_id'] ?? ''}',
      subjectLabel: '${json['subject_label'] ?? ''}',
      kind: '${json['kind'] ?? 'book'}',
      title: '${json['title'] ?? ''}',
      pages: (json['pages'] as num?)?.toInt() ?? 0,
      sizeMb: (json['size_mb'] as num?)?.toDouble() ?? 0.0,
      hasRag: json['has_rag'] == true,
      chunkCount: (json['chunk_count'] as num?)?.toInt() ?? 0,
      topics: rawTopics is List
          ? rawTopics.map((e) => '$e').where((e) => e.trim().isNotEmpty).toList()
          : const [],
      previewUrl: '${json['preview_url'] ?? ''}',
      downloadUrl: '${json['download_url'] ?? ''}',
      sourceUrl: '${json['source_url'] ?? ''}',
    );
  }

  String kindLabel(bool en) => switch (kind) {
        'solution' => en ? 'Solved Book' : 'حل الكتاب',
        'exam' => en ? 'Exam' : 'امتحان',
        'summary' => en ? 'Summary & Worksheets' : 'ملخص وأوراق عمل',
        _ => en ? 'Textbook' : 'كتاب مدرسي',
      };

  IconData get kindIcon => switch (kind) {
        'solution' => Icons.check_circle_outline_rounded,
        'exam' => Icons.quiz_rounded,
        'summary' => Icons.summarize_rounded,
        _ => Icons.menu_book_rounded,
      };

  Color get kindAccent => switch (kind) {
        'solution' => const Color(0xFF34D399),
        'exam' => const Color(0xFFF59E0B),
        'summary' => const Color(0xFFA78BFA),
        _ => const Color(0xFF38BDF8),
      };
}

class CurriculumSubjectGroup {
  const CurriculumSubjectGroup({
    required this.id,
    required this.label,
    required this.items,
  });

  final String id;
  final String label;
  final List<CurriculumResourceItem> items;

  int get bookCount => items.where((e) => e.kind == 'book').length;
  int get solutionCount => items.where((e) => e.kind == 'solution').length;
  int get examCount => items.where((e) => e.kind == 'exam').length;
  int get summaryCount => items.where((e) => e.kind == 'summary').length;

  IconData get icon {
    if (id == 'math' || label.contains('رياضيات')) return Icons.functions_rounded;
    if (id == 'physics' || label.contains('فيزياء')) return Icons.bolt_rounded;
    if (id == 'chemistry' || label.contains('كيمياء')) return Icons.science_rounded;
    if (id == 'biology' || label.contains('أحياء') || label.contains('احياء')) {
      return Icons.biotech_rounded;
    }
    if (id == 'engineering' || label.contains('هندسي')) {
      return Icons.architecture_rounded;
    }
    if (id == 'cs' || id == 'ict' || label.contains('حاسوب') || label.contains('تكنولوجيا')) {
      return Icons.computer_rounded;
    }
    if (id == 'arabic' || label.contains('عربي')) return Icons.menu_book_rounded;
    if (id == 'english' || label.contains('انجليز') || label.contains('إنجليز')) {
      return Icons.translate_rounded;
    }
    if (id == 'french' || label.contains('فرنسي')) return Icons.language_rounded;
    if (id == 'science' || label.contains('علوم')) return Icons.science_rounded;
    if (id == 'islamic' || id == 'quran' || label.contains('إسلام') || label.contains('اسلام') || label.contains('قرآن')) {
      return Icons.auto_stories_rounded;
    }
    if (id == 'history' || label.contains('تاريخ')) {
      return Icons.account_balance_rounded;
    }
    if (id == 'geography' || label.contains('جغرافيا')) return Icons.public_rounded;
    if (id == 'art' || label.contains('فني') || label.contains('فنون')) {
      return Icons.palette_rounded;
    }
    if (id == 'tech' || label.contains('تقنية')) return Icons.build_rounded;
    if (id == 'civics' || label.contains('وطنية')) return Icons.flag_rounded;
    if (id == 'family' || label.contains('أسرية')) return Icons.home_work_rounded;
    if (id == 'military' || label.contains('عسكرية')) return Icons.shield_rounded;
    if (id == 'entrepreneurship' || label.contains('ريادة')) {
      return Icons.lightbulb_rounded;
    }
    return Icons.school_rounded;
  }

  Color get accent {
    if (id == 'math') return const Color(0xFF60A5FA);
    if (id == 'physics') return const Color(0xFFC58AF9);
    if (id == 'chemistry') return const Color(0xFF34D399);
    if (id == 'biology') return const Color(0xFF4ADE80);
    if (id == 'engineering') return const Color(0xFFF59E0B);
    if (id == 'cs' || id == 'ict') return const Color(0xFF818CF8);
    if (id == 'arabic') return const Color(0xFFFBBF24);
    if (id == 'english') return const Color(0xFF34D399);
    if (id == 'french') return const Color(0xFFF472B6);
    if (id == 'science') return const Color(0xFF22D3EE);
    if (id == 'islamic' || id == 'quran') return const Color(0xFFF472B6);
    if (id == 'history') return const Color(0xFFFB923C);
    if (id == 'geography') return const Color(0xFF4ADE80);
    if (id == 'art') return const Color(0xFFE879F9);
    return const Color(0xFFFDD663);
  }

  factory CurriculumSubjectGroup.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    return CurriculumSubjectGroup(
      id: '${json['id'] ?? ''}',
      label: '${json['label'] ?? ''}',
      items: rawItems is List
          ? rawItems
              .whereType<Map<String, dynamic>>()
              .map(CurriculumResourceItem.fromJson)
              .toList(growable: false)
          : const [],
    );
  }
}

class CurriculumGradeGroup {
  const CurriculumGradeGroup({
    required this.grade,
    required this.label,
    required this.subjects,
  });

  final int grade;
  final String label;
  final List<CurriculumSubjectGroup> subjects;

  int get totalItems => subjects.fold(0, (sum, s) => sum + s.items.length);

  factory CurriculumGradeGroup.fromJson(Map<String, dynamic> json) {
    final rawSubjects = json['subjects'];
    return CurriculumGradeGroup(
      grade: (json['grade'] as num?)?.toInt() ?? 1,
      label: '${json['label'] ?? ''}',
      subjects: rawSubjects is List
          ? rawSubjects
              .whereType<Map<String, dynamic>>()
              .map(CurriculumSubjectGroup.fromJson)
              .toList(growable: false)
          : const [],
    );
  }
}

class SudanPrimaryCurriculum {
  const SudanPrimaryCurriculum({
    required this.sourceUrl,
    required this.totalItems,
    required this.indexedRagCount,
    required this.grades,
    this.secondaryTotalItems = 0,
    this.secondaryIndexedRagCount = 0,
    this.secondaryGrades = const [],
  });

  final String sourceUrl;
  final int totalItems;
  final int indexedRagCount;
  final List<CurriculumGradeGroup> grades;
  final int secondaryTotalItems;
  final int secondaryIndexedRagCount;
  final List<CurriculumGradeGroup> secondaryGrades;

  factory SudanPrimaryCurriculum.fromJson(Map<String, dynamic> json) {
    final rawGrades = json['grades'];
    final rawSecondaryGrades = json['secondary_grades'];
    return SudanPrimaryCurriculum(
      sourceUrl: '${json['source_url'] ?? ''}',
      totalItems: (json['total_items'] as num?)?.toInt() ?? 0,
      indexedRagCount: (json['indexed_rag_count'] as num?)?.toInt() ?? 0,
      grades: rawGrades is List
          ? rawGrades
              .whereType<Map<String, dynamic>>()
              .map(CurriculumGradeGroup.fromJson)
              .toList(growable: false)
          : const [],
      secondaryTotalItems:
          (json['secondary_total_items'] as num?)?.toInt() ?? 0,
      secondaryIndexedRagCount:
          (json['secondary_indexed_rag_count'] as num?)?.toInt() ?? 0,
      secondaryGrades: rawSecondaryGrades is List
          ? rawSecondaryGrades
              .whereType<Map<String, dynamic>>()
              .map(CurriculumGradeGroup.fromJson)
              .toList(growable: false)
          : const [],
    );
  }

  List<CurriculumGradeGroup> gradesForStage(String stage) =>
      stage == 'secondary' ? secondaryGrades : grades;

  CurriculumGradeGroup? gradeByNumber(int grade) =>
      gradeForStage('primary', grade) ?? gradeForStage('secondary', grade);

  CurriculumGradeGroup? gradeForStage(String stage, int grade) {
    for (final g in gradesForStage(stage)) {
      if (g.grade == grade) return g;
    }
    return null;
  }

  List<CurriculumResourceItem> search(String query) =>
      searchStage('primary', query);

  List<CurriculumResourceItem> searchSecondary(String query) =>
      searchStage('secondary', query);

  List<CurriculumResourceItem> searchStage(String stage, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final out = <CurriculumResourceItem>[];
    for (final g in gradesForStage(stage)) {
      for (final s in g.subjects) {
        for (final it in s.items) {
          final hay =
              '${it.title} ${it.subjectLabel} ${it.gradeLabel} ${it.topics.join(' ')}'
                  .toLowerCase();
          if (hay.contains(q)) {
            out.add(it);
          }
        }
      }
    }
    return out;
  }
}

class SudanPrimaryCurriculumStore {
  SudanPrimaryCurriculumStore._();

  static final SudanPrimaryCurriculumStore instance =
      SudanPrimaryCurriculumStore._();

  static const assetPath = 'assets/curriculum/sudan_primary_catalog.json';

  SudanPrimaryCurriculum? _cached;
  bool _syncedRemote = false;

  SudanPrimaryCurriculum loadSync({bool forceRefresh = false}) {
    if (_cached != null && !forceRefresh) {
      return _cached!;
    }
    final decoded = jsonDecode(kSudanPrimaryCatalogJson);
    if (decoded is Map<String, dynamic>) {
      _cached = SudanPrimaryCurriculum.fromJson(decoded);
    } else {
      _cached = const SudanPrimaryCurriculum(
        sourceUrl: '',
        totalItems: 0,
        indexedRagCount: 0,
        grades: [],
      );
    }
    return _cached!;
  }

  Future<SudanPrimaryCurriculum> load({bool forceRefresh = false}) async {
    final loaded = loadSync(forceRefresh: forceRefresh);
    if (!_syncedRemote) {
      _syncedRemote = true;
      _refreshFromBackendSilently();
    }
    return loaded;
  }

  void _refreshFromBackendSilently() {
    LocalApiClient.instance
        .request('GET', '/curriculum/sudan/catalog?stage=all')
        .then((res) {
      if ((res['total_items'] as num?)?.toInt() != null &&
          (res['total_items'] as num).toInt() > 0) {
        _cached = SudanPrimaryCurriculum.fromJson(res);
      }
    }).catchError((_) {});
  }

  String resolvePdfUrl(CurriculumResourceItem item) {
    if (item.previewUrl.isNotEmpty) return item.previewUrl;
    if (item.downloadUrl.isNotEmpty) return item.downloadUrl;
    return resolveBackendPdfUrl(item);
  }

  String resolveBackendPdfUrl(CurriculumResourceItem item) {
    return '${LocalApiClient.instance.baseUrl}/curriculum/sudan/primary/items/${item.id}/pdf';
  }
}
