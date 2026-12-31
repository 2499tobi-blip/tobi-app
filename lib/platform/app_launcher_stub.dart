import 'dart:typed_data';

import '../chat/chat_store.dart';
import 'app_launcher.dart';

AppLauncher createAppLauncherImpl() => const _StubAppLauncher();

class _StubAppLauncher implements AppLauncher {
  const _StubAppLauncher();

  @override
  Future<AppLaunchOutcome> launch(ChatLaunchAction action) async =>
      const AppLaunchOutcome(
        launched: false,
        message: 'فتح التطبيقات غير متاح على هذه المنصة.',
      );

  @override
  Future<bool> openExternalUrl(String url) async => false;

  @override
  Future<ShareChannelOutcome> shareToWhatsApp({
    required String phone,
    required String text,
    Uint8List? imageBytes,
    String? fallbackUrl,
  }) async =>
      const ShareChannelOutcome(launched: false);

  @override
  Future<ShareChannelOutcome> shareToEmail({
    required String email,
    required String subject,
    required String text,
    Uint8List? imageBytes,
    String? fallbackUrl,
  }) async =>
      const ShareChannelOutcome(launched: false);
}
