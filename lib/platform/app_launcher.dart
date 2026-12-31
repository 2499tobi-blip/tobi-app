import 'dart:typed_data';

import '../chat/chat_store.dart';
import 'app_launcher_stub.dart'
    if (dart.library.js_interop) 'app_launcher_web.dart'
    if (dart.library.io) 'app_launcher_io.dart';

class AppLaunchOutcome {
  const AppLaunchOutcome({required this.launched, required this.message});

  final bool launched;
  final String message;
}

class ShareChannelOutcome {
  const ShareChannelOutcome({
    required this.launched,
    this.imageAttached = false,
    this.imageCopiedToClipboard = false,
  });

  final bool launched;
  final bool imageAttached;
  final bool imageCopiedToClipboard;
}

abstract interface class AppLauncher {
  Future<AppLaunchOutcome> launch(ChatLaunchAction action);
  Future<bool> openExternalUrl(String url);
  Future<ShareChannelOutcome> shareToWhatsApp({
    required String phone,
    required String text,
    Uint8List? imageBytes,
    String? fallbackUrl,
  });
  Future<ShareChannelOutcome> shareToEmail({
    required String email,
    required String subject,
    required String text,
    Uint8List? imageBytes,
    String? fallbackUrl,
  });
}

AppLauncher createPlatformAppLauncher() => createAppLauncherImpl();
