import 'dart:async';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../local_api.dart';
import '../platform/app_launcher.dart';
import '../settings/app_preferences.dart';

/// Shared Google Gemini Dark Mode color palette used uniformly across inner
/// workspaces, chat bubbles, composer, cards, and action pills.
class GeminiPalette {
  const GeminiPalette._();

  static const Color canvas = Color(0xFF131314);
  static const Color surface = Color(0xFF1E1F20);
  static const Color surfaceHigh = Color(0xFF282A2C);
  static const Color surfaceHover = Color(0xFF333537);
  static const Color activePill = Color(0xFF004A77);
  static const Color activePillInk = Color(0xFFC2E7FF);
  static const Color blueAccent = Color(0xFFA8C7FA);
  static const Color blueInk = Color(0xFF062E6F);
  static const Color coralRed = Color(0xFFF28B82);
  static const Color green = Color(0xFF81C995);
  static const Color hairline = Color(0xFF3C4043);
  static const Color textPrimary = Color(0xFFE3E3E3);
  static const Color textSecondary = Color(0xFFC4C7C5);
  static const Color textMuted = Color(0xFF9AA0A6);

  static const List<Color> sparkleGradient = [
    Color(0xFF4285F4),
    Color(0xFF9B72CB),
    Color(0xFFD96570),
    Color(0xFFA8C7FA),
  ];
}

/// Displays the official Tobi brand logo (`assets/branding/tobi_logo.png`) in
/// place of the generic sparkle icon, with optional soft ambient glow.
class GeminiSparkleIcon extends StatelessWidget {
  const GeminiSparkleIcon({
    super.key,
    this.size = 24,
    this.glow = false,
  });

  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular((size * 0.28).clamp(6.0, 20.0));
    final logo = ClipRRect(
      borderRadius: radius,
      child: Image.asset(
        'assets/branding/tobi_logo.png',
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          width: size,
          height: size,
          color: GeminiPalette.surfaceHigh,
          child: Icon(
            Icons.auto_awesome_rounded,
            size: size * 0.62,
            color: GeminiPalette.blueAccent,
          ),
        ),
      ),
    );
    if (!glow) return logo;
    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4285F4).withValues(alpha: 0.26),
            blurRadius: size * 0.45,
          ),
        ],
      ),
      child: logo,
    );
  }
}

/// Enables fluid spring bouncing physics and pointer responsiveness across
/// touch, mouse, trackpad, and high-refresh-rate (120Hz+) displays.
class FluidScrollBehavior extends MaterialScrollBehavior {
  const FluidScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
        PointerDeviceKind.invertedStylus,
      };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
}

