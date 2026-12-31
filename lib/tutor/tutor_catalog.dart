import 'package:flutter/material.dart';

class TutorSubjectItem {
  const TutorSubjectItem({
    required this.id,
    required this.label,
    required this.icon,
    required this.accent,
    required this.tracks,
    required this.hint,
    required this.quickTopics,
  });

  final String id;
  final String label;
  final IconData icon;
  final Color accent;
  /// Allowed secondary tracks: 'scientific', 'literary', or both.
  final Set<String> tracks;
  final String hint;
  final List<String> quickTopics;
}

class UniversityMajorItem {
  const UniversityMajorItem({
    required this.id,
    required this.label,
    required this.facultyId,
    required this.facultyLabel,
    required this.icon,
    required this.accent,
    required this.quickTopics,
    this.backendSubject = 'general',
  });

  final String id;
  final String label;
  final String facultyId;
  final String facultyLabel;
  final IconData icon;
  final Color accent;
  final List<String> quickTopics;
  final String backendSubject;
}

class UniversityFacultyGroup {
  const UniversityFacultyGroup({
    required this.id,
    required this.label,
    required this.icon,
    required this.accent,
  });

  final String id;
  final String label;
  final IconData icon;
  final Color accent;
}

class TutorCatalog {
  const TutorCatalog._();

  static const List<(String, String, IconData)> stageLevels = [
    ('beginner', 'ابتدائي / أساس', Icons.child_care_rounded),
    ('intermediate', 'ثانوي', Icons.menu_book_rounded),
    ('advanced', 'جامعي', Icons.account_balance_rounded),
  ];

  static const List<(String, String, IconData)> secondaryTracks = [
    ('all', 'الكل', Icons.apps_rounded),
    ('scientific', 'المسار العلمي', Icons.biotech_rounded),
    ('literary', 'المسار الأدبي', Icons.history_edu_rounded),
  ];

  static const List<int> quizCounts = [5, 10, 15, 20];
  static const List<int> flashcardCounts = [6, 8, 12];

  static const List<(String, String, String, IconData)> explainStyles = [
    ('step_by_step', 'خطوة بخطوة', 'اشرح لي خطوة بخطوة', Icons.format_list_numbered_rounded),
    ('concise', 'مختصر وزبدة', 'اشرح لي باختصار', Icons.bolt_rounded),
    ('simple', 'مبسّط جداً', 'اشرح بطريقة مبسّطة', Icons.lightbulb_outline_rounded),
    ('deep', 'شرح معمّق', 'اشرح بالتفصيل المعمّق', Icons.psychology_rounded),
    ('examples', 'بالأمثلة', 'اشرح بأمثلة محلولة', Icons.menu_book_rounded),
    ('mindmap', 'خريطة مفاهيم', 'لخّص بخريطة مفاهيم', Icons.account_tree_rounded),
  ];

  static const List<(String, String, IconData)> explainMoreModes = [
    ('simpler', 'بسّطها أكثر', Icons.sentiment_satisfied_alt_rounded),
    ('example', 'مثال مختلف', Icons.library_add_rounded),
    ('analogy', 'اشرح بتشبيه', Icons.compare_arrows_rounded),
    ('deeper', 'فصّل أكثر', Icons.manage_search_rounded),
    ('concise', 'الزبدة المختصرة', Icons.bolt_rounded),
  ];

  static const List<String> primarySubjectSuggestions = [
    'اللغة العربية',
    'الرياضيات',
    'العلوم',
    'اللغة الإنجليزية',
    'التربية الإسلامية',
    'الدراسات الاجتماعية',
    'المهارات الرقمية',
  ];

