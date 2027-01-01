import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';

import 'mic_recorder.dart';

MicRecorder createMicRecorderImpl() => _WebMicRecorder();

@JS('navigator')
external _JsNavigator? get _navigator;

extension type _JsNavigator._(JSObject _) implements JSObject {
  external _JsMediaDevices? get mediaDevices;
}

extension type _JsMediaDevices._(JSObject _) implements JSObject {
  external JSPromise<_JsMediaStream> getUserMedia(JSAny constraints);
}

extension type _JsMediaStream._(JSObject _) implements JSObject {
  external JSArray<_JsMediaStreamTrack> getTracks();
}

extension type _JsMediaStreamTrack._(JSObject _) implements JSObject {
  external void stop();
}

@JS('MediaRecorder')
extension type _JsMediaRecorder._(JSObject _) implements JSObject {
  external factory _JsMediaRecorder(_JsMediaStream stream, [JSAny? options]);
  external static bool isTypeSupported(String mimeType);
  external set ondataavailable(JSFunction? handler);
  external set onstop(JSFunction? handler);
  external set onerror(JSFunction? handler);
  external String get mimeType;
  external String get state;
  external void start([int timeslice]);
  external void stop();
}

@JS('Blob')
extension type _JsBlob._(JSObject _) implements JSObject {
  external factory _JsBlob(JSArray<_JsBlob> parts, [JSAny? options]);
  external int get size;
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

extension type _JsBlobEvent._(JSObject _) implements JSObject {
  external _JsBlob? get data;
}

@JS('SpeechRecognition')
external JSFunction? get _speechRecognitionCtor;

@JS('webkitSpeechRecognition')
external JSFunction? get _webkitSpeechRecognitionCtor;

extension type _JsSpeechRecognition._(JSObject _) implements JSObject {
  external set lang(String value);
  external set interimResults(bool value);
  external set continuous(bool value);
  external set onresult(JSFunction? handler);
  external set onerror(JSFunction? handler);
  external set onend(JSFunction? handler);
  external void start();
  external void stop();
  external void abort();
}

@JS('SpeechRecognition')
extension type _JsNativeSpeechRecognition._(JSObject _)
    implements _JsSpeechRecognition {
  external factory _JsNativeSpeechRecognition();
}

@JS('webkitSpeechRecognition')
extension type _JsWebkitSpeechRecognition._(JSObject _)
    implements _JsSpeechRecognition {
  external factory _JsWebkitSpeechRecognition();
}

_JsSpeechRecognition? _createSpeechRecognition() {
  if (_speechRecognitionCtor != null) {
    return _JsNativeSpeechRecognition();
  }
  if (_webkitSpeechRecognitionCtor != null) {
    return _JsWebkitSpeechRecognition();
  }
  return null;
}

extension type _JsSpeechRecognitionEvent._(JSObject _) implements JSObject {
  external JSArray<_JsSpeechResult> get results;
}

extension type _JsSpeechResult._(JSObject _) implements JSObject {
  external int get length;
  external _JsSpeechAlternative item(int index);
}

extension type _JsSpeechAlternative._(JSObject _) implements JSObject {
  external String get transcript;
}

@JS('AudioContext')
external JSFunction? get _audioContextCtor;

@JS('AudioContext')
extension type _JsAudioContext._(JSObject _) implements JSObject {
  external factory _JsAudioContext();
  external _JsAudioNode createMediaStreamSource(_JsMediaStream stream);
  external _JsAnalyserNode createAnalyser();
  external JSPromise<JSAny?> close();
}

extension type _JsAudioNode._(JSObject _) implements JSObject {
  external void connect(_JsAudioNode destination);
}

extension type _JsAnalyserNode._(JSObject _) implements _JsAudioNode {
  external set fftSize(int value);
  external int get frequencyBinCount;
  external void getByteTimeDomainData(JSUint8Array array);
}

class _WebMicRecorder implements SnapshotMicRecorder {
  _JsMediaStream? _stream;
  _JsMediaRecorder? _recorder;
  _JsAudioContext? _audioContext;
  Timer? _meterTimer;
  final _levelController = StreamController<double>.broadcast();
  final _liveTranscriptController = StreamController<String>.broadcast();
  final List<_JsBlob> _chunks = [];
  Completer<void>? _stopCompleter;
  String _chosenMimeType = 'audio/webm';
  bool _recording = false;

