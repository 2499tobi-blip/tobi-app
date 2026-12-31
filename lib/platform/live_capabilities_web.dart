import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'live_capabilities.dart';

LiveCapabilities createLiveCapabilitiesImpl() => _WebLiveCapabilities();

@JS('navigator')
external _JsNav? get _nav;

extension type _JsNav._(JSObject _) implements JSObject {
  external _JsMedia? get mediaDevices;
}

extension type _JsMedia._(JSObject _) implements JSObject {
  external JSPromise<_JsStream> getDisplayMedia(JSAny constraints);
}

extension type _JsStream._(JSObject _) implements JSObject {
  external JSArray<_JsTrack> getTracks();
}

extension type _JsTrack._(JSObject _) implements JSObject {
  external void stop();
  external set onended(JSFunction? fn);
}

@JS('document')
external _JsDoc get _doc;

extension type _JsDoc._(JSObject _) implements JSObject {
  external JSObject createElement(String tag);
}

@JS()
extension type _JsVideoEl._(JSObject _) implements JSObject {
  external set srcObject(_JsStream? value);
  external set muted(bool value);
  external set playsInline(bool value);
  external int get videoWidth;
  external int get videoHeight;
  external JSPromise<JSAny?> play();
}

extension type _JsCanvasEl._(JSObject _) implements JSObject {
  external set width(int value);
  external set height(int value);
  external _JsCtx2D getContext(String kind);
  external String toDataURL([String? mime, double? quality]);
}

extension type _JsCtx2D._(JSObject _) implements JSObject {
  external void drawImage(_JsVideoEl img, int x, int y, int w, int h);
}

@JS('window.scrollBy')
external void _jsScrollBy(int dx, int dy);

@JS('SpeechRecognition')
external JSFunction? get _srCtor;

@JS('webkitSpeechRecognition')
external JSFunction? get _wkCtor;

extension type _JsSR._(JSObject _) implements JSObject {
  external set lang(String v);
  external set continuous(bool v);
  external set interimResults(bool v);
  external set onresult(JSFunction? fn);
  external set onend(JSFunction? fn);
  external set onerror(JSFunction? fn);
  external void start();
  external void abort();
}

@JS('SpeechRecognition')
extension type _JsNativeSR._(JSObject _) implements _JsSR {
  external factory _JsNativeSR();
}

@JS('webkitSpeechRecognition')
extension type _JsWebkitSR._(JSObject _) implements _JsSR {
  external factory _JsWebkitSR();
}

extension type _JsSREvent._(JSObject _) implements JSObject {
  external JSArray<_JsSRResult> get results;
}

extension type _JsSRResult._(JSObject _) implements JSObject {
  external int get length;
  external _JsSRAlt item(int idx);
}

extension type _JsSRAlt._(JSObject _) implements JSObject {
  external String get transcript;
}

class _WebLiveCapabilities implements LiveCapabilities {
  _JsStream? _screenStream;
  _JsVideoEl? _videoEl;
  _JsCanvasEl? _canvasEl;
  bool _sharing = false;

  _JsSR? _wakeRec;
  bool _wakeActive = false;
  DateTime _lastWakeAt = DateTime.fromMillisecondsSinceEpoch(0);
  final _wakeController = StreamController<String>.broadcast();
  final List<Timer> _scheduledAlarms = [];

  static final _wakePhraseRe = RegExp(
    r'(?:يا\s*توبي|هي\s*توبي|هاي\s*توبي|hey\s+tobi|hi\s+tobi|ok\s+tobi|wake\s+up\s+bixby|hey\s+bixby|بيكسبي)',
    caseSensitive: false,
  );

  @override
  bool get isScreenSharing => _sharing;

  @override
  bool get isWakeListening => _wakeActive;

  @override
  Stream<String> get wakeCommandStream => _wakeController.stream;

  @override
  Future<bool> startScreenShare() async {
    await stopScreenShare();
    final media = _nav?.mediaDevices;
    if (media == null) return false;
    try {
      final stream = await media.getDisplayMedia({'video': true}.jsify()!).toDart;
      _screenStream = stream;
      final vid = _doc.createElement('video') as _JsVideoEl
        ..muted = true
        ..playsInline = true
        ..srcObject = stream;
      await vid.play().toDart;
      _videoEl = vid;
      _canvasEl = _doc.createElement('canvas') as _JsCanvasEl;
      _sharing = true;
      for (final track in stream.getTracks().toDart) {
        track.onended = (() {
          unawaited(stopScreenShare());
        }).toJS;
      }
      return true;
    } catch (_) {
      await stopScreenShare();
      return false;
    }
  }

  @override
  Future<void> stopScreenShare() async {
    _sharing = false;
    final stream = _screenStream;
    _screenStream = null;
    if (stream != null) {
      try {
        for (final t in stream.getTracks().toDart) {
          t.stop();
        }
      } catch (_) {}
    }
    if (_videoEl != null) {
      try {
        _videoEl!.srcObject = null;
      } catch (_) {}
    }
    _videoEl = null;
    _canvasEl = null;
  }

