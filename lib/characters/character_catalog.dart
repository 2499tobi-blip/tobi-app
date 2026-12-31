import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum CharacterVisualStyle {
  tobiHero,
  nouraScholar,
  kodaCyber,
  hakeemSage,
  rawiStoryteller,
  lulwaTutor,
  aishaStrategist,
  zaynBuddy,
  customStar,
}

class CharacterSuggestion {
  const CharacterSuggestion({
    required this.icon,
    required this.label,
    required this.prompt,
  });

  final IconData icon;
  final String label;
  final String prompt;
}

class TobiCharacter {
  const TobiCharacter({
    required this.id,
    required this.name,
    required this.englishName,
    required this.role,
    required this.description,
    required this.greeting,
    required this.composerHint,
    required this.defaultVoiceId,
    required this.primaryColor,
    required this.accentColor,
    required this.surfaceTint,
    required this.visualStyle,
    this.idleAsset,
    this.scratchAsset,
    this.speakAsset,
    this.lookAsset,
    this.suggestions = const [],
    this.customPrompt,
    this.isCustom = false,
  });

  final String id;
  final String name;
  final String englishName;
  final String role;
  final String description;
  final String greeting;
  final String composerHint;
  final String defaultVoiceId;
  final Color primaryColor;
  final Color accentColor;
  final Color surfaceTint;
  final CharacterVisualStyle visualStyle;
  final String? idleAsset;
  final String? scratchAsset;
  final String? speakAsset;
  final String? lookAsset;
  final List<CharacterSuggestion> suggestions;
  final String? customPrompt;
  final bool isCustom;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'englishName': englishName,
        'role': role,
        'description': description,
        'greeting': greeting,
        'composerHint': composerHint,
        'defaultVoiceId': defaultVoiceId,
        'primaryColor': primaryColor.toARGB32(),
        'accentColor': accentColor.toARGB32(),
        'surfaceTint': surfaceTint.toARGB32(),
        'visualStyle': visualStyle.name,
        'customPrompt': customPrompt,
        'isCustom': isCustom,
      };

  factory TobiCharacter.fromJson(Map<String, dynamic> json) {
    final name = (json['name'] as String?)?.trim() ?? 'شخصية مخصصة';
    final styleName = json['visualStyle'] as String?;
    final style = CharacterVisualStyle.values.firstWhere(
      (item) => item.name == styleName,
      orElse: () => CharacterVisualStyle.customStar,
    );
    return TobiCharacter(
      id: (json['id'] as String?) ?? 'custom-${name.hashCode}',
      name: name,
      englishName: (json['englishName'] as String?) ?? name,
      role: (json['role'] as String?) ?? 'شخصية ذكاء اصطناعي مخصصة',
      description: (json['description'] as String?) ?? 'شخصية صممتها بطريقتك وأسلوبك.',
      greeting: (json['greeting'] as String?) ?? 'مرحباً بك، أنا $name',
      composerHint: (json['composerHint'] as String?) ?? 'اكتب رسالتك لـ $name هنا...',
      defaultVoiceId: (json['defaultVoiceId'] as String?) ?? 'fahad',
      primaryColor: Color(
        (json['primaryColor'] as int?) ?? 0xFF818CF8,
      ),
      accentColor: Color(
        (json['accentColor'] as int?) ?? 0xFFF472B6,
      ),
      surfaceTint: Color(
        (json['surfaceTint'] as int?) ?? 0xFF1E1B3A,
      ),
      visualStyle: style,
      customPrompt: json['customPrompt'] as String?,
      isCustom: true,
      suggestions: const [
        CharacterSuggestion(
          icon: Icons.chat_bubble_outline_rounded,
          label: 'ابدأ حوارًا مع الشخصية',
          prompt: 'مرحباً! عرّفني بنفسك وكيف يمكنك مساعدتي اليوم.',
        ),
        CharacterSuggestion(
          icon: Icons.lightbulb_outline_rounded,
          label: 'اقترح فكرة مبدعة',
          prompt: 'اقترح علي فكرة جديدة ومفيدة بأسلوبك الخاص.',
        ),
      ],
    );
  }
}