  _JsSpeechRecognition? _speechFallback;
  String _priorSpeechText = '';
  String _speechTranscript = '';
  Completer<String>? _speechStopCompleter;

  @override
  bool get isRecording => _recording;

  @override
  Stream<double> get levelStream => _levelController.stream;

  @override
  Stream<String> get liveTranscriptStream => _liveTranscriptController.stream;

  @override
  Future<void> startRecording({String languageHint = 'ar'}) async {
    await cancelRecording();
    _priorSpeechText = '';
    _speechTranscript = '';

    // 1) Try MediaRecorder + AudioContext VU meter FIRST so Web Speech never
    // steals or collides with hardware mic ownership on Android Chrome.
    final mediaDevices = _navigator?.mediaDevices;
    if (mediaDevices != null) {
      try {
        _JsMediaStream stream;
        try {
          final constraints = {
            'audio': {
              'echoCancellation': true,
              'noiseSuppression': true,
              'autoGainControl': true,
              'channelCount': 1,
            }
          }.jsify()!;
          stream = await mediaDevices.getUserMedia(constraints).toDart;
        } catch (_) {
          final fallbackConstraints = {'audio': true}.jsify()!;
          stream = await mediaDevices.getUserMedia(fallbackConstraints).toDart;
        }
        _stream = stream;
        _chunks.clear();

        final preferredMimes = [
          'audio/webm;codecs=opus',
          'audio/webm',
          'audio/ogg;codecs=opus',
          'audio/mp4',
        ];
        String? supportedMime;
        for (final candidate in preferredMimes) {
          try {
            if (_JsMediaRecorder.isTypeSupported(candidate)) {
              supportedMime = candidate;
              break;
            }
          } catch (_) {}
        }

        final options = <String, Object>{'audioBitsPerSecond': 48000};
        if (supportedMime != null) {
          options['mimeType'] = supportedMime;
        }
        final recorder = _JsMediaRecorder(stream, options.jsify());
        _chosenMimeType = supportedMime ?? 'audio/webm';
        _recorder = recorder;
        _recording = true;
        _startWebMeter(stream);

        recorder.ondataavailable = ((JSAny event) {
          final blob = (event as _JsBlobEvent).data;
          if (blob != null && blob.size > 0) {
            _chunks.add(blob);
          }
        }).toJS;

        recorder.onerror = ((JSAny event) {
          final c = _stopCompleter;
          if (c != null && !c.isCompleted) {
            c.complete();
          }
        }).toJS;

        recorder.start(250);
        return;
      } catch (error) {
        _stopWebMeter();
        _stopStreamTracks();
        // Fallback to Web Speech Recognition only when MediaRecorder failed.
        if (_tryStartLiveSpeech(languageHint)) {
          _recording = true;
          return;
        }
        throw Exception(
          'تعذر فتح الميكروفون: تأكد من إعطاء صلاحية المايك للمتصفح ($error).',
        );
      }
    }

    if (_tryStartLiveSpeech(languageHint)) {
      _recording = true;
      return;
    }
    throw UnsupportedError('المتصفح لا يدعم تسجيل الصوت أو التعرف على الكلام.');
  }

