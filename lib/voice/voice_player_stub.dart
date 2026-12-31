import 'dart:typed_data';

import 'voice_catalog.dart';
import 'voice_player.dart';

VoicePlayer createVoicePlayerImpl() => _StubVoicePlayer();

class _StubVoicePlayer implements VoicePlayer {
  @override
  Future<void> playWavBytes(
    Uint8List wavBytes, {
    double playbackRate = 1.0,
  }) async {}

  @override
  Future<void> speakFallback({
    required String text,
    required VoiceOption voice,
    double playbackRate = 1.0,
  }) async {}

  @override
  Future<void> stop() async {}

  @override
  void dispose() {}
}
