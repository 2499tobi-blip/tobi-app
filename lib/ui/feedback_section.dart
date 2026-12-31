import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../local_api.dart';
import '../platform/app_launcher.dart';
import '../settings/app_preferences.dart';
import 'glass_chrome.dart';

typedef SubmitRatedFeedbackCallback = Future<FeedbackSubmitResult?> Function(
  String comment, {
  int? rating,
  String? category,
  String? cardImageBase64,
});

typedef OpenFeedbackChannelCallback = Future<bool> Function(String url);

typedef ShareWhatsAppCardCallback = Future<ShareChannelOutcome> Function({
  required String phone,
  required String text,
  Uint8List? imageBytes,
  String? fallbackUrl,
});

typedef ShareEmailCardCallback = Future<ShareChannelOutcome> Function({
  required String email,
  required String subject,
  required String text,
  Uint8List? imageBytes,
  String? fallbackUrl,
});

typedef SaveCardImageCallback = Future<void> Function(
  String filename,
  Uint8List bytes,
);

/// Settings section "الشكوى والتقييم" featuring interactive 5-star rating,
/// live official Arabic letter preview with Tobi's visible logo, and direct
/// WhatsApp / Email / card-save actions — without displaying other users' reviews.
class SettingsFeedbackHub extends StatefulWidget {
  const SettingsFeedbackHub({
    super.key,
    this.accentColor = GeminiPalette.blueAccent,
    this.onSubmitFeedback,
    this.onOpenUrl,
    this.onShareWhatsApp,
    this.onShareEmail,
    this.onSaveCardImage,
  });

  final Color accentColor;
  final SubmitRatedFeedbackCallback? onSubmitFeedback;
  final OpenFeedbackChannelCallback? onOpenUrl;
  final ShareWhatsAppCardCallback? onShareWhatsApp;
  final ShareEmailCardCallback? onShareEmail;
  final SaveCardImageCallback? onSaveCardImage;

  @override
  State<SettingsFeedbackHub> createState() => _SettingsFeedbackHubState();
}

class _SettingsFeedbackHubState extends State<SettingsFeedbackHub> {
  final TextEditingController _commentController = TextEditingController();
  final GlobalKey _letterCardKey = GlobalKey();
  int _selectedRating = 5;
  String _selectedCategory = 'rating';
  bool _submitting = false;
  bool _hoveredCard = false;
  FeedbackSubmitResult? _lastResult;
  Uint8List? _lastCapturedCardPng;
  String? _lastSubmittedNote;
  String? _statusMessage;
  String? _errorMessage;
  Timer? _statusTimer;

  @override
  void dispose() {
    _statusTimer?.cancel();
    _commentController.dispose();
    super.dispose();
  }

  bool get _en => AppPreferencesController.instance.isEnglish;

  Color get _activeMoodColor => switch (_selectedCategory) {
        'complaint' => GeminiPalette.coralRed,
        _ => const Color(0xFFFACC15),
      };

  String get _ratingLabel => _en
      ? switch (_selectedRating) {
          5 => 'Excellent & Outstanding (5 of 5 stars)',
          4 => 'Great & Very Good (4 of 5 stars)',
          3 => 'Good & Acceptable (3 of 5 stars)',
          2 => 'Needs Improvement (2 stars)',
          _ => 'Poor & Needs Follow-up (1 star)',
        }
      : switch (_selectedRating) {
          5 => 'ممتاز واستثنائي (5 من 5 نجمات)',
          4 => 'رائع وجيد جداً (4 من 5 نجمات)',
          3 => 'جيد ومقبول (3 من 5 نجمات)',
          2 => 'يحتاج إلى تحسين (نجمتان)',
          _ => 'ضعيف ويتطلب متابعة (نجمة واحدة)',
        };

  String get _moodReactionText => _en
      ? switch (_selectedRating) {
          5 => 'Awesome! Glad you rated us 5 stars — thank you for trusting Tobi ✨',
          4 => 'Great! A 4-star rating motivates us to keep improving 💙',
          3 => 'Good rating! Tell us what to improve to earn 5 stars 🌟',
          2 => 'We appreciate your honesty — share your note so we can fix it fast 🛠️',
          _ => 'Sorry for the trouble — write your complaint for immediate review 🛡️',
        }
      : switch (_selectedRating) {
          5 => 'ممتاز! يسعدنا تقييمك بـ 5 نجمات — شكراً لثقتك بتوبي ✨',
          4 => 'رائع جداً! تقييم 4 نجمات يحفزنا لتقديم الأفضل دائماً 💙',
          3 => 'تقييم جيد! أخبرنا بما ينقصك لنصل معك إلى 5 نجمات 🌟',
          2 => 'نقدّر صراحتك — شاركنا ملاحظتك لنحسّن التجربة سريعاً 🛠️',
          _ => 'نعتذر عن أي إزعاج — اكتب شكواك ليتم رفعها ومتابعتها فوراً 🛡️',
        };

