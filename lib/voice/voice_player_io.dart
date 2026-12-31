import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'voice_catalog.dart';
import 'voice_player.dart';

VoicePlayer createVoicePlayerImpl() => _IoVoicePlayer();

class _IoVoicePlayer implements VoicePlayer {
  static const _channel = MethodChannel('tobi/voice_player');

  Process? _desktopProcess;
  Completer<void>? _activeCompleter;
  bool _channelInitialized = false;

  void _ensureMethodChannelHandler() {
    if (_channelInitialized || !Platform.isAndroid) return;
    _channelInitialized = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onPlaybackComplete') {
        final completer = _activeCompleter;
        _activeCompleter = null;
        if (completer != null && !completer.isCompleted) {
          completer.complete();
        }
      }
    });
  }

  @override
  Future<void> playWavBytes(
    Uint8List wavBytes, {
    double playbackRate = 1.0,
  }) async {
    await stop();
    if (Platform.isAndroid) {
      _ensureMethodChannelHandler();
      final completer = Completer<void>();
      _activeCompleter = completer;
      try {
        await _channel.invokeMethod<void>('playAudioBytes', {
          'bytes': wavBytes,
          'rate': playbackRate,
        });
      } catch (error) {
        if (!completer.isCompleted) completer.completeError(error);
      }
      await completer.future;
      return;
    }

    final isWav = wavBytes.length >= 4 &&
        wavBytes[0] == 0x52 &&
        wavBytes[1] == 0x49 &&
        wavBytes[2] == 0x46 &&
        wavBytes[3] == 0x46;
    final extension = isWav ? 'wav' : 'mp3';
    final tempFile = File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}tobi_speech_${DateTime.now().microsecondsSinceEpoch}.$extension',
    );
    await tempFile.writeAsBytes(wavBytes, flush: true);
    try {
      if (Platform.isWindows) {
        final escaped = tempFile.path.replaceAll("'", "''");
        _desktopProcess = await Process.start('powershell', [
          '-NoProfile',
          '-NonInteractive',
          '-Command',
          if (isWav)
            "(New-Object System.Media.SoundPlayer '$escaped').PlaySync()"
          else
            "Add-Type -AssemblyName PresentationCore; "
                "\$p = New-Object System.Windows.Media.MediaPlayer; "
                "\$p.Open([Uri]'$escaped'); "
                "\$p.SpeedRatio = $playbackRate; "
                "\$p.Play(); "
                "Start-Sleep -Milliseconds 300; "
                "while (\$p.NaturalDuration.HasTimeSpan -and \$p.Position -lt \$p.NaturalDuration.TimeSpan) { Start-Sleep -Milliseconds 150 }; "
                "\$p.Close()",
        ]);
      } else if (Platform.isMacOS) {
        _desktopProcess = await Process.start('afplay', [tempFile.path]);
      } else if (Platform.isLinux) {
        _desktopProcess = await Process.start('aplay', [tempFile.path]);
      }
      await _desktopProcess?.exitCode;
    } finally {
      _desktopProcess = null;
      if (await tempFile.exists()) {
        await tempFile.delete().catchError((_) => tempFile);
      }
    }
  }

  @override
  Future<void> speakFallback({
    required String text,
    required VoiceOption voice,
    double playbackRate = 1.0,
  }) async {
    await stop();
    final hasArabic = RegExp(r'[\u0600-\u06FF]').hasMatch(text);
    if (Platform.isAndroid) {
      _ensureMethodChannelHandler();
      final completer = Completer<void>();
      _activeCompleter = completer;
      try {
        await _channel.invokeMethod<void>('speakFallback', {
          'text': text,
          'language': hasArabic ? 'ar-SA' : 'en-US',
          'pitch': voice.fallbackPitch,
          'rate': (voice.fallbackRate * playbackRate).clamp(0.6, 1.8).toDouble(),
          'preferFemale': voice.gender == VoiceGender.female,
        });
      } catch (error) {
        if (!completer.isCompleted) completer.completeError(error);
      }
      await completer.future;
      return;
    }

    if (Platform.isWindows) {
      final sanitized = text.replaceAll("'", "''").replaceAll('\n', ' ');
      final rate = ((voice.fallbackRate * playbackRate - 1.0) * 5).round().clamp(-5, 5);
      _desktopProcess = await Process.start('powershell', [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        "Add-Type -AssemblyName System.Speech; "
            "\$s = New-Object System.Speech.Synthesis.SpeechSynthesizer; "
            "\$s.Rate = $rate; "
            "\$s.Speak('$sanitized')",
      ]);
      await _desktopProcess?.exitCode;
      _desktopProcess = null;
    }
  }

  @override
  Future<void> stop() async {
    _desktopProcess?.kill();
    _desktopProcess = null;
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod<void>('stop');
      } catch (_) {}
    }
    final completer = _activeCompleter;
    _activeCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  @override
  void dispose() {
    stop();
  }
}
