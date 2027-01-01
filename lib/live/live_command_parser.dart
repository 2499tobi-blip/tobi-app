import '../chat/chat_store.dart';

class _KnownClientApp {
  const _KnownClientApp({
    required this.id,
    required this.labelAr,
    required this.aliases,
    this.url,
    this.androidPackages = const [],
    this.windowsExecutable,
    this.searchUrlTemplate,
  });

  final String id;
  final String labelAr;
  final List<String> aliases;
  final String? url;
  final List<String> androidPackages;
  final String? windowsExecutable;
  final String? searchUrlTemplate;
}

class LiveCommandParser {
  const LiveCommandParser._();

  static const _knownApps = <_KnownClientApp>[
    _KnownClientApp(
      id: 'whatsapp',
      labelAr: 'واتساب',
      url: 'https://api.whatsapp.com/send',
      androidPackages: ['com.whatsapp', 'com.whatsapp.w4b'],
      aliases: ['whatsapp', 'واتساب', 'الواتساب', 'واتس', 'الواتس', 'وتساب', 'الوتساب'],
    ),
    _KnownClientApp(
      id: 'youtube',
      labelAr: 'يوتيوب',
      url: 'https://www.youtube.com',
      androidPackages: ['com.google.android.youtube'],
      aliases: ['youtube', 'يوتيوب', 'اليوتيوب', 'اليوتوب', 'يوتوب', 'yt'],
      searchUrlTemplate: 'https://www.youtube.com/results?search_query={query}',
    ),
    _KnownClientApp(
      id: 'google',
      labelAr: 'جوجل',
      url: 'https://www.google.com',
      androidPackages: ['com.android.chrome', 'com.google.android.googlequicksearchbox'],
      aliases: ['google', 'قوقل', 'جوجل', 'غوغل', 'بحث جوجل'],
      searchUrlTemplate: 'https://www.google.com/search?q={query}',
    ),
    _KnownClientApp(
      id: 'facebook',
      labelAr: 'فيسبوك',
      url: 'https://www.facebook.com',
      androidPackages: ['com.facebook.katana', 'com.facebook.lite'],
      aliases: ['facebook', 'فيسبوك', 'الفيسبوك', 'الفيس', 'فيس بوك'],
    ),
    _KnownClientApp(
      id: 'messenger',
      labelAr: 'ماسنجر',
      url: 'https://www.messenger.com',
      androidPackages: ['com.facebook.orca', 'com.facebook.mlite'],
      aliases: ['messenger', 'ماسنجر', 'الماسنجر', 'مسنجر'],
    ),
    _KnownClientApp(
      id: 'instagram',
      labelAr: 'إنستغرام',
      url: 'https://www.instagram.com',
      androidPackages: ['com.instagram.android'],
      aliases: ['instagram', 'انستغرام', 'إنستغرام', 'انستقرام', 'انستا', 'الانستا'],
    ),
    _KnownClientApp(
      id: 'tiktok',
      labelAr: 'تيك توك',
      url: 'https://www.tiktok.com',
      androidPackages: ['com.zhiliaoapp.musically', 'com.ss.android.ugc.trill'],
      aliases: ['tiktok', 'تيك توك', 'تيكتوك', 'التيك توك'],
    ),
    _KnownClientApp(
      id: 'telegram',
      labelAr: 'تليجرام',
      url: 'https://web.telegram.org',
      androidPackages: ['org.telegram.messenger'],
      aliases: ['telegram', 'تليجرام', 'تلغرام', 'التليجرام', 'تليغرام'],
    ),
    _KnownClientApp(
      id: 'snapchat',
      labelAr: 'سناب شات',
      url: 'https://web.snapchat.com',
      androidPackages: ['com.snapchat.android'],
      aliases: ['snapchat', 'سناب', 'سناب شات', 'السناب'],
    ),
    _KnownClientApp(
      id: 'x',
      labelAr: 'منصة إكس',
      url: 'https://x.com',
      androidPackages: ['com.twitter.android'],
      aliases: ['twitter', 'x', 'تويتر', 'اكس', 'إكس'],
    ),
    _KnownClientApp(
      id: 'maps',
      labelAr: 'خرائط جوجل',
      url: 'https://maps.google.com',
      androidPackages: ['com.google.android.apps.maps'],
      aliases: ['maps', 'google maps', 'الخرائط', 'خرائط', 'خرائط جوجل', 'مابس'],
      searchUrlTemplate: 'https://www.google.com/maps/search/{query}',
    ),
    _KnownClientApp(
      id: 'gmail',
      labelAr: 'جيميل',
      url: 'https://mail.google.com',
      androidPackages: ['com.google.android.gm'],
      aliases: ['gmail', 'جيميل', 'الايميل', 'الإيميل', 'البريد'],
    ),
    _KnownClientApp(
      id: 'spotify',
      labelAr: 'سبوتيفاي',
      url: 'https://open.spotify.com',
      androidPackages: ['com.spotify.music'],
      aliases: ['spotify', 'سبوتيفاي', 'سبوتيفي'],
      searchUrlTemplate: 'https://open.spotify.com/search/{query}',
    ),
    _KnownClientApp(
      id: 'github',
      labelAr: 'جيت هاب',
      url: 'https://github.com',
      androidPackages: ['com.github.android'],
      aliases: ['github', 'جيت هاب', 'جيتهوب'],
    ),
    _KnownClientApp(
      id: 'camera',
      labelAr: 'الكاميرا',
      androidPackages: [
        'com.sec.android.app.camera',
        'com.android.camera',
        'com.android.camera2',
        'com.google.android.GoogleCamera',
      ],
      aliases: ['camera', 'كاميرا', 'الكاميرا', 'الكامرة'],
    ),
    _KnownClientApp(
      id: 'settings',
      labelAr: 'الإعدادات',
      androidPackages: ['com.android.settings'],
      aliases: ['settings', 'الاعدادات', 'الإعدادات', 'الضبط', 'اعدادات', 'إعدادات'],
    ),
    _KnownClientApp(
      id: 'phone',
      labelAr: 'الهاتف والاتصال',
      androidPackages: [
        'com.samsung.android.dialer',
        'com.google.android.dialer',
        'com.android.dialer',
      ],
      aliases: ['phone', 'dialer', 'الهاتف', 'المكالمات', 'الاتصال', 'التلفون'],
    ),
    _KnownClientApp(
      id: 'contacts',
      labelAr: 'جهات الاتصال',
      androidPackages: [
        'com.samsung.android.app.contacts',
        'com.google.android.contacts',
        'com.android.contacts',
      ],
      aliases: ['contacts', 'جهات الاتصال', 'الأسماء', 'الاسماء'],
    ),
    _KnownClientApp(
      id: 'messages',
      labelAr: 'الرسائل',
      androidPackages: [
        'com.google.android.apps.messaging',
        'com.samsung.android.messaging',
        'com.android.mms',
      ],
      aliases: ['sms', 'messages', 'الرسائل', 'رسائل'],
    ),
    _KnownClientApp(
      id: 'clock',
      labelAr: 'الساعة والمنبه',
      androidPackages: [
        'com.sec.android.app.clockpackage',
        'com.google.android.deskclock',
        'com.android.deskclock',
      ],
      aliases: ['clock', 'الساعة', 'ساعة', 'المنبه'],
    ),
    _KnownClientApp(
      id: 'gallery',
      labelAr: 'المعرض والاستوديو',
      url: 'https://photos.google.com',
      androidPackages: [
        'com.sec.android.gallery3d',
        'com.google.android.apps.photos',
        'com.android.gallery3d',
      ],
      aliases: ['gallery', 'photos', 'المعرض', 'الاستوديو', 'استوديو', 'الصور'],
    ),
    _KnownClientApp(
      id: 'playstore',
      labelAr: 'متجر بلاي',
      url: 'https://play.google.com',
      androidPackages: ['com.android.vending'],
      aliases: ['play store', 'google play', 'متجر بلاي', 'جوجل بلاي', 'المتجر', 'بلاي ستور'],
    ),
    _KnownClientApp(
      id: 'calculator',
      labelAr: 'الآلة الحاسبة',
      androidPackages: ['com.google.android.calculator', 'com.android.calculator2'],
      windowsExecutable: 'calc.exe',
      aliases: ['calculator', 'calc', 'الحاسبة', 'حاسبة', 'آلة حاسبة', 'كالكوليتر'],
    ),
    _KnownClientApp(
      id: 'notepad',
      labelAr: 'المفكرة (Notepad)',
      windowsExecutable: 'notepad.exe',
      aliases: ['notepad', 'المفكرة', 'مفكرة', 'نوت باد'],
    ),
    _KnownClientApp(
      id: 'chrome',
      labelAr: 'متصفح كروم',
      url: 'https://www.google.com',
      androidPackages: ['com.android.chrome'],
      windowsExecutable: 'chrome.exe',
      aliases: ['chrome', 'كروم', 'جوجل كروم', 'المتصفح'],
    ),
  ];

