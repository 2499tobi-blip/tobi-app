import 'dart:convert';
import 'dart:typed_data';

import '../local_api.dart';

abstract interface class VoiceService {
  Future<Uint8List> synthesize({
    required String text,
    required String voiceId,
    String language = 'auto',
  });
}

/// Optional extension for speaking brief human thinking cues ("هممم... مم مم")
/// before the main answer finishes generating.
abstract interface class ThinkingVoiceService implements VoiceService {
  Future<Uint8List> synthesizeThinkingCue({required String voiceId});
}

/// Converts recorded voice audio into written text via backend Whisper STT.
abstract interface class TranscriptionService {
  Future<String> transcribe({
    required Uint8List audioBytes,
    required String filename,
    String language = 'ar',
  });
}

/// Optional extension supporting fast live-chunk vs high-accuracy final STT.
abstract interface class LiveTranscriptionService implements TranscriptionService {
  Future<String> transcribeWithMode({
    required Uint8List audioBytes,
    required String filename,
    String language = 'ar',
    String mode = 'accurate',
  });
}

class LocalVoiceService implements ThinkingVoiceService, LiveTranscriptionService {
  const LocalVoiceService();

  @override
  Future<Uint8List> synthesize({
    required String text,
    required String voiceId,
    String language = 'auto',
  }) {
    return LocalApiClient.instance.postBinary(
      '/speech/synthesize',
      body: {
        'text': text,
        'voice': voiceId,
        'language': language,
      },
    );
  }

  @override
  Future<Uint8List> synthesizeThinkingCue({required String voiceId}) {
    return synthesize(
      text: 'ممم... حسناً، دعني أفكر في هذا الأمر لحظة.',
      voiceId: voiceId,
      language: 'ar',
    );
  }

  @override
  Future<String> transcribe({
    required Uint8List audioBytes,
    required String filename,
    String language = 'ar',
  }) {
    return transcribeWithMode(
      audioBytes: audioBytes,
      filename: filename,
      language: language,
      mode: 'accurate',
    );
  }

  @override
  Future<String> transcribeWithMode({
    required Uint8List audioBytes,
    required String filename,
    String language = 'ar',
    String mode = 'accurate',
  }) async {
    final response = await LocalApiClient.instance.uploadFile(
      '/audio/transcribe',
      filename: filename,
      bytes: audioBytes,
      fields: {
        'language': language,
        'mode': mode,
      },
    );
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is Map<String, dynamic> && decoded['text'] is String) {
      return (decoded['text'] as String).trim();
    }
    return '';
  }
}