const TobiCharacter defaultTobiCharacter = TobiCharacter(
  id: 'tobi',
  name: 'توبي',
  englishName: 'Tobi',
  role: 'المساعد العربي الذكي',
  description: 'مساعدك الذكي للحوار، الإجابة على الأسئلة السريعة، البرمجة، والترجمة بالعربية الفصحى.',
  greeting: 'مرحباً بك، أنا توبي',
  composerHint: 'اكتب سؤالك لتوبي هنا...',
  defaultVoiceId: 'fahad',
  primaryColor: Color(0xFF6C8CFF),
  accentColor: Color(0xFFF5B841),
  surfaceTint: Color(0xFF1A2542),
  visualStyle: CharacterVisualStyle.tobiHero,
  idleAsset: 'assets/characters/tobi_idle.jpg',
  scratchAsset: 'assets/characters/tobi_scratch.jpg',
  speakAsset: 'assets/characters/tobi_speak.jpg',
  lookAsset: 'assets/characters/tobi_look.jpg',
  suggestions: [
    CharacterSuggestion(
      icon: Icons.school_outlined,
      label: 'تبسيط موضوع معقّد',
      prompt: 'اشرح لي فكرة صعبة ببساطة وبالعربية الفصحى',
    ),
    CharacterSuggestion(
      icon: Icons.code_rounded,
      label: 'مساعدة في البرمجة',
      prompt: 'ساعدني في كتابة كود برمجي وإصلاح أخطائه',
    ),
    CharacterSuggestion(
      icon: Icons.translate_rounded,
      label: 'ترجمة احترافية',
      prompt: 'أريدك أن تترجم لي نصاً بدقة وفصاحة',
    ),
  ],
);

