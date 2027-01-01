import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import '../chat/chat_store.dart';
import '../local_api.dart';
import 'app_launcher.dart';

AppLauncher createAppLauncherImpl() => const _WebAppLauncher();

@JS('window.open')
external JSObject? _jsWindowOpen(String url, String target, [String? features]);

@JS('document')
external _JsDocument? get _jsDocument;

@JS('navigator')
external _JsNavigator? get _jsNavigator;

extension type _JsDocument._(JSObject _) implements JSObject {
  external _JsAnchorElement createElement(String tagName);
  external _JsElement? get body;
}

extension type _JsElement._(JSObject _) implements JSObject {
  external void appendChild(_JsAnchorElement child);
  external void removeChild(_JsAnchorElement child);
}

extension type _JsAnchorElement._(JSObject _) implements JSObject {
  external set href(String value);
  external set target(String value);
  external set rel(String value);
  external void click();
}

@JS('Blob')
extension type _JsBlob._(JSObject _) implements JSObject {
  external factory _JsBlob(
    JSArray<JSUint8Array> parts,
    JSObject? options,
  );
}

@JS('ClipboardItem')
extension type _JsClipboardItem._(JSObject _) implements JSObject {
  external factory _JsClipboardItem(JSObject items);
}

extension type _JsNavigator._(JSObject _) implements JSObject {
  external _JsClipboard? get clipboard;
  external String get userAgent;
}

extension type _JsClipboard._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> write(JSArray<_JsClipboardItem> items);
}

class _WebAppLauncher implements AppLauncher {
  const _WebAppLauncher();

  bool get _isMobileBrowser {
    try {
      final ua = (_jsNavigator?.userAgent ?? '').toLowerCase();
      return ua.contains('android') ||
          ua.contains('iphone') ||
          ua.contains('ipad') ||
          ua.contains('mobile');
    } catch (_) {
      return false;
    }
  }

