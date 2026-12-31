class TobiFontOption {
  const TobiFontOption({
    required this.id,
    required this.family,
    required this.labelAr,
    required this.labelEn,
    required this.descriptionAr,
    required this.descriptionEn,
    required this.sampleAr,
    required this.sampleEn,
    required this.language,
  });

  final String id;
  final String family;
  final String labelAr;
  final String labelEn;
  final String descriptionAr;
  final String descriptionEn;
  final String sampleAr;
  final String sampleEn;
  final String language; // 'ar' | 'en'

  String label(bool isEnglish) => isEnglish ? labelEn : labelAr;
  String description(bool isEnglish) =>
      isEnglish ? descriptionEn : descriptionAr;
  String sample(bool isEnglish) => isEnglish ? sampleEn : sampleAr;
}

class TobiFontCatalog {
  const TobiFontCatalog._();

  static const String defaultArabicFontFamily = 'Cairo';
  static const String defaultEnglishFontFamily = 'Inter';

  static const List<TobiFontOption> arabicFonts = [
    TobiFontOption(
      id: 'ar_cairo',
      family: 'Cairo',
      labelAr: 'القاهرة (Cairo)',
      labelEn: 'Cairo',
      descriptionAr: 'خط هندسي عصري وأنيق (الافتراضي)',
      descriptionEn: 'Modern geometric Arabic sans',
      sampleAr: 'أهلاً بك في تطبيق توبي الذكي',
      sampleEn: 'Welcome to Tobi AI',
      language: 'ar',
    ),
    TobiFontOption(
      id: 'ar_tajawal',
      family: 'Tajawal',
      labelAr: 'تجوال (Tajawal)',
      labelEn: 'Tajawal',
      descriptionAr: 'ناعم ومريح جداً للقراءة الطويلة',
      descriptionEn: 'Smooth and airy for long reading',
      sampleAr: 'أهلاً بك في تطبيق توبي الذكي',
      sampleEn: 'Welcome to Tobi AI',
      language: 'ar',
    ),
    TobiFontOption(
      id: 'ar_ibm',
      family: 'IBMPlexSansArabic',
      labelAr: 'آي بي إم (IBM Plex)',
      labelEn: 'IBM Plex Arabic',
      descriptionAr: 'دقيق واحترافي للتقنية والدراسة',
      descriptionEn: 'Sharp technical & study clarity',
      sampleAr: 'أهلاً بك في تطبيق توبي الذكي',
      sampleEn: 'Welcome to Tobi AI',
      language: 'ar',
    ),
    TobiFontOption(
      id: 'ar_almarai',
      family: 'Almarai',
      labelAr: 'المراعي (Almarai)',
      labelEn: 'Almarai',
      descriptionAr: 'واضح ومتوازن للهواتف والشاشات',
      descriptionEn: 'Balanced mobile readability',
      sampleAr: 'أهلاً بك في تطبيق توبي الذكي',
      sampleEn: 'Welcome to Tobi AI',
      language: 'ar',
    ),
    TobiFontOption(
      id: 'ar_readex',
      family: 'ReadexPro',
      labelAr: 'ريدكس برو (Readex)',
      labelEn: 'Readex Pro',
      descriptionAr: 'حداثي ومناسب للواجهات الذكية',
      descriptionEn: 'Contemporary UI typeface',
      sampleAr: 'أهلاً بك في تطبيق توبي الذكي',
      sampleEn: 'Welcome to Tobi AI',
      language: 'ar',
    ),
    TobiFontOption(
      id: 'ar_changa',
      family: 'Changa',
      labelAr: 'تشانجا (Changa)',
      labelEn: 'Changa',
      descriptionAr: 'شبابي وبارز بزوايا أنيقة',
      descriptionEn: 'Expressive angular character',
      sampleAr: 'أهلاً بك في تطبيق توبي الذكي',
      sampleEn: 'Welcome to Tobi AI',
      language: 'ar',
    ),
    TobiFontOption(
      id: 'ar_amiri',
      family: 'Amiri',
      labelAr: 'أميري (Amiri)',
      labelEn: 'Amiri',
      descriptionAr: 'نسخ كلاسيكي أدبي فاخر',
      descriptionEn: 'Classic calligraphic elegance',
      sampleAr: 'أهلاً بك في تطبيق توبي الذكي',
      sampleEn: 'Welcome to Tobi AI',
      language: 'ar',
    ),
    TobiFontOption(
      id: 'ar_messiri',
      family: 'ElMessiri',
      labelAr: 'المسيري (El Messiri)',
      labelEn: 'El Messiri',
      descriptionAr: 'خط عرض فني مميز للعناوين',
      descriptionEn: 'Artistic display flair',
      sampleAr: 'أهلاً بك في تطبيق توبي الذكي',
      sampleEn: 'Welcome to Tobi AI',
      language: 'ar',
    ),
    TobiFontOption(
      id: 'ar_noto',
      family: 'NotoSansArabic',
      labelAr: 'نوتو (Noto Sans)',
      labelEn: 'Noto Sans Arabic',
      descriptionAr: 'واضح ومحايد ومتناسق عالمياً',
      descriptionEn: 'Neutral universal clarity',
      sampleAr: 'أهلاً بك في تطبيق توبي الذكي',
      sampleEn: 'Welcome to Tobi AI',
      language: 'ar',
    ),
  ];