  static const List<TutorSubjectItem> secondarySubjects = [
    TutorSubjectItem(
      id: 'arabic',
      label: 'عربي',
      icon: Icons.menu_book_rounded,
      accent: Color(0xFFFDD663),
      tracks: {'scientific', 'literary'},
      hint: 'اكتب درس النحو أو البلاغة أو النص الأدبي الذي تريد شرحه...',
      quickTopics: [
        'إعراب الفعل المضارع (الرفع والنصب والجزم)',
        'الفرق بين التشبيه والاستعارة بأمثلة واضحة',
        'شرح قاعدة المبتدأ والخبر وأنواع الخبر',
      ],
    ),
    TutorSubjectItem(
      id: 'math',
      label: 'رياضيات',
      icon: Icons.functions_rounded,
      accent: Color(0xFFA8C7FA),
      tracks: {'scientific', 'literary'},
      hint: 'اكتب المسألة الرياضية هنا، مثلاً: 2x + 6 = 14',
      quickTopics: [
        'حل المعادلة 2x + 6 = 14 خطوة بخطوة',
        'حل المعادلة التربيعية x² - 5x + 6 = 0',
        'أساسيات التفاضل والمشتقة الأولى مع أمثلة',
      ],
    ),
    TutorSubjectItem(
      id: 'english',
      label: 'إنجليزي',
      icon: Icons.translate_rounded,
      accent: Color(0xFF81C995),
      tracks: {'scientific', 'literary'},
      hint: 'اكتب القاعدة أو الجملة الإنجليزية التي تريد شرحها ونطقها...',
      quickTopics: [
        'الفرق بين Present Simple و Present Continuous',
        'أهم 5 جمل إنجليزية للمحادثة اليومية',
        'شرح قاعدة Passive Voice بأمثلة مبسطة',
      ],
    ),
    TutorSubjectItem(
      id: 'physics',
      label: 'فيزياء',
      icon: Icons.bolt_rounded,
      accent: Color(0xFFC58AF9),
      tracks: {'scientific'},
      hint: 'اكتب قانون الفيزياء أو المسألة الحسابية التي تريد حلها...',
      quickTopics: [
        'قانون نيوتن الثاني للحركة بأمثلة محلولة',
        'قانون أوم وحساب المقاومات على التوالي والتوازي',
        'الفرق بين الشغل والطاقة الحركية وطاقة الوضع',
      ],
    ),
    TutorSubjectItem(
      id: 'chemistry',
      label: 'كيمياء',
      icon: Icons.science_rounded,
      accent: Color(0xFF78D9EC),
      tracks: {'scientific'},
      hint: 'اكتب المعادلة الكيميائية أو الدرس الذي تريد تبسيطه...',
      quickTopics: [
        'موازنة المعادلات الكيميائية خطوة بخطوة',
        'الفرق بين الرابطة الأيونية والتساهمية',
        'الأحماض والقواعد ومقياس الرقم الهيدروجيني pH',
      ],
    ),
    TutorSubjectItem(
      id: 'biology',
      label: 'أحياء',
      icon: Icons.biotech_rounded,
      accent: Color(0xFF80CBC4),
      tracks: {'scientific'},
      hint: 'اكتب الجهاز الحيوي أو العملية الخلوية التي تريد شرحها...',
      quickTopics: [
        'عملية البناء الضوئي في النباتات ومراحلها',
        'الفرق بين الانقسام المتساوي والانقسام المنصف',
        'تركيب الحمض النووي DNA ووظيفته في الوراثة',
      ],
    ),
    TutorSubjectItem(
      id: 'coding',
      label: 'حاسوب وبرمجة',
      icon: Icons.code_rounded,
      accent: Color(0xFF90CAF9),
      tracks: {'scientific'},
      hint: 'اكتب المفهوم البرمجي أو الكود الذي تريد شرحه...',
      quickTopics: [
        'شرح الدوال والحلقات في بايثون للمبتدئين',
        'أساسيات قواعد البيانات والمفتاح الأساسي',
      ],
    ),
    TutorSubjectItem(
      id: 'history',
      label: 'تاريخ',
      icon: Icons.account_balance_rounded,
      accent: Color(0xFFFFAB91),
      tracks: {'literary'},
      hint: 'اكتب الحدث التاريخي أو الحقبة التي تريد تلخيصها...',
      quickTopics: [
        'أسباب ونتائج قيام الحضارة الإسلامية في الأندلس',
        'تلخيص أهم أحداث الثورة الصناعية وتأثيرها',
      ],
    ),
    TutorSubjectItem(
      id: 'geography',
      label: 'جغرافيا',
      icon: Icons.public_rounded,
      accent: Color(0xFFA5D6A7),
      tracks: {'literary'},
      hint: 'اكتب الظاهرة الجغرافية أو الإقليم الذي تريد دراسته...',
      quickTopics: [
        'العوامل المؤثرة في المناخ وتوزيع الأمطار',
        'مقارنة بين خطوط الطول ودوائر العرض وفائدتها',
      ],
    ),
    TutorSubjectItem(
      id: 'islamic',
      label: 'دراسات إسلامية',
      icon: Icons.auto_stories_rounded,
      accent: Color(0xFFF48FB1),
      tracks: {'literary'},
      hint: 'اكتب درس الفقه أو التفسير أو السيرة الذي تريد مراجعته...',
      quickTopics: [
        'أركان الإسلام والإيمان والفرق بينهما',
        'مقاصد الشريعة الإسلامية الخمسة بأمثلة',
      ],
    ),
    TutorSubjectItem(
      id: 'philosophy',
      label: 'فلسفة ومنطق',
      icon: Icons.psychology_rounded,
      accent: Color(0xFFCE93D8),
      tracks: {'literary'},
      hint: 'اكتب القاعدة المنطقية أو المدرسة الفلسفية المطلوبة...',
      quickTopics: [
        'الفرق بين الاستنباط والاستقراء في المنطق',
        'خطوات التفكير العلمي الناقد وحل المشكلات',
      ],
    ),
  ];

  static const List<UniversityFacultyGroup> universityFaculties = [
    UniversityFacultyGroup(
      id: 'all',
      label: 'جميع التخصصات',
      icon: Icons.apps_rounded,
      accent: Color(0xFFA8C7FA),
    ),
    UniversityFacultyGroup(
      id: 'medical',
      label: 'الطب والصحية',
      icon: Icons.local_hospital_rounded,
      accent: Color(0xFFF28B82),
    ),
    UniversityFacultyGroup(
      id: 'engineering',
      label: 'الهندسة والعمارة',
      icon: Icons.engineering_rounded,
      accent: Color(0xFF78D9EC),
    ),
    UniversityFacultyGroup(
      id: 'computing',
      label: 'الحاسوب والتقنية',
      icon: Icons.computer_rounded,
      accent: Color(0xFFA8C7FA),
    ),
    UniversityFacultyGroup(
      id: 'science',
      label: 'العلوم الأساسية',
      icon: Icons.science_rounded,
      accent: Color(0xFFC58AF9),
    ),
    UniversityFacultyGroup(
      id: 'business_law',
      label: 'الأعمال والقانون',
      icon: Icons.gavel_rounded,
      accent: Color(0xFFFDD663),
    ),
    UniversityFacultyGroup(
      id: 'humanities',
      label: 'الآداب والتربية',
      icon: Icons.menu_book_rounded,
      accent: Color(0xFF81C995),
    ),
    UniversityFacultyGroup(
      id: 'agri_arts',
      label: 'الزراعة والفنون',
      icon: Icons.palette_rounded,
      accent: Color(0xFFFFAB91),
    ),
  ];

