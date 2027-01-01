import 'dart:typed_data';

import 'voice_catalog.dart';
import 'voice_player_stub.dart'
    if (dart.library.js_interop) 'voice_player_web.dart'
    if (dart.library.io) 'voice_player_io.dart';

abstract interface class VoicePlayer {
  Future<void> playWavBytes(Uint8List wavBytes, {double playbackRate = 1.0});

  Future<void> speakFallback({
    required String text,
    required VoiceOption voice,
    double playbackRate = 1.0,
  });

  Future<void> stop();

  void dispose();
}

/// Optional capability allowing browsers (mobile Safari/Chrome) to unlock an
/// audio element synchronously inside a tap gesture so async TTS replies play aloud.
abstract interface class UnlockableVoicePlayer implements VoicePlayer {
  void unlockFromGesture();
}

VoicePlayer createPlatformVoicePlayer() => createVoicePlayerImpl();
