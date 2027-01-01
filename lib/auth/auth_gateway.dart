import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../local_api.dart';
import '../settings/app_preferences.dart';

enum AuthEntryMode { choose, signIn, createAccount }

/// Clean white/cyan SignUp & Login gateway with the sweeping curved wave curtain
/// matching the @ilmah mobile & desktop morphing card model.
class TobiAuthGatewayScreen extends StatefulWidget {
  const TobiAuthGatewayScreen({
    super.key,
    required this.onContinueAsGuest,
    required this.onAuthenticated,
    this.initialMode = AuthEntryMode.choose,
    this.onSendOtp,
    this.onRegisterAccount,
    this.onSignInAccount,
    this.onRequestPasswordReset,
    this.onConfirmPasswordReset,
  });

  final VoidCallback onContinueAsGuest;
  final VoidCallback onAuthenticated;
  final AuthEntryMode initialMode;
  final Future<Map<String, dynamic>> Function(String email, {String purpose})?
      onSendOtp;
  final Future<void> Function(
    String email,
    String password, {
    String displayName,
    String? otpCode,
  })? onRegisterAccount;
  final Future<void> Function(String email, String password)? onSignInAccount;
  final Future<Map<String, dynamic>> Function(String email)?
      onRequestPasswordReset;
  final Future<void> Function({
    required String email,
    required String code,
    required String newPassword,
  })? onConfirmPasswordReset;

  @override
  State<TobiAuthGatewayScreen> createState() => _TobiAuthGatewayScreenState();
}

