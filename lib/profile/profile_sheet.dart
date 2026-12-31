import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../local_api.dart';
import '../settings/app_preferences.dart';

typedef PickAvatarCallback = Future<({String filename, Uint8List bytes})?> Function();
typedef SaveUsernameCallback = Future<LocalUser> Function(String displayName);
typedef UploadAvatarCallback = Future<LocalUser> Function(
  String filename,
  Uint8List bytes,
);
typedef ClearAvatarCallback = Future<LocalUser> Function();
typedef ChangePasswordCallback = Future<Map<String, dynamic>> Function({
  required String currentPassword,
  required String newPassword,
  bool revokeOtherSessions,
});
typedef ListSessionsCallback = Future<List<AuthSessionInfo>> Function();
typedef RevokeSessionsCallback = Future<int> Function({
  bool keepCurrent,
  String? sessionId,
});

Future<void> showTobiProfileSheet(
  BuildContext context, {
  required LocalUser? user,
  required VoidCallback onSwitchAccount,
  required Future<void> Function() onSignOut,
  VoidCallback? onSignIn,
  VoidCallback? onCreateAccount,
  PickAvatarCallback? onPickAvatar,
  SaveUsernameCallback? onSaveUsername,
  UploadAvatarCallback? onUploadAvatar,
  ClearAvatarCallback? onClearAvatar,
  ChangePasswordCallback? onChangePassword,
  ListSessionsCallback? onListSessions,
  RevokeSessionsCallback? onRevokeSessions,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => TobiProfileSheet(
      user: user,
      onSwitchAccount: onSwitchAccount,
      onSignOut: onSignOut,
      onSignIn: onSignIn,
      onCreateAccount: onCreateAccount,
      onPickAvatar: onPickAvatar,
      onSaveUsername: onSaveUsername,
      onUploadAvatar: onUploadAvatar,
      onClearAvatar: onClearAvatar,
      onChangePassword: onChangePassword,
      onListSessions: onListSessions,
      onRevokeSessions: onRevokeSessions,
    ),
  );
}

class TobiProfileSheet extends StatefulWidget {
  const TobiProfileSheet({
    super.key,
    required this.user,
    required this.onSwitchAccount,
    required this.onSignOut,
    this.onSignIn,
    this.onCreateAccount,
    this.onPickAvatar,
    this.onSaveUsername,
    this.onUploadAvatar,
    this.onClearAvatar,
    this.onChangePassword,
    this.onListSessions,
    this.onRevokeSessions,
  });

  final LocalUser? user;
  final VoidCallback onSwitchAccount;
  final Future<void> Function() onSignOut;
  final VoidCallback? onSignIn;
  final VoidCallback? onCreateAccount;
  final PickAvatarCallback? onPickAvatar;
  final SaveUsernameCallback? onSaveUsername;
  final UploadAvatarCallback? onUploadAvatar;
  final ClearAvatarCallback? onClearAvatar;
  final ChangePasswordCallback? onChangePassword;
  final ListSessionsCallback? onListSessions;
  final RevokeSessionsCallback? onRevokeSessions;

  @override
  State<TobiProfileSheet> createState() => _TobiProfileSheetState();
}

