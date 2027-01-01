import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../features/features_api.dart';
import '../settings/app_preferences.dart';

Future<void> showShareChatDialog(
  BuildContext context, {
  required String chatId,
  required String title,
  required List<Map<String, String>> messages,
  String senderName = '',
  SharedChatInfo? existingShare,
  ValueChanged<SharedChatInfo>? onActivateRoom,
  VoidCallback? onRevoked,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ShareChatDialog(
      chatId: chatId,
      title: title,
      messages: messages,
      senderName: senderName,
      existingShare: existingShare,
      onActivateRoom: onActivateRoom,
      onRevoked: onRevoked,
    ),
  );
}

Future<SharedChatInfo?> showJoinSharedRoomDialog(BuildContext context) {
  return showDialog<SharedChatInfo>(
    context: context,
    builder: (_) => const _JoinSharedRoomDialog(),
  );
}

class TobiQrCodeView extends StatelessWidget {
  const TobiQrCodeView({
    super.key,
    required this.matrix,
    required this.fallbackPngUrl,
    this.size = 192,
  });

  final List<List<bool>> matrix;
  final String fallbackPngUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (matrix.isNotEmpty) {
      return CustomPaint(
        size: Size.square(size),
        painter: TobiQrPainter(matrix: matrix),
      );
    }
    if (fallbackPngUrl.isNotEmpty) {
      return Image.network(
        fallbackPngUrl,
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => SizedBox(
          width: size,
          height: size,
          child: const Center(
            child: Icon(
              Icons.qr_code_2_rounded,
              size: 96,
              color: Color(0xFF0F172A),
            ),
          ),
        ),
      );
    }
    return SizedBox(
      width: size,
      height: size,
      child: const Center(
        child: Icon(
          Icons.qr_code_2_rounded,
          size: 96,
          color: Color(0xFF0F172A),
        ),
      ),
    );
  }
}

class TobiQrPainter extends CustomPainter {
  const TobiQrPainter({
    required this.matrix,
    this.quietModules = 3,
    this.foreground = const Color(0xFF0F172A),
    this.background = Colors.white,
  });

  final List<List<bool>> matrix;
  final int quietModules;
  final Color foreground;
  final Color background;

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = background;
    canvas.drawRect(Offset.zero & size, bgPaint);

    final count = matrix.length;
    if (count == 0) return;

    final totalModules = count + quietModules * 2;
    final modulePx = size.width / totalModules;
    final fgPaint = Paint()
      ..color = foreground
      ..style = PaintingStyle.fill
      ..isAntiAlias = false;

    for (var r = 0; r < count; r++) {
      final row = matrix[r];
      for (var c = 0; c < row.length; c++) {
        if (!row[c]) continue;
        final x = (c + quietModules) * modulePx;
        final y = (r + quietModules) * modulePx;
        // Slight overlap (0.2px) avoids hairline subpixel seams on scaled displays.
        canvas.drawRect(
          Rect.fromLTWH(x, y, modulePx + 0.2, modulePx + 0.2),
          fgPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant TobiQrPainter oldDelegate) =>
      oldDelegate.matrix != matrix ||
      oldDelegate.quietModules != quietModules ||
      oldDelegate.foreground != foreground ||
      oldDelegate.background != background;
}

class _ShareChatDialog extends StatefulWidget {
  const _ShareChatDialog({
    required this.chatId,
    required this.title,
    required this.messages,
    required this.senderName,
    this.existingShare,
    this.onActivateRoom,
    this.onRevoked,
  });

  final String chatId;
  final String title;
  final List<Map<String, String>> messages;
  final String senderName;
  final SharedChatInfo? existingShare;
  final ValueChanged<SharedChatInfo>? onActivateRoom;
  final VoidCallback? onRevoked;

  @override
  State<_ShareChatDialog> createState() => _ShareChatDialogState();
}

class _ShareChatDialogState extends State<_ShareChatDialog> {
  bool _loading = true;
  bool _updating = false;
  bool _copied = false;
  bool _copiedApp = false;
  bool _allowContinue = true;
  SharedChatInfo? _share;
  String? _error;

  String _appShareUrl(String token) {
    final base = Uri.base;
    if (base.scheme == 'http' || base.scheme == 'https') {
      final path = base.path.isEmpty ? '/' : base.path;
      return '${base.origin}$path?room=$token';
    }
    return 'https://2499tobi-blip.github.io/tobi-app/?room=$token';
  }

  @override
  void initState() {
    super.initState();
    if (widget.existingShare != null) {
      _share = widget.existingShare;
      _allowContinue = widget.existingShare!.allowContinue;
      _loading = false;
      _refreshExisting();
    } else {
      _generate();
    }
  }

  Future<void> _refreshExisting() async {
    final token = _share?.token ?? '';
    if (token.isEmpty) return;
    final fresh = await FeaturesApi.instance.fetchSharedRoom(token, poll: true);
    if (!mounted || fresh == null) return;
    setState(() {
      _share = fresh;
      _allowContinue = fresh.allowContinue;
    });
  }

  Future<void> _generate() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final res = await FeaturesApi.instance.shareChat(
      chatId: widget.chatId,
      title: widget.title,
      messages: widget.messages,
      allowContinue: _allowContinue,
      senderName: widget.senderName,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _share = res;
      if (res != null) {
        _allowContinue = res.allowContinue;
        widget.onActivateRoom?.call(res);
      } else {
        _error = AppPreferencesController.instance.isEnglish
            ? 'Could not create share link right now.'
            : 'تعذر إنشاء رابط المشاركة حالياً.';
      }
    });
  }