  static const List<TobiFontOption> englishFonts = [
    TobiFontOption(
      id: 'en_inter',
      family: 'Inter',
      labelAr: 'إنتر (Inter)',
      labelEn: 'Inter',
      descriptionAr: 'خط واجهات فائق الوضوح (الافتراضي)',
      descriptionEn: 'Ultra-crisp flagship UI font',
      sampleAr: 'Welcome to Tobi AI',
      sampleEn: 'The quick smart fox learns fast.',
      language: 'en',
    ),
    TobiFontOption(
      id: 'en_jakarta',
      family: 'PlusJakartaSans',
      labelAr: 'جاكارتا (Jakarta)',
      labelEn: 'Plus Jakarta Sans',
      descriptionAr: 'هندسي عصري بلمسة احترافية',
      descriptionEn: 'Clean geometric startup style',
      sampleAr: 'Welcome to Tobi AI',
      sampleEn: 'The quick smart fox learns fast.',
      language: 'en',
    ),
    TobiFontOption(
      id: 'en_poppins',
      family: 'Poppins',
      labelAr: 'بوبينز (Poppins)',
      labelEn: 'Poppins',
      descriptionAr: 'دائري ناعم ومريح للعين',
      descriptionEn: 'Friendly rounded geometry',
      sampleAr: 'Welcome to Tobi AI',
      sampleEn: 'The quick smart fox learns fast.',
      language: 'en',
    ),
    TobiFontOption(
      id: 'en_outfit',
      family: 'Outfit',
      labelAr: 'أوتفيت (Outfit)',
      labelEn: 'Outfit',
      descriptionAr: 'جريء ونظيف بطابع مستقبلي',
      descriptionEn: 'Sleek futuristic display sans',
      sampleAr: 'Welcome to Tobi AI',
      sampleEn: 'The quick smart fox learns fast.',
      language: 'en',
    ),
    TobiFontOption(
      id: 'en_dmsans',
      family: 'DMSans',
      labelAr: 'دي إم سانس (DM Sans)',
      labelEn: 'DM Sans',
      descriptionAr: 'بسيط ومقروء بأناقة عالية',
      descriptionEn: 'Minimal editorial crispness',
      sampleAr: 'Welcome to Tobi AI',
      sampleEn: 'The quick smart fox learns fast.',
      language: 'en',
    ),
    TobiFontOption(
      id: 'en_montserrat',
      family: 'Montserrat',
      labelAr: 'مونتسيرات (Montserrat)',
      labelEn: 'Montserrat',
      descriptionAr: 'متين ومثالي للعناوين الواضحة',
      descriptionEn: 'Bold confident modern sans',
      sampleAr: 'Welcome to Tobi AI',
      sampleEn: 'The quick smart fox learns fast.',
      language: 'en',
    ),
    TobiFontOption(
      id: 'en_nunito',
      family: 'Nunito',
      labelAr: 'نونيتو (Nunito)',
      labelEn: 'Nunito',
      descriptionAr: 'دافئ ولطيف بزوايا مستديرة',
      descriptionEn: 'Warm soft rounded letters',
      sampleAr: 'Welcome to Tobi AI',
      sampleEn: 'The quick smart fox learns fast.',
      language: 'en',
    ),
    TobiFontOption(
      id: 'en_space',
      family: 'SpaceGrotesk',
      labelAr: 'سبيس جروتيسك (Space)',
      labelEn: 'Space Grotesk',
      descriptionAr: 'طابع ذكاء اصطناعي وتقنية مميز',
      descriptionEn: 'Distinctive tech & AI feel',
      sampleAr: 'Welcome to Tobi AI',
      sampleEn: 'The quick smart fox learns fast.',
      language: 'en',
    ),
    TobiFontOption(
      id: 'en_merriweather',
      family: 'Merriweather',
      labelAr: 'ميريوذر (Merriweather)',
      labelEn: 'Merriweather',
      descriptionAr: 'خط كلاسيكي فاخر للمقالات والكتب',
      descriptionEn: 'Refined classic editorial serif',
      sampleAr: 'Welcome to Tobi AI',
      sampleEn: 'The quick smart fox learns fast.',
      language: 'en',
    ),
  ];

  static TobiFontOption findArabicFont(String family) =>
      arabicFonts.firstWhere(
        (f) => f.family == family,
        orElse: () => arabicFonts.first,
      );

  static TobiFontOption findEnglishFont(String family) =>
      englishFonts.firstWhere(
        (f) => f.family == family,
        orElse: () => englishFonts.first,
      );
}