  static final _waWordRe = RegExp(
    r'(?:واتساب|الواتساب|واتس\s*اب|الواتس|واتس|وتساب|الوتساب|whatsapp)',
    caseSensitive: false,
  );

  static final _waSendRe = RegExp(
    r'^\s*(?:من فضلك|لو سمحت|يا توبي|يا زول|ممكن|عاوزك|عايزك|دايرك|داير|ابغى|أبغى)?[\s،,]*'
    r'(?:(?:افتح\s+(?:لي\s+)?(?:واتساب|الواتساب|واتس\s*اب|الواتس|واتس|وتساب|الوتساب|whatsapp)\s*(?:و\s*)?)?'
    r'(?:أرسل|ارسل|إرسال|ابعت|أبعث|ابعث|راسل|كلم|كلّم|تواصل\s+مع|دز|send(?:\s+a)?\s+message(?:\s+to)?)'
    r'|افتح\s+(?:لي\s+)?(?:محادث[ةه]|شات|رسالة|دردشة)\s*(?:مع|إلى|الى|لـ?)?)'
    r'\s*(?:رسالة|رساله|مسج|message)?\s*(?:إلى|الى|لـ?|ل|مع|to|for)?\s*(.+)$',
    caseSensitive: false,
  );

  static final _waMsgSplitRe = RegExp(
    r'(?:\s+(?:مفادها|نصها|محتواها|وتقول|وقول\s*ل[هي]|واكتب|تقول|قائلا|قائل[ةه]?|بـ\s*[:"]|say(?:ing)?|text(?:ing)?)\s+|\s*[:\-،]\s*)',
    caseSensitive: false,
  );