  String get _officialIntro => _en
      ? (_selectedCategory == 'complaint'
          ? 'We submit an official complaint / report received from the Tobi app for immediate review and resolution:'
          : 'We are pleased to share a new official rating submitted by a Tobi app user through the feedback hub:')
      : (_selectedCategory == 'complaint'
          ? 'نرفع إلى عنايتكم بلاغاً / شكوى رسمية وردت من تطبيق توبي للمراجعة والمعالجة الفورية:'
          : 'يسعدنا إحاطتكم بورود تقييم رسمي جديد من أحد مستخدمي تطبيق توبي عبر واجهة التقييم والملاحظات:');

  String get _officialClosing => _en
      ? (_selectedCategory == 'complaint'
          ? 'Kindly review and resolve this matter in service of our valued Tobi users.'
          : 'With warm regards, Tobi AI Official App Team.')
      : (_selectedCategory == 'complaint'
          ? 'نرجو التكرم بمراجعتها ومعالجتها خدمةً لمستخدمي توبي الكرام.'
          : 'مع خالص التقدير والاحترام، إدارة تطبيق توبي الرسمي — Tobi AI.');

  void _selectStars(int stars) {
    setState(() {
      _selectedRating = stars.clamp(1, 5);
      if (stars <= 2) {
        _selectedCategory = 'complaint';
      } else {
        _selectedCategory = 'rating';
      }
      _errorMessage = null;
    });
  }