  static const List<UniversityMajorItem> universityMajors = [
    // الطب والعلوم الصحية
    UniversityMajorItem(
      id: 'medicine',
      label: 'الطب البشري والجراحة',
      facultyId: 'medical',
      facultyLabel: 'الطب والصحية',
      icon: Icons.medical_services_rounded,
      accent: Color(0xFFF28B82),
      backendSubject: 'science',
      quickTopics: [
        'تشريح وفسيولوجيا القلب والدورة الدموية الكبرى',
        'آلية عمل المضادات الحيوية ومقاومة البكتيريا',
      ],
    ),
    UniversityMajorItem(
      id: 'dentistry',
      label: 'طب الأسنان',
      facultyId: 'medical',
      facultyLabel: 'الطب والصحية',
      icon: Icons.healing_rounded,
      accent: Color(0xFFF28B82),
      backendSubject: 'science',
      quickTopics: [
        'تشريح السن ومراحل تكوّن التسوس والوقاية منه',
        'أساسيات التخدير الموضعي في طب الأسنان',
      ],
    ),
    UniversityMajorItem(
      id: 'pharmacy',
      label: 'الصيدلة',
      facultyId: 'medical',
      facultyLabel: 'الطب والصحية',
      icon: Icons.medication_rounded,
      accent: Color(0xFFF28B82),
      backendSubject: 'science',
      quickTopics: [
        'مبادئ الحرائك الدوائية ADME (الامتصاص والتوزيع والأيض والإخراج)',
        'التفاعلات الدوائية الشائعة وكيفية تجنبها',
      ],
    ),
    UniversityMajorItem(
      id: 'nursing',
      label: 'التمريض',
      facultyId: 'medical',
      facultyLabel: 'الطب والصحية',
      icon: Icons.favorite_rounded,
      accent: Color(0xFFF28B82),
      backendSubject: 'science',
      quickTopics: [
        'قياس العلامات الحيوية وتفسير القيم الطبيعية وغير الطبيعية',
        'مبادئ ضبط العدوى والرعاية التمريضية للمريض',
      ],
    ),
    UniversityMajorItem(
      id: 'med_lab',
      label: 'المختبرات الطبية',
      facultyId: 'medical',
      facultyLabel: 'الطب والصحية',
      icon: Icons.biotech_rounded,
      accent: Color(0xFFF28B82),
      backendSubject: 'science',
      quickTopics: [
        'تفسير تحليل صورة الدم الكاملة CBC',
        'أساسيات الزراعة البكتيرية وصبغة جرام',
      ],
    ),
    UniversityMajorItem(
      id: 'physio',
      label: 'العلاج الطبيعي',
      facultyId: 'medical',
      facultyLabel: 'الطب والصحية',
      icon: Icons.accessibility_new_rounded,
      accent: Color(0xFFF28B82),
      backendSubject: 'science',
      quickTopics: [
        'ميكانيكا حركة المفصل وإعادة تأهيل إصابات الركبة',
        'الفرق بين التمارين العلاجية الهوائية والمقاومة',
      ],
    ),
    UniversityMajorItem(
      id: 'nutrition',
      label: 'التغذية العلاجية',
      facultyId: 'medical',
      facultyLabel: 'الطب والصحية',
      icon: Icons.restaurant_menu_rounded,
      accent: Color(0xFFF28B82),
      backendSubject: 'science',
      quickTopics: [
        'حساب السعرات الحرارية ومعدل الأيض الأساسي BMR',
        'التغذية المناسبة لمرضى السكري وارتفاع ضغط الدم',
      ],
    ),
    UniversityMajorItem(
      id: 'public_health',
      label: 'الصحة العامة والوبائيات',
      facultyId: 'medical',
      facultyLabel: 'الطب والصحية',
      icon: Icons.health_and_safety_rounded,
      accent: Color(0xFFF28B82),
      backendSubject: 'science',
      quickTopics: [
        'الفرق بين معدل الحدوث ومعدل الانتشار في علم الأوبئة',
        'تصميم الدراسات الوبائية المقطعية ودراسات الحالات والشواهد',
      ],
    ),

    // الهندسة والعمارة
    UniversityMajorItem(
      id: 'civil_eng',
      label: 'الهندسة المدنية',
      facultyId: 'engineering',
      facultyLabel: 'الهندسة والعمارة',
      icon: Icons.location_city_rounded,
      accent: Color(0xFF78D9EC),
      backendSubject: 'math',
      quickTopics: [
        'رسم مخططات قوى القص والعزم للكمرات البسيطة',
        'مبادئ تصميم الخرسانة المسلحة ومقاومة الضغط',
      ],
    ),
    UniversityMajorItem(
      id: 'electrical_eng',
      label: 'الهندسة الكهربائية',
      facultyId: 'engineering',
      facultyLabel: 'الهندسة والعمارة',
      icon: Icons.electrical_services_rounded,
      accent: Color(0xFF78D9EC),
      backendSubject: 'science',
      quickTopics: [
        'قوانين كيرشوف لتحليل الدوائر الكهربائية',
        'تحليل دوائر التيار المتردد والممانعة المركبة',
      ],
    ),
    UniversityMajorItem(
      id: 'telecom_eng',
      label: 'هندسة الاتصالات والإلكترونيات',
      facultyId: 'engineering',
      facultyLabel: 'الهندسة والعمارة',
      icon: Icons.cell_tower_rounded,
      accent: Color(0xFF78D9EC),
      backendSubject: 'science',
      quickTopics: [
        'تحويل فورييه وتحليل الإشارات في نطاق التردد',
        'الفرق بين التضمين AM و FM في أنظمة الاتصالات',
      ],
    ),
    UniversityMajorItem(
      id: 'mechanical_eng',
      label: 'الهندسة الميكانيكية',
      facultyId: 'engineering',
      facultyLabel: 'الهندسة والعمارة',
      icon: Icons.precision_manufacturing_rounded,
      accent: Color(0xFF78D9EC),
      backendSubject: 'science',
      quickTopics: [
        'القانون الأول والثاني للديناميكا الحرارية',
        'مبادئ الإجهاد والانفعال في مقاومة المواد',
      ],
    ),
    UniversityMajorItem(
      id: 'chemical_eng',
      label: 'الهندسة الكيميائية',
      facultyId: 'engineering',
      facultyLabel: 'الهندسة والعمارة',
      icon: Icons.factory_rounded,
      accent: Color(0xFF78D9EC),
      backendSubject: 'science',
      quickTopics: [
        'موازنات المادة والطاقة في العمليات الصناعية',
        'أساسيات انتقال الحرارة والكتلة في المبادلات',
      ],
    ),
    UniversityMajorItem(
      id: 'industrial_eng',
      label: 'الهندسة الصناعية',
      facultyId: 'engineering',
      facultyLabel: 'الهندسة والعمارة',
      icon: Icons.analytics_rounded,
      accent: Color(0xFF78D9EC),
      backendSubject: 'math',
      quickTopics: [
        'بحوث العمليات والبرمجة الخطية لتعظيم الإنتاج',
        'ضبط الجودة الإحصائي ومخططات سيكس سيجما',
      ],
    ),
    UniversityMajorItem(
      id: 'architecture',
      label: 'الهندسة المعمارية',
      facultyId: 'engineering',
      facultyLabel: 'الهندسة والعمارة',
      icon: Icons.architecture_rounded,
      accent: Color(0xFF78D9EC),
      backendSubject: 'general',
      quickTopics: [
        'مبادئ التصميم المعماري المستدام والإضاءة الطبيعية',
        'تحليل الموقع وتوزيع الفراغات الوظيفية',
      ],
    ),
    UniversityMajorItem(
      id: 'mechatronics',
      label: 'هندسة الميكاترونكس',
      facultyId: 'engineering',
      facultyLabel: 'الهندسة والعمارة',
      icon: Icons.smart_toy_rounded,
      accent: Color(0xFF78D9EC),
      backendSubject: 'coding',
      quickTopics: [
        'أنظمة التحكم الآلي PID وتطبيقاتها في الروبوتات',
        'ربط الحساسات والمشغلات بالمتحكمات الدقيقة',
      ],
    ),
    UniversityMajorItem(
      id: 'petroleum_eng',
      label: 'هندسة البترول والتعدين',
      facultyId: 'engineering',
      facultyLabel: 'الهندسة والعمارة',
      icon: Icons.oil_barrel_rounded,
      accent: Color(0xFF78D9EC),
      backendSubject: 'science',
      quickTopics: [
        'خصائص المكامن البترولية والمسامية والنفاذية',
        'مراحل الحفر والاستكشاف واستخراج النفط',
      ],
    ),

    // الحاسوب والتقنية
    UniversityMajorItem(
      id: 'cs',
      label: 'علوم الحاسوب',
      facultyId: 'computing',
      facultyLabel: 'الحاسوب والتقنية',
      icon: Icons.code_rounded,
      accent: Color(0xFFA8C7FA),
      backendSubject: 'coding',
      quickTopics: [
        'تحليل التعقيد الزمني Big-O وهياكل البيانات الأساسية',
        'خوارزميات البحث والترتيب (Merge Sort و Quick Sort)',
      ],
    ),
    UniversityMajorItem(
      id: 'software_eng',
      label: 'هندسة البرمجيات',
      facultyId: 'computing',
      facultyLabel: 'الحاسوب والتقنية',
      icon: Icons.developer_mode_rounded,
      accent: Color(0xFFA8C7FA),
      backendSubject: 'coding',
      quickTopics: [
        'مبادئ SOLID وأنماط التصميم البرمجي الشائعة',
        'مراحل دورة حياة تطوير البرمجيات ومنهجية Agile',
      ],
    ),
    UniversityMajorItem(
      id: 'it',
      label: 'تقنية المعلومات',
      facultyId: 'computing',
      facultyLabel: 'الحاسوب والتقنية',
      icon: Icons.dns_rounded,
      accent: Color(0xFFA8C7FA),
      backendSubject: 'coding',
      quickTopics: [
        'طبقات نموذج OSI وبروتوكولات TCP/IP الأساسية',
        'تصميم قواعد البيانات العلائقية والتطبيع Normalization',
      ],
    ),
    UniversityMajorItem(
      id: 'ai_ds',
      label: 'الذكاء الاصطناعي وعلوم البيانات',
      facultyId: 'computing',
      facultyLabel: 'الحاسوب والتقنية',
      icon: Icons.auto_awesome_rounded,
      accent: Color(0xFFA8C7FA),
      backendSubject: 'coding',
      quickTopics: [
        'الفرق بين التعلّم الخاضع للإشراف وغير الخاضع للإشراف',
        'مبدأ عمل الشبكات العصبية والانحدار التدرّجي',
      ],
    ),
    UniversityMajorItem(
      id: 'cybersecurity',
      label: 'الأمن السيبراني',
      facultyId: 'computing',
      facultyLabel: 'الحاسوب والتقنية',
      icon: Icons.security_rounded,
      accent: Color(0xFFA8C7FA),
      backendSubject: 'coding',
      quickTopics: [
        'الفرق بين التشفير المتماثل وغير المتماثل والتوقيع الرقمي',
        'مبادئ مثلث الحماية CIA وأشهر ثغرات الويب OWASP',
      ],
    ),
    UniversityMajorItem(
      id: 'networks',
      label: 'الشبكات والحوسبة السحابية',
      facultyId: 'computing',
      facultyLabel: 'الحاسوب والتقنية',
      icon: Icons.cloud_rounded,
      accent: Color(0xFFA8C7FA),
      backendSubject: 'coding',
      quickTopics: [
        'تقسيم الشبكات الفرعية Subnetting بخطوات بسيطة',
        'مقارنة نماذج الحوسبة السحابية IaaS و PaaS و SaaS',
      ],
    ),

    // العلوم الأساسية
    UniversityMajorItem(
      id: 'univ_math',
      label: 'الرياضيات',
      facultyId: 'science',
      facultyLabel: 'العلوم الأساسية',
      icon: Icons.functions_rounded,
      accent: Color(0xFFC58AF9),
      backendSubject: 'math',
      quickTopics: [
        'القيم الذاتية والمتجهات الذاتية في الجبر الخطي',
        'طرق حل المعادلات التفاضلية العادية من الرتبة الأولى',
      ],
    ),
    UniversityMajorItem(
      id: 'statistics',
      label: 'الإحصاء والعلوم الاكتوارية',
      facultyId: 'science',
      facultyLabel: 'العلوم الأساسية',
      icon: Icons.bar_chart_rounded,
      accent: Color(0xFFC58AF9),
      backendSubject: 'math',
      quickTopics: [
        'التوزيع الطبيعي واختبارات الفرضيات وقيمة p-value',
        'الارتباط والانحدار الخطي البسيط بأمثلة',
      ],
    ),
    UniversityMajorItem(
      id: 'univ_physics',
      label: 'الفيزياء',
      facultyId: 'science',
      facultyLabel: 'العلوم الأساسية',
      icon: Icons.bolt_rounded,
      accent: Color(0xFFC58AF9),
      backendSubject: 'science',
      quickTopics: [
        'معادلات ماكسويل ومعناها الفيزيائي المبسط',
        'مبادئ ميكانيكا الكم ومعادلة شرودنجر',
      ],
    ),
    UniversityMajorItem(
      id: 'univ_chemistry',
      label: 'الكيمياء',
      facultyId: 'science',
      facultyLabel: 'العلوم الأساسية',
      icon: Icons.science_rounded,
      accent: Color(0xFFC58AF9),
      backendSubject: 'science',
      quickTopics: [
        'تسمية المركبات العضوية وفق نظام IUPAC',
        'قوانين سرعة التفاعل الكيميائي والاتزان',
      ],
    ),
    UniversityMajorItem(
      id: 'univ_biology',
      label: 'الأحياء والتقنية الحيوية',
      facultyId: 'science',
      facultyLabel: 'العلوم الأساسية',
      icon: Icons.biotech_rounded,
      accent: Color(0xFFC58AF9),
      backendSubject: 'science',
      quickTopics: [
        'تقنية تفاعل البوليميراز المتسلسل PCR وتطبيقاتها',
        'تنظيم التعبير الجيني وتخليق البروتين في الخلية',
      ],
    ),
    UniversityMajorItem(
      id: 'geology',
      label: 'الجيولوجيا وعلوم الأرض',
      facultyId: 'science',
      facultyLabel: 'العلوم الأساسية',
      icon: Icons.terrain_rounded,
      accent: Color(0xFFC58AF9),
      backendSubject: 'science',
      quickTopics: [
        'دورة الصخور والفرق بين النارية والرسوبية والمتحولة',
        'نظرية تكتونية الصفائح ونشأة الزلازل والبراكين',
      ],
    ),

    // الأعمال والقانون
    UniversityMajorItem(
      id: 'business_admin',
      label: 'إدارة الأعمال',
      facultyId: 'business_law',
      facultyLabel: 'الأعمال والقانون',
      icon: Icons.business_center_rounded,
      accent: Color(0xFFFDD663),
      backendSubject: 'general',
      quickTopics: [
        'التحليل الرباعي SWOT والتخطيط الاستراتيجي للشركات',
        'وظائف الإدارة الأربع ومبادئ القيادة الفعّالة',
      ],
    ),
    UniversityMajorItem(
      id: 'accounting',
      label: 'المحاسبة',
      facultyId: 'business_law',
      facultyLabel: 'الأعمال والقانون',
      icon: Icons.receipt_long_rounded,
      accent: Color(0xFFFDD663),
      backendSubject: 'math',
      quickTopics: [
        'إعداد القيود المحاسبية والميزانية العمومية',
        'الفرق بين قائمة الدخل وقائمة التدفقات النقدية',
      ],
    ),
    UniversityMajorItem(
      id: 'finance',
      label: 'المالية والمصارف',
      facultyId: 'business_law',
      facultyLabel: 'الأعمال والقانون',
      icon: Icons.account_balance_wallet_rounded,
      accent: Color(0xFFFDD663),
      backendSubject: 'math',
      quickTopics: [
        'القيمة الزمنية للنقود وحساب صافي القيمة الحالية NPV',
        'مبادئ إدارة المحافظ الاستثمارية وتوزيع المخاطر',
      ],
    ),
    UniversityMajorItem(
      id: 'marketing',
      label: 'التسويق',
      facultyId: 'business_law',
      facultyLabel: 'الأعمال والقانون',
      icon: Icons.campaign_rounded,
      accent: Color(0xFFFDD663),
      backendSubject: 'general',
      quickTopics: [
        'المزيج التسويقي 4Ps واستراتيجيات التسعير',
        'تحليل سلوك المستهلك وبناء العلامة التجارية',
      ],
    ),
    UniversityMajorItem(
      id: 'economics',
      label: 'الاقتصاد والعلوم السياسية',
      facultyId: 'business_law',
      facultyLabel: 'الأعمال والقانون',
      icon: Icons.trending_up_rounded,
      accent: Color(0xFFFDD663),
      backendSubject: 'general',
      quickTopics: [
        'قانون العرض والطلب ونقطة التوازن في السوق',
        'السياسة النقدية والمالية وأثرهما على التضخم',
      ],
    ),
    UniversityMajorItem(
      id: 'law',
      label: 'القانون والحقوق',
      facultyId: 'business_law',
      facultyLabel: 'الأعمال والقانون',
      icon: Icons.gavel_rounded,
      accent: Color(0xFFFDD663),
      backendSubject: 'general',
      quickTopics: [
        'أركان العقد الصحيح وبطلانه في القانون المدني',
        'الفرق بين القانون العام والقانون الخاص بأمثلة',
      ],
    ),
    UniversityMajorItem(
      id: 'supply_chain',
      label: 'سلاسل الإمداد والموارد البشرية',
      facultyId: 'business_law',
      facultyLabel: 'الأعمال والقانون',
      icon: Icons.local_shipping_rounded,
      accent: Color(0xFFFDD663),
      backendSubject: 'general',
      quickTopics: [
        'إدارة المخزون ونموذج الكمية الاقتصادية للطلب EOQ',
        'أساسيات الاستقطاب وتقييم الأداء في الموارد البشرية',
      ],
    ),

    // الآداب والتربية والإنسانيات
    UniversityMajorItem(
      id: 'univ_arabic',
      label: 'اللغة العربية وآدابها',
      facultyId: 'humanities',
      facultyLabel: 'الآداب والتربية',
      icon: Icons.menu_book_rounded,
      accent: Color(0xFF81C995),
      backendSubject: 'general',
      quickTopics: [
        'مناهج النقد الأدبي الحديث وتطبيقاتها على النص الشعري',
        'أبواب النحو العربي ومسائل الإعراب المتقدمة',
      ],
    ),
    UniversityMajorItem(
      id: 'translation',
      label: 'اللغة الإنجليزية والترجمة',
      facultyId: 'humanities',
      facultyLabel: 'الآداب والتربية',
      icon: Icons.translate_rounded,
      accent: Color(0xFF81C995),
      backendSubject: 'english',
      quickTopics: [
        'استراتيجيات الترجمة القانونية والإعلامية من الإنجليزية للعربية',
        'مقدمة في علم اللغويات التطبيقي والصوتيات',
      ],
    ),
    UniversityMajorItem(
      id: 'media',
      label: 'الإعلام والصحافة',
      facultyId: 'humanities',
      facultyLabel: 'الآداب والتربية',
      icon: Icons.newspaper_rounded,
      accent: Color(0xFF81C995),
      backendSubject: 'general',
      quickTopics: [
        'قالب الهرم المقلوب في كتابة الخبر الصحفي',
        'نظريات الاتصال الجماهيري وتأثير الإعلام الرقمي',
      ],
    ),
    UniversityMajorItem(
      id: 'education',
      label: 'التربية وطرق التدريس',
      facultyId: 'humanities',
      facultyLabel: 'الآداب والتربية',
      icon: Icons.school_rounded,
      accent: Color(0xFF81C995),
      backendSubject: 'general',
      quickTopics: [
        'تصنيف بلوم للأهداف التعليمية وكيفية صياغتها',
        'استراتيجيات التعلّم النشط والتقويم البنائي',
      ],
    ),
    UniversityMajorItem(
      id: 'psychology',
      label: 'علم النفس وعلم الاجتماع',
      facultyId: 'humanities',
      facultyLabel: 'الآداب والتربية',
      icon: Icons.psychology_rounded,
      accent: Color(0xFF81C995),
      backendSubject: 'general',
      quickTopics: [
        'مقارنة بين المدرسة السلوكية والمعرفية في علم النفس',
        'مناهج البحث الاجتماعي وتصميم الاستبيانات',
      ],
    ),
    UniversityMajorItem(
      id: 'sharia',
      label: 'الشريعة والدراسات الإسلامية',
      facultyId: 'humanities',
      facultyLabel: 'الآداب والتربية',
      icon: Icons.auto_stories_rounded,
      accent: Color(0xFF81C995),
      backendSubject: 'general',
      quickTopics: [
        'أصول الفقه ومصادر التشريع المتفق عليها والمختلف فيها',
        'القواعد الفقهية الخمس الكبرى وتطبيقاتها المعاصرة',
      ],
    ),

    // الزراعة والفنون
    UniversityMajorItem(
      id: 'agriculture',
      label: 'العلوم الزراعية',
      facultyId: 'agri_arts',
      facultyLabel: 'الزراعة والفنون',
      icon: Icons.eco_rounded,
      accent: Color(0xFFFFAB91),
      backendSubject: 'science',
      quickTopics: [
        'خصوبة التربة وتوازن العناصر الغذائية للنباتات',
        'أنظمة الري الحديث وترشيد المياه الزراعية',
      ],
    ),
    UniversityMajorItem(
      id: 'veterinary',
      label: 'الطب البيطري',
      facultyId: 'agri_arts',
      facultyLabel: 'الزراعة والفنون',
      icon: Icons.pets_rounded,
      accent: Color(0xFFFFAB91),
      backendSubject: 'science',
      quickTopics: [
        'أساسيات الأمراض المشتركة بين الإنسان والحيوان',
        'مبادئ التغذية والرعاية الصحية للحيوانات',
      ],
    ),
    UniversityMajorItem(
      id: 'fine_arts',
      label: 'الفنون الجميلة والتصميم الجرافيكي',
      facultyId: 'agri_arts',
      facultyLabel: 'الزراعة والفنون',
      icon: Icons.palette_rounded,
      accent: Color(0xFFFFAB91),
      backendSubject: 'general',
      quickTopics: [
        'نظرية الألوان والتباين والتسلسل البصري في التصميم',
        'قواعد التكوين الفني والتوازن في الأعمال البصرية',
      ],
    ),
  ];