/// Frosted liquid-glass container isolated in its own RepaintBoundary so 120Hz
/// animations stay silky without triggering full-tree backdrop blur repaints.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = 24,
    this.blurSigma = 22,
    this.tintColor = const Color(0xFF171822),
    this.highlightColor = const Color(0xFFFFFFFF),
    this.opacity = 0.72,
    this.borderOpacity = 0.18,
    this.padding,
    this.margin,
    this.showShadow = true,
  });

  final Widget child;
  final double borderRadius;
  final double blurSigma;
  final Color tintColor;
  final Color highlightColor;
  final double opacity;
  final double borderOpacity;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final bool showShadow;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    return RepaintBoundary(
      child: Container(
        margin: margin,
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: showShadow
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.36),
                    blurRadius: 28,
                    offset: const Offset(0, 12),
                  ),
                ]
              : null,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
            child: Container(
              padding: padding,
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [
                    Color.lerp(tintColor, highlightColor, 0.08)!
                        .withValues(alpha: opacity),
                    tintColor.withValues(
                      alpha: (opacity + 0.12).clamp(0.0, 0.92),
                    ),
                  ],
                ),
                border: Border.all(
                  color: highlightColor.withValues(alpha: borderOpacity),
                  width: 1.0,
                ),
              ),
              child: Material(
                type: MaterialType.transparency,
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SidebarNavItem {
  const SidebarNavItem({
    required this.id,
    required this.icon,
    required this.label,
    required this.section,
    this.badge,
    this.accentColor,
    required this.onTap,
  });

  final String id;
  final IconData icon;
  final String label;
  final String section;
  final String? badge;
  final Color? accentColor;
  final VoidCallback onTap;
}

/// Floating frosted-glass AI Sidebar (`AiGlassSidebar`) that smoothly morphs
/// between a slim icon rail (68px) and expanded glass sidebar (252px) with a
/// vertically gliding illuminated capsule pill across rows.
class AiGlassSidebar extends StatelessWidget {
  const AiGlassSidebar({
    super.key,
    required this.expanded,
    required this.onToggleExpanded,
    required this.activeId,
    required this.items,
    required this.accentColor,
    required this.onAskOrbTap,
    required this.userLabel,
    required this.userSubtitle,
    required this.isGuest,
    required this.onAccountTap,
    this.avatarBytes,
    this.onSubmitFeedback,
    this.onOpenFeedbackUrl,
    this.onShareWhatsApp,
    this.onShareEmail,
  });

  final bool expanded;
  final VoidCallback onToggleExpanded;
  final String activeId;
  final List<SidebarNavItem> items;
  final Color accentColor;
  final VoidCallback onAskOrbTap;
  final String userLabel;
  final String userSubtitle;
  final bool isGuest;
  final VoidCallback onAccountTap;
  final Uint8List? avatarBytes;
  final Future<FeedbackSubmitResult?> Function(String comment)? onSubmitFeedback;
  final Future<bool> Function(String url)? onOpenFeedbackUrl;
  final Future<ShareChannelOutcome> Function({
    required String phone,
    required String text,
    Uint8List? imageBytes,
    String? fallbackUrl,
  })? onShareWhatsApp;
  final Future<ShareChannelOutcome> Function({
    required String email,
    required String subject,
    required String text,
    Uint8List? imageBytes,
    String? fallbackUrl,
  })? onShareEmail;

  @override
  Widget build(BuildContext context) {
    final width = expanded ? 252.0 : 68.0;
    final sections = <String>[];
    for (final item in items) {
      if (!sections.contains(item.section)) {
        sections.add(item.section);
      }
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      width: width,
      margin: const EdgeInsets.fromLTRB(8, 12, 12, 12),
      child: GlassSurface(
        borderRadius: expanded ? 28 : 34,
        blurSigma: 24,
        tintColor: const Color(0xFF171822),
        highlightColor: Colors.white,
        opacity: 0.72,
        borderOpacity: 0.18,
        padding: EdgeInsets.symmetric(
          horizontal: expanded ? 12 : 8,
          vertical: 12,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final showExpanded = expanded && constraints.maxWidth >= 148;
            return Column(
              crossAxisAlignment: showExpanded
                  ? CrossAxisAlignment.stretch
                  : CrossAxisAlignment.center,
              children: [
                if (showExpanded)
                  Row(
                    children: [
                      const GeminiSparkleIcon(size: 34),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppPreferencesController.instance.isEnglish
                                  ? 'Tobi • AI'
                                  : 'توبي • Tobi',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFFF8FAFC),
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                              ),
                            ),
                            Text(
                              AppPreferencesController.instance.isEnglish
                                  ? 'Smart Workspace'
                                  : 'المساحة الذكية',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFF94A3B8),
                                fontSize: 10.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _RoundGlassChevron(
                        expanded: true,
                        onTap: onToggleExpanded,
                      ),
                    ],
                  )
                else
                  _RoundGlassChevron(
                    expanded: false,
                    onTap: onToggleExpanded,
                  ),

                const SizedBox(height: 12),

                // Glowing Live Ask glass pill
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: onAskOrbTap,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: EdgeInsets.symmetric(
                        horizontal: showExpanded ? 10 : 5,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: LinearGradient(
                          colors: [
                            accentColor.withValues(alpha: 0.22),
                            Colors.white.withValues(alpha: 0.08),
                          ],
                        ),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.18),
                        ),
                      ),
                      child: Row(
                        mainAxisSize:
                            showExpanded ? MainAxisSize.max : MainAxisSize.min,
                        children: [
                          ClipOval(
                            child: Image.asset(
                              'assets/branding/tobi_orb.png',
                              width: 30,
                              height: 30,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  const GeminiSparkleIcon(size: 26),
                            ),
                          ),
                          if (showExpanded) ...[
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                AppPreferencesController.instance.isEnglish
                                    ? 'Ask Tobi Live...'
                                    : 'اسأل توبي لايف...',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFFE2E8F0),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 10),

                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.zero,
                    child: _AnimatedSidebarNavList(
                      sections: sections,
                      items: items,
                      activeId: activeId,
                      showExpanded: showExpanded,
                      accentColor: accentColor,
                    ),
                  ),
                ),

                const SizedBox(height: 8),

                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: onAccountTap,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: showExpanded ? 8 : 4,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisAlignment: showExpanded
                            ? MainAxisAlignment.start
                            : MainAxisAlignment.center,
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              CircleAvatar(
                                radius: 16,
                                backgroundColor:
                                    accentColor.withValues(alpha: 0.24),
                                backgroundImage: avatarBytes != null
                                    ? MemoryImage(avatarBytes!)
                                    : null,
                                child: avatarBytes == null
                                    ? Icon(
                                        isGuest
                                            ? Icons.person_outline_rounded
                                            : Icons.verified_user_rounded,
                                        size: 18,
                                        color: Colors.white,
                                      )
                                    : null,
                              ),
                              Positioned(
                                right: -1,
                                bottom: -1,
                                child: Container(
                                  width: 9,
                                  height: 9,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF4ADE80),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: const Color(0xFF171822),
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (showExpanded) ...[
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    userLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    userSubtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Color(0xFF94A3B8),
                                      fontSize: 10.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.swap_horiz_rounded,
                              size: 17,
                              color: Colors.white.withValues(alpha: 0.65),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 8),

                SidebarFeedbackField(
                  compact: !showExpanded,
                  accentColor: accentColor,
                  onExpandRequest: showExpanded ? null : onToggleExpanded,
                  onSubmitFeedback: onSubmitFeedback,
                  onOpenUrl: onOpenFeedbackUrl,
                  onShareWhatsApp: onShareWhatsApp,
                  onShareEmail: onShareEmail,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class SidebarFeedbackField extends StatefulWidget {
  const SidebarFeedbackField({
    super.key,
    required this.compact,
    this.accentColor = const Color(0xFFA8C7FA),
    this.onExpandRequest,
    this.onSubmitFeedback,
    this.onOpenUrl,
    this.onShareWhatsApp,
    this.onShareEmail,
  });

  final bool compact;
  final Color accentColor;
  final VoidCallback? onExpandRequest;
  final Future<FeedbackSubmitResult?> Function(String comment)? onSubmitFeedback;
  final Future<bool> Function(String url)? onOpenUrl;
  final Future<ShareChannelOutcome> Function({
    required String phone,
    required String text,
    Uint8List? imageBytes,
    String? fallbackUrl,
  })? onShareWhatsApp;
  final Future<ShareChannelOutcome> Function({
    required String email,
    required String subject,
    required String text,
    Uint8List? imageBytes,
    String? fallbackUrl,
  })? onShareEmail;

  @override
  State<SidebarFeedbackField> createState() => _SidebarFeedbackFieldState();
}

class _SidebarFeedbackFieldState extends State<SidebarFeedbackField> {
  final _controller = TextEditingController();
  bool _submitting = false;
  bool _sent = false;
  FeedbackSubmitResult? _lastResult;
  String? _errorText;
  Timer? _resetStatusTimer;

  @override
  void dispose() {
    _resetStatusTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  String get _confirmationMessage {
    final en = AppPreferencesController.instance.isEnglish;
    final result = _lastResult;
    if (result == null) {
      return en ? 'Feedback sent, thank you!' : 'تم إرسال تعليقك، شكراً لك!';
    }
    if (result.emailSent && result.whatsappSent) {
      return en
          ? 'Feedback sent to email & WhatsApp successfully!'
          : 'تم إرسال تعليقك إلى الإيميل وواتساب بنجاح!';
    }
    if (result.emailSent) {
      return en
          ? 'Feedback sent to email successfully!'
          : 'تم إرسال تعليقك إلى بريدك الإلكتروني بنجاح!';
    }
    if (result.whatsappSent) {
      return en
          ? 'Feedback sent to WhatsApp successfully!'
          : 'تم إرسال تعليقك إلى واتساب بنجاح!';
    }
    return en
        ? 'Feedback saved! Send directly via WhatsApp or Email:'
        : 'تم حفظ تعليقك! أرسله مباشرة عبر واتساب أو الإيميل:';
  }

  Future<void> _submit() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _submitting) return;
    setState(() {
      _submitting = true;
      _sent = false;
      _lastResult = null;
      _errorText = null;
    });
    try {
      FeedbackSubmitResult? result;
      if (widget.onSubmitFeedback != null) {
        result = await widget.onSubmitFeedback!(text);
      }
      if (!mounted) return;
      _controller.clear();
      setState(() {
        _sent = true;
        _lastResult = result;
        _submitting = false;
      });
      _resetStatusTimer?.cancel();
      final stayLonger =
          result != null && (!result.emailSent || !result.whatsappSent);
      _resetStatusTimer = Timer(
        stayLonger ? const Duration(seconds: 18) : const Duration(seconds: 3),
        () {
          if (mounted) {
            setState(() {
              _sent = false;
              _lastResult = null;
            });
          }
        },
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorText = 'تعذر إرسال التعليق حالياً.';
        });
      }
    }
  }

  Future<void> _launchDirectChannel(String url) async {
    if (url.isEmpty || widget.onOpenUrl == null) return;
    final opened = await widget.onOpenUrl!(url);
    if (!opened && mounted) {
      setState(() => _errorText = 'تعذر فتح التطبيق الخارجي، تأكد من السماح للنوافذ المنبثقة.');
    }
  }

  Future<void> _shareWhatsApp(FeedbackSubmitResult result) async {
    final letter = result.officialLetterText.isNotEmpty
        ? result.officialLetterText
        : result.comment;
    if (widget.onShareWhatsApp != null) {
      final outcome = await widget.onShareWhatsApp!(
        phone: result.whatsappNumber,
        text: letter,
        imageBytes: result.cardImageBytes,
        fallbackUrl: result.whatsappUrl,
      );
      if (!mounted) return;
      if (!outcome.launched) {
        setState(() => _errorText = 'تعذر فتح واتساب.');
      } else if (outcome.imageCopiedToClipboard) {
        setState(() => _errorText = null);
      }
      return;
    }
    await _launchDirectChannel(result.whatsappUrl);
  }

  Future<void> _shareEmail(FeedbackSubmitResult result) async {
    final letter = result.officialLetterText.isNotEmpty
        ? result.officialLetterText
        : result.comment;
    if (widget.onShareEmail != null) {
      final outcome = await widget.onShareEmail!(
        email: result.emailRecipient,
        subject: result.emailSubject,
        text: letter,
        imageBytes: result.cardImageBytes,
        fallbackUrl: result.mailtoUrl,
      );
      if (!mounted) return;
      if (!outcome.launched) {
        setState(() => _errorText = 'تعذر فتح البريد.');
      }
      return;
    }
    await _launchDirectChannel(result.mailtoUrl);
  }

  @override
  Widget build(BuildContext context) {
    final en = AppPreferencesController.instance.isEnglish;
    if (widget.compact) {
      return Tooltip(
        message: en ? 'User Feedback' : 'تعليقات المستخدم',
        child: Material(
          color: Colors.white.withValues(alpha: 0.08),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: widget.onExpandRequest,
            child: SizedBox(
              width: 36,
              height: 36,
              child: Icon(
                Icons.rate_review_outlined,
                size: 18,
                color: widget.accentColor,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.14),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                Icons.rate_review_outlined,
                size: 14,
                color: widget.accentColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  en ? 'User Feedback' : 'تعليقات المستخدم',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFC4C7C5),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 160),
                  child: TextField(
                    controller: _controller,
                    minLines: 1,
                    maxLines: null,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                    ),
                  decoration: InputDecoration(
                    hintText: en
                        ? 'Write your feedback or note...'
                        : 'اكتب تعليقك أو ملاحظتك...',
                    hintStyle: const TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 11.5,
                    ),
                    isDense: true,
                    filled: true,
                    fillColor: Colors.black.withValues(alpha: 0.28),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: widget.accentColor.withValues(alpha: 0.7),
                        width: 1.1,
                      ),
                    ),
                  ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 32,
                height: 32,
                child: IconButton.filled(
                  tooltip: en ? 'Send feedback' : 'إرسال التعليق',
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    backgroundColor: widget.accentColor,
                    foregroundColor: const Color(0xFF062E6F),
                  ),
                  onPressed: _submitting ? null : _submit,
                  icon: _submitting
                      ? const SizedBox.square(
                          dimension: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFF062E6F),
                          ),
                        )
                      : const Icon(Icons.send_rounded, size: 15),
                ),
              ),
            ],
          ),
          if (_sent) ...[
            const SizedBox(height: 5),
            Text(
              _confirmationMessage,
              style: const TextStyle(
                color: Color(0xFF81C995),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (_lastResult != null &&
                (!_lastResult!.emailSent || !_lastResult!.whatsappSent)) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (!_lastResult!.whatsappSent &&
                      _lastResult!.whatsappUrl.isNotEmpty)
                    _FeedbackQuickChip(
                      icon: Icons.chat_rounded,
                      label: en ? 'WhatsApp' : 'واتساب',
                      color: const Color(0xFF4ADE80),
                      onTap: () => _shareWhatsApp(_lastResult!),
                    ),
                  if (!_lastResult!.emailSent &&
                      _lastResult!.mailtoUrl.isNotEmpty)
                    _FeedbackQuickChip(
                      icon: Icons.mail_outline_rounded,
                      label: en ? 'Email' : 'الإيميل',
                      color: widget.accentColor,
                      onTap: () => _shareEmail(_lastResult!),
                    ),
                ],
              ),
            ],
          ] else if (_errorText != null) ...[
            const SizedBox(height: 5),
            Text(
              _errorText!,
              style: const TextStyle(
                color: Color(0xFFF28B82),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FeedbackQuickChip extends StatelessWidget {
  const _FeedbackQuickChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: color),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundGlassChevron extends StatelessWidget {
  const _RoundGlassChevron({required this.expanded, required this.onTap});

  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final en = AppPreferencesController.instance.isEnglish;
    return Tooltip(
      message: expanded
          ? (en ? 'Collapse sidebar' : 'تصغير القائمة')
          : (en ? 'Expand sidebar' : 'توسيع القائمة'),
      child: Material(
        color: Colors.white.withValues(alpha: 0.14),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 30,
            height: 30,
            child: Icon(
              expanded
                  ? Icons.chevron_right_rounded
                  : Icons.chevron_left_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarTile extends StatelessWidget {
  const _SidebarTile({
    required this.item,
    required this.expanded,
    required this.active,
    required this.accentColor,
  });

  final SidebarNavItem item;
  final bool expanded;
  final bool active;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final iconColor = active
        ? Colors.white
        : (item.accentColor ?? Colors.white.withValues(alpha: 0.78));

    final child = SizedBox(
      height: 44,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: item.onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: expanded ? 10 : 0,
                vertical: 8,
              ),
              child: expanded
                  ? Row(
                      children: [
                        Icon(item.icon, size: 19, color: iconColor),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: active
                                  ? Colors.white
                                  : const Color(0xFFE2E8F0),
                              fontSize: 13,
                              fontWeight:
                                  active ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ),
                        if (item.badge != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: (item.accentColor ?? accentColor)
                                  .withValues(alpha: 0.9),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              item.badge!,
                              style: const TextStyle(
                                color: Color(0xFF070B14),
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                      ],
                    )
                  : Center(
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Icon(item.icon, size: 21, color: iconColor),
                          if (item.badge != null)
                            Positioned(
                              right: -5,
                              top: -4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: item.accentColor ?? accentColor,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  item.badge!,
                                  style: const TextStyle(
                                    color: Color(0xFF070B14),
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ),
    );

    if (!expanded) {
      return Tooltip(message: item.label, child: child);
    }
    return child;
  }
}

class _AnimatedSidebarNavList extends StatelessWidget {
  const _AnimatedSidebarNavList({
    required this.sections,
    required this.items,
    required this.activeId,
    required this.showExpanded,
    required this.accentColor,
  });

  final List<String> sections;
  final List<SidebarNavItem> items;
  final String activeId;
  final bool showExpanded;
  final Color accentColor;

  static const double _tileHeight = 44.0;
  static const double _expandedHeaderHeight = 28.0;
  static const double _collapsedDividerHeight = 13.0;

  @override
  Widget build(BuildContext context) {
    var cursorY = 0.0;
    double? activeTop;
    final rows = <Widget>[];

    for (var sIdx = 0; sIdx < sections.length; sIdx++) {
      final section = sections[sIdx];
      if (showExpanded) {
        rows.add(
          SizedBox(
            height: _expandedHeaderHeight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 2),
              child: Text(
                section,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.45),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ),
        );
        cursorY += _expandedHeaderHeight;
      } else if (sIdx > 0) {
        rows.add(
          SizedBox(
            height: _collapsedDividerHeight,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Divider(
                  height: 1,
                  color: Colors.white.withValues(alpha: 0.10),
                ),
              ),
            ),
          ),
        );
        cursorY += _collapsedDividerHeight;
      }

      for (final item in items.where((i) => i.section == section)) {
        if (item.id == activeId) {
          activeTop = cursorY + 2;
        }
        rows.add(
          _SidebarTile(
            item: item,
            expanded: showExpanded,
            active: item.id == activeId,
            accentColor: accentColor,
          ),
        );
        cursorY += _tileHeight;
      }
    }

    return Stack(
      children: [
        if (activeTop != null)
          AnimatedPositioned(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            top: activeTop,
            left: 0,
            right: 0,
            height: _tileHeight - 4,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.white.withValues(alpha: 0.24),
                    accentColor.withValues(alpha: 0.14),
                  ],
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.26),
                ),
                boxShadow: [
                  BoxShadow(
                    color: accentColor.withValues(alpha: 0.18),
                    blurRadius: 14,
                  ),
                ],
              ),
            ),
          ),
        Column(
          crossAxisAlignment: showExpanded
              ? CrossAxisAlignment.stretch
              : CrossAxisAlignment.center,
          children: rows,
        ),
      ],
    );
  }
}