  Future<Uint8List?> _captureOfficialCardPng() async {
    try {
      final ctx = _letterCardKey.currentContext;
      if (ctx == null) return null;
      final boundary = ctx.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null || !boundary.hasSize) return null;
      final image = await boundary
          .toImage(pixelRatio: 2.0)
          .timeout(const Duration(seconds: 2));
      try {
        final byteData = await image
            .toByteData(format: ui.ImageByteFormat.png)
            .timeout(const Duration(seconds: 2));
        return byteData?.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    } catch (_) {
      return null;
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final en = _en;
    final rawText = _commentController.text.trim();
    final effectiveComment = rawText.isNotEmpty
        ? rawText
        : (_selectedCategory == 'complaint'
            ? (en
                ? 'Official complaint with rating $_selectedRating/5 stars'
                : 'شكوى رسمية مع تقييم $_selectedRating من 5 نجمات')
            : (en
                ? 'App rating of $_selectedRating/5 stars'
                : 'تقييم التطبيق بـ $_selectedRating من 5 نجمات'));

    setState(() {
      _submitting = true;
      _errorMessage = null;
      _statusMessage = null;
    });

    try {
      final capturedPng = await _captureOfficialCardPng();
      final cardB64 = capturedPng != null && capturedPng.isNotEmpty
          ? base64Encode(capturedPng)
          : null;
      final result = widget.onSubmitFeedback != null
          ? await widget.onSubmitFeedback!(
              effectiveComment,
              rating: _selectedRating,
              category: _selectedCategory,
              cardImageBase64: cardB64,
            )
          : await LocalApiClient.instance.submitFeedback(
              effectiveComment,
              rating: _selectedRating,
              category: _selectedCategory,
              cardImageBase64: cardB64,
            );
      if (!mounted) return;
      _commentController.clear();
      setState(() {
        _submitting = false;
        _lastResult = result;
        _lastCapturedCardPng = capturedPng ?? result?.cardImageBytes;
        _lastSubmittedNote = effectiveComment;
        if (result != null && result.emailSent && result.whatsappSent) {
          _statusMessage = _en
              ? 'Official letter with app logo sent to email & WhatsApp successfully!'
              : 'تم إرسال الخطاب الرسمي بشعار التطبيق إلى الإيميل والواتساب بنجاح!';
        } else if (result != null && result.emailSent) {
          _statusMessage = _en
              ? 'Official letter with app logo sent to email successfully!'
              : 'تم إرسال الخطاب الرسمي بشعار التطبيق إلى بريدك الإلكتروني بنجاح!';
        } else if (result != null && result.whatsappSent) {
          _statusMessage = _en
              ? 'Official message with app logo sent to WhatsApp successfully!'
              : 'تم إرسال الرسالة الرسمية بشعار التطبيق إلى واتساب بنجاح!';
        } else {
          _statusMessage = _en
              ? 'Official letter ready — send it directly via WhatsApp, email, or save the card:'
              : 'تم تجهيز الخطاب الرسمي بشعار التطبيق — أرسله مباشرة إلى واتساب أو الإيميل أو احفظ الصورة:';
        }
      });
      _statusTimer?.cancel();
      _statusTimer = Timer(const Duration(seconds: 25), () {
        if (mounted) {
          setState(() {
            _statusMessage = null;
            _lastResult = null;
          });
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorMessage = _en
              ? 'Could not send feedback right now. Please try again.'
              : 'تعذر إرسال الشكوى والتقييم حالياً، حاول مرة أخرى.';
        });
      }
    }
  }

  Future<void> _sendViaWhatsApp() async {
    final result = _lastResult;
    if (result == null) return;
    final letter = result.officialLetterText.isNotEmpty
        ? result.officialLetterText
        : result.comment;
    final cardPng = _lastCapturedCardPng ?? result.cardImageBytes;
    if (widget.onShareWhatsApp != null) {
      final outcome = await widget.onShareWhatsApp!(
        phone: result.whatsappNumber,
        text: letter,
        imageBytes: cardPng,
        fallbackUrl: result.whatsappUrl,
      );
      if (!mounted) return;
      if (!outcome.launched) {
        setState(() => _errorMessage = 'تعذر فتح واتساب، تأكد من السماح للنوافذ المنبثقة.');
      } else if (outcome.imageAttached) {
        setState(() => _statusMessage = 'تمت مشاركة صورة الخطاب الرسمي المدمجة مع الشعار عبر واتساب!');
      } else if (outcome.imageCopiedToClipboard) {
        setState(() => _statusMessage = 'تم فتح واتساب ونسخ صورة الخطاب بالشعار للحافظة — الصقها بـ Ctrl+V!');
      }
      return;
    }
    if (widget.onOpenUrl != null) {
      await widget.onOpenUrl!(result.whatsappUrl);
    }
  }

  Future<void> _sendViaEmail() async {
    final result = _lastResult;
    if (result == null) return;
    final letter = result.officialLetterText.isNotEmpty
        ? result.officialLetterText
        : result.comment;
    final cardPng = _lastCapturedCardPng ?? result.cardImageBytes;
    if (widget.onShareEmail != null) {
      final outcome = await widget.onShareEmail!(
        email: result.emailRecipient,
        subject: result.emailSubject,
        text: letter,
        imageBytes: cardPng,
        fallbackUrl: result.mailtoUrl,
      );
      if (!mounted) return;
      if (!outcome.launched) {
        setState(() => _errorMessage = 'تعذر فتح تطبيق البريد الإلكتروني.');
      } else if (outcome.imageAttached) {
        setState(() => _statusMessage = 'تم إرفاق صورة الخطاب الرسمي بالشعار في رسالة البريد!');
      } else if (outcome.imageCopiedToClipboard) {
        setState(() => _statusMessage = 'تم فتح البريد ونسخ صورة الخطاب بالشعار للحافظة — الصقها بـ Ctrl+V!');
      }
      return;
    }
    if (widget.onOpenUrl != null) {
      final opened = await widget.onOpenUrl!(result.mailtoUrl);
      if (!opened && mounted) {
        setState(() => _errorMessage = 'تعذر فتح تطبيق البريد الإلكتروني.');
      }
    }
  }

  Future<void> _saveBrandedCardImage() async {
    final bytes = _lastCapturedCardPng ??
        _lastResult?.cardImageBytes ??
        await _captureOfficialCardPng();
    if (bytes == null || bytes.isEmpty) {
      if (mounted) {
        setState(() => _errorMessage = 'تعذر التقاط بطاقة الخطاب الآن.');
      }
      return;
    }
    if (widget.onSaveCardImage != null) {
      await widget.onSaveCardImage!('tobi_official_letter.png', bytes);
    } else {
      await FilePicker.platform.saveFile(
        fileName: 'tobi_official_letter.png',
        bytes: bytes,
      );
    }
    if (mounted) {
      setState(() {
        _errorMessage = null;
        _statusMessage = 'تم حفظ صورة الخطاب الرسمي بشعار توبي بنجاح.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final moodColor = _activeMoodColor;
    final typedText = _commentController.text.trim();
    final livePreviewNote = typedText.isNotEmpty
        ? typedText
        : (_lastSubmittedNote ??
            (_selectedCategory == 'complaint'
                ? (_en
                    ? 'Type complaint details here to appear in the official letter...'
                    : 'اكتب تفاصيل الشكوى هنا لتظهر داخل الخطاب الرسمي...')
                : (_en
                    ? 'Official app rating of $_selectedRating of 5 stars.'
                    : 'تقييم رسمي للتطبيق بـ $_selectedRating من 5 نجمات.')));

    return MouseRegion(
      onEnter: (_) => setState(() => _hoveredCard = true),
      onExit: (_) => setState(() => _hoveredCard = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [
              GeminiPalette.surface,
              moodColor.withValues(alpha: _hoveredCard ? 0.10 : 0.05),
            ],
          ),
          border: Border.all(
            color: moodColor.withValues(alpha: _hoveredCard ? 0.45 : 0.22),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: moodColor.withValues(alpha: _hoveredCard ? 0.16 : 0.07),
              blurRadius: _hoveredCard ? 24 : 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Branded Header
            Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  width: 48,
                  height: 48,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: LinearGradient(
                      colors: [
                        moodColor.withValues(alpha: 0.8),
                        widget.accentColor.withValues(alpha: 0.6),
                      ],
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: Image.asset(
                      'assets/branding/tobi_logo.png',
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const ColoredBox(
                        color: Color(0xFF042B3E),
                        child: Icon(Icons.auto_awesome, color: Colors.white),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppPreferencesController.instance.isEnglish
                            ? 'Complaint & Rating'
                            : 'الشكوى والتقييم',
                        style: const TextStyle(
                          color: GeminiPalette.textPrimary,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        AppPreferencesController.instance.isEnglish
                            ? 'Send an official rating or complaint via email & WhatsApp'
                            : 'أرسل شكواك أو تقييمك بخطاب رسمي مع شعار التطبيق إلى البريد والواتساب',
                        style: const TextStyle(
                          color: GeminiPalette.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Category Pills (تقييم / شكوى)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in <(String, String, IconData, Color)>[
                  (
                    'rating',
                    AppPreferencesController.instance.isEnglish
                        ? 'Rating'
                        : 'تقييم',
                    Icons.star_rounded,
                    const Color(0xFFFACC15),
                  ),
                  (
                    'complaint',
                    AppPreferencesController.instance.isEnglish
                        ? 'Complaint'
                        : 'شكوى',
                    Icons.support_agent_rounded,
                    GeminiPalette.coralRed,
                  ),
                ])
                  ChoiceChip(
                    avatar: Icon(
                      entry.$3,
                      size: 16,
                      color: _selectedCategory == entry.$1
                          ? entry.$4
                          : GeminiPalette.textMuted,
                    ),
                    label: Text(entry.$2),
                    selected: _selectedCategory == entry.$1,
                    selectedColor: entry.$4.withValues(alpha: 0.20),
                    labelStyle: TextStyle(
                      color: _selectedCategory == entry.$1
                          ? GeminiPalette.textPrimary
                          : GeminiPalette.textSecondary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                    side: BorderSide(
                      color: _selectedCategory == entry.$1
                          ? entry.$4.withValues(alpha: 0.65)
                          : GeminiPalette.hairline,
                    ),
                    onSelected: (_) =>
                        setState(() => _selectedCategory = entry.$1),
                  ),
              ],
            ),
            const SizedBox(height: 12),

            // 5-Star & 4-Star Presets + Full 5-Star Interactive Selector
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _QuickStarPresetCard(
                  title: AppPreferencesController.instance.isEnglish
                      ? '5-Star Rating'
                      : 'تقييم 5 نجمات',
                  subtitle: AppPreferencesController.instance.isEnglish
                      ? 'Excellent experience'
                      : 'تجربة ممتازة',
                  starsCount: 5,
                  selected: _selectedRating == 5 && _selectedCategory == 'rating',
                  accentColor: const Color(0xFFFACC15),
                  onTap: () => _selectStars(5),
                ),
                _QuickStarPresetCard(
                  title: AppPreferencesController.instance.isEnglish
                      ? '4-Star Rating'
                      : 'تقييم 4 نجمات',
                  subtitle: AppPreferencesController.instance.isEnglish
                      ? 'Very good experience'
                      : 'تجربة رائعة جداً',
                  starsCount: 4,
                  selected: _selectedRating == 4 && _selectedCategory == 'rating',
                  accentColor: const Color(0xFF38BDF8),
                  onTap: () => _selectStars(4),
                ),
              ],
            ),
            const SizedBox(height: 12),

            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.24),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: moodColor.withValues(alpha: 0.26),
                ),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (int s = 1; s <= 5; s++)
                        Semantics(
                          label: _en
                              ? 'Rate $s out of 5 stars'
                              : 'تقييم $s من 5 نجمات',
                          button: true,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: () => _selectStars(s),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 5, vertical: 2),
                              child: AnimatedScale(
                                scale: s <= _selectedRating ? 1.16 : 0.94,
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOutBack,
                                child: Icon(
                                  s <= _selectedRating
                                      ? Icons.star_rounded
                                      : Icons.star_outline_rounded,
                                  size: 32,
                                  color: s <= _selectedRating
                                      ? const Color(0xFFFACC15)
                                      : GeminiPalette.textMuted,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 240),
                    child: Text(
                      _moodReactionText,
                      key: ValueKey('mood_$_selectedRating'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: moodColor,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Message Input Box (grows dynamically from 1 line to full length)
            TextField(
              controller: _commentController,
              minLines: 1,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              onChanged: (_) => setState(() => _lastSubmittedNote = null),
              style: const TextStyle(
                color: GeminiPalette.textPrimary,
                fontSize: 13.5,
              ),
              decoration: InputDecoration(
                hintText: _selectedCategory == 'complaint'
                    ? (_en
                        ? 'Write your complaint details to send in an official letter...'
                        : 'اكتب تفاصيل شكواك هنا لإرسالها بخطاب رسمي...')
                    : (_en
                        ? 'Write your feedback or note to appear in the official letter...'
                        : 'اكتب رأيك أو ملاحظتك هنا لتظهر داخل الخطاب الرسمي...'),
                hintStyle: const TextStyle(
                  color: GeminiPalette.textMuted,
                  fontSize: 12.5,
                ),
                filled: true,
                fillColor: GeminiPalette.canvas.withValues(alpha: 0.72),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: GeminiPalette.hairline),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: GeminiPalette.hairline),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: moodColor, width: 1.4),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Live Official Branded Letter Preview Card (Captured as PNG & Shown Clearly)
            Text(
              _en
                  ? 'Official Letter & App Logo:'
                  : 'الخطاب الرسمي وشعار التطبيق:',
              style: const TextStyle(
                color: GeminiPalette.textSecondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            RepaintBoundary(
              key: _letterCardKey,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF0E1726),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: moodColor.withValues(alpha: 0.45),
                    width: 1.2,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Official Branded Banner with Visible App Logo Image
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerRight,
                          end: Alignment.centerLeft,
                          colors: [
                            Color(0xFF042B3E),
                            Color(0xFF08698F),
                            Color(0xFF00B4EE),
                          ],
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.7),
                                width: 1.8,
                              ),
                              color: Colors.white,
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Image.asset(
                              'assets/branding/tobi_logo.png',
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const ColoredBox(
                                color: Color(0xFF042B3E),
                                child: Icon(Icons.auto_awesome,
                                    color: Colors.white),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _en
                                      ? 'Tobi Official App • TOBI AI'
                                      : 'تطبيق توبي الرسمي • TOBI AI',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  _selectedCategory == 'complaint'
                                      ? (_en
                                          ? 'Official Complaint Letter'
                                          : 'خطاب شكوى رسمي')
                                      : (_en
                                          ? 'Official Rating & Feedback Letter'
                                          : 'خطاب تقييم وملاحظة رسمي'),
                                  style: const TextStyle(
                                    color: Color(0xFFE0F2FE),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: moodColor.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: moodColor.withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Text(
                                  _selectedCategory == 'complaint'
                                      ? (_en ? 'Official Complaint' : 'شكوى رسمية')
                                      : (_en ? 'Official Rating' : 'تقييم رسمي'),
                                  style: TextStyle(
                                    color: moodColor,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (var s = 1; s <= 5; s++)
                                    Icon(
                                      s <= _selectedRating
                                          ? Icons.star_rounded
                                          : Icons.star_border_rounded,
                                      size: 16,
                                      color: s <= _selectedRating
                                          ? const Color(0xFFFACC15)
                                          : GeminiPalette.textMuted,
                                    ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _en
                                ? 'Dear Tobi Team,'
                                : 'السلام عليكم ورحمة الله وبركاته،،',
                            style: const TextStyle(
                              color: GeminiPalette.textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _officialIntro,
                            style: const TextStyle(
                              color: GeminiPalette.textSecondary,
                              fontSize: 12.5,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _en
                                ? 'Rating: $_ratingLabel'
                                : 'التقييم: $_ratingLabel',
                            style: TextStyle(
                              color: moodColor,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(12),
                              border: Border(
                                right: BorderSide(color: moodColor, width: 3.5),
                              ),
                            ),
                            child: Text(
                              '«$livePreviewNote»',
                              style: const TextStyle(
                                color: GeminiPalette.textPrimary,
                                fontSize: 13,
                                height: 1.55,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _officialClosing,
                            style: const TextStyle(
                              color: Color(0xFF7DD3FC),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            FilledButton.icon(
              onPressed: _submitting ? null : _submit,
              style: FilledButton.styleFrom(
                backgroundColor: moodColor,
                foregroundColor: const Color(0xFF0B1320),
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: _submitting
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Color(0xFF0B1320),
                      ),
                    )
                  : const Icon(Icons.send_rounded),
              label: Text(
                _submitting
                    ? (AppPreferencesController.instance.isEnglish
                        ? 'Preparing & sending official letter...'
                        : 'جارٍ إعداد وإرسال الخطاب الرسمي...')
                    : (AppPreferencesController.instance.isEnglish
                        ? 'Submit Rating / Complaint'
                        : 'إرسال الشكوى والتقييم'),
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
              ),
            ),

            if (_statusMessage != null) ...[
              const SizedBox(height: 12),
              AnimatedContainer(
                duration: const Duration(milliseconds: 240),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF19352B),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: GeminiPalette.green.withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _statusMessage!,
                      style: const TextStyle(
                        color: GeminiPalette.green,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (_lastResult != null) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (!_lastResult!.whatsappSent)
                            FilledButton.tonalIcon(
                              onPressed: _sendViaWhatsApp,
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF163D2B),
                                foregroundColor: const Color(0xFF4ADE80),
                              ),
                              icon: const Icon(Icons.chat_rounded, size: 17),
                              label: Text(_en ? 'Send via WhatsApp' : 'إرسال عبر واتساب'),
                            ),
                          if (!_lastResult!.emailSent &&
                              _lastResult!.mailtoUrl.isNotEmpty)
                            FilledButton.tonalIcon(
                              onPressed: _sendViaEmail,
                              style: FilledButton.styleFrom(
                                backgroundColor: GeminiPalette.activePill,
                                foregroundColor: GeminiPalette.activePillInk,
                              ),
                              icon: const Icon(Icons.mail_outline_rounded,
                                  size: 17),
                              label: Text(_en ? 'Send via Email' : 'إرسال بالإيميل'),
                            ),
                          OutlinedButton.icon(
                            onPressed: _saveBrandedCardImage,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFE0F2FE),
                              side: const BorderSide(color: Color(0xFF38BDF8)),
                            ),
                            icon: const Icon(Icons.image_outlined, size: 17),
                            label: Text(_en
                                ? 'Save Branded Letter Image'
                                : 'حفظ صورة الخطاب بالشعار'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ] else if (_errorMessage != null) ...[
              const SizedBox(height: 10),
              Text(
                _errorMessage!,
                style: const TextStyle(
                  color: GeminiPalette.coralRed,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _QuickStarPresetCard extends StatelessWidget {
  const _QuickStarPresetCard({
    required this.title,
    required this.subtitle,
    required this.starsCount,
    required this.selected,
    required this.accentColor,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final int starsCount;
  final bool selected;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: selected
                ? accentColor.withValues(alpha: 0.18)
                : GeminiPalette.surfaceHigh,
            border: Border.all(
              color: selected
                  ? accentColor.withValues(alpha: 0.85)
                  : GeminiPalette.hairline,
              width: selected ? 1.5 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color:
                          selected ? accentColor : GeminiPalette.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < starsCount; i++)
                        const Icon(
                          Icons.star_rounded,
                          size: 14,
                          color: Color(0xFFFACC15),
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  color: GeminiPalette.textMuted,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
