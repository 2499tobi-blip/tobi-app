import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'voice_catalog.dart';
import 'voice_player.dart';

VoicePlayer createVoicePlayerImpl() => _WebVoicePlayer();

@JS('Audio')
extension type _JsAudio._(JSObject _) implements JSObject {
  external factory _JsAudio();
  external set src(String value);
  external set playbackRate(double value);
  external JSPromise<JSAny?> play();
  external void pause();
  external set currentTime(double value);
  external set onended(JSFunction? handler);
  external set onerror(JSFunction? handler);
}

@JS('speechSynthesis')
external _JsSpeechSynthesis? get _speechSynthesis;

extension type _JsSpeechSynthesis._(JSObject _) implements JSObject {
  external void speak(_JsUtterance utterance);
  external void cancel();
  external JSArray<_JsSpeechVoice> getVoices();
}

@JS('SpeechSynthesisUtterance')
extension type _JsUtterance._(JSObject _) implements JSObject {
  external factory _JsUtterance(String text);
  external set lang(String value);
  external set rate(double value);
  external set pitch(double value);
  external set voice(_JsSpeechVoice? value);
  external set onend(JSFunction? handler);
  external set onerror(JSFunction? handler);
}

extension type _JsSpeechVoice._(JSObject _) implements JSObject {
  external String get name;
  external String get lang;
}

class _WebVoicePlayer implements UnlockableVoicePlayer {
  static const _silentWavDataUri =
      'data:audio/wav;base64,UklGRiQAAABXQVZFZm10IBAAAAABAAEAQB8AAEAfAAABAAgAZGF0YQAAAAA=';
  _JsAudio? _activeAudio;
  bool _unlocked = false;
  Completer<void>? _activeCompleter;

  @override
  void unlockFromGesture() {
    if (_unlocked) return;
    try {
      final audio = _activeAudio ??= _JsAudio();
      audio.src = _silentWavDataUri;
      unawaited(
        audio.play().toDart.then((_) {
          _unlocked = true;
        }).catchError((_) {}),
      );
    } catch (_) {}
  }

  @override
  Future<void> playWavBytes(
    Uint8List audioBytes, {
    double playbackRate = 1.0,
  }) async {
    await stop();
    final isWav = audioBytes.length >= 4 &&
        audioBytes[0] == 0x52 &&
        audioBytes[1] == 0x49 &&
        audioBytes[2] == 0x46 &&
        audioBytes[3] == 0x46;
    final mimeType = isWav ? 'audio/wav' : 'audio/mpeg';
    final dataUri = Uri.dataFromBytes(audioBytes, mimeType: mimeType).toString();
    final audio = (_activeAudio ??= _JsAudio())
      ..src = dataUri
      ..playbackRate = playbackRate;
    final completer = Completer<void>();
    _activeAudio = audio;
    _activeCompleter = completer;

    audio.onended = (() {
      if (!completer.isCompleted) completer.complete();
    }).toJS;
    audio.onerror = (() {
      if (!completer.isCompleted) {
        completer.completeError(Exception('تعذر تشغيل الصوت في المتصفح.'));
      }
    }).toJS;

    try {
      await audio.play().toDart;
    } catch (error) {
      await stop();
      rethrow;
    }

    await completer.future;
  }

  @override
  Future<void> speakFallback({
    required String text,
    required VoiceOption voice,
    double playbackRate = 1.0,
  }) async {
    await stop();
    final synthesis = _speechSynthesis;
    if (synthesis == null) {
      throw UnsupportedError('تشغيل النطق التلقائي غير مدعوم في هذا المتصفح.');
    }

    final hasArabic = RegExp(r'[\u0600-\u06FF]').hasMatch(text);
    final targetLang = hasArabic ? 'ar' : 'en';
    final utterance = _JsUtterance(text)
      ..lang = hasArabic ? 'ar-SA' : 'en-US'
      ..pitch = voice.fallbackPitch
      ..rate = (voice.fallbackRate * playbackRate).clamp(0.6, 1.8).toDouble();

    final selectedVoice = _pickWebVoice(
      synthesis.getVoices().toDart,
      targetLang: targetLang,
      gender: voice.gender,
    );
    if (selectedVoice != null) {
      utterance.voice = selectedVoice;
    }

    final completer = Completer<void>();
    _activeCompleter = completer;
    utterance.onend = (() {
      if (!completer.isCompleted) completer.complete();
    }).toJS;
    utterance.onerror = (() {
      if (!completer.isCompleted) completer.complete();
    }).toJS;

    synthesis.speak(utterance);
    await completer.future;
  }

  _JsSpeechVoice? _pickWebVoice(
    List<_JsSpeechVoice> voices, {
    required String targetLang,
    required VoiceGender gender,
  }) {
    final matchingLang = voices
        .where((item) => item.lang.toLowerCase().startsWith(targetLang))
        .toList(growable: false);
    if (matchingLang.isEmpty) return null;

    final femaleHints = [
      'female',
      'salma',
      'laila',
      'noura',
      'hoda',
      'mariam',
      'amira',
      'rana',
      'zira',
      'samantha',
      'victoria',
      'aria',
      'jenny',
      'sara',
    ];
    final maleHints = [
      'male',
      'maged',
      'tarik',
      'naayf',
      'hamed',
      'hamza',
      'shakir',
      'david',
      'daniel',
      'mark',
      'guy',
      'ryan',
    ];
    final hints = gender == VoiceGender.female ? femaleHints : maleHints;
    for (final voice in matchingLang) {
      final lower = voice.name.toLowerCase();
      if (hints.any(lower.contains)) return voice;
    }
    return matchingLang.length > 1 && gender == VoiceGender.female
        ? matchingLang[1]
        : matchingLang.first;
  }

  @override
  Future<void> stop() async {
    final audio = _activeAudio;
    if (audio != null) {
      audio.onended = null;
      audio.onerror = null;
      try {
        audio.pause();
        audio.currentTime = 0;
      } catch (_) {}
    }
    try {
      _speechSynthesis?.cancel();
    } catch (_) {}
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