  static final _openPrefixRe = RegExp(
    r'^\s*(?:من فضلك|لو سمحت|يا توبي|يا زول|عاوزك|عايزك|دايرك|داير|عاوز|عايز|ابغى|ممكن|أبغى|لو تكرمت)?[\s،,]*'
    r'(?:تفتح\s+لي|افتح\s+لي|افتح|إفتح|تفتح|شغّل\s+لي|شغل\s+لي|شغل|شغّل|فك\s+لي|فك|'
    r'وديني\s+(?:لـ?|على)|ادخل\s+(?:لي\s+)?على|ادخل|open|launch|start|go\s+to)\s+(.+?)\s*$',
    caseSensitive: false,
  );

  static final _searchSplitRe = RegExp(
    r'\s+(?:وشغل|شغل|وابحث\s+عن|عن|على|في|for|search|and\s+play|play)\s+(.+)$',
    caseSensitive: false,
  );

  static final _fillersRe = RegExp(
    r'^(?:تطبيق|برنامج|موقع|صفحة|منصة|التطبيق|البرنامج|الموقع|app|website|site)\s+',
    caseSensitive: false,
  );

  static final _domainRe = RegExp(
    r'^(?:https?://)?([a-z0-9-]+(?:\.[a-z0-9-]+)+(?:/[^\s]*)?)$',
    caseSensitive: false,
  );

  static String normalizeDigits(String input) {
    const src = '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹';
    const dst = '01234567890123456789';
    var out = input;
    for (var i = 0; i < src.length; i++) {
      out = out.replaceAll(src[i], dst[i]);
    }
    return out;
  }

  static String normalizeWhatsAppPhone(String raw) {
    var digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return '';
    if (digits.startsWith('00')) {
      digits = digits.substring(2);
    } else if (digits.length == 10 &&
        (digits.startsWith('09') || digits.startsWith('01'))) {
      digits = '249${digits.substring(1)}';
    }
    return digits.length >= 8 ? digits : '';
  }

