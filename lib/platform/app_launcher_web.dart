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

@JS('File')
extension type _JsFile._(JSObject _) implements JSObject {
  external factory _JsFile(
    JSArray<JSUint8Array> parts,
    String name,
    JSObject? options,
  );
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
  external bool canShare(JSObject data);
  external JSPromise<JSAny?> share(JSObject data);
  external _JsClipboard? get clipboard;
}

extension type _JsClipboard._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> write(JSArray<_JsClipboardItem> items);
}

class _WebAppLauncher implements AppLauncher {
  const _WebAppLauncher();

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

    final url = action.url;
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

    final handle = _jsWindowOpen(parsed.toString(), '_blank', 'noopener,noreferrer');
    if (handle == null) {
      return AppLaunchOutcome(
        launched: false,
        message: 'المتصفح حجب النافذة المنبثقة — اضغط زر "فتح ${action.label}" أدناه.',
      );
    }
    return AppLaunchOutcome(
      launched: true,
      message: 'تم فتح ${action.label} في تبويب جديد.',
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
      return _triggerMailtoAnchor(parsed.toString());
    }
    final handle = _jsWindowOpen(
      parsed.toString(),
      '_blank',
      'noopener,noreferrer',
    );
    return handle != null;
  }

  JSObject? _buildSharePayloadIfSupported({
    required Uint8List imageBytes,
    required String title,
    required String text,
  }) {
    final nav = _jsNavigator;
    if (nav == null) return null;
    try {
      final options = JSObject();
      options.setProperty('type'.toJS, 'image/png'.toJS);
      final file = _JsFile(
        <JSUint8Array>[imageBytes.toJS].toJS,
        'tobi_official_letter.png',
        options,
      );
      final payload = JSObject();
      payload.setProperty('files'.toJS, <JSObject>[file].toJS);
      payload.setProperty('title'.toJS, title.toJS);
      payload.setProperty('text'.toJS, text.toJS);
      if (!nav.canShare(payload)) return null;
      return payload;
    } catch (_) {
      return null;
    }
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

  @override
  Future<ShareChannelOutcome> shareToWhatsApp({
    required String phone,
    required String text,
    Uint8List? imageBytes,
    String? fallbackUrl,
  }) async {
    if (imageBytes != null && imageBytes.isNotEmpty) {
      final sharePayload = _buildSharePayloadIfSupported(
        imageBytes: imageBytes,
        title: 'تطبيق توبي الرسمي • TOBI AI',
        text: text,
      );
      if (sharePayload != null) {
        try {
          await _jsNavigator!.share(sharePayload).toDart;
          return const ShareChannelOutcome(launched: true, imageAttached: true);
        } catch (_) {}
      }
    }
    final copied = imageBytes != null &&
        imageBytes.isNotEmpty &&
        _triggerClipboardImageCopy(imageBytes);
    final target = (fallbackUrl != null && fallbackUrl.trim().isNotEmpty)
        ? fallbackUrl.trim()
        : 'https://wa.me/${phone.replaceAll(RegExp(r'\D'), '')}'
            '?text=${Uri.encodeComponent(text)}';
    final ok = await openExternalUrl(target);
    return ShareChannelOutcome(
      launched: ok,
      imageCopiedToClipboard: copied,
    );
  }

  bool _triggerMailtoAnchor(String url) {
    final doc = _jsDocument;
    if (doc != null) {
      try {
        final anchor = doc.createElement('a');
        anchor.href = url;
        anchor.target = '_self';
        anchor.rel = 'noopener';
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
    _jsWindowOpen(url, '_self');
    return true;
  }

  @override
  Future<ShareChannelOutcome> shareToEmail({
    required String email,
    required String subject,
    required String text,
    Uint8List? imageBytes,
    String? fallbackUrl,
  }) async {
    if (imageBytes != null && imageBytes.isNotEmpty) {
      final sharePayload = _buildSharePayloadIfSupported(
        imageBytes: imageBytes,
        title: subject,
        text: text,
      );
      if (sharePayload != null) {
        try {
          await _jsNavigator!.share(sharePayload).toDart;
          return const ShareChannelOutcome(launched: true, imageAttached: true);
        } catch (_) {}
      }
    }
    final copied = imageBytes != null &&
        imageBytes.isNotEmpty &&
        _triggerClipboardImageCopy(imageBytes);
    final target = (fallbackUrl != null && fallbackUrl.trim().isNotEmpty)
        ? fallbackUrl.trim()
        : 'mailto:$email'
            '?subject=${Uri.encodeComponent(subject)}'
            '&body=${Uri.encodeComponent(text)}';
    final ok = await openExternalUrl(target);
    return ShareChannelOutcome(
      launched: ok,
      imageCopiedToClipboard: copied,
    );
  }
}