class _TobiAuthGatewayScreenState extends State<TobiAuthGatewayScreen>
    with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _otpController = TextEditingController();

  late final AnimationController _waveCtrl;
  late final Animation<double> _wave;
  late final AnimationController _guestLiftCtrl;
  late final Animation<double> _guestLift;
  late final AnimationController _ambientCtrl;

  late bool _isRegisterMode = widget.initialMode == AuthEntryMode.createAccount;
  bool _passwordVisible = false;
  bool _awaitingRegisterOtp = false;
  bool _busy = false;
  bool _guestLifting = false;
  String? _error;
  String? _infoHint;

  bool get _en => AppPreferencesController.instance.isEnglish;
  bool get _locked => _busy || _guestLifting;

  static const _deepTeal = Color(0xFF042B3E);
  static const _oceanBlue = Color(0xFF08698F);
  static const _brightCyan = Color(0xFF00B4EE);
  static const _pureCyan = Color(0xFF00C6FF);
  static const _inputBg = Color(0xFFEFEFEF);
  static const _headingInk = Color(0xFF222831);

  @override
  void initState() {
    super.initState();
    _waveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
      value: _isRegisterMode ? 1.0 : 0.0,
    );
    _wave = CurvedAnimation(
      parent: _waveCtrl,
      curve: Curves.easeInOutCubic,
    );
    _guestLiftCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
    );
    _guestLift = CurvedAnimation(
      parent: _guestLiftCtrl,
      curve: Curves.easeInOutCubic,
    );
    _ambientCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..forward();
  }

  @override
  void dispose() {
    _ambientCtrl.dispose();
    _waveCtrl.dispose();
    _guestLiftCtrl.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _handleGuestEntry() async {
    if (_locked) return;
    setState(() {
      _guestLifting = true;
      _error = null;
      _infoHint = null;
    });
    try {
      await _guestLiftCtrl.forward(from: 0.0);
    } finally {
      if (mounted) {
        setState(() => _guestLifting = false);
        widget.onContinueAsGuest();
      }
    }
  }

  void _toggleRegisterMode(bool register) {
    if (_locked || _isRegisterMode == register) return;
    setState(() {
      _isRegisterMode = register;
      _awaitingRegisterOtp = false;
      _otpController.clear();
      _error = null;
      _infoHint = null;
      _passwordVisible = false;
    });
    if (register) {
      _waveCtrl.forward();
    } else {
      _waveCtrl.reverse();
    }
    _ambientCtrl.forward(from: 0.0);
  }

  bool _validEmail(String email) {
    final trimmed = email.trim();
    if (trimmed.isEmpty || trimmed.contains('..')) return false;
    return RegExp(
      r"^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)+$",
    ).hasMatch(trimmed);
  }

  Future<void> _sendRegisterOtp({
    bool resend = false,
    bool fallbackDirectOnUnconfigured = true,
  }) async {
    final email = _emailController.text.trim();
    if (!_validEmail(email)) {
      setState(() => _error = _en
          ? 'Enter a valid email address.'
          : 'أدخل بريداً إلكترونياً صحيحاً.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _infoHint = null;
    });
    try {
      final sendFn = widget.onSendOtp;
      if (sendFn != null) {
        await sendFn(email, purpose: 'register');
      } else {
        await LocalApiClient.instance.sendOtp(email, purpose: 'register');
      }
      if (!mounted) return;
      setState(() {
        _awaitingRegisterOtp = true;
        _infoHint = resend
            ? (_en
                ? 'A 6-digit verification code was resent to your email.'
                : 'تمت إعادة إرسال رمز التحقق المكوّن من 6 أرقام إلى بريدك.')
            : (_en
                ? 'A 6-digit verification code was sent to your email.'
                : 'تم إرسال رمز تحقق مكوّن من 6 أرقام إلى بريدك الإلكتروني.');
      });
    } on LocalApiException catch (err) {
      final emailUnconfigured = err.statusCode == 503 ||
          err.code == 'email-delivery-unconfigured' ||
          err.message.contains('RESEND_API_KEY') ||
          err.message.contains('SMTP_PASSWORD');
      if (fallbackDirectOnUnconfigured &&
          widget.onSendOtp == null &&
          emailUnconfigured) {
        await _completeDirectRegistration();
        return;
      }
      if (mounted) {
        setState(() => _error = _mapError(err.code, err.message));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = _en
            ? 'Could not send verification code right now.'
            : 'تعذر إرسال رمز التحقق عبر البريد حالياً.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _completeDirectRegistration() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final displayName = _nameController.text.trim();
    try {
      final registerFn = widget.onRegisterAccount;
      if (registerFn != null) {
        await registerFn(
          email,
          password,
          displayName: displayName,
        );
      } else {
        await LocalApiClient.instance.register(
          email,
          password,
          displayName: displayName,
        );
      }
      if (!mounted) return;
      widget.onAuthenticated();
    } on LocalApiException catch (err) {
      if (mounted) {
        setState(() => _error = _mapError(err.code, err.message));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = _en
            ? 'Could not reach the server right now.'
            : 'تعذر الاتصال بالخادم حالياً.');
      }
    }
  }

  Future<void> _submitForm() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final displayName = _nameController.text.trim();

    if (_isRegisterMode && !_awaitingRegisterOtp) {
      if (widget.onSendOtp != null) {
        await _sendRegisterOtp(fallbackDirectOnUnconfigured: false);
        return;
      }
      setState(() {
        _busy = true;
        _error = null;
        _infoHint = null;
      });
      final otpEnabled = await LocalApiClient.instance.isOtpEmailEnabled();
      if (!mounted) return;
      if (otpEnabled) {
        setState(() => _busy = false);
        await _sendRegisterOtp(fallbackDirectOnUnconfigured: true);
        return;
      }
      try {
        await _completeDirectRegistration();
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
      _infoHint = null;
    });
    try {
      if (_isRegisterMode) {
        final otp = _awaitingRegisterOtp ? _otpController.text.trim() : null;
        final registerFn = widget.onRegisterAccount;
        if (registerFn != null) {
          await registerFn(
            email,
            password,
            displayName: displayName,
            otpCode: otp,
          );
        } else {
          await LocalApiClient.instance.register(
            email,
            password,
            displayName: displayName,
            otpCode: otp,
          );
        }
      } else {
        final signInFn = widget.onSignInAccount;
        if (signInFn != null) {
          await signInFn(email, password);
        } else {
          await LocalApiClient.instance.signIn(email, password);
        }
      }
      if (!mounted) return;
      widget.onAuthenticated();
    } on LocalApiException catch (err) {
      if (mounted) {
        setState(() => _error = _mapError(err.code, err.message));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = _en
            ? 'Could not reach the server right now.'
            : 'تعذر الاتصال بالخادم حالياً.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openForgotPasswordDialog() async {
    final succeeded = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (_) => _ForgotPasswordDialog(
        initialEmail: _emailController.text.trim(),
        validateEmail: _validEmail,
        mapError: _mapError,
        onRequestReset: widget.onRequestPasswordReset,
        onConfirmReset: widget.onConfirmPasswordReset,
      ),
    );
    if (succeeded == true && mounted) {
      widget.onAuthenticated();
    }
  }

  String _mapError(String code, String fallback) {
    final lower = fallback.toLowerCase();
    final en = _en;
    return switch (code) {
      'email-already-in-use' ||
      'already-exists' =>
        en ? 'This email is already registered.' : 'هذا البريد الإلكتروني مسجل مسبقاً.',
      'invalid-email' =>
        en ? 'Invalid email format.' : 'صيغة البريد الإلكتروني غير صحيحة.',
      'weak-password' => en
          ? 'Use a password with at least 8 characters.'
          : 'استخدم كلمة مرور من 8 أحرف على الأقل.',
      'invalid-argument' => lower.contains('password')
          ? (en
              ? 'Use a password with at least 8 characters.'
              : 'استخدم كلمة مرور من 8 أحرف على الأقل.')
          : lower.contains('email')
              ? (en
                  ? 'Invalid email format.'
                  : 'صيغة البريد الإلكتروني غير صحيحة.')
              : (en ? 'Please check the entered details.' : 'تحقق من صحة البيانات المدخلة.'),
      'user-not-found' ||
      'wrong-password' ||
      'invalid-credential' ||
      'unauthenticated' =>
        en
            ? 'Incorrect email or password.'
            : 'البريد الإلكتروني أو كلمة المرور غير صحيحة.',
      'too-many-requests' =>
        en ? 'Too many attempts, please wait a moment.' : 'محاولات كثيرة، انتظر لحظة.',
      _ => (fallback.contains('RESEND_API_KEY') ||
              fallback.contains('SMTP_PASSWORD') ||
              code == 'email-delivery-unconfigured')
          ? (en
              ? 'Email verification codes are currently unavailable on this server.'
              : 'إرسال رموز التحقق عبر البريد غير مفعّل على الخادم حالياً.')
          : fallback.isEmpty
              ? (en ? 'Could not sign in.' : 'تعذر تسجيل الدخول.')
              : fallback,
    };
  }

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.canPop(context);
    return AnimatedBuilder(
      animation: AppPreferencesController.instance,
      builder: (context, _) {
        final en = _en;
        final prefs = AppPreferencesController.instance;
        return Directionality(
          textDirection: en ? TextDirection.ltr : TextDirection.rtl,
          child: Theme(
            data: ThemeData.light(useMaterial3: true).copyWith(
              textTheme: ThemeData.light(useMaterial3: true).textTheme.apply(
                    fontFamily: prefs.activeFontFamily,
                    fontFamilyFallback: prefs.activeFontFallback,
                  ),
            ),
        child: Scaffold(
          backgroundColor: const Color(0xFFD6E6F2),
          body: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFE6EFF7),
                  Color(0xFFCEE2F2),
                ],
              ),
            ),
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isMobile = constraints.maxWidth <= 650;
                  final cardWidth = isMobile
                      ? (constraints.maxWidth - 28).clamp(290.0, 410.0)
                      : (constraints.maxWidth - 40).clamp(620.0, 840.0);
                  final minCardH = isMobile ? 590.0 : 500.0;
                  final cardHeight = isMobile
                      ? (constraints.maxHeight - 28).clamp(minCardH, 700.0)
                      : (constraints.maxHeight - 40).clamp(minCardH, 550.0);

                  return Stack(
                    children: [
                      Center(
                        child: AnimatedBuilder(
                          animation: _guestLift,
                          builder: (context, child) {
                            final liftT = _guestLift.value;
                            final slideUpT =
                                ((liftT - 0.18) / 0.82).clamp(0.0, 1.0);
                            return Opacity(
                              opacity: (1.0 - slideUpT * 0.28).clamp(0.0, 1.0),
                              child: Transform.translate(
                                offset: Offset(0, -cardHeight * 0.16 * slideUpT),
                                child: child,
                              ),
                            );
                          },
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(14),
                            child: Container(
                              width: cardWidth,
                              height: cardHeight,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(30),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x2E042B3E),
                                    blurRadius: 34,
                                    offset: Offset(0, 14),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(30),
                                child: AnimatedBuilder(
                                  animation:
                                      Listenable.merge([_wave, _guestLift]),
                                  builder: (context, _) {
                                    final t = _wave.value;
                                    final liftT = _guestLift.value;
                                    final showRegisterUi = t >= 0.5;
                                    return Stack(
                                      children: [
                                        // Active form area positioned opposite the curved curtain.
                                        _buildPositionedForm(
                                          isMobile: isMobile,
                                          cardW: cardWidth,
                                          cardH: cardHeight,
                                          showRegister: showRegisterUi,
                                          t: t,
                                        ),
                                        // Giant sweeping curved wave curtain (CSS toggle-box::before).
                                        _buildSweepingCurtain(
                                          isMobile: isMobile,
                                          cardW: cardWidth,
                                          cardH: cardHeight,
                                          t: t,
                                        ),
                                        // Login banner ("أهلاً بك!" -> Register)
                                        _buildTogglePanel(
                                          isMobile: isMobile,
                                          cardW: cardWidth,
                                          cardH: cardHeight,
                                          isRegisterPanel: false,
                                          t: t,
                                        ),
                                        // Register banner ("مرحباً بعودتك!" -> Login)
                                        _buildTogglePanel(
                                          isMobile: isMobile,
                                          cardW: cardWidth,
                                          cardH: cardHeight,
                                          isRegisterPanel: true,
                                          t: t,
                                        ),
                                        // Upward sweeping gradient wave curtain when entering as Guest.
                                        if (liftT > 0.001)
                                          _buildGuestUpwardCurtain(
                                            cardW: cardWidth,
                                            cardH: cardHeight,
                                            liftT: liftT,
                                          ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (canPop)
                        PositionedDirectional(
                          top: 8,
                          start: 8,
                          child: IconButton.filledTonal(
                            tooltip: en ? 'Back' : 'رجوع',
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.white.withValues(alpha: 0.88),
                              foregroundColor: _deepTeal,
                            ),
                            onPressed: _locked ? null : () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
      },
    );
  }

  Widget _buildSweepingCurtain({
    required bool isMobile,
    required double cardW,
    required double cardH,
    required double t,
  }) {
    if (isMobile) {
      final giantH = cardH * 3.0;
      final top = lerpDouble(-cardH * 2.68, cardH * 0.69, t)!;
      return Positioned(
        left: 0,
        right: 0,
        top: top,
        height: giantH,
        child: IgnorePointer(
          child: AnimatedBuilder(
            animation: _ambientCtrl,
            builder: (context, _) {
              final pulse = _ambientCtrl.value;
              return DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(cardW * 0.36),
                  boxShadow: [
                    BoxShadow(
                      color: _pureCyan.withValues(alpha: 0.22 + 0.14 * pulse),
                      blurRadius: 34 + 12 * pulse,
                      spreadRadius: 2,
                    ),
                  ],
                  gradient: LinearGradient(
                    begin: Alignment(-0.2 + 0.4 * pulse, 1.0),
                    end: Alignment(0.2 - 0.4 * pulse, -1.0),
                    stops: const [0.0, 0.34, 0.70, 1.0],
                    colors: const [_deepTeal, _oceanBlue, _brightCyan, _pureCyan],
                  ),
                ),
              );
            },
          ),
        ),
      );
    }

    final giantW = cardW * 3.0;
    final left = lerpDouble(-cardW * 2.50, cardW * 0.50, t)!;
    return Positioned(
      top: 0,
      bottom: 0,
      left: left,
      width: giantW,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _ambientCtrl,
          builder: (context, _) {
            final pulse = _ambientCtrl.value;
            return DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(145),
                boxShadow: [
                  BoxShadow(
                    color: _pureCyan.withValues(alpha: 0.20 + 0.16 * pulse),
                    blurRadius: 36 + 14 * pulse,
                    spreadRadius: 2,
                  ),
                ],
                gradient: LinearGradient(
                  begin: Alignment(1.0, -0.2 + 0.4 * pulse),
                  end: Alignment(-1.0, 0.2 - 0.4 * pulse),
                  stops: const [0.0, 0.34, 0.70, 1.0],
                  colors: const [_deepTeal, _oceanBlue, _brightCyan, _pureCyan],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildGuestUpwardCurtain({
    required double cardW,
    required double cardH,
    required double liftT,
  }) {
    final top = lerpDouble(cardH + 16, -cardH * 0.38, liftT)!;
    final labelOpacity = ((liftT - 0.16) / 0.45).clamp(0.0, 1.0);
    return Positioned(
      left: -cardW * 0.12,
      right: -cardW * 0.12,
      top: top,
      height: cardH * 1.65,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(cardW * 0.42),
            gradient: const LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              stops: [0.0, 0.34, 0.70, 1.0],
              colors: [_deepTeal, _oceanBlue, _brightCyan, _pureCyan],
            ),
          ),
          child: Align(
            alignment: const Alignment(0, -0.35),
            child: Opacity(
              opacity: labelOpacity,
              child: Transform.translate(
                offset: Offset(0, (1.0 - labelOpacity) * 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.arrow_upward_rounded,
                      color: Colors.white,
                      size: 32,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _en ? 'Welcome as a Guest' : 'مرحباً بك كضيف',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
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
  }

  Widget _buildTogglePanel({
    required bool isMobile,
    required double cardW,
    required double cardH,
    required bool isRegisterPanel,
    required double t,
  }) {
    final visibleStrength = isRegisterPanel
        ? ((t - 0.62) / 0.38).clamp(0.0, 1.0)
        : (1.0 - (t / 0.38)).clamp(0.0, 1.0);
    if (visibleStrength <= 0.01) {
      return const SizedBox.shrink();
    }

    final slideOffset = isRegisterPanel
        ? (1.0 - visibleStrength) * 26.0
        : -(1.0 - visibleStrength) * 26.0;

    final panelContent = Opacity(
      opacity: visibleStrength,
      child: Transform.translate(
        offset: Offset(isMobile ? 0 : slideOffset, isMobile ? slideOffset : 0),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                isRegisterPanel
                    ? (_en ? 'Welcome Back!' : 'مرحباً بعودتك!')
                    : (_en ? 'Hello!' : 'أهلاً بك!'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: isMobile ? 25 : 28,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isRegisterPanel
                    ? (_en ? 'Already have an account?' : 'لديك حساب بالفعل؟')
                    : (_en ? "Don't have an account?" : 'ليس لديك حساب؟'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.92),
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: 158,
                height: 44,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white, width: 1.6),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: _locked
                      ? null
                      : () => _toggleRegisterMode(!isRegisterPanel),
                  child: Text(
                    isRegisterPanel
                        ? (_en ? 'Sign In' : 'تسجيل الدخول')
                        : (_en ? 'Sign Up' : 'تسجيل حساب'),
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (isMobile) {
      return Positioned(
        left: 0,
        right: 0,
        top: isRegisterPanel ? null : 0,
        bottom: isRegisterPanel ? 0 : null,
        height: cardH * 0.31,
        child: IgnorePointer(
          ignoring: visibleStrength < 0.75,
          child: panelContent,
        ),
      );
    }

    return Positioned(
      top: 0,
      bottom: 0,
      left: isRegisterPanel ? null : 0,
      right: isRegisterPanel ? 0 : null,
      width: cardW * 0.50,
      child: IgnorePointer(
        ignoring: visibleStrength < 0.75,
        child: panelContent,
      ),
    );
  }

  Widget _buildPositionedForm({
    required bool isMobile,
    required double cardW,
    required double cardH,
    required bool showRegister,
    required double t,
  }) {
    final formOpacity = showRegister
        ? ((t - 0.5) / 0.5).clamp(0.0, 1.0)
        : ((0.5 - t) / 0.5).clamp(0.0, 1.0);

    final child = Opacity(
      opacity: formOpacity,
      child: IgnorePointer(
        ignoring: formOpacity < 0.65,
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: isMobile ? 24 : 34,
              vertical: isMobile ? 16 : 24,
            ),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    showRegister
                        ? (_en ? 'Create Account' : 'إنشاء حساب')
                        : (_en ? 'Sign In' : 'تسجيل الدخول'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: _headingInk,
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: showRegister ? 14 : 18),
                  if (showRegister) ...[
                    _buildModelInput(
                      controller: _nameController,
                      hint: _en ? 'Username' : 'اسم المستخدم',
                      icon: Icons.person_rounded,
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 11),
                  ],
                  _buildModelInput(
                    controller: _emailController,
                    hint: _en ? 'Email' : 'البريد الإلكتروني',
                    icon: showRegister ? Icons.mail_rounded : Icons.person_rounded,
                    keyboardType: TextInputType.emailAddress,
                    textDirection: TextDirection.ltr,
                    textInputAction: TextInputAction.next,
                    validator: (value) {
                      if (value == null || !_validEmail(value.trim())) {
                        return _en
                            ? 'Enter a valid email address.'
                            : 'أدخل بريداً إلكترونياً صحيحاً.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 11),
                  _buildModelInput(
                    controller: _passwordController,
                    hint: _en ? 'Password' : 'كلمة المرور',
                    icon: Icons.lock_rounded,
                    obscureText: !_passwordVisible,
                    textInputAction: TextInputAction.done,
                    onToggleVisibility: () =>
                        setState(() => _passwordVisible = !_passwordVisible),
                    passwordVisible: _passwordVisible,
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return _en ? 'Enter your password.' : 'أدخل كلمة المرور.';
                      }
                      if (showRegister && value.length < 8) {
                        return _en ? 'At least 8 characters.' : '8 أحرف على الأقل.';
                      }
                      return null;
                    },
                    onFieldSubmitted: (_) => _submitForm(),
                  ),
                  if (!showRegister) ...[
                    const SizedBox(height: 8),
                    Center(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: _locked ? null : _openForgotPasswordDialog,
                        child: Padding(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          child: Text(
                            _en ? 'Forgot password?' : 'نسيت كلمة المرور؟',
                            style: const TextStyle(
                              color: Color(0xFF4B5563),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (showRegister && _awaitingRegisterOtp) ...[
                    const SizedBox(height: 11),
                    _buildModelInput(
                      controller: _otpController,
                      hint: _en
                          ? 'Verification code sent to email (6 digits)'
                          : 'رمز التحقق المرسل للبريد (6 أرقام)',
                      icon: Icons.verified_user_outlined,
                      keyboardType: TextInputType.number,
                      textDirection: TextDirection.ltr,
                      textInputAction: TextInputAction.done,
                      validator: (value) {
                        final cleaned = value?.trim() ?? '';
                        if (!RegExp(r'^\d{6}$').hasMatch(cleaned)) {
                          return _en
                              ? 'Enter a 6-digit code.'
                              : 'أدخل رمزاً مكوّناً من 6 أرقام.';
                        }
                        return null;
                      },
                      onFieldSubmitted: (_) => _submitForm(),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        TextButton(
                          onPressed: _locked
                              ? null
                              : () => setState(() {
                                    _awaitingRegisterOtp = false;
                                    _otpController.clear();
                                    _error = null;
                                    _infoHint = null;
                                  }),
                          child: Text(
                            _en ? 'Edit email' : 'تعديل البريد',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        TextButton(
                          onPressed: _locked
                              ? null
                              : () => _sendRegisterOtp(resend: true),
                          child: Text(
                            _en ? 'Resend code' : 'إعادة إرسال الرمز',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFFDC2626),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ] else if (_infoHint != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _infoHint!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: _oceanBlue,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  SizedBox(height: showRegister ? 14 : 12),
                  _GradientPillButton(
                    label: showRegister
                        ? (_awaitingRegisterOtp
                            ? (_en
                                ? 'Verify Code & Create Account'
                                : 'تأكيد الرمز وإنشاء الحساب')
                            : (_en
                                ? 'Create Account & Continue'
                                : 'إنشاء الحساب والدخول'))
                        : (_en ? 'Sign In' : 'تسجيل الدخول'),
                    busy: _busy,
                    onPressed: _locked ? null : _submitForm,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _en ? 'Or continue quickly now' : 'أو تابع بسرعة الآن',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFF6B7280),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _SquareModelAction(
                        icon: Icons.bolt_rounded,
                        label: _en ? 'Continue as Guest' : 'الدخول كضيف',
                        onTap: _locked ? null : _handleGuestEntry,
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

    if (isMobile) {
      return Positioned(
        left: 0,
        right: 0,
        top: showRegister ? 0 : cardH * 0.31,
        bottom: showRegister ? cardH * 0.31 : 0,
        child: child,
      );
    }

    return Positioned(
      top: 0,
      bottom: 0,
      left: showRegister ? 0 : cardW * 0.50,
      right: showRegister ? cardW * 0.50 : 0,
      child: child,
    );
  }

  Widget _buildModelInput({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    TextInputType? keyboardType,
    TextDirection? textDirection,
    TextInputAction? textInputAction,
    bool obscureText = false,
    bool? passwordVisible,
    VoidCallback? onToggleVisibility,
    String? Function(String?)? validator,
    ValueChanged<String>? onFieldSubmitted,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      textDirection: textDirection,
      textInputAction: textInputAction,
      obscureText: obscureText,
      validator: validator,
      onFieldSubmitted: onFieldSubmitted,
      style: const TextStyle(
        color: _headingInk,
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(
          color: Color(0xFF888888),
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        filled: true,
        fillColor: _inputBg,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _brightCyan, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFDC2626), width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFDC2626), width: 1.4),
        ),
        errorStyle: const TextStyle(fontSize: 11, height: 1.0),
        suffixIcon: onToggleVisibility != null
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: (passwordVisible ?? false)
                        ? (_en ? 'Hide password' : 'إخفاء كلمة المرور')
                        : (_en ? 'Show password' : 'إظهار كلمة المرور'),
                    onPressed: onToggleVisibility,
                    icon: Icon(
                      (passwordVisible ?? false)
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 18,
                      color: const Color(0xFF6B7280),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 12),
                    child: Icon(icon, size: 19, color: const Color(0xFF4B5563)),
                  ),
                ],
              )
            : Icon(icon, size: 19, color: const Color(0xFF4B5563)),
      ),
    );
  }
}

class _GradientPillButton extends StatelessWidget {
  const _GradientPillButton({
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFF042B3E),
            Color(0xFF08698F),
            Color(0xFF00B4EE),
          ],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22042B3E),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onPressed,
          child: Center(
            child: busy
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _SquareModelAction extends StatelessWidget {
  const _SquareModelAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: const Color(0xFFD1D5DB),
              width: 1.5,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 19, color: const Color(0xFF08698F)),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  color: Color(0xFF222831),
                  fontSize: 13.5,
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

class _ForgotPasswordDialog extends StatefulWidget {
  const _ForgotPasswordDialog({
    required this.initialEmail,
    required this.validateEmail,
    required this.mapError,
    this.onRequestReset,
    this.onConfirmReset,
  });

  final String initialEmail;
  final bool Function(String) validateEmail;
  final String Function(String code, String fallback) mapError;
  final Future<Map<String, dynamic>> Function(String email)? onRequestReset;
  final Future<void> Function({
    required String email,
    required String code,
    required String newPassword,
  })? onConfirmReset;

  @override
  State<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<_ForgotPasswordDialog> {
  late final TextEditingController _emailCtrl;
  final _codeCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  bool _passVisible = false;
  String? _error;
  String? _info;

  @override
  void initState() {
    super.initState();
    _emailCtrl = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _codeCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _requestCode() async {
    final email = _emailCtrl.text.trim();
    final en = AppPreferencesController.instance.isEnglish;
    if (!widget.validateEmail(email)) {
      setState(() {
        _error = en
            ? 'Enter a valid email address.'
            : 'أدخل بريداً إلكترونياً صحيحاً.';
        _info = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      final fn = widget.onRequestReset;
      if (fn != null) {
        await fn(email);
      } else {
        await LocalApiClient.instance.requestPasswordReset(email);
      }
      if (mounted) {
        setState(() {
          _codeSent = true;
          _info = en
              ? 'A 6-digit code was sent to your email (valid for 10 minutes).'
              : 'تم إرسال رمز من 6 أرقام إلى بريدك الإلكتروني (صالح لمدة 10 دقائق).';
        });
      }
    } on LocalApiException catch (e) {
      if (mounted) setState(() => _error = widget.mapError(e.code, e.message));
    } catch (_) {
      if (mounted) {
        setState(() => _error = en
            ? 'Could not send reset code right now.'
            : 'تعذر إرسال رمز الاستعادة الآن.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmReset() async {
    final en = AppPreferencesController.instance.isEnglish;
    final email = _emailCtrl.text.trim();
    final code = _codeCtrl.text.trim();
    final nextPass = _passCtrl.text;
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = en
          ? 'Enter the 6-digit verification code.'
          : 'أدخل رمز التحقق المكوّن من 6 أرقام.');
      return;
    }
    if (nextPass.length < 8) {
      setState(() => _error = en
          ? 'New password must be at least 8 characters.'
          : 'كلمة المرور الجديدة يجب أن تكون 8 أحرف فأكثر.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final fn = widget.onConfirmReset;
      if (fn != null) {
        await fn(email: email, code: code, newPassword: nextPass);
      } else {
        await LocalApiClient.instance.confirmPasswordReset(
          email: email,
          code: code,
          newPassword: nextPass,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } on LocalApiException catch (e) {
      if (mounted) setState(() => _error = widget.mapError(e.code, e.message));
    } catch (_) {
      if (mounted) {
        setState(() => _error = en
            ? 'Could not update password right now.'
            : 'تعذر تحديث كلمة المرور الآن.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final en = AppPreferencesController.instance.isEnglish;
    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: AlertDialog(
        title: Text(en ? 'Reset Password' : 'استعادة كلمة المرور'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                en
                    ? 'We will send a 6-digit verification code to your email to reset your password.'
                    : 'سنرسل لك رمز تحقق مكوّن من 6 أرقام عبر البريد الإلكتروني لإعادة تعيين كلمة المرور.',
                style: const TextStyle(fontSize: 13, height: 1.45),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _emailCtrl,
                enabled: !_busy && !_codeSent,
                keyboardType: TextInputType.emailAddress,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: en ? 'Email' : 'البريد الإلكتروني',
                  prefixIcon: const Icon(Icons.email_outlined),
                  border: const OutlineInputBorder(),
                ),
              ),
              if (_codeSent) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _codeCtrl,
                  enabled: !_busy,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: en
                        ? 'Verification code (6 digits)'
                        : 'رمز التحقق (6 أرقام)',
                    hintText: '123456',
                    counterText: '',
                    prefixIcon: const Icon(Icons.verified_user_outlined),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _passCtrl,
                  enabled: !_busy,
                  obscureText: !_passVisible,
                  decoration: InputDecoration(
                    labelText: en
                        ? 'New password (8+ characters)'
                        : 'كلمة المرور الجديدة (8 أحرف فأكثر)',
                    prefixIcon: const Icon(Icons.lock_reset_rounded),
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _passVisible = !_passVisible),
                      icon: Icon(_passVisible
                          ? Icons.visibility_off_rounded
                          : Icons.visibility_rounded),
                    ),
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(
                      color: Color(0xFFDC2626),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600),
                ),
              ] else if (_info != null) ...[
                const SizedBox(height: 10),
                Text(
                  _info!,
                  style: const TextStyle(
                      color: Color(0xFF08698F),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600),
                ),
              ],
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed:
                        _busy ? null : () => Navigator.of(context).pop(false),
                    child: Text(en ? 'Cancel' : 'إلغاء'),
                  ),
                  if (_codeSent)
                    TextButton(
                      onPressed: _busy ? null : _requestCode,
                      child: Text(en ? 'Resend' : 'إعادة إرسال'),
                    ),
                  FilledButton(
                    onPressed:
                        _busy ? null : (_codeSent ? _confirmReset : _requestCode),
                    child: Text(
                      _busy
                          ? (en ? 'Working...' : 'جارٍ التنفيذ...')
                          : (_codeSent
                              ? (en
                                  ? 'Confirm & Update Password'
                                  : 'تأكيد وتحديث كلمة المرور')
                              : (en
                                  ? 'Send Verification Code'
                                  : 'إرسال رمز التحقق')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