class _TobiProfileSheetState extends State<TobiProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  final _passwordFormKey = GlobalKey<FormState>();
  late final TextEditingController _usernameController;
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  late LocalUser? _activeUser = widget.user ?? LocalApiClient.instance.currentUser;
  bool _savingProfile = false;
  bool _uploadingAvatar = false;
  bool _changingPassword = false;
  bool _revokeOthersOnPwChange = true;
  bool _loadingSessions = false;
  bool _revokingSessions = false;
  bool _showSecurityPanel = false;
  List<AuthSessionInfo> _sessions = const [];
  String? _statusMessage;
  bool _isError = false;

  bool get _en => AppPreferencesController.instance.isEnglish;
  bool get _isGuest => _activeUser == null || _activeUser!.isAnonymous;

  @override
  void initState() {
    super.initState();
    _usernameController = TextEditingController(
      text: _activeUser?.displayName.trim().isNotEmpty == true
          ? _activeUser!.displayName
          : (_activeUser?.preferredName ?? ''),
    );
    if (!_isGuest) {
      _loadSessions();
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _loadSessions() async {
    if (_isGuest) return;
    setState(() => _loadingSessions = true);
    try {
      final list = widget.onListSessions != null
          ? await widget.onListSessions!()
          : await LocalApiClient.instance.listSessions();
      if (mounted) {
        setState(() => _sessions = list);
      }
    } catch (_) {
      // Quietly keep empty sessions if offline or running inside isolated UI tests.
    } finally {
      if (mounted) setState(() => _loadingSessions = false);
    }
  }

  Future<void> _changePassword() async {
    if (_changingPassword) return;
    if (!(_passwordFormKey.currentState?.validate() ?? false)) return;
    setState(() {
      _changingPassword = true;
      _isError = false;
      _statusMessage = null;
    });
    try {
      final fn = widget.onChangePassword;
      if (fn != null) {
        await fn(
          currentPassword: _currentPasswordController.text,
          newPassword: _newPasswordController.text,
          revokeOtherSessions: _revokeOthersOnPwChange,
        );
      } else {
        await LocalApiClient.instance.changePassword(
          currentPassword: _currentPasswordController.text,
          newPassword: _newPasswordController.text,
          revokeOtherSessions: _revokeOthersOnPwChange,
        );
      }
      _currentPasswordController.clear();
      _newPasswordController.clear();
      _confirmPasswordController.clear();
      if (!mounted) return;
      setState(() {
        _isError = false;
        _statusMessage = _en
            ? 'Password updated successfully.'
            : 'تم تحديث كلمة المرور بنجاح.';
      });
      await _loadSessions();
    } on LocalApiException catch (err) {
      if (mounted) {
        setState(() {
          _isError = true;
          _statusMessage = err.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isError = true;
          _statusMessage = _en
              ? 'Could not update password right now.'
              : 'تعذر تحديث كلمة المرور الآن.';
        });
      }
    } finally {
      if (mounted) setState(() => _changingPassword = false);
    }
  }

  Future<void> _revokeSessions({
    bool keepCurrent = true,
    String? sessionId,
  }) async {
    if (_revokingSessions) return;
    setState(() {
      _revokingSessions = true;
      _isError = false;
      _statusMessage = null;
    });
    try {
      final fn = widget.onRevokeSessions;
      final revoked = fn != null
          ? await fn(keepCurrent: keepCurrent, sessionId: sessionId)
          : await LocalApiClient.instance
              .revokeSessions(keepCurrent: keepCurrent, sessionId: sessionId);
      if (!mounted) return;
      if (!keepCurrent && sessionId == null) {
        Navigator.of(context).pop();
        await widget.onSignOut();
        return;
      }
      setState(() {
        _isError = false;
        _statusMessage = sessionId != null
            ? (_en
                ? 'Selected session ended successfully.'
                : 'تم إنهاء الجلسة المحددة بنجاح.')
            : (_en
                ? 'Signed out from $revoked other session(s).'
                : 'تم تسجيل الخروج من $revoked جلسة/أجهزة أخرى.');
      });
      await _loadSessions();
    } on LocalApiException catch (err) {
      if (mounted) {
        setState(() {
          _isError = true;
          _statusMessage = err.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isError = true;
          _statusMessage = _en
              ? 'Could not update sessions right now.'
              : 'تعذر تحديث الجلسات الآن.';
        });
      }
    } finally {
      if (mounted) setState(() => _revokingSessions = false);
    }
  }

  String get _initialLetter {
    final name = _activeUser?.preferredName ?? '';
    if (name.isNotEmpty) return name.characters.first.toUpperCase();
    final email = _activeUser?.email ?? '';
    if (email.isNotEmpty) return email.characters.first.toUpperCase();
    return 'T';
  }

  Future<void> _pickAndUploadAvatar() async {
    if (_uploadingAvatar || _savingProfile) return;
    try {
      final picked = await (widget.onPickAvatar != null
          ? widget.onPickAvatar!()
          : _defaultPickAvatar());
      if (picked == null) return;
      if (picked.bytes.length > 8 * 1024 * 1024) {
        if (mounted) {
          setState(() {
            _isError = true;
            _statusMessage = _en
                ? 'Image size exceeds the limit (8 MB).'
                : 'حجم الصورة أكبر من الحد المسموح (8 ميجابايت).';
          });
        }
        return;
      }
      setState(() {
        _uploadingAvatar = true;
        _isError = false;
        _statusMessage = null;
      });
      final updated = widget.onUploadAvatar != null
          ? await widget.onUploadAvatar!(picked.filename, picked.bytes)
          : await LocalApiClient.instance.uploadProfileAvatar(
              filename: picked.filename,
              bytes: picked.bytes,
            );
      if (!mounted) return;
      setState(() {
        _activeUser = updated;
        _isError = false;
        _statusMessage = _en
            ? 'Profile photo updated successfully.'
            : 'تم تحديث صورة البروفايل بنجاح.';
      });
    } on LocalApiException catch (error) {
      if (mounted) {
        setState(() {
          _isError = true;
          _statusMessage = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isError = true;
          _statusMessage = _en
              ? 'Could not upload profile photo right now.'
              : 'تعذر رفع الصورة الشخصية الآن.';
        });
      }
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<({String filename, Uint8List bytes})?> _defaultPickAvatar() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.single;
    final bytes = file.bytes;
    if (bytes == null) return null;
    return (filename: file.name, bytes: bytes);
  }

  Future<void> _clearAvatar() async {
    if (_uploadingAvatar || _savingProfile) return;
    setState(() {
      _uploadingAvatar = true;
      _isError = false;
      _statusMessage = null;
    });
    try {
      final updated = widget.onClearAvatar != null
          ? await widget.onClearAvatar!()
          : await LocalApiClient.instance.updateProfile(clearAvatar: true);
      if (!mounted) return;
      setState(() {
        _activeUser = updated;
        _isError = false;
        _statusMessage = _en
            ? 'Profile photo removed.'
            : 'تمت إزالة الصورة الشخصية.';
      });
    } on LocalApiException catch (error) {
      if (mounted) {
        setState(() {
          _isError = true;
          _statusMessage = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isError = true;
          _statusMessage = _en
              ? 'Could not remove photo right now.'
              : 'تعذر إزالة الصورة الآن.';
        });
      }
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _saveUsername() async {
    if (_savingProfile || _uploadingAvatar) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final nextName = _usernameController.text.trim();
    setState(() {
      _savingProfile = true;
      _isError = false;
      _statusMessage = null;
    });
    try {
      final updated = widget.onSaveUsername != null
          ? await widget.onSaveUsername!(nextName)
          : await LocalApiClient.instance.updateProfile(displayName: nextName);
      if (!mounted) return;
      setState(() {
        _activeUser = updated;
        _isError = false;
        _statusMessage = _en
            ? 'Username saved successfully.'
            : 'تم حفظ اسم المستخدم بنجاح.';
      });
    } on LocalApiException catch (error) {
      if (mounted) {
        setState(() {
          _isError = true;
          _statusMessage = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isError = true;
          _statusMessage = _en
              ? 'Could not update username right now.'
              : 'تعذر تحديث اسم المستخدم الآن.';
        });
      }
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _activeUser;
    final avatarBytes = user?.avatarBytes;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return AnimatedBuilder(
      animation: AppPreferencesController.instance,
      builder: (context, _) {
        final prefs = AppPreferencesController.instance;
        final en = _en;
        final palette = TobiSurfaceColors.of(prefs.isLightMode);
        final accent = palette.resolveAccent(const Color(0xFF38BDF8));
        return Directionality(
          textDirection: en ? TextDirection.ltr : TextDirection.rtl,
          child: Container(
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
              border: Border(
                top: BorderSide(color: palette.hairline),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: palette.isLight ? 0.12 : 0.45),
                  blurRadius: 32,
                  offset: const Offset(0, -8),
                ),
              ],
            ),
            padding: EdgeInsets.fromLTRB(20, 14, 20, 22 + bottomInset),
            child: SingleChildScrollView(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 44,
                          height: 4.5,
                          decoration: BoxDecoration(
                            color: palette.textMuted.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          gradient: LinearGradient(
                            colors: [
                              accent.withValues(
                                  alpha: palette.isLight ? 0.12 : 0.18),
                              palette.surfaceHigh,
                            ],
                          ),
                          border: Border.all(color: palette.hairline),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(11),
                                gradient: const LinearGradient(
                                  colors: [Color(0xFF0EA5E9), Color(0xFF6366F1)],
                                ),
                              ),
                              child: const Icon(
                                Icons.person_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                en ? 'Profile' : 'الملف الشخصي',
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: en ? 'Close' : 'إغلاق',
                              onPressed: () => Navigator.of(context).pop(),
                              icon: Icon(
                                Icons.close_rounded,
                                color: palette.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                  const SizedBox(height: 16),
                  if (_isGuest) ...[
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: const Color(0xFF282A2C),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFF3C4043)),
                      ),
                      child: Column(
                        children: [
                          const CircleAvatar(
                            radius: 36,
                            backgroundColor: Color(0xFF004A77),
                            child: Icon(
                              Icons.person_outline_rounded,
                              size: 36,
                              color: Color(0xFFC2E7FF),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            en
                                ? 'You are currently browsing as a guest'
                                : 'أنت تتصفح التطبيق حالياً بحساب ضيف',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFFE3E3E3),
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            en
                                ? 'Sign in or create a new email account right here to edit your username, profile photo, and keep your chats synced without leaving this session.'
                                : 'يمكنك تسجيل الدخول بحسابك أو إنشاء حساب جديد بالبريد الإلكتروني مباشرة من هنا لتعديل اسم المستخدم وصورة البروفايل وحفظ محادثاتك دون مغادرة هذه الجلسة.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFF9AA0A6),
                              fontSize: 13,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: () {
                                Navigator.of(context).pop();
                                (widget.onSignIn ?? widget.onSwitchAccount)();
                              },
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFA8C7FA),
                                foregroundColor: const Color(0xFF062E6F),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 13,
                                ),
                              ),
                              icon: const Icon(Icons.login_rounded),
                              label: Text(
                                en
                                    ? 'I have an account (Sign in)'
                                    : 'لدي حساب (تسجيل الدخول)',
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: () {
                                Navigator.of(context).pop();
                                (widget.onCreateAccount ??
                                    widget.onSwitchAccount)();
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFFA8C7FA),
                                side:
                                    const BorderSide(color: Color(0xFF3C4043)),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 13,
                                ),
                              ),
                              icon: const Icon(Icons.person_add_alt_1_rounded),
                              label: Text(
                                en
                                    ? 'Create new account with email'
                                    : 'إنشاء حساب جديد بالبريد الإلكتروني',
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    Center(
                      child: Column(
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              InkWell(
                                borderRadius: BorderRadius.circular(999),
                                onTap: _pickAndUploadAvatar,
                                child: CircleAvatar(
                                  radius: 46,
                                  backgroundColor: const Color(0xFF004A77),
                                  backgroundImage: avatarBytes != null
                                      ? MemoryImage(avatarBytes)
                                      : null,
                                  child: _uploadingAvatar
                                      ? const CircularProgressIndicator(
                                          strokeWidth: 2.5,
                                          color: Color(0xFFC2E7FF),
                                        )
                                      : avatarBytes == null
                                          ? Text(
                                              _initialLetter,
                                              style: const TextStyle(
                                                fontSize: 32,
                                                fontWeight: FontWeight.w800,
                                                color: Color(0xFFC2E7FF),
                                              ),
                                            )
                                          : null,
                                ),
                              ),
                              Positioned(
                                bottom: 0,
                                left: 0,
                                child: Material(
                                  color: const Color(0xFFA8C7FA),
                                  shape: const CircleBorder(),
                                  child: InkWell(
                                    customBorder: const CircleBorder(),
                                    onTap: _pickAndUploadAvatar,
                                    child: const Padding(
                                      padding: EdgeInsets.all(7),
                                      child: Icon(
                                        Icons.camera_alt_rounded,
                                        size: 16,
                                        color: Color(0xFF062E6F),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: [
                              FilledButton.tonalIcon(
                                onPressed:
                                    _uploadingAvatar ? null : _pickAndUploadAvatar,
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF282A2C),
                                  foregroundColor: const Color(0xFFA8C7FA),
                                ),
                                icon: const Icon(Icons.photo_library_rounded,
                                    size: 18),
                                label: Text(en
                                    ? 'Change profile photo'
                                    : 'تغيير صورة البروفايل'),
                              ),
                              if (avatarBytes != null)
                                TextButton.icon(
                                  onPressed:
                                      _uploadingAvatar ? null : _clearAvatar,
                                  style: TextButton.styleFrom(
                                    foregroundColor: const Color(0xFFF28B82),
                                  ),
                                  icon: const Icon(Icons.delete_outline_rounded,
                                      size: 18),
                                  label: Text(en ? 'Remove photo' : 'إزالة الصورة'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF282A2C),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFF3C4043)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.alternate_email_rounded,
                            color: Color(0xFFA8C7FA),
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  en
                                      ? 'Registered email'
                                      : 'البريد الإلكتروني المسجّل',
                                  style: const TextStyle(
                                    color: Color(0xFF9AA0A6),
                                    fontSize: 11.5,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                SelectableText(
                                  user?.email ?? '—',
                                  textDirection: TextDirection.ltr,
                                  style: const TextStyle(
                                    color: Color(0xFFE3E3E3),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF19352B),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              en ? 'Active' : 'مفعّل',
                              style: const TextStyle(
                                color: Color(0xFF81C995),
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextFormField(
                            controller: _usernameController,
                            style: const TextStyle(color: Color(0xFFE3E3E3)),
                            textInputAction: TextInputAction.done,
                            decoration: InputDecoration(
                              labelText: en ? 'Username' : 'اسم المستخدم (Username)',
                              hintText: en
                                  ? 'Enter the name shown in the app'
                                  : 'اكتب اسمك الذي يظهر في التطبيق',
                              prefixIcon: const Icon(Icons.badge_outlined),
                            ),
                            validator: (value) {
                              final trimmed = value?.trim() ?? '';
                              if (trimmed.length < 2) {
                                return en
                                    ? 'Enter a username with at least 2 characters.'
                                    : 'أدخل اسم مستخدم من حرفين على الأقل.';
                              }
                              return null;
                            },
                            onFieldSubmitted: (_) => _saveUsername(),
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: _savingProfile ? null : _saveUsername,
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFFA8C7FA),
                              foregroundColor: const Color(0xFF062E6F),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                            ),
                            icon: _savingProfile
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Color(0xFF062E6F),
                                    ),
                                  )
                                : const Icon(Icons.save_rounded),
                            label: Text(
                              _savingProfile
                                  ? (en ? 'Saving...' : 'جارٍ الحفظ...')
                                  : (en ? 'Save username' : 'حفظ اسم المستخدم'),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_statusMessage != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: _isError
                              ? const Color(0xFF3E1B1E)
                              : const Color(0xFF19352B),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _statusMessage!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: _isError
                                ? const Color(0xFFF28B82)
                                : const Color(0xFF81C995),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF282A2C),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFF3C4043)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => setState(
                                () => _showSecurityPanel = !_showSecurityPanel),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  const Icon(Icons.security_rounded,
                                      color: Color(0xFF38BDF8), size: 20),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      en
                                          ? 'Password & account security'
                                          : 'تغيير كلمة المرور وأمان الحساب',
                                      style: const TextStyle(
                                        color: Color(0xFFE3E3E3),
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF004A77),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      en
                                          ? '${_sessions.length} sessions'
                                          : '${_sessions.length} جلسة',
                                      style: const TextStyle(
                                        color: Color(0xFFC2E7FF),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(
                                    _showSecurityPanel
                                        ? Icons.keyboard_arrow_up_rounded
                                        : Icons.keyboard_arrow_down_rounded,
                                    color: const Color(0xFF9AA0A6),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (_showSecurityPanel) ...[
                            const Divider(height: 1, color: Color(0xFF3C4043)),
                            Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Form(
                                    key: _passwordFormKey,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        TextFormField(
                                          controller:
                                              _currentPasswordController,
                                          obscureText: true,
                                          style: const TextStyle(
                                              color: Color(0xFFE3E3E3)),
                                          decoration: InputDecoration(
                                            labelText: en
                                                ? 'Current password'
                                                : 'كلمة المرور الحالية',
                                            prefixIcon:
                                                const Icon(Icons.lock_outline_rounded),
                                          ),
                                          validator: (v) =>
                                              (v == null || v.isEmpty)
                                                  ? (en
                                                      ? 'Enter your current password.'
                                                      : 'أدخل كلمة المرور الحالية.')
                                                  : null,
                                        ),
                                        const SizedBox(height: 10),
                                        TextFormField(
                                          controller: _newPasswordController,
                                          obscureText: true,
                                          style: const TextStyle(
                                              color: Color(0xFFE3E3E3)),
                                          decoration: InputDecoration(
                                            labelText: en
                                                ? 'New password (8+ characters)'
                                                : 'كلمة المرور الجديدة (8 أحرف فأكثر)',
                                            prefixIcon:
                                                const Icon(Icons.lock_reset_rounded),
                                          ),
                                          validator: (v) =>
                                              (v == null || v.length < 8)
                                                  ? (en
                                                      ? 'At least 8 characters.'
                                                      : '8 أحرف على الأقل.')
                                                  : null,
                                        ),
                                        const SizedBox(height: 10),
                                        TextFormField(
                                          controller:
                                              _confirmPasswordController,
                                          obscureText: true,
                                          style: const TextStyle(
                                              color: Color(0xFFE3E3E3)),
                                          decoration: InputDecoration(
                                            labelText: en
                                                ? 'Confirm new password'
                                                : 'تأكيد كلمة المرور الجديدة',
                                            prefixIcon: const Icon(
                                                Icons.check_circle_outline_rounded),
                                          ),
                                          validator: (v) =>
                                              v != _newPasswordController.text
                                                  ? (en
                                                      ? 'Passwords do not match.'
                                                      : 'كلمتا المرور غير متطابقتين.')
                                                  : null,
                                        ),
                                        const SizedBox(height: 8),
                                        Material(
                                          type: MaterialType.transparency,
                                          child: SwitchListTile.adaptive(
                                            contentPadding: EdgeInsets.zero,
                                            dense: true,
                                            value: _revokeOthersOnPwChange,
                                            onChanged: (val) => setState(() =>
                                                _revokeOthersOnPwChange = val),
                                            title: Text(
                                              en
                                                  ? 'Sign out other devices after change'
                                                  : 'إنهاء الأجهزة الأخرى بعد التغيير',
                                              style: const TextStyle(
                                                color: Color(0xFFE3E3E3),
                                                fontSize: 12.5,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        FilledButton.tonalIcon(
                                          onPressed: _changingPassword
                                              ? null
                                              : _changePassword,
                                          style: FilledButton.styleFrom(
                                            backgroundColor:
                                                const Color(0xFF004A77),
                                            foregroundColor:
                                                const Color(0xFFC2E7FF),
                                          ),
                                          icon: _changingPassword
                                              ? const SizedBox.square(
                                                  dimension: 16,
                                                  child:
                                                      CircularProgressIndicator(
                                                          strokeWidth: 2),
                                                )
                                              : const Icon(Icons.key_rounded,
                                                  size: 18),
                                          label: Text(_changingPassword
                                              ? (en ? 'Updating...' : 'جارٍ التحديث...')
                                              : (en
                                                  ? 'Update password'
                                                  : 'تحديث كلمة المرور')),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  const Divider(color: Color(0xFF3C4043)),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          en
                                              ? 'Active devices & sessions'
                                              : 'الأجهزة والجلسات النشطة',
                                          style: const TextStyle(
                                            color: Color(0xFFE3E3E3),
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: en
                                            ? 'Refresh sessions'
                                            : 'تحديث الجلسات',
                                        onPressed: _loadingSessions
                                            ? null
                                            : _loadSessions,
                                        icon: const Icon(Icons.refresh_rounded,
                                            size: 18,
                                            color: Color(0xFFA8C7FA)),
                                      ),
                                    ],
                                  ),
                                  if (_loadingSessions)
                                    const Padding(
                                      padding: EdgeInsets.all(10),
                                      child: Center(
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2)),
                                    )
                                  else if (_sessions.isEmpty)
                                    Text(
                                      en
                                          ? 'No active sessions to show.'
                                          : 'لا توجد جلسات مسجلة للعرض.',
                                      style: const TextStyle(
                                          color: Color(0xFF9AA0A6),
                                          fontSize: 12),
                                    )
                                  else
                                    for (final s in _sessions)
                                      Container(
                                        margin: const EdgeInsets.only(bottom: 6),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF1E1F20),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                              color: const Color(0xFF3C4043)),
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              s.isCurrent
                                                  ? Icons.devices_rounded
                                                  : Icons.phonelink_rounded,
                                              size: 17,
                                              color: s.isCurrent
                                                  ? const Color(0xFF81C995)
                                                  : const Color(0xFF9AA0A6),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                s.userAgent,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Color(0xFFE3E3E3),
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ),
                                            if (s.isCurrent)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 7,
                                                        vertical: 2),
                                                decoration: BoxDecoration(
                                                  color:
                                                      const Color(0xFF19352B),
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          999),
                                                ),
                                                child: Text(
                                                  en ? 'This device' : 'الجهاز الحالي',
                                                  style: const TextStyle(
                                                    color: Color(0xFF81C995),
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              )
                                            else
                                              IconButton(
                                                tooltip: en
                                                    ? 'End this session'
                                                    : 'إنهاء هذه الجلسة',
                                                onPressed: _revokingSessions
                                                    ? null
                                                    : () => _revokeSessions(
                                                        keepCurrent: true,
                                                        sessionId: s.id),
                                                icon: const Icon(
                                                    Icons.close_rounded,
                                                    size: 16,
                                                    color: Color(0xFFF28B82)),
                                              ),
                                          ],
                                        ),
                                      ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      OutlinedButton.icon(
                                        onPressed: _revokingSessions
                                            ? null
                                            : () => _revokeSessions(
                                                keepCurrent: true),
                                        icon: const Icon(
                                            Icons.devices_other_rounded,
                                            size: 16),
                                        label: Text(en
                                            ? 'Close other devices'
                                            : 'إغلاق الأجهزة الأخرى'),
                                      ),
                                      OutlinedButton.icon(
                                        onPressed: _revokingSessions
                                            ? null
                                            : () => _revokeSessions(
                                                keepCurrent: false),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor:
                                              const Color(0xFFF28B82),
                                          side: const BorderSide(
                                              color: Color(0xFF532325)),
                                        ),
                                        icon: const Icon(
                                            Icons.logout_rounded,
                                            size: 16),
                                        label: Text(en
                                            ? 'Sign out all devices'
                                            : 'خروج من كل الأجهزة'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Divider(color: Color(0xFF3C4043)),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(context).pop();
                              widget.onSwitchAccount();
                            },
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFE3E3E3),
                              side: const BorderSide(color: Color(0xFF3C4043)),
                            ),
                            icon: const Icon(Icons.switch_account_outlined,
                                size: 18),
                            label: Text(en ? 'Switch account' : 'تبديل الحساب'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              Navigator.of(context).pop();
                              await widget.onSignOut();
                            },
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFF28B82),
                              side: const BorderSide(color: Color(0xFF532325)),
                            ),
                            icon: const Icon(Icons.logout_rounded, size: 18),
                            label: Text(en ? 'Sign out' : 'تسجيل الخروج'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
      },
    );
  }
}