class BottomDockItem {
  const BottomDockItem({
    required this.id,
    required this.icon,
    required this.label,
    this.accentColor,
  });

  final String id;
  final IconData icon;
  final String label;
  final Color? accentColor;
}

/// Floating frosted-glass bottom dock synced continuously to a [PageController]
/// so its illuminated selection pill glides smoothly between tabs on swipe/tap.
class GlassBottomDock extends StatelessWidget {
  const GlassBottomDock({
    super.key,
    required this.items,
    required this.pageController,
    required this.activeIndex,
    required this.onSelect,
    required this.accentColor,
  });

  final List<BottomDockItem> items;
  final PageController pageController;
  final int activeIndex;
  final ValueChanged<int> onSelect;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      borderRadius: 28,
      blurSigma: 26,
      tintColor: const Color(0xFF151928),
      highlightColor: accentColor,
      opacity: 0.80,
      borderOpacity: 0.22,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: SizedBox(
        height: 56,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final slotW = constraints.maxWidth / items.length;
            return AnimatedBuilder(
              animation: pageController,
              builder: (context, _) {
                var page = activeIndex.toDouble();
                if (pageController.hasClients &&
                    pageController.positions.length == 1) {
                  try {
                    page = (pageController.page ?? page)
                        .clamp(0.0, (items.length - 1).toDouble());
                  } catch (_) {}
                }
                final activeAccent = items[activeIndex].accentColor ?? accentColor;

                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    PositionedDirectional(
                      start: page * slotW + 2,
                      top: 2,
                      bottom: 2,
                      width: (slotW - 4).clamp(24.0, double.infinity),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.white.withValues(alpha: 0.25),
                              activeAccent.withValues(alpha: 0.16),
                            ],
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.28),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: activeAccent.withValues(alpha: 0.22),
                              blurRadius: 14,
                            ),
                          ],
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < items.length; i++)
                          Expanded(
                            child: _BottomDockTile(
                              item: items[i],
                              selected: i == activeIndex,
                              proximity:
                                  (1.0 - (page - i).abs()).clamp(0.0, 1.0),
                              accentColor: items[i].accentColor ?? accentColor,
                              onTap: () => onSelect(i),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _BottomDockTile extends StatelessWidget {
  const _BottomDockTile({
    required this.item,
    required this.selected,
    required this.proximity,
    required this.accentColor,
    required this.onTap,
  });

  final BottomDockItem item;
  final bool selected;
  final double proximity;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scale = 0.94 + (0.12 * proximity);
    final labelColor = Color.lerp(
      const Color(0xFF94A3B8),
      Colors.white,
      proximity,
    );
    final iconColor = Color.lerp(
      Colors.white.withValues(alpha: 0.72),
      accentColor,
      proximity,
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Transform.scale(
          scale: scale,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(item.icon, size: 20, color: iconColor),
              const SizedBox(height: 2),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    item.label,
                    maxLines: 1,
                    style: TextStyle(
                      color: labelColor,
                      fontSize: 10.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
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