  @override
  Future<RecordedAudio?> snapshotAudio() async {
    final recorder = _recorder;
    if (!_recording || recorder == null || _chunks.isEmpty) return null;
    final actualMime =
        recorder.mimeType.isNotEmpty ? recorder.mimeType : _chosenMimeType;
    // Safari MP4 fragmented chunks lack a finalized moov atom before stop().
    if (actualMime.contains('mp4') || actualMime.contains('aac')) {
      return null;
    }
    try {
      final snapshotChunks = List<_JsBlob>.of(_chunks);
      final combined =
          _JsBlob(snapshotChunks.toJS, {'type': actualMime}.jsify()!);
      final buffer = await combined.arrayBuffer().toDart;
      final bytes = buffer.toDart.asUint8List();
      if (bytes.isEmpty) return null;
      return RecordedAudio(
        bytes: bytes,
        filename: actualMime.contains('ogg') ? 'live_chunk.ogg' : 'live_chunk.webm',
      );
    } catch (_) {
      return null;
    }
  }

  bool _tryStartLiveSpeech(String languageHint) {
    final recognition = _createSpeechRecognition();
    if (recognition == null) return false;
    try {
      recognition
        ..lang = languageHint == 'en'
            ? 'en-US'
            : languageHint == 'auto'
                ? 'ar-EG'
                : 'ar-SA'
        ..interimResults = true
        ..continuous = true;

      recognition.onresult = ((JSAny event) {
        final results = (event as _JsSpeechRecognitionEvent).results.toDart;
        final buf = StringBuffer();
        for (final result in results) {
          if (result.length > 0) {
            buf.write(result.item(0).transcript);
            buf.write(' ');
          }
        }
        final current = buf.toString().trim();
        final combined = _priorSpeechText.isEmpty
            ? current
            : current.isEmpty
                ? _priorSpeechText
                : '$_priorSpeechText $current';
        _speechTranscript = combined;
        if (_recording && combined.isNotEmpty && !_liveTranscriptController.isClosed) {
          _liveTranscriptController.add(combined);
        }
      }).toJS;

      recognition.onend = (() {
        if (_recording && _speechFallback == recognition) {
          // Browser auto-paused continuous recognition; carry text forward & resume
          _priorSpeechText = _speechTranscript;
          try {
            recognition.start();
            return;
          } catch (_) {}
        }
        final c = _speechStopCompleter;
        if (c != null && !c.isCompleted) {
          c.complete(_speechTranscript);
        }
      }).toJS;

      recognition.onerror = ((JSAny err) {
        final c = _speechStopCompleter;
        if (c != null && !c.isCompleted) {
          c.complete(_speechTranscript);
        }
      }).toJS;

      _speechFallback = recognition;
      recognition.start();
      return true;
    } catch (_) {
      _speechFallback = null;
      return false;
    }
  }

  void _startWebMeter(_JsMediaStream stream) {
    _stopWebMeter();
    if (_audioContextCtor == null) return;
    try {
      final ctx = _JsAudioContext();
      final source = ctx.createMediaStreamSource(stream);
      final analyser = ctx.createAnalyser()..fftSize = 256;
      source.connect(analyser);
      final bins = analyser.frequencyBinCount;
      final buf = Uint8List(bins);
      final jsBuf = buf.toJS;
      _audioContext = ctx;
      _meterTimer = Timer.periodic(const Duration(milliseconds: 65), (_) {
        if (!_recording || _audioContext == null) return;
        try {
          analyser.getByteTimeDomainData(jsBuf);
          final samples = jsBuf.toDart;
          var peak = 0.0;
          var sumSq = 0.0;
          for (var i = 0; i < samples.length; i++) {
            final dev = (samples[i] - 128).abs() / 128.0;
            if (dev > peak) peak = dev;
            sumSq += dev * dev;
          }
          final rms =
              samples.isEmpty ? 0.0 : math.sqrt(sumSq / samples.length);
          final combined = math.max(peak * 0.7, rms * 2.2);
          final level =
              math.min(1.0, math.pow(combined * 1.9, 0.75).toDouble());
          if (!_levelController.isClosed) {
            _levelController.add(level);
          }
        } catch (_) {}
      });
    } catch (_) {
      _stopWebMeter();
    }
  }