  Future<void> _toggleAllowContinue(bool value) async {
    final share = _share;
    if (share == null || _updating) return;
    setState(() {
      _updating = true;
      _allowContinue = value;
    });
    final updated = await FeaturesApi.instance.updateSharedRoom(
      share.token,
      allowContinue: value,
    );
    if (!mounted) return;
    setState(() {
      _updating = false;
      if (updated != null) {
        _share = updated;
        _allowContinue = updated.allowContinue;
        widget.onActivateRoom?.call(updated);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final accent = palette.resolveAccent(const Color(0xFF38BDF8));

    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: palette.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            Icon(Icons.qr_code_2_rounded, color: accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                en ? 'Shared Team Room & QR' : 'غرفة عمل مشتركة ورمز QR',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 360,
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              : _error != null
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, style: const TextStyle(color: Color(0xFFF43F5E))),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _generate,
                          child: Text(en ? 'Retry' : 'إعادة المحاولة'),
                        ),
                      ],
                    )
                  : SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            en
                                ? 'Send this link or scan the QR so teammates can read and continue this same Tobi chat together.'
                                : 'أرسل الرابط أو امسح رمز QR ليتمكن زميلك من رؤية المحادثة ومواصلتها مع توبي معك في نفس المكان.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.5,
                              color: palette.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: palette.hairline),
                            ),
                            child: TobiQrCodeView(
                              matrix: _share!.qrMatrix,
                              fallbackPngUrl: _share!.qrPngUrl,
                              size: 184,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: palette.surfaceHigh,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: palette.hairline),
                            ),
                            child: SelectableText(
                              _share!.shareUrl,
                              textDirection: TextDirection.ltr,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: accent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            value: _allowContinue,
                            onChanged: _updating ? null : _toggleAllowContinue,
                            activeThumbColor: accent,
                            title: Text(
                              en
                                  ? 'Allow teammates to continue chat'
                                  : 'السماح لزملائك بمواصلة المحادثة',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: palette.textPrimary,
                              ),
                            ),
                            subtitle: Text(
                              en
                                  ? 'Everyone with the link sees replies live and can ask Tobi together.'
                                  : 'الكل في نفس المحادثة يرى الردود مباشرةً ويكمل النقاش مع توبي.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: palette.textMuted,
                              ),
                            ),
                          ),
                          if (_share!.participants.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              alignment: WrapAlignment.center,
                              children: [
                                for (final p in _share!.participants)
                                  Chip(
                                    visualDensity: VisualDensity.compact,
                                    backgroundColor: palette.chipFill,
                                    side: BorderSide(color: palette.hairline),
                                    avatar: Icon(
                                      Icons.person_rounded,
                                      size: 14,
                                      color: accent,
                                    ),
                                    label: Text(
                                      p,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: palette.textPrimary,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () async {
                                    await Clipboard.setData(
                                      ClipboardData(
                                        text: _appShareUrl(_share!.token),
                                      ),
                                    );
                                    if (mounted) {
                                      setState(() {
                                        _copiedApp = true;
                                        _copied = false;
                                      });
                                    }
                                  },
                                  style: FilledButton.styleFrom(
                                    backgroundColor: accent,
                                    foregroundColor: Colors.white,
                                  ),
                                  icon: Icon(
                                    _copiedApp
                                        ? Icons.check_rounded
                                        : Icons.link_rounded,
                                    size: 17,
                                  ),
                                  label: Text(_copiedApp
                                      ? (en
                                          ? 'App Link Copied!'
                                          : 'تم نسخ رابط التطبيق!')
                                      : (en
                                          ? 'Copy App Chat Link'
                                          : 'نسخ رابط المحادثة في التطبيق')),
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton(
                                onPressed: () async {
                                  await FeaturesApi.instance
                                      .revokeShare(_share!.token);
                                  widget.onRevoked?.call();
                                  if (context.mounted) Navigator.of(context).pop();
                                },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFFF43F5E),
                                ),
                                child: Text(en ? 'Revoke' : 'إلغاء'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                await Clipboard.setData(
                                  ClipboardData(text: _share!.shareUrl),
                                );
                                if (mounted) {
                                  setState(() {
                                    _copied = true;
                                    _copiedApp = false;
                                  });
                                }
                              },
                              icon: Icon(
                                _copied
                                    ? Icons.check_rounded
                                    : Icons.copy_rounded,
                                size: 16,
                              ),
                              label: Text(_copied
                                  ? (en
                                      ? 'Web Room Link Copied!'
                                      : 'تم نسخ رابط الغرفة المباشر!')
                                  : (en
                                      ? 'Copy Direct Web Room Link'
                                      : 'نسخ رابط الغرفة المباشر (/s/)')),
                            ),
                          ),
                        ],
                      ),
                    ),
        ),
        actions: [
          if (_share != null && widget.onActivateRoom != null)
            FilledButton.tonalIcon(
              onPressed: () {
                widget.onActivateRoom!(_share!);
                Navigator.of(context).pop();
              },
              icon: const Icon(Icons.groups_rounded, size: 17),
              label: Text(
                en ? 'Sync Room Here' : 'متابعة الغرفة هنا',
              ),
            ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(en ? 'Close' : 'إغلاق'),
          ),
        ],
      ),
    );
  }
}

