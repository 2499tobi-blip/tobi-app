import 'dart:io';

import 'package:flutter/services.dart';

import '../chat/chat_store.dart';
import '../local_api.dart';
import 'app_launcher.dart';

AppLauncher createAppLauncherImpl() => const _IoAppLauncher();

class _IoAppLauncher implements AppLauncher {
  const _IoAppLauncher();

  static const _channel = MethodChannel('tobi/app_launcher');

  @override
  Future<AppLaunchOutcome> launch(ChatLaunchAction action) async {
    if (Platform.isAndroid) {
      try {
        final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
          'openApp',
          {
            'id': action.id,
            'packages': action.androidPackages,
            'target': action.target,
            'url': action.url,
            'contactName': action.contactName,
            'phone': action.phone,
            'prefillText': action.prefillText,
          },
        );
        final launched = raw?['launched'] == true;
        final msg = raw?['message'] as String? ??
            (launched ? 'تم فتح ${action.label}.' : 'تعذر فتح ${action.label}.');
        return AppLaunchOutcome(launched: launched, message: msg);
      } on PlatformException catch (error) {
        return AppLaunchOutcome(
          launched: false,
          message: error.message ?? 'تعذر فتح التطبيق على أندرويد.',
        );
      }
    }

    if (Platform.isWindows) {
      if (action.supportsLocal && action.windowsExecutable != null) {
        try {
          final response = await LocalApiClient.instance.request(
            'POST',
            '/actions/open-local-app',
            body: {'target': action.windowsExecutable},
          );
          if (response['opened'] == true) {
            return AppLaunchOutcome(
              launched: true,
              message: response['message'] as String? ??
                  'تم فتح ${action.label} على جهازك.',
            );
          }
        } catch (_) {}
      }
      final url = action.url;
      final parsed = url == null ? null : Uri.tryParse(url);
      if (parsed != null &&
          (parsed.scheme == 'https' || parsed.scheme == 'http')) {
        await Process.run(
          'rundll32.exe',
          ['url.dll,FileProtocolHandler', parsed.toString()],
        );
        return AppLaunchOutcome(
          launched: true,
          message: 'تم فتح ${action.label} في المتصفح.',
        );
      }
      return const AppLaunchOutcome(
        launched: false,
        message: 'تعذر إيجاد التطبيق محلياً أو فتح رابط له.',
      );
    }

    final url = action.url;
    final parsed = url == null ? null : Uri.tryParse(url);
    if (parsed != null && (parsed.scheme == 'https' || parsed.scheme == 'http')) {
      if (Platform.isMacOS) {
        await Process.run('open', [parsed.toString()]);
        return AppLaunchOutcome(launched: true, message: 'تم فتح ${action.label}.');
      }
      if (Platform.isLinux) {
        await Process.run('xdg-open', [parsed.toString()]);
        return AppLaunchOutcome(launched: true, message: 'تم فتح ${action.label}.');
      }
    }
    return const AppLaunchOutcome(
      launched: false,
      message: 'تعذر فتح التطبيق على هذا النظام.',
    );
  }

  @override
  Future<bool> openExternalUrl(String url) async {
    final parsed = Uri.tryParse(url.trim());
    if (parsed == null) return false;
    final scheme = parsed.scheme.toLowerCase();
    if (scheme != 'https' && scheme != 'http' && scheme != 'mailto') {
      return false;
    }
    if (Platform.isAndroid) {
      try {
        final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
          'openApp',
          {
            'packages': const <String>[],
            'target': '',
            'url': parsed.toString(),
          },
        );
        return raw?['launched'] == true;
      } catch (_) {
        return false;
      }
    }
    if (Platform.isWindows) {
      await Process.run(
        'rundll32.exe',
        ['url.dll,FileProtocolHandler', parsed.toString()],
      );
      return true;
    }
    if (Platform.isMacOS) {
      await Process.run('open', [parsed.toString()]);
      return true;
    }
    if (Platform.isLinux) {
      await Process.run('xdg-open', [parsed.toString()]);
      return true;
    }
    return false;
  }

  @override
  Future<ShareChannelOutcome> shareToWhatsApp({
    required String phone,
    required String text,
    Uint8List? imageBytes,
    String? fallbackUrl,
  }) async {
    if (Platform.isAndroid) {
      try {
        final ok = await _channel.invokeMethod<bool>('shareWhatsApp', {
          'phone': phone,
          'text': text,
          'imageBytes': imageBytes,
        });
        if (ok == true) {
          return ShareChannelOutcome(
            launched: true,
            imageAttached: imageBytes != null && imageBytes.isNotEmpty,
          );
        }
      } catch (_) {}
    }
    final target = (fallbackUrl != null && fallbackUrl.trim().isNotEmpty)
        ? fallbackUrl.trim()
        : 'https://wa.me/${phone.replaceAll(RegExp(r'\D'), '')}'
            '?text=${Uri.encodeComponent(text)}';
    final ok = await openExternalUrl(target);
    return ShareChannelOutcome(launched: ok);
  }

  @override
  Future<ShareChannelOutcome> shareToEmail({
    required String email,
    required String subject,
    required String text,
    Uint8List? imageBytes,
    String? fallbackUrl,
  }) async {
    if (Platform.isAndroid) {
      try {
        final ok = await _channel.invokeMethod<bool>('shareEmail', {
          'email': email,
          'subject': subject,
          'text': text,
          'imageBytes': imageBytes,
        });
        if (ok == true) {
          return ShareChannelOutcome(
            launched: true,
            imageAttached: imageBytes != null && imageBytes.isNotEmpty,
          );
        }
      } catch (_) {}
    }
    final target = (fallbackUrl != null && fallbackUrl.trim().isNotEmpty)
        ? fallbackUrl.trim()
        : 'mailto:$email'
            '?subject=${Uri.encodeComponent(subject)}'
            '&body=${Uri.encodeComponent(text)}';
    final ok = await openExternalUrl(target);
    return ShareChannelOutcome(launched: ok);
  }
}
