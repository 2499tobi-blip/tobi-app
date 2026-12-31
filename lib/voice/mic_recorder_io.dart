import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'mic_recorder.dart';

MicRecorder createMicRecorderImpl() => _IoMicRecorder();

class _IoMicRecorder implements MicRecorder {
  static const _channel = MethodChannel('tobi/mic_recorder');
  final _levelController = StreamController<double>.broadcast();
  Timer? _meterTimer;
  bool _recording = false;

  @override
  bool get isRecording => _recording;

  @override
  Stream<double> get levelStream => _levelController.stream;

  @override
  Stream<String> get liveTranscriptStream => const Stream.empty();

  @override
  Future<void> startRecording({String languageHint = 'ar'}) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('تسجيل الميكروفون متاح حالياً عبر الويب أو تطبيق الأندرويد.');
    }
    await _channel.invokeMethod<void>('startRecording');
    _recording = true;
    _meterTimer?.cancel();
    _meterTimer = Timer.periodic(const Duration(milliseconds: 90), (_) async {
      if (!_recording) return;
      try {
        final level = await _channel.invokeMethod<double>('getAmplitude');
        if (level != null && !_levelController.isClosed) {
          _levelController.add(level.clamp(0.0, 1.0));
        }
      } catch (_) {}
    });
  }

  @override
  Future<RecordedAudio?> stopRecording() async {
    if (!_recording) return null;
    _recording = false;
    _meterTimer?.cancel();
    _meterTimer = null;
    if (!_levelController.isClosed) _levelController.add(0.0);
    final result = await _channel.invokeMapMethod<String, dynamic>('stopRecording');
    if (result == null) return null;
    final raw = result['bytes'];
    if (raw is! Uint8List || raw.isEmpty) return null;
    final filename = result['filename'] as String? ?? 'voice.m4a';
    return RecordedAudio(bytes: raw, filename: filename);
  }

  @override
  Future<void> cancelRecording() async {
    if (!_recording) return;
    _recording = false;
    _meterTimer?.cancel();
    _meterTimer = null;
    if (!_levelController.isClosed) _levelController.add(0.0);
    try {
      await _channel.invokeMethod<void>('cancelRecording');
    } catch (_) {}
  }

  @override
  void dispose() {
    _meterTimer?.cancel();
    _meterTimer = null;
    if (_recording) {
      _recording = false;
      _channel.invokeMethod<void>('cancelRecording').catchError((_) {});
    }
    unawaited(_levelController.close());
  }
}