  @override
  Future<ScreenSnapshot?> captureScreenSnapshot() async {
    if (!_sharing || _videoEl == null || _canvasEl == null) return null;
    final vw = _videoEl!.videoWidth;
    final vh = _videoEl!.videoHeight;
    if (vw <= 0 || vh <= 0) return null;
    final scale = vw > 1280 ? 1280 / vw : 1.0;
    final w = (vw * scale).round().clamp(64, 1280);
    final h = (vh * scale).round().clamp(64, 960);
    _canvasEl!
      ..width = w
      ..height = h;
    _canvasEl!.getContext('2d').drawImage(_videoEl!, 0, 0, w, h);
    final dataUrl = _canvasEl!.toDataURL('image/jpeg', 0.72);
    final comma = dataUrl.indexOf(',');
    if (comma < 0) return null;
    final bytes = base64Decode(dataUrl.substring(comma + 1));
    return ScreenSnapshot(imageBytes: Uint8List.fromList(bytes));
  }

  @override
  Future<bool> startWakeWordListener() async {
    await stopWakeWordListener();
    final _JsSR? sr = _srCtor != null
        ? _JsNativeSR()
        : _wkCtor != null
            ? _JsWebkitSR()
            : null;
    if (sr == null) return false;
    try {
      sr
        ..lang = 'ar-SA'
        ..continuous = true
        ..interimResults = true;
      _wakeActive = true;
      _wakeRec = sr;

      sr.onresult = ((JSAny event) {
        final results = (event as _JsSREvent).results.toDart;
        if (results.isEmpty) return;
        final latest = results.last;
        if (latest.length == 0) return;
        final text = latest.item(0).transcript.trim();
        final match = _wakePhraseRe.firstMatch(text);
        if (match != null) {
          final now = DateTime.now();
          if (now.difference(_lastWakeAt).inSeconds >= 3) {
            _lastWakeAt = now;
            final after = text.substring(match.end).trim();
            if (!_wakeController.isClosed) {
              _wakeController.add(after);
            }
          }
        }
      }).toJS;

      sr.onend = (() {
        if (_wakeActive && _wakeRec == sr) {
          try {
            sr.start();
          } catch (_) {}
        }
      }).toJS;

      sr.onerror = ((JSAny _) {}).toJS;
      sr.start();
      return true;
    } catch (_) {
      _wakeActive = false;
      _wakeRec = null;
      return false;
    }
  }

  @override
  Future<void> stopWakeWordListener() async {
    _wakeActive = false;
    final sr = _wakeRec;
    _wakeRec = null;
    if (sr != null) {
      sr.onresult = null;
      sr.onend = null;
      sr.onerror = null;
      try {
        sr.abort();
      } catch (_) {}
    }
  }

  @override
  Future<DeviceCommandResult> executeDeviceControl(String command) async {
    switch (command) {
      case 'scroll_down':
        _jsScrollBy(0, 420);
        return const DeviceCommandResult(success: true, message: 'تم النزول للأسفل.');
      case 'scroll_up':
        _jsScrollBy(0, -420);
        return const DeviceCommandResult(success: true, message: 'تم الصعود للأعلى.');
      default:
        return const DeviceCommandResult(
          success: true,
          message: 'غير متاح في المتصفح',
        );
    }
  }

  @override
  Future<DeviceCommandResult> setAlarm({
    required int hour,
    required int minute,
    String label = 'منبه توبي',
  }) async {
    final now = DateTime.now();
    var target = DateTime(now.year, now.month, now.day, hour, minute);
    if (!target.isAfter(now)) {
      target = target.add(const Duration(days: 1));
    }
    final delay = target.difference(now);
    _scheduledAlarms.add(Timer(delay, () {
      if (!_wakeController.isClosed) {
        _wakeController.add('__ALARM_RING__:${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}');
      }
    }));
    final hh = hour.toString().padLeft(2, '0');
    final mm = minute.toString().padLeft(2, '0');
    return DeviceCommandResult(
      success: true,
      message: 'تم ضبط $label ($hh:$mm)',
    );
  }

  @override
  Future<DeviceCommandResult> setTimer({
    required int seconds,
    String label = 'مؤقت توبي',
  }) async {
    _scheduledAlarms.add(Timer(Duration(seconds: seconds), () {
      if (!_wakeController.isClosed) {
        _wakeController.add('__ALARM_RING__:$label');
      }
    }));
    return DeviceCommandResult(
      success: true,
      message: 'تم بدء $label لمدة $seconds ثانية وسيرن داخل التطبيق.',
    );
  }

  @override
  Future<bool> openOverlayPermissionsIfNeeded() async => false;

  @override
  Future<bool> openAccessibilitySettings() async => false;

  @override
  Future<void> setNativeOverlayOrb(bool enabled) async {}

  @override
  void dispose() {
    for (final t in _scheduledAlarms) {
      t.cancel();
    }
    _scheduledAlarms.clear();
    unawaited(stopScreenShare());
    unawaited(stopWakeWordListener());
    unawaited(_wakeController.close());
  }
}