  static List<TutorSubjectItem> secondarySubjectsForTrack(String track) {
    if (track == 'all') return secondarySubjects;
    return secondarySubjects
        .where((item) => item.tracks.contains(track))
        .toList(growable: false);
  }

  static List<UniversityMajorItem> filterUniversityMajors({
    required String facultyId,
    required String query,
    bool english = false,
  }) {
    final clean = query.trim().toLowerCase();
    return universityMajors.where((m) {
      final matchesFaculty = facultyId == 'all' || m.facultyId == facultyId;
      if (!matchesFaculty) return false;
      if (clean.isEmpty) return true;
      return m.label.toLowerCase().contains(clean) ||
          m.facultyLabel.toLowerCase().contains(clean) ||
          majorLabel(m, english).toLowerCase().contains(clean) ||
          facultyLabelById(m.facultyId, english).toLowerCase().contains(clean);
    }).toList(growable: false);
  }

  static String stageLabel(String id, bool en) {
    if (!en) {
      return stageLevels
          .firstWhere((e) => e.$1 == id, orElse: () => stageLevels[1])
          .$2;
    }
    return switch (id) {
      'beginner' => 'Primary / Basic',
      'advanced' => 'University',
      _ => 'Secondary',
    };
  }

  static String stageFullName(String id, bool en) => en
      ? switch (id) {
          'beginner' => 'Primary Stage',
          'advanced' => 'University Stage',
          _ => 'Secondary Stage',
        }
      : switch (id) {
          'beginner' => 'المرحلة الابتدائية',
          'advanced' => 'المرحلة الجامعية',
          _ => 'المرحلة الثانوية',
        };

