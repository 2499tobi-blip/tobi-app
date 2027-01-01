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
  bool _showCardPreview = false;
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
    final en = _en;
    final isComplaint = _selectedCategory == 'complaint';
    final typedText = _commentController.text.trim();
    final livePreviewNote = typedText.isNotEmpty
        ? typedText
        : (_lastSubmittedNote ??
            (isComplaint
                ? (en
                    ? 'Type complaint details here...'
                    : 'اكتب تفاصيل الشكوى هنا...')
                : (en
                    ? 'Official app rating of $_selectedRating/5 stars.'
                    : 'تقييم رسمي للتطبيق ($_selectedRating من 5 نجمات).')));

    Future<void> openGmailCompose() async {
      final result = _lastResult;
      final subject = result?.emailSubject ??
          (isComplaint
              ? 'تطبيق توبي الرسمي | شكوى وملاحظة رسمية'
              : 'تطبيق توبي الرسمي | تقييم رسمي ($_selectedRating/5)');
      final body = result?.officialLetterText.isNotEmpty == true
          ? result!.officialLetterText
          : (livePreviewNote);
      final to = result?.emailRecipient ?? LocalApiClient.defaultFeedbackEmail;
      final gmailUrl =
          'https://mail.google.com/mail/?view=cm&fs=1&to=${Uri.encodeComponent(to)}'
          '&su=${Uri.encodeComponent(subject)}'
          '&body=${Uri.encodeComponent(body)}';
      if (widget.onOpenUrl != null) {
        await widget.onOpenUrl!(gmailUrl);
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: GeminiPalette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: GeminiPalette.hairline.withValues(alpha: 0.75),
        ),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Compact Header
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.asset(
                  'assets/branding/tobi_logo.png',
                  width: 34,
                  height: 34,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const ColoredBox(
                    color: Color(0xFF042B3E),
                    child: Icon(Icons.auto_awesome, color: Colors.white, size: 18),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      en ? 'Complaint & Rating' : 'الشكوى والتقييم',
                      style: const TextStyle(
                        color: GeminiPalette.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${LocalApiClient.defaultFeedbackEmail} • +${LocalApiClient.defaultFeedbackWhatsapp}',
                      textDirection: TextDirection.ltr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: GeminiPalette.textMuted,
                        fontSize: 10.8,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Single Compact Row: [تقييم | شكوى] + Inline 5 Stars
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final entry in <(String, String, Color)>[
                    ('rating', en ? 'Rating' : 'تقييم', const Color(0xFFFACC15)),
                    ('complaint', en ? 'Complaint' : 'شكوى', GeminiPalette.coralRed),
                  ])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => setState(() => _selectedCategory = entry.$1),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            color: _selectedCategory == entry.$1
                                ? entry.$3
                                : GeminiPalette.surfaceHigh,
                            border: Border.all(
                              color: _selectedCategory == entry.$1
                                  ? entry.$3
                                  : GeminiPalette.hairline,
                            ),
                          ),
                          child: Text(
                            entry.$2,
                            style: TextStyle(
                              color: _selectedCategory == entry.$1
                                  ? const Color(0xFF0B1320)
                                  : GeminiPalette.textPrimary,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (int s = 1; s <= 5; s++)
                    Semantics(
                      label: en
                          ? 'Rate $s out of 5 stars'
                          : 'تقييم $s من 5 نجمات',
                      button: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => _selectStars(s),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Icon(
                            s <= _selectedRating
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            size: 27,
                            color: s <= _selectedRating
                                ? const Color(0xFFFACC15)
                                : GeminiPalette.textMuted,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _moodReactionText,
            style: const TextStyle(
              color: GeminiPalette.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),

          // Compact Message Input
          TextField(
            controller: _commentController,
            minLines: 2,
            maxLines: 5,
            keyboardType: TextInputType.multiline,
            onChanged: (_) => setState(() => _lastSubmittedNote = null),
            style: const TextStyle(
              color: GeminiPalette.textPrimary,
              fontSize: 13,
            ),
            decoration: InputDecoration(
              hintText: isComplaint
                  ? (en
                      ? 'Write your complaint briefly...'
                      : 'اكتب تفاصيل شكواك باختصار...')
                  : (en
                      ? 'Write your rating note briefly...'
                      : 'اكتب ملاحظتك أو تقييمك باختصار...'),
              hintStyle: const TextStyle(
                color: GeminiPalette.textMuted,
                fontSize: 12,
              ),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              filled: true,
              fillColor: GeminiPalette.canvas,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: GeminiPalette.hairline),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: GeminiPalette.hairline),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: moodColor, width: 1.3),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Primary Send + Optional Preview Toggle
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _submitting ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: moodColor,
                    foregroundColor: const Color(0xFF0B1320),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: _submitting
                      ? const SizedBox.square(
                          dimension: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFF0B1320),
                          ),
                        )
                      : const Icon(Icons.send_rounded, size: 17),
                  label: Text(
                    _submitting
                        ? (en ? 'Sending...' : 'جارٍ الإرسال...')
                        : (en
                            ? 'Submit Rating / Complaint'
                            : 'إرسال الشكوى والتقييم'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: en
                    ? 'Preview official letter'
                    : 'معاينة الخطاب الرسمي',
                onPressed: () =>
                    setState(() => _showCardPreview = !_showCardPreview),
                icon: Icon(
                  _showCardPreview
                      ? Icons.visibility_off_rounded
                      : Icons.visibility_rounded,
                  size: 18,
                  color: GeminiPalette.textSecondary,
                ),
              ),
            ],
          ),

          if (_showCardPreview) ...[
            const SizedBox(height: 10),
            Text(
              en ? 'Official Letter & App Logo:' : 'الخطاب الرسمي وشعار التطبيق:',
              style: const TextStyle(
                color: GeminiPalette.textSecondary,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            RepaintBoundary(
              key: _letterCardKey,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF0E1726),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: moodColor.withValues(alpha: 0.45),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color(0xFF042B3E),
                            Color(0xFF08698F),
                            Color(0xFF00B4EE),
                          ],
                        ),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(9),
                            child: Image.asset(
                              'assets/branding/tobi_logo.png',
                              width: 36,
                              height: 36,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const ColoredBox(
                                color: Color(0xFF042B3E),
                                child: Icon(Icons.auto_awesome,
                                    color: Colors.white, size: 18),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              en
                                  ? 'Tobi Official App • TOBI AI'
                                  : 'تطبيق توبي الرسمي • TOBI AI',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '$_officialIntro\n$_ratingLabel',
                            style: const TextStyle(
                              color: GeminiPalette.textSecondary,
                              fontSize: 11.5,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(10),
                              border: Border(
                                right: BorderSide(color: moodColor, width: 3),
                              ),
                            ),
                            child: Text(
                              '«$livePreviewNote»',
                              style: const TextStyle(
                                color: GeminiPalette.textPrimary,
                                fontSize: 12.2,
                                height: 1.45,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '$_officialClosing\n${LocalApiClient.defaultFeedbackEmail} • +${LocalApiClient.defaultFeedbackWhatsapp}',
                            style: const TextStyle(
                              color: Color(0xFF7DD3FC),
                              fontSize: 10.8,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],

          if (_statusMessage != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF19352B),
                borderRadius: BorderRadius.circular(12),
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
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (_lastResult != null) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (!_lastResult!.whatsappSent)
                          FilledButton.tonalIcon(
                            onPressed: _sendViaWhatsApp,
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF163D2B),
                              foregroundColor: const Color(0xFF4ADE80),
                              visualDensity: VisualDensity.compact,
                            ),
                            icon: const Icon(Icons.chat_rounded, size: 15),
                            label: Text(en
                                ? 'Send via WhatsApp'
                                : 'إرسال عبر واتساب'),
                          ),
                        if (!_lastResult!.emailSent &&
                            _lastResult!.mailtoUrl.isNotEmpty)
                          FilledButton.tonalIcon(
                            onPressed: _sendViaEmail,
                            style: FilledButton.styleFrom(
                              backgroundColor: GeminiPalette.activePill,
                              foregroundColor: GeminiPalette.activePillInk,
                              visualDensity: VisualDensity.compact,
                            ),
                            icon: const Icon(Icons.mail_outline_rounded,
                                size: 15),
                            label: Text(en
                                ? 'Send via Email'
                                : 'إرسال بالإيميل'),
                          ),
                        if (!_lastResult!.emailSent && widget.onOpenUrl != null)
                          OutlinedButton.icon(
                            onPressed: openGmailCompose,
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            icon: const Icon(Icons.open_in_new_rounded,
                                size: 14),
                            label: Text(en ? 'Open Gmail' : 'فتح في Gmail'),
                          ),
                        if (_showCardPreview || _lastCapturedCardPng != null)
                          OutlinedButton.icon(
                            onPressed: _saveBrandedCardImage,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFE0F2FE),
                              side: const BorderSide(color: Color(0xFF38BDF8)),
                              visualDensity: VisualDensity.compact,
                            ),
                            icon: const Icon(Icons.image_outlined, size: 15),
                            label: Text(en
                                ? 'Save Card'
                                : 'حفظ صورة البطاقة'),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ] else if (_errorMessage != null) ...[
            const SizedBox(height: 8),
            Text(
              _errorMessage!,
              style: const TextStyle(
                color: GeminiPalette.coralRed,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