  @override
  Future<AppLaunchOutcome> launch(ChatLaunchAction action) async {
    if (action.supportsLocal &&
        action.windowsExecutable != null &&
        (action.url == null || action.url!.isEmpty)) {
      try {
        final response = await LocalApiClient.instance.request(
          'POST',
          '/actions/open-local-app',
          body: {'target': action.windowsExecutable},
        );
        final opened = response['opened'] == true;
        final msg = response['message'] as String? ??
            (opened
                ? 'تم تشغيل ${action.label} على الجهاز.'
                : 'تعذر تشغيل ${action.label} محلياً.');
        return AppLaunchOutcome(launched: opened, message: msg);
      } on LocalApiException catch (error) {
        return AppLaunchOutcome(launched: false, message: error.message);
      } catch (_) {
        return const AppLaunchOutcome(
          launched: false,
          message: 'تعذر الوصول لأداة التشغيل المحلية.',
        );
      }
    }

    var url = action.url;
    if (action.id == 'whatsapp') {
      url = _isMobileBrowser
          ? 'https://api.whatsapp.com/send'
          : 'https://web.whatsapp.com';
    } else if (action.id == 'whatsapp_chat') {
      if (action.phone != null && action.phone!.trim().isNotEmpty) {
        final digits = action.phone!.replaceAll(RegExp(r'\D'), '');
        final txt = (action.prefillText ?? '').trim();
        url = 'https://wa.me/$digits'
            '${txt.isNotEmpty ? '?text=${Uri.encodeQueryComponent(txt)}' : ''}';
      } else {
        final contact = (action.contactName ?? action.target).trim();
        final txt = (action.prefillText ?? '').trim();
        final body = txt.isNotEmpty
            ? txt
            : (contact.isNotEmpty ? 'السلام عليكم يا $contact' : '');
        url = body.isNotEmpty
            ? 'https://api.whatsapp.com/send?text=${Uri.encodeQueryComponent(body)}'
            : (_isMobileBrowser
                ? 'https://api.whatsapp.com/send'
                : 'https://web.whatsapp.com');
      }
    }

    if (url == null || url.isEmpty) {
      if (action.windowsExecutable != null) {
        try {
          final response = await LocalApiClient.instance.request(
            'POST',
            '/actions/open-local-app',
            body: {'target': action.windowsExecutable},
          );
          final opened = response['opened'] == true;
          final msg = response['message'] as String? ??
              'تم تشغيل ${action.label} محلياً.';
          return AppLaunchOutcome(launched: opened, message: msg);
        } catch (_) {}
      }
      return const AppLaunchOutcome(
        launched: false,
        message: 'لا يوجد رابط ويب مباشر لهذا التطبيق في المتصفح.',
      );
    }

    final parsed = Uri.tryParse(url);
    if (parsed == null || (parsed.scheme != 'https' && parsed.scheme != 'http')) {
      return const AppLaunchOutcome(
        launched: false,
        message: 'رابط التطبيق غير صالح.',
      );
    }

    // Use anchor click + window.open fallback cleanly so mobile browsers route Universal/App Links
    final opened = _triggerLinkAnchor(parsed.toString(), newTab: true);
    if (!opened) {
      return AppLaunchOutcome(
        launched: false,
        message: 'المتصفح حجب النافذة المنبثقة — اضغط زر "فتح ${action.label}" أدناه.',
      );
    }
    return AppLaunchOutcome(
      launched: true,
      message: action.id == 'whatsapp_chat'
          ? 'تم فتح واتساب — اختر «${action.contactName ?? action.target}» لإرسال رسالتك.'
          : 'تم فتح ${action.label} مباشرة.',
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
    if (scheme == 'mailto') {
      return _triggerLinkAnchor(parsed.toString(), newTab: false);
    }
    return _triggerLinkAnchor(parsed.toString(), newTab: true);
  }

  bool _triggerClipboardImageCopy(Uint8List imageBytes) {
    final nav = _jsNavigator;
    final clipboard = nav?.clipboard;
    if (clipboard == null) return false;
    try {
      final blobOptions = JSObject();
      blobOptions.setProperty('type'.toJS, 'image/png'.toJS);
      final blob = _JsBlob(<JSUint8Array>[imageBytes.toJS].toJS, blobOptions);
      final entry = JSObject();
      entry.setProperty('image/png'.toJS, blob);
      final item = _JsClipboardItem(entry);
      unawaited(clipboard.write(<_JsClipboardItem>[item].toJS).toDart.catchError((_) => null));
      return true;
    } catch (_) {
      return false;
    }
  }

  bool _triggerLinkAnchor(String url, {required bool newTab}) {
    final doc = _jsDocument;
    if (doc != null) {
      try {
        final anchor = doc.createElement('a');
        anchor.href = url;
        anchor.target = newTab ? '_blank' : '_self';
        anchor.rel = newTab ? 'noopener noreferrer' : 'noopener';
        final body = doc.body;
        if (body != null) {
          body.appendChild(anchor);
          anchor.click();
          body.removeChild(anchor);
        } else {
          anchor.click();
        }
        return true;
      } catch (_) {}
    }
    _jsWindowOpen(
      url,
      newTab ? '_blank' : '_self',
      newTab ? 'noopener,noreferrer' : null,
    );
    return true;
  }

  @override
  Future<ShareChannelOutcome> shareToWhatsApp({
    required String phone,
    required String text,
    Uint8List? imageBytes,
    String? fallbackUrl,
  }) async {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    final targetPhone =
        digits.isNotEmpty ? digits : LocalApiClient.defaultFeedbackWhatsapp;
    final copied = imageBytes != null &&
        imageBytes.isNotEmpty &&
        _triggerClipboardImageCopy(imageBytes);
    final directWa =
        'https://wa.me/$targetPhone?text=${Uri.encodeComponent(text)}';
    final target = (fallbackUrl != null &&
            fallbackUrl.trim().isNotEmpty &&
            fallbackUrl.contains('wa.me/'))
        ? fallbackUrl.trim()
        : directWa;
    final ok = _triggerLinkAnchor(target, newTab: true);
    return ShareChannelOutcome(
      launched: ok,
      imageCopiedToClipboard: copied,
    );
  }

  @override
  Future<ShareChannelOutcome> shareToEmail({
    required String email,
    required String subject,
    required String text,
    Uint8List? imageBytes,
    String? fallbackUrl,
  }) async {
    final targetEmail = email.trim().isNotEmpty
        ? email.trim()
        : LocalApiClient.defaultFeedbackEmail;
    final copied = imageBytes != null &&
        imageBytes.isNotEmpty &&
        _triggerClipboardImageCopy(imageBytes);
    final directMailto = 'mailto:$targetEmail'
        '?subject=${Uri.encodeComponent(subject)}'
        '&body=${Uri.encodeComponent(text)}';
    final target = (fallbackUrl != null &&
            fallbackUrl.trim().isNotEmpty &&
            fallbackUrl.toLowerCase().startsWith('mailto:'))
        ? fallbackUrl.trim()
        : directMailto;
    final ok = _triggerLinkAnchor(target, newTab: false);
    return ShareChannelOutcome(
      launched: ok,
      imageCopiedToClipboard: copied,
    );
  }
}