  static String trackLabel(String id, bool en) {
    if (!en) {
      return secondaryTracks
          .firstWhere((e) => e.$1 == id, orElse: () => secondaryTracks.first)
          .$2;
    }
    return switch (id) {
      'scientific' => 'Scientific Track',
      'literary' => 'Literary Track',
      _ => 'All',
    };
  }

  static String explainStyleLabel(String id, bool en) {
    final found = explainStyles.firstWhere(
      (e) => e.$1 == id,
      orElse: () => explainStyles.first,
    );
    if (!en) return found.$2;
    return switch (id) {
      'concise' => 'Concise Summary',
      'simple' => 'Super Simple',
      'deep' => 'In-Depth',
      'examples' => 'With Examples',
      'mindmap' => 'Concept Map',
      _ => 'Step by Step',
    };
  }

  static String explainStyleActionLabel(String id, bool en) {
    final found = explainStyles.firstWhere(
      (e) => e.$1 == id,
      orElse: () => explainStyles.first,
    );
    if (!en) return found.$3;
    return switch (id) {
      'concise' => 'Summarize Briefly',
      'simple' => 'Explain Simply',
      'deep' => 'Explain in Depth',
      'examples' => 'Explain with Examples',
      'mindmap' => 'Build Concept Map',
      _ => 'Explain Step by Step',
    };
  }