  static ChatLaunchAction? parseDeviceControlAction(String rawText) {
    final cleaned = rawText.trim();
    if (cleaned.isEmpty) return null;
    final controls = <(String, String, RegExp)>[
      (
        'open_notifications',
        'لوحة الإشعارات والستارة',
        RegExp(r'(?:نزل|انزل|افتح|اسحب)\s+(?:لي\s+)?(?:الستار[ةه]|الإشعارات|الاشعارات|شريط الإشعارات)', caseSensitive: false),
      ),
      (
        'scroll_down',
        'التمرير للأسفل',
        RegExp(r'(?:انزل|أنزل|نزل|اسحب)\s*(?:لي\s*)?(?:ل?تحت|للأسفل|للاسفل)|scroll\s*down', caseSensitive: false),
      ),
      (
        'scroll_up',
        'التمرير للأعلى',
        RegExp(r'(?:اطلع|أطلع|ارفع|طلع)\s*(?:لي\s*)?(?:ل?فوق|للأعلى|للاعلي|للاعلى)|scroll\s*up', caseSensitive: false),
      ),
      (
        'back',
        'الرجوع للخلف',
        RegExp(r'^(?:يا\s*توبي\s+)?(?:رجوع|ارجع\s+ورا|ارجع\s+للخلف|go\s+back)$', caseSensitive: false),
      ),
      (
        'home',
        'الشاشة الرئيسية',
        RegExp(r'(?:روح|ارجع|افتح|وديني)\s+(?:ل?ل?شاش[ةه]\s+الرئيسي[ةه]|الهوم|go\s+home)', caseSensitive: false),
      ),
      (
        'volume_up',
        'رفع الصوت',
        RegExp(r'(?:ارفع|علي|زود|زيد)\s+(?:لي\s+)?الصوت|volume\s*up', caseSensitive: false),
      ),
      (
        'volume_down',
        'خفض الصوت',
        RegExp(r'(?:وطي|وطّي|نزل|خفض|اخفض)\s+(?:لي\s+)?الصوت|volume\s*down', caseSensitive: false),
      ),
      (
        'volume_mute',
        'كتم الصوت',
        RegExp(r'(?:اكتم|صامت|mute)\s*(?:لي\s*)?(?:الصوت|الجهاز|الهاتف)?', caseSensitive: false),
      ),
    ];
    for (final c in controls) {
      if (c.$3.hasMatch(cleaned)) {
        return ChatLaunchAction(
          type: 'device_control',
          id: c.$1,
          label: c.$2,
          target: c.$1,
          command: c.$1,
        );
      }
    }
    return null;
  }

