import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../features/features_api.dart';
import '../settings/app_preferences.dart';

Future<void> showShareChatDialog(
  BuildContext context, {
  required String chatId,
  required String title,
  required List<Map<String, String>> messages,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ShareChatDialog(
      chatId: chatId,
      title: title,
      messages: messages,
    ),
  );
}

class _ShareChatDialog extends StatefulWidget {
  const _ShareChatDialog({
    required this.chatId,
    required this.title,
    required this.messages,
  });

  final String chatId;
  final String title;
  final List<Map<String, String>> messages;

  @override
  State<_ShareChatDialog> createState() => _ShareChatDialogState();
}

class _ShareChatDialogState extends State<_ShareChatDialog> {
  bool _loading = true;
  bool _copied = false;
  SharedChatInfo? _share;
  String? _error;

  @override
  void initState() {
    super.initState();
    _generate();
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
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _share = res;
      if (res == null) {
        _error = AppPreferencesController.instance.isEnglish
            ? 'Could not create share link right now.'
            : 'تعذر إنشاء رابط المشاركة حالياً.';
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
            Text(
              en ? 'Share Chat & QR' : 'مشاركة المحادثة ورمز QR',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 340,
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              : _error != null
                  ? Text(_error!, style: const TextStyle(color: Color(0xFFF43F5E)))
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Image.network(
                            _share!.qrUrl,
                            width: 180,
                            height: 180,
                            errorBuilder: (_, __, ___) => const SizedBox(
                              width: 180,
                              height: 180,
                              child: Center(
                                child: Icon(Icons.qr_code_2_rounded,
                                    size: 110, color: Color(0xFF0F172A)),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: palette.surfaceHigh,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: palette.hairline),
                          ),
                          child: SelectableText(
                            _share!.shareUrl,
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              fontSize: 12,
                              color: accent,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () async {
                                  await Clipboard.setData(
                                      ClipboardData(text: _share!.shareUrl));
                                  if (mounted) setState(() => _copied = true);
                                },
                                style: FilledButton.styleFrom(
                                  backgroundColor: accent,
                                  foregroundColor: Colors.white,
                                ),
                                icon: Icon(
                                  _copied
                                      ? Icons.check_rounded
                                      : Icons.copy_rounded,
                                  size: 17,
                                ),
                                label: Text(_copied
                                    ? (en ? 'Copied!' : 'تم النسخ!')
                                    : (en ? 'Copy Link' : 'نسخ الرابط')),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              onPressed: () async {
                                await FeaturesApi.instance
                                    .revokeShare(_share!.token);
                                if (context.mounted) Navigator.of(context).pop();
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFFF43F5E),
                              ),
                              child: Text(en ? 'Revoke' : 'إلغاء'),
                            ),
                          ],
                        ),
                      ],
                    ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(en ? 'Close' : 'إغلاق'),
          ),
        ],
      ),
    );
  }
}