  static String explainMoreModeLabel(String id, bool en) {
    final found = explainMoreModes.firstWhere(
      (e) => e.$1 == id,
      orElse: () => explainMoreModes.first,
    );
    if (!en) return found.$2;
    return switch (id) {
      'example' => 'Another Example',
      'analogy' => 'Use an Analogy',
      'deeper' => 'Go Deeper',
      'concise' => 'Quick Summary',
      _ => 'Make It Simpler',
    };
  }

  static const Map<String, String> _primarySuggestionsEn = {
    'اللغة العربية': 'Arabic Language',
    'الرياضيات': 'Mathematics',
    'العلوم': 'Science',
    'اللغة الإنجليزية': 'English Language',
    'التربية الإسلامية': 'Islamic Studies',
    'الدراسات الاجتماعية': 'Social Studies',
    'المهارات الرقمية': 'Digital Skills',
  };

  static String primarySuggestionLabel(String ar, bool en) =>
      en ? (_primarySuggestionsEn[ar] ?? ar) : ar;

  static const Map<String, String> _secondaryLabelsEn = {
    'arabic': 'Arabic',
    'math': 'Mathematics',
    'english': 'English',
    'physics': 'Physics',
    'chemistry': 'Chemistry',
    'biology': 'Biology',
    'coding': 'CS & Coding',
    'history': 'History',
    'geography': 'Geography',
    'islamic': 'Islamic Studies',
    'philosophy': 'Philosophy & Logic',
  };