  static ChatLaunchAction? parseWhatsAppChatAction(String rawText) {
    final cleaned = normalizeDigits(rawText.trim())
        .replaceAll(RegExp(r'^[؟?!.،,"]+|[؟?!.،,"]+$'), '')
        .trim();
    if (!_waWordRe.hasMatch(cleaned)) return null;

    String? remainder;
    final m = _waSendRe.firstMatch(cleaned);
    if (m != null) {
      remainder = m.group(1)?.trim();
    } else {
      final fallback = RegExp(
        r'^(?:افتح\s+(?:لي\s+)?|شغّل\s+|شغل\s+)?(?:واتساب|الواتساب|واتس\s*اب|الواتس|واتس|وتساب|الوتساب|whatsapp)\s+(.+)$',
        caseSensitive: false,
      ).firstMatch(cleaned);
      remainder = fallback?.group(1)?.trim();
    }
    if (remainder == null || remainder.isEmpty) return null;

    var recipient = remainder;
    var body = '';
    final split = _waMsgSplitRe.firstMatch(remainder);
    if (split != null) {
      recipient = remainder.substring(0, split.start).trim();
      body = remainder
          .substring(split.end)
          .replaceAll(RegExp(r'^[«»"\x27 ]+|[«»"\x27 ]+$'), '');
    }

    recipient = recipient
        .replaceAll(
          RegExp(
            r'\s*(?:في|على|عبر|من|عن\s+طريق|on|in|via)?\s*(?:واتساب|الواتساب|واتس\s*اب|الواتس|واتس|وتساب|الوتساب|whatsapp)\s*',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(
          RegExp(r'^(?:إلى|الى|لـ?|مع|ال|الأستاذ|الأخ|الاخ|صديقي|زميلي)\s+'),
          '',
        )
        .trim();
    body = body
        .replaceAll(
          RegExp(
            r'\s*(?:في|على|عبر|عن\s+طريق|on|via)\s+(?:واتساب|الواتساب|واتس\s*اب|الواتس|واتس|وتساب|الوتساب|whatsapp)\s*$',
            caseSensitive: false,
          ),
          '',
        )
        .trim();

    if (recipient.isEmpty) return null;

    final phone = normalizeWhatsAppPhone(recipient);
    if (phone.isNotEmpty) {
      var url = 'https://wa.me/$phone';
      if (body.isNotEmpty) {
        url += '?text=${Uri.encodeQueryComponent(body)}';
      }
      return ChatLaunchAction(
        type: 'open_app',
        id: 'whatsapp_chat',
        label: 'واتساب • $phone',
        target: phone,
        phone: phone,
        prefillText: body,
        url: url,
        androidPackages: const ['com.whatsapp', 'com.whatsapp.w4b'],
      );
    }

    final textForUrl = body.isNotEmpty ? body : 'السلام عليكم يا $recipient';
    return ChatLaunchAction(
      type: 'open_app',
      id: 'whatsapp_chat',
      label: 'واتساب • $recipient',
      target: recipient,
      contactName: recipient,
      prefillText: body,
      url: 'https://api.whatsapp.com/send?text=${Uri.encodeQueryComponent(textForUrl)}',
      androidPackages: const ['com.whatsapp', 'com.whatsapp.w4b'],
    );
  }

  static ChatLaunchAction? parseOpenAppAction(String rawText) {
    final cleanedInput = rawText.trim();
    final match = _openPrefixRe.firstMatch(cleanedInput);
    if (match == null) return null;

    var remainder = (match.group(1) ?? '')
        .trim()
        .replaceAll(RegExp(r'^[؟?!.،,"]+|[؟?!.،,"]+$'), '')
        .trim();
    if (remainder.isEmpty) return null;

    String? queryText;
    var targetCandidate = remainder;
    final sm = _searchSplitRe.firstMatch(remainder);
    if (sm != null) {
      final possibleTarget =
          remainder.substring(0, sm.start).replaceFirst(_fillersRe, '').trim();
      final possibleQuery = (sm.group(1) ?? '').trim();
      if (possibleTarget.isNotEmpty && possibleQuery.isNotEmpty) {
        targetCandidate = possibleTarget;
        queryText = possibleQuery;
      }
    }

    final cleanedTarget =
        targetCandidate.replaceFirst(_fillersRe, '').trim();
    final lowered = cleanedTarget.toLowerCase();
    if (lowered.isEmpty) return null;

    final domain = _domainRe.firstMatch(cleanedTarget);
    if (domain != null) {
      final rawUrl = domain.group(0)!;
      final url = rawUrl.toLowerCase().startsWith('http')
          ? rawUrl
          : 'https://$rawUrl';
      return ChatLaunchAction(
        type: 'open_app',
        id: 'custom_url',
        label: cleanedTarget,
        target: cleanedTarget,
        url: url,
      );
    }

    for (final app in _knownApps) {
      if (app.aliases.any((a) => a == lowered || lowered.contains(a))) {
        var finalUrl = app.url;
        var label = app.labelAr;
        if (queryText != null && app.searchUrlTemplate != null) {
          finalUrl = app.searchUrlTemplate!
              .replaceAll('{query}', Uri.encodeQueryComponent(queryText));
          label = '${app.labelAr} ($queryText)';
        }
        return ChatLaunchAction(
          type: 'open_app',
          id: app.id,
          label: label,
          target: cleanedTarget,
          url: finalUrl,
          androidPackages: app.androidPackages,
          windowsExecutable: app.windowsExecutable,
          supportsLocal: app.windowsExecutable != null,
        );
      }
    }

    return ChatLaunchAction(
      type: 'open_app',
      id: 'dynamic_app',
      label: cleanedTarget,
      target: cleanedTarget,
      url: 'https://www.google.com/search?q=${Uri.encodeQueryComponent(cleanedTarget)}',
    );
  }
}