class _JoinSharedRoomDialog extends StatefulWidget {
  const _JoinSharedRoomDialog();

  @override
  State<_JoinSharedRoomDialog> createState() => _JoinSharedRoomDialogState();
}

class _JoinSharedRoomDialogState extends State<_JoinSharedRoomDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final en = AppPreferencesController.instance.isEnglish;
    final token = SharedChatInfo.extractToken(_controller.text);
    if (token == null) {
      setState(() {
        _error = en
            ? 'Paste a valid shared room link or code.'
            : 'أدخل رابط الغرفة المشتركة أو رمزها بشكل صحيح.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final room = await FeaturesApi.instance.fetchSharedRoom(token);
    if (!mounted) return;
    if (room == null) {
      setState(() {
        _loading = false;
        _error = en
            ? 'Shared room not found or expired.'
            : 'الغرفة غير موجودة أو انتهت صلاحية رابطها.';
      });
      return;
    }
    Navigator.of(context).pop(room);
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final accent = palette.resolveAccent(const Color(0xFF38BDF8));

    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: palette.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            Icon(Icons.groups_rounded, color: accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                en ? 'Join Shared Team Chat' : 'انضمام لمحادثة مشروع مشتركة',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                en
                    ? 'Paste the link or room code sent by your teammate to collaborate together with Tobi.'
                    : 'ألصق رابط المحادثة أو رمز الغرفة الذي أرسله زميلك لتعملوا معاً مع توبي في نفس المحادثة.',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.5,
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _controller,
                autofocus: true,
                textDirection: TextDirection.ltr,
                onSubmitted: (_) => _join(),
                decoration: InputDecoration(
                  hintText: 'https://tobi-api.../s/abcd1234',
                  errorText: _error,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _loading ? null : () => Navigator.of(context).pop(),
            child: Text(en ? 'Cancel' : 'إلغاء'),
          ),
          FilledButton.icon(
            onPressed: _loading ? null : _join,
            icon: _loading
                ? const SizedBox.square(
                    dimension: 15,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.login_rounded, size: 17),
            label: Text(en ? 'Join Room' : 'دخول الغرفة'),
          ),
        ],
      ),
    );
  }
}