  static const Map<String, String> _secondaryHintsEn = {
    'arabic': 'Type an Arabic grammar, rhetoric, or literature lesson...',
    'math': 'Type a math problem here, e.g. 2x + 6 = 14',
    'english': 'Type an English grammar rule or sentence to explain & pronounce...',
    'physics': 'Type a physics law or calculation problem to solve...',
    'chemistry': 'Type a chemical equation or lesson to simplify...',
    'biology': 'Type a biological system or cellular process to explain...',
    'coding': 'Type a programming concept or code snippet to explain...',
    'history': 'Type a historical event or era to summarize...',
    'geography': 'Type a geographical phenomenon or region to study...',
    'islamic': 'Type a lesson in Fiqh, Tafsir, or Seerah to review...',
    'philosophy': 'Type a logic rule or philosophical school to explore...',
  };

  static const Map<String, List<String>> _secondaryQuickTopicsEn = {
    'arabic': [
      'Conjugation of Arabic present-tense verbs (nominative, subjunctive, jussive)',
      'Difference between simile and metaphor with clear examples',
      'Subject and predicate sentence structure and types',
    ],
    'math': [
      'Solve the equation 2x + 6 = 14 step by step',
      'Solve the quadratic equation x² - 5x + 6 = 0',
      'Basics of differentiation and the first derivative with examples',
    ],
    'english': [
      'Difference between Present Simple and Present Continuous',
      'Top 5 English sentences for daily conversation',
      'Passive Voice rules explained with simple examples',
    ],
    'physics': [
      'Newton’s second law of motion with solved examples',
      'Ohm’s law and calculating series vs parallel resistors',
      'Difference between work, kinetic energy, and potential energy',
    ],
    'chemistry': [
      'Balancing chemical equations step by step',
      'Difference between ionic and covalent bonding',
      'Acids, bases, and the pH scale explained',
    ],
    'biology': [
      'Photosynthesis in plants and its main stages',
      'Difference between mitosis and meiosis',
      'DNA structure and its role in genetics',
    ],
    'coding': [
      'Functions and loops in Python for beginners',
      'Database basics and primary keys',
    ],
    'history': [
      'Causes and impact of the Islamic civilization in Andalusia',
      'Summary of the Industrial Revolution and its key events',
    ],
    'geography': [
      'Factors affecting climate and rainfall distribution',
      'Latitude vs longitude lines and how they work',
    ],
    'islamic': [
      'Pillars of Islam and Iman and the difference between them',
      'The five objectives of Islamic law (Maqasid al-Shariah)',
    ],
    'philosophy': [
      'Difference between deduction and induction in logic',
      'Steps of scientific critical thinking and problem solving',
    ],
  };