const List<TobiCharacter> builtInCharacters = [
  defaultTobiCharacter,
  TobiCharacter(
    id: 'noura',
    name: 'نورة',
    englishName: 'Noura',
    role: 'أستاذة اللغات والترجمة',
    description: 'تصوغ الكلام وتترجمه بأسلوب عربي فصيح راقٍ وتوضّح الفروق اللغوية.',
    greeting: 'مرحباً بك، أنا نورة',
    composerHint: 'اسأل نورة في اللغة والصياغة...',
    defaultVoiceId: 'noura',
    primaryColor: Color(0xFFF472B6),
    accentColor: Color(0xFFFBBF24),
    surfaceTint: Color(0xFF2D192B),
    visualStyle: CharacterVisualStyle.nouraScholar,
    idleAsset: 'assets/characters/noura.jpg',
    suggestions: [
      CharacterSuggestion(
        icon: Icons.translate_rounded,
        label: 'ترجمة أنيقة',
        prompt: 'ترجمي لي الكلام ده للإنجليزي بصياغة رايقة',
      ),
      CharacterSuggestion(
        icon: Icons.edit_note_rounded,
        label: 'تظبيط رسالة مهمة',
        prompt: 'أعيدي صياغة رسالتي بأسلوب سمح ومحترم',
      ),
      CharacterSuggestion(
        icon: Icons.menu_book_rounded,
        label: 'فروق لغوية',
        prompt: 'وضحي لي الفرق بين الكلام الرسمي والونسة بالإنجليزي',
      ),
    ],
  ),
  TobiCharacter(
    id: 'koda',
    name: 'كودا',
    englishName: 'Koda',
    role: 'مهندس البرمجة والأنظمة',
    description: 'يكتب شيفرات برمجية نظيفة ويكتشف الأعطال ويقارن الحلول الهندسية بدقة.',
    greeting: 'أهلاً بك، أنا كودا',
    composerHint: 'اسأل كودا في الكود والتقنية...',
    defaultVoiceId: 'sultan',
    primaryColor: Color(0xFF2DD4BF),
    accentColor: Color(0xFF34D399),
    surfaceTint: Color(0xFF102A2B),
    visualStyle: CharacterVisualStyle.kodaCyber,
    idleAsset: 'assets/characters/koda.jpg',
    suggestions: [
      CharacterSuggestion(
        icon: Icons.bug_report_outlined,
        label: 'لقى لي العطل في الكود',
        prompt: 'راجع الكود ده يا هندسة ووريني الغلط وين',
      ),
      CharacterSuggestion(
        icon: Icons.architecture_rounded,
        label: 'تصميم API نضيف',
        prompt: 'صمّم لي بنية API قوية ومرتبة',
      ),
      CharacterSuggestion(
        icon: Icons.terminal_rounded,
        label: 'تسريع التطبيق',
        prompt: 'كيف نسرّع التطبيق ونقلل استهلاك الذاكرة؟',
      ),
    ],
  ),
  TobiCharacter(
    id: 'hakeem',
    name: 'حكيم',
    englishName: 'Hakeem',
    role: 'المستشار التحليلي والمفكر',
    description: 'يزن معك القرارات الصعبة بهدوء وعقل تحليلي رزين.',
    greeting: 'أهلاً وسهلاً بك، أنا حكيم',
    composerHint: 'شاور حكيم في قرارك أو موضوعك...',
    defaultVoiceId: 'abdullah',
    primaryColor: Color(0xFF818CF8),
    accentColor: Color(0xFFF5B841),
    surfaceTint: Color(0xFF1C203D),
    visualStyle: CharacterVisualStyle.hakeemSage,
    idleAsset: 'assets/characters/hakeem.jpg',
    suggestions: [
      CharacterSuggestion(
        icon: Icons.balance_rounded,
        label: 'موازنة قرار مهم',
        prompt: 'حلّل لي إيجابيات وسلبيات القرار ده بالراحة',
      ),
      CharacterSuggestion(
        icon: Icons.psychology_outlined,
        label: 'تفكير عميق للمستقبل',
        prompt: 'خلينا نرسم خطة طويلة المدى لمشروعي',
      ),
      CharacterSuggestion(
        icon: Icons.summarize_outlined,
        label: 'تلخيص وترتيب أفكار',
        prompt: 'رتّب لي الأفكار الكتيرة دي في خلاصة واضحة',
      ),
    ],
  ),
  TobiCharacter(
    id: 'rawi',
    name: 'راوي',
    englishName: 'Rawi',
    role: 'الأديب والكاتب الإبداعي',
    description: 'ينسج القصص والحكايات والسيناريوهات بأسلوب أدبي عربي أصيل.',
    greeting: 'أهلاً بك، أنا راوي',
    composerHint: 'اطلب قصة أو فكرة إبداعية من راوي...',
    defaultVoiceId: 'fahad',
    primaryColor: Color(0xFFFB923C),
    accentColor: Color(0xFFFACC15),
    surfaceTint: Color(0xFF2D1D14),
    visualStyle: CharacterVisualStyle.rawiStoryteller,
    idleAsset: 'assets/characters/rawi.jpg',
    suggestions: [
      CharacterSuggestion(
        icon: Icons.auto_stories_outlined,
        label: 'قصة قصيرة مشوقة',
        prompt: 'احكي لي قصة قصيرة سمحة بنهاية مفاجئة',
      ),
      CharacterSuggestion(
        icon: Icons.movie_creation_outlined,
        label: 'سيناريو فيديو',
        prompt: 'اكتب لي سيناريو فيديو قصير يجذب المشاهدين من اللحظة الأولى',
      ),
      CharacterSuggestion(
        icon: Icons.campaign_outlined,
        label: 'إعلان عربي مميز',
        prompt: 'اقترح لي 3 أفكار إعلانية إبداعية بالعربية الفصحى',
      ),
    ],
  ),
  TobiCharacter(
    id: 'lulwa',
    name: 'لولوة',
    englishName: 'Lulwa',
    role: 'المعلمة المبسطة والمشجعة',
    description: 'بتحوّل أصعب الدروس لكلام سهل وأمثلة قريبة من يومنا بتشجيع جميل.',
    greeting: 'منوّر يا بطل، أنا لولوة',
    composerHint: 'اسأل لولوة عن أي درس أو فكرة...',
    defaultVoiceId: 'lulwa',
    primaryColor: Color(0xFF38BDF8),
    accentColor: Color(0xFF22D3EE),
    surfaceTint: Color(0xFF112639),
    visualStyle: CharacterVisualStyle.lulwaTutor,
    idleAsset: 'assets/characters/lulwa.jpg',
    suggestions: [
      CharacterSuggestion(
        icon: Icons.lightbulb_outline_rounded,
        label: 'تبسيط درس صعب',
        prompt: 'بسّطي لي الموضوع ده كأني بسمعه لأول مرة',
      ),
      CharacterSuggestion(
        icon: Icons.quiz_outlined,
        label: 'اختبار سريع',
        prompt: 'اسأليني 3 أسئلة عشان أختبر فهمي',
      ),
      CharacterSuggestion(
        icon: Icons.child_care_rounded,
        label: 'شرح بحكاية حلوة',
        prompt: 'اشرحي لي كيف الكواكب بتدور بحكاية بسيطة',
      ),
    ],
  ),
  TobiCharacter(
    id: 'aisha',
    name: 'عائشة',
    englishName: 'Aisha',
    role: 'مدربة الشغل والإنتاجية',
    description: 'ترتّب وقتك ومشاريعك وتقسّم أهدافك إلى خطوات عملية واضحة ومباشرة.',
    greeting: 'جاهزين يا أبطال؟ أنا عائشة',
    composerHint: 'رتّب يومك وشغلك مع عائشة...',
    defaultVoiceId: 'aisha',
    primaryColor: Color(0xFF4ADE80),
    accentColor: Color(0xFFFDE047),
    surfaceTint: Color(0xFF122B1E),
    visualStyle: CharacterVisualStyle.aishaStrategist,
    idleAsset: 'assets/characters/aisha.jpg',
    suggestions: [
      CharacterSuggestion(
        icon: Icons.checklist_rounded,
        label: 'خطة شغل أسبوعية',
        prompt: 'رتّبي لي جدول شغل أسبوعي واضح بأولويات محددة',
      ),
      CharacterSuggestion(
        icon: Icons.trending_up_rounded,
        label: 'عرض مشروع مقنع',
        prompt: 'ساعديني أجهز عرض مختصر ومقنع لمشروعي',
      ),
      CharacterSuggestion(
        icon: Icons.timer_outlined,
        label: 'تنظيم الوقت',
        prompt: 'كيف أخلّص شغلي بدري بدون كسل ولا تشتت؟',
      ),
    ],
  ),
  TobiCharacter(
    id: 'zayn',
    name: 'زين',
    englishName: 'Zayn',
    role: 'المستشار الثقافي والمعرفي',
    description: 'يثري حوارك بأفكار منعشة وحقائق معرفية شيقة.',
    greeting: 'مرحباً بك، أنا زين',
    composerHint: 'اتونّس مع زين في أي موضوع...',
    defaultVoiceId: 'sultan',
    primaryColor: Color(0xFFFB7185),
    accentColor: Color(0xFFFB923C),
    surfaceTint: Color(0xFF2D1720),
    visualStyle: CharacterVisualStyle.zaynBuddy,
    idleAsset: 'assets/characters/zayn.jpg',
    suggestions: [
      CharacterSuggestion(
        icon: Icons.celebration_outlined,
        label: 'أفكار حلوة للفراغ',
        prompt: 'اديني أفكار ونسة ومغامرات خفيفة لوقت الفراغ',
      ),
      CharacterSuggestion(
        icon: Icons.mood_rounded,
        label: 'ونسة وحقائق عجيبة',
        prompt: 'اديني 5 معلومات غريبة وتفتح النفس',
      ),
      CharacterSuggestion(
        icon: Icons.restaurant_menu_rounded,
        label: 'اقتراح وجبة سريعة',
        prompt: 'اقترح لي فكرة عشاء شهي وسريع التحضير',
      ),
    ],
  ),
];

TobiCharacter findCharacterById(
  String? id,
  List<TobiCharacter> allCharacters,
) {
  if (id == null || id.isEmpty) return defaultTobiCharacter;
  for (final character in allCharacters) {
    if (character.id == id) return character;
  }
  return defaultTobiCharacter;
}

class CharacterPreferencesStore {
  static const _selectedCharacterKey = 'tobi.selected-character-id';
  static const _customCharactersKey = 'tobi.custom-characters';

  Future<String> loadSelectedCharacterId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_selectedCharacterKey) ?? defaultTobiCharacter.id;
  }

  Future<void> saveSelectedCharacterId(String characterId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_selectedCharacterKey, characterId);
  }

  Future<List<TobiCharacter>> loadCustomCharacters() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_customCharactersKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(TobiCharacter.fromJson)
          .toList(growable: false);
    } on FormatException {
      return const [];
    }
  }

  Future<void> saveCustomCharacters(List<TobiCharacter> characters) async {
    final prefs = await SharedPreferences.getInstance();
    final customOnly = characters
        .where((item) => item.isCustom)
        .map((item) => item.toJson())
        .toList(growable: false);
    await prefs.setString(_customCharactersKey, jsonEncode(customOnly));
  }
}
