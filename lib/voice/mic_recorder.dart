import 'dart:typed_data';

import 'mic_recorder_stub.dart'
    if (dart.library.js_interop) 'mic_recorder_web.dart'
    if (dart.library.io) 'mic_recorder_io.dart';

class RecordedAudio {
  const RecordedAudio({
    required this.bytes,
    required this.filename,
    this.directTranscript,
  });

  final Uint8List bytes;
  final String filename;
  final String? directTranscript;
}

abstract interface class MicRecorder {
  bool get isRecording;

  Stream<double> get levelStream;

  Stream<String> get liveTranscriptStream;

  Future<void> startRecording({String languageHint = 'ar'});

  Future<RecordedAudio?> stopRecording();

  Future<void> cancelRecording();

  void dispose();
}

/// Optional capability for recorders that can return a valid audio snapshot
/// while recording is still active (used for real-time Whisper live typing).
abstract interface class SnapshotMicRecorder implements MicRecorder {
  Future<RecordedAudio?> snapshotAudio();
}

MicRecorder createPlatformMicRecorder() => createMicRecorderImpl();