  static String subjectLabel(TutorSubjectItem item, bool en) =>
      en ? (_secondaryLabelsEn[item.id] ?? item.label) : item.label;

  static String subjectHint(TutorSubjectItem item, bool en) =>
      en ? (_secondaryHintsEn[item.id] ?? item.hint) : item.hint;

  static List<String> subjectQuickTopics(TutorSubjectItem item, bool en) =>
      en ? (_secondaryQuickTopicsEn[item.id] ?? item.quickTopics) : item.quickTopics;

  static const Map<String, String> _facultyLabelsEn = {
    'all': 'All Majors',
    'medical': 'Medicine & Health',
    'engineering': 'Engineering & Arch',
    'computing': 'Computing & IT',
    'science': 'Basic Sciences',
    'business_law': 'Business & Law',
    'humanities': 'Arts & Education',
    'agri_arts': 'Agri & Fine Arts',
  };

  static String facultyLabel(UniversityFacultyGroup f, bool en) =>
      en ? (_facultyLabelsEn[f.id] ?? f.label) : f.label;

  static String facultyLabelById(String id, bool en) {
    if (en) return _facultyLabelsEn[id] ?? id;
    return universityFaculties
        .firstWhere((f) => f.id == id, orElse: () => universityFaculties.first)
        .label;
  }

  static const Map<String, String> _majorLabelsEn = {
    'medicine': 'Medicine & Surgery',
    'dentistry': 'Dentistry',
    'pharmacy': 'Pharmacy',
    'nursing': 'Nursing',
    'med_lab': 'Medical Laboratories',
    'physio': 'Physical Therapy',
    'nutrition': 'Clinical Nutrition',
    'public_health': 'Public Health & Epidemiology',
    'civil_eng': 'Civil Engineering',
    'electrical_eng': 'Electrical Engineering',
    'telecom_eng': 'Telecom & Electronics Eng',
    'mechanical_eng': 'Mechanical Engineering',
    'chemical_eng': 'Chemical Engineering',
    'industrial_eng': 'Industrial Engineering',
    'architecture': 'Architecture',
    'mechatronics': 'Mechatronics Engineering',
    'petroleum_eng': 'Petroleum & Mining Eng',
    'cs': 'Computer Science',
    'software_eng': 'Software Engineering',
    'it': 'Information Technology',
    'ai_ds': 'AI & Data Science',
    'cybersecurity': 'Cybersecurity',
    'networks': 'Networks & Cloud Computing',
    'univ_math': 'Mathematics',
    'statistics': 'Statistics & Actuarial Sci',
    'univ_physics': 'Physics',
    'univ_chemistry': 'Chemistry',
    'univ_biology': 'Biology & Biotechnology',
    'geology': 'Geology & Earth Sciences',
    'business_admin': 'Business Administration',
    'accounting': 'Accounting',
    'finance': 'Finance & Banking',
    'marketing': 'Marketing',
    'economics': 'Economics & Political Sci',
    'law': 'Law & Legal Studies',
    'supply_chain': 'Supply Chain & HR',
    'univ_arabic': 'Arabic Language & Lit',
    'translation': 'English & Translation',
    'media': 'Media & Journalism',
    'education': 'Education & Teaching',
    'psychology': 'Psychology & Sociology',
    'sharia': 'Sharia & Islamic Studies',
    'agriculture': 'Agricultural Sciences',
    'veterinary': 'Veterinary Medicine',
    'fine_arts': 'Fine Arts & Graphic Design',
  };

  static String majorLabel(UniversityMajorItem m, bool en) =>
      en ? (_majorLabelsEn[m.id] ?? m.label) : m.label;

  static List<String> majorQuickTopics(UniversityMajorItem m, bool en) {
    if (!en) return m.quickTopics;
    final name = majorLabel(m, true);
    return [
      'Core foundations and key concepts of $name',
      'Essential exam terms and solved examples in $name',
    ];
  }
}