  void _stopWebMeter() {
    _meterTimer?.cancel();
    _meterTimer = null;
    final ctx = _audioContext;
    _audioContext = null;
    if (ctx != null) {
      try {
        ctx.close();
      } catch (_) {}
    }
    if (!_levelController.isClosed) {
      _levelController.add(0.0);
    }
  }

  @override
  Future<RecordedAudio?> stopRecording() async {
    if (!_recording) return null;
    _recording = false;

    final speech = _speechFallback;
    if (speech != null) {
      _speechFallback = null;
      final c = Completer<String>();
      _speechStopCompleter = c;
      try {
        speech.stop();
        await c.future.timeout(
          const Duration(milliseconds: 900),
          onTimeout: () => _speechTranscript,
        );
      } catch (_) {
      } finally {
        speech.onresult = null;
        speech.onend = null;
        speech.onerror = null;
        _speechStopCompleter = null;
      }
    }

    var recordedBytes = Uint8List(0);
    var recordedFilename = 'voice_note.webm';
    final recorder = _recorder;
    if (recorder != null) {
      _recorder = null;
      final completer = Completer<void>();
      _stopCompleter = completer;

      recorder.onstop = (() {
        if (!completer.isCompleted) completer.complete();
      }).toJS;

      try {
        if (recorder.state != 'inactive') {
          recorder.stop();
          await completer.future.timeout(
            const Duration(seconds: 3),
            onTimeout: () {},
          );
        }
      } finally {
        recorder.ondataavailable = null;
        recorder.onstop = null;
        recorder.onerror = null;
        _stopWebMeter();
        _stopStreamTracks();
        _stopCompleter = null;
      }

      if (_chunks.isNotEmpty) {
        final actualMime = recorder.mimeType.isNotEmpty
            ? recorder.mimeType
            : _chosenMimeType;
        final combined = _JsBlob(_chunks.toJS, {'type': actualMime}.jsify()!);
        _chunks.clear();
        final buffer = await combined.arrayBuffer().toDart;
        recordedBytes = buffer.toDart.asUint8List();
        recordedFilename = actualMime.contains('mp4') || actualMime.contains('aac')
            ? 'voice_note.m4a'
            : actualMime.contains('ogg')
                ? 'voice_note.ogg'
                : 'voice_note.webm';
      }
    }

    final liveTrimmed = _speechTranscript.trim();
    _priorSpeechText = '';
    _speechTranscript = '';
    if (liveTrimmed.isNotEmpty) {
      return RecordedAudio(
        bytes: recordedBytes,
        filename: recordedFilename,
        directTranscript: liveTrimmed,
      );
    }
    if (recordedBytes.isEmpty) return null;
    return RecordedAudio(bytes: recordedBytes, filename: recordedFilename);
  }

  @override
  Future<void> cancelRecording() async {
    _recording = false;
    _stopWebMeter();
    final recorder = _recorder;
    _recorder = null;
    if (recorder != null) {
      recorder.ondataavailable = null;
      recorder.onstop = null;
      recorder.onerror = null;
      try {
        if (recorder.state != 'inactive') recorder.stop();
      } catch (_) {}
    }
    _chunks.clear();
    _stopStreamTracks();
    final c = _stopCompleter;
    _stopCompleter = null;
    if (c != null && !c.isCompleted) c.complete();

    final speech = _speechFallback;
    _speechFallback = null;
    if (speech != null) {
      speech.onresult = null;
      speech.onend = null;
      speech.onerror = null;
      try {
        speech.abort();
      } catch (_) {}
    }
    final sc = _speechStopCompleter;
    _speechStopCompleter = null;
    if (sc != null && !sc.isCompleted) sc.complete('');
  }

  void _stopStreamTracks() {
    final stream = _stream;
    _stream = null;
    if (stream == null) return;
    try {
      for (final track in stream.getTracks().toDart) {
        track.stop();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    unawaited(cancelRecording());
    unawaited(_levelController.close());
    unawaited(_liveTranscriptController.close());
  }
}
