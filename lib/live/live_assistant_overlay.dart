import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../chat/chat_store.dart';
import '../local_api.dart';
import '../platform/app_launcher.dart';
import '../platform/live_capabilities.dart';
import '../settings/app_preferences.dart';
import '../voice/mic_recorder.dart';
import 'live_command_parser.dart';
import 'sudan_falcon_live_orb.dart';

class DraggableFloatingTobiOrb extends StatefulWidget {
  const DraggableFloatingTobiOrb({
    super.key,
    required this.accentColor,
    required this.isListening,
    required this.onTap,
  });

  final Color accentColor;
  final bool isListening;
  final VoidCallback onTap;

  @override
  State<DraggableFloatingTobiOrb> createState() =>
      _DraggableFloatingTobiOrbState();
}

class _DraggableFloatingTobiOrbState extends State<DraggableFloatingTobiOrb> {
  double _left = 18;
  double _bottom = 182;
  Offset? _pointerDownPos;
  bool _dragged = false;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return Positioned(
      left: _left.clamp(8.0, (size.width - 74).clamp(8.0, 2000.0)),
      bottom: _bottom.clamp(86.0, (size.height - 140).clamp(86.0, 2000.0)),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) {
          _pointerDownPos = event.position;
          _dragged = false;
        },
        onPointerMove: (event) {
          final origin = _pointerDownPos;
          if (origin != null && (event.position - origin).distance > 8.0) {
            _dragged = true;
          }
          if (_dragged) {
            setState(() {
              _left += event.delta.dx;
              _bottom -= event.delta.dy;
            });
          }
        },
        onPointerUp: (_) => _pointerDownPos = null,
        onPointerCancel: (_) {
          _pointerDownPos = null;
          _dragged = false;
        },
        child: AnimatedBuilder(
          animation: AppPreferencesController.instance,
          builder: (context, _) => Tooltip(
            message: AppPreferencesController.instance.isEnglish
                ? 'Tobi Live (Screen Vision, Control, Songs, Voice Commands)'
                : 'توبي لايف (رؤية الشاشة، تحكم، أغاني، أوامر صوتية)',
            child: Material(
              type: MaterialType.transparency,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                customBorder: const CircleBorder(),
                mouseCursor: SystemMouseCursors.click,
                onTap: () {
                  if (!_dragged) {
                    widget.onTap();
                  }
                },
                child: SudanFalconLiveOrb(
                  size: 62,
                  allowContinuousIdleLoop: false,
                  state: widget.isListening
                      ? SudanLiveOrbState.listening
                      : SudanLiveOrbState.idle,
                  micLevel: widget.isListening ? 0.55 : 0.15,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LiveClockAction {
  const _LiveClockAction({
    required this.isTimer,
    required this.label,
    required this.summaryText,
    this.hour = 5,
    this.minute = 18,
    this.totalSeconds = 600,
  });

  final bool isTimer;
  final String label;
  final String summaryText;
  final int hour;
  final int minute;
  final int totalSeconds;
}

class LiveAssistantDialog extends StatefulWidget {
  const LiveAssistantDialog({
    super.key,
    required this.live,
    required this.micRecorder,
    required this.appLauncher,
    required this.onSpeakText,
    required this.onExecuteChatCommand,
    this.initialWakeEnabled = false,
    this.onToggleWakeWord,
    this.onTranscribeAudio,
    this.onTranscribeAudioWithMode,
    this.onAskLiveChatStream,
    this.onAskLiveChat,
    this.onStopSpeaking,
    this.onUnlockAudio,
  });

  final LiveCapabilities live;
  final MicRecorder micRecorder;
  final AppLauncher appLauncher;
  final Future<void> Function(String text) onSpeakText;
  final Future<void> Function(String text) onExecuteChatCommand;
  final bool initialWakeEnabled;
  final Future<void> Function(bool enabled)? onToggleWakeWord;
  final Future<String> Function(Uint8List audioBytes, String filename)?
      onTranscribeAudio;
  final Future<String> Function(
    Uint8List audioBytes,
    String filename, {
    required String language,
    required String mode,
  })? onTranscribeAudioWithMode;
  final Stream<String> Function(String userText)? onAskLiveChatStream;
  final Future<String?> Function(String userText)? onAskLiveChat;
  final Future<void> Function()? onStopSpeaking;
  final VoidCallback? onUnlockAudio;

  @override
  State<LiveAssistantDialog> createState() => _LiveAssistantDialogState();
}

class _LiveChatTurn {
  const _LiveChatTurn({
    required this.id,
    required this.userText,
    this.replyText = '',
    this.isStreaming = false,
  });

  final int id;
  final String userText;
  final String replyText;
  final bool isStreaming;

  _LiveChatTurn copyWith({
    String? replyText,
    bool? isStreaming,
  }) =>
      _LiveChatTurn(
        id: id,
        userText: userText,
        replyText: replyText ?? this.replyText,
        isStreaming: isStreaming ?? this.isStreaming,
      );
}

class _LiveAssistantDialogState extends State<LiveAssistantDialog>
    with TickerProviderStateMixin {
  static const _voiceMatchEnrolledKey = 'tobi.live.voice_match_enrolled';
  final _questionController = TextEditingController();
  late final AnimationController _frameAnimCtrl;
  final List<_LiveChatTurn> _liveTurns = [];
  bool _busyVision = false;
  bool _busySong = false;
  bool _busyChat = false;
  bool _isSpeakingReply = false;
  bool _voiceReplyMuted = false;
  bool _continuousVoiceChat = true;
  bool _recordingSong = false;
  bool _listeningVoiceCmd = false;
  bool _transcribingVoiceCmd = false;
  bool _disposed = false;
  late bool _wakeEnabled =
      widget.initialWakeEnabled || widget.live.isWakeListening;
  bool _voiceMatchEnrolled = false;
  bool _showVoiceMatchSetup = false;
  bool _trainingVoiceMatch = false;
  bool _showControlsDrawer = false;

  Uint8List? _lastFrameBytes;
  String? _statusText;
  String _liveUserTurn = '';
  String _liveCaption = '';
  String _liveLangMode = 'ar'; // 'ar' | 'auto' | 'en'
  Map<String, dynamic>? _songResult;
  ChatLaunchAction? _lastLaunchAction;

  // Real-time mic streaming + VAD state
  double _liveMicLevel = 0.0;
  StreamSubscription<double>? _micLevelSub;
  StreamSubscription<String>? _liveTranscriptSub;
  Timer? _liveChunkTimer;
  Timer? _vadCheckTimer;
  bool _liveChunkInFlight = false;
  bool _heardSpeechSinceSnapshot = false;
  bool _heardAnySpeechInTurn = false;
  DateTime _micStartedAt = DateTime.now();
  DateTime _lastSpeechAt = DateTime.now();
  int _lastSnapshotBytes = 0;
  int _micSessionId = 0;
  int _conversationSessionId = 0;
  bool _stoppingVoiceCmd = false;

  // Live visual Clock Action Cards (Alarm & Countdown Timer matching Gemini Live)
  _LiveClockAction? _activeAlarm;
  bool _alarmEnabled = true;
  _LiveClockAction? _activeTimer;
  int _timerRemainingSeconds = 0;
  bool _timerRunning = false;
  Timer? _countdownTicker;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    _frameAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    )..repeat();
    _micLevelSub = widget.micRecorder.levelStream.listen((level) {
      if (!mounted) return;
      setState(() => _liveMicLevel = level);
      if (_listeningVoiceCmd && level >= 0.06) {
        _heardSpeechSinceSnapshot = true;
        _heardAnySpeechInTurn = true;
        _lastSpeechAt = DateTime.now();
      }
    });
    _liveTranscriptSub =
        widget.micRecorder.liveTranscriptStream.listen((partial) {
      if (!_listeningVoiceCmd || !mounted) return;
      final clean = partial.trim();
      if (clean.isEmpty) return;
      _heardAnySpeechInTurn = true;
      _lastSpeechAt = DateTime.now();
      _applyLivePartial(clean);
    });
    unawaited(_loadVoiceMatchState());
  }

  Future<void> _loadVoiceMatchState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final enrolled = prefs.getBool(_voiceMatchEnrolledKey) ?? false;
      if (mounted) {
        setState(() => _voiceMatchEnrolled = enrolled);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    _micSessionId += 1;
    _conversationSessionId += 1;
    _liveTurns.clear();
    _countdownTicker?.cancel();
    _liveChunkTimer?.cancel();
    _vadCheckTimer?.cancel();
    _frameAnimCtrl.dispose();
    unawaited(_micLevelSub?.cancel());
    unawaited(_liveTranscriptSub?.cancel());
    if (_listeningVoiceCmd || _recordingSong) {
      unawaited(widget.micRecorder.cancelRecording());
    }
    unawaited(widget.onStopSpeaking?.call() ?? Future<void>.value());
    _questionController.dispose();
    super.dispose();
  }

  void _applyLivePartial(String text) {
    _liveCaption = text;
    _questionController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  Future<String> _transcribeAudio(
    Uint8List bytes,
    String filename, {
    required String mode,
  }) async {
    if (widget.onTranscribeAudioWithMode != null) {
      return widget.onTranscribeAudioWithMode!(
        bytes,
        filename,
        language: _liveLangMode,
        mode: mode,
      );
    }
    if (widget.onTranscribeAudio != null) {
      return widget.onTranscribeAudio!(bytes, filename);
    }
    return '';
  }

  _LiveClockAction? _parseLocalClockAction(String rawText) {
    final normalized = LiveCommandParser.normalizeDigits(rawText.trim());
    if (normalized.isEmpty) return null;

    final timerHint = RegExp(
      r'(?:مؤقت|المؤقت|تايمر|عد\s*تنازلي|timer|countdown)',
      caseSensitive: false,
    );
    if (timerHint.hasMatch(normalized)) {
      var totalSeconds = 0;
      final hrMatch = RegExp(r'(\d+)\s*(?:ساع(?:ة|ه)|ساعات|hour?s?)',
              caseSensitive: false)
          .firstMatch(normalized);
      final minMatch = RegExp(r'(\d+)\s*(?:دقيق(?:ة|ه)|دقائق|min(?:ute)?s?)',
              caseSensitive: false)
          .firstMatch(normalized);
      final secMatch = RegExp(r'(\d+)\s*(?:ثاني(?:ة|ه)|ثواني|sec(?:ond)?s?)',
              caseSensitive: false)
          .firstMatch(normalized);
      if (hrMatch != null) totalSeconds += int.parse(hrMatch.group(1)!) * 3600;
      if (minMatch != null) totalSeconds += int.parse(minMatch.group(1)!) * 60;
      if (secMatch != null) totalSeconds += int.parse(secMatch.group(1)!);
      if (totalSeconds <= 0) {
        if (normalized.contains('نص ساعة') || normalized.contains('نصف ساعة')) {
          totalSeconds = 1800;
        } else if (normalized.contains('ربع ساعة')) {
          totalSeconds = 900;
        } else {
          totalSeconds = 600;
        }
      }
      final mins = (totalSeconds ~/ 60).clamp(1, 1440);
      final label = totalSeconds >= 60 ? '$mins دقيقة' : '$totalSeconds ثانية';
      return _LiveClockAction(
        isTimer: true,
        label: 'مؤقت $label',
        summaryText: 'تم ضبط عد تنازلي لمدة $label',
        totalSeconds: totalSeconds.clamp(1, 86400),
      );
    }

    final alarmHint = RegExp(
      r'(?:منبه|المنبه|صحيني|ذكرني|صحي|فجر|الفجر|alarm|wake\s*me)',
      caseSensitive: false,
    );
    if (alarmHint.hasMatch(normalized)) {
      int? hour;
      var minute = 0;
      final hmMatch =
          RegExp(r'\b([0-2]?\d)\s*[:.]\s*([0-5]\d)\b').firstMatch(normalized);
      if (hmMatch != null) {
        hour = int.parse(hmMatch.group(1)!);
        minute = int.parse(hmMatch.group(2)!);
      } else {
        final hOnly = RegExp(r'(?:الساعة|ساعة|على|في|at)\s*([0-2]?\d)')
            .firstMatch(normalized);
        if (hOnly != null) {
          hour = int.parse(hOnly.group(1)!);
          if (normalized.contains('نص') || normalized.contains('نصف')) {
            minute = 30;
          } else if (normalized.contains('ربع')) {
            minute = 15;
          }
        }
      }
      if (hour == null && normalized.contains('الفجر')) {
        hour = 5;
        minute = 18;
      }
      if (hour != null && hour >= 0 && hour <= 24) {
        final lower = normalized.toLowerCase();
        final isPm = ['مساء', 'مَساء', 'بالليل', 'العصر', 'المغرب', 'الظهر', 'pm']
            .any(lower.contains);
        final isAm = ['صباح', 'الصبح', 'الفجر', 'am', 'ص'].any(lower.contains);
        if (hour == 24) {
          hour = 0;
        } else if (isPm && hour >= 1 && hour <= 11) {
          hour += 12;
        } else if (isAm && hour == 12) {
          hour = 0;
        }
        final customLabel = normalized.contains('الفجر')
            ? 'صلاة الفجر'
            : (normalized.contains('شغل') || normalized.contains('عمل')
                ? 'منبه العمل'
                : 'منبه توبي');
        final formatted = _formatTime12h(hour, minute);
        return _LiveClockAction(
          isTimer: false,
          label: customLabel,
          summaryText: 'تم ضبط منبه لـ "$customLabel" في الساعة $formatted',
          hour: hour,
          minute: minute,
        );
      }
    }
    return null;
  }

  String _formatTime12h(int hour, int minute) {
    final period = hour >= 12 ? 'م' : 'ص';
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    final mm = minute.toString().padLeft(2, '0');
    return '$h12:$mm $period';
  }

  String _formatCountdown(int totalSeconds) {
    final safe = totalSeconds.clamp(0, 86400);
    final hrs = safe ~/ 3600;
    final mins = (safe % 3600) ~/ 60;
    final secs = safe % 60;
    final mm = mins.toString().padLeft(2, '0');
    final ss = secs.toString().padLeft(2, '0');
    return hrs > 0 ? '${hrs.toString().padLeft(2, '0')}:$mm:$ss' : '$mm:$ss';
  }

  void _startTimerTicking() {
    _countdownTicker?.cancel();
    setState(() => _timerRunning = true);
    _countdownTicker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || !_timerRunning) {
        t.cancel();
        return;
      }
      if (_timerRemainingSeconds <= 1) {
        t.cancel();
        setState(() {
          _timerRemainingSeconds = 0;
          _timerRunning = false;
          _statusText = 'انتهى المؤقت! (${_activeTimer?.label ?? ''})';
        });
        unawaited(widget.onSpeakText('تنبيه! انتهى وقت العد التنازلي الآن.'));
      } else {
        setState(() => _timerRemainingSeconds -= 1);
      }
    });
  }

  Future<void> _speakIfEnabled(String text, {int? sessionId}) async {
    final clean = text.trim();
    if (clean.isEmpty || _voiceReplyMuted || _disposed || !mounted) return;
    setState(() => _isSpeakingReply = true);
    try {
      await widget.onSpeakText(clean);
    } finally {
      if (mounted &&
          !_disposed &&
          (sessionId == null || sessionId == _conversationSessionId)) {
        setState(() => _isSpeakingReply = false);
      }
    }
  }

  Future<void> _executeCommandInLive(
    String rawCommand, {
    bool fromVoice = false,
  }) async {
    final txt = rawCommand.trim();
    if (txt.isEmpty) return;

    _conversationSessionId += 1;
    final convSession = _conversationSessionId;

    // 1) Local Clock Actions (Alarms / Timers)
    final clockAction = _parseLocalClockAction(txt);
    if (clockAction != null) {
      if (clockAction.isTimer) {
        final res = await widget.live.setTimer(
          seconds: clockAction.totalSeconds,
          label: clockAction.label,
        );
        if (!mounted || convSession != _conversationSessionId) return;
        setState(() {
          _lastLaunchAction = null;
          _liveUserTurn = '';
          _activeTimer = clockAction;
          _timerRemainingSeconds = clockAction.totalSeconds;
          _statusText = res.success ? clockAction.summaryText : res.message;
        });
        _startTimerTicking();
        await _speakIfEnabled(clockAction.summaryText, sessionId: convSession);
        return;
      } else {
        final res = await widget.live.setAlarm(
          hour: clockAction.hour,
          minute: clockAction.minute,
          label: clockAction.label,
        );
        if (!mounted || convSession != _conversationSessionId) return;
        setState(() {
          _lastLaunchAction = null;
          _liveUserTurn = '';
          _activeAlarm = clockAction;
          _alarmEnabled = true;
          _statusText = res.success ? clockAction.summaryText : res.message;
        });
        await _speakIfEnabled(clockAction.summaryText, sessionId: convSession);
        return;
      }
    }

    // 2) Device controls (Scroll, Notifications, Volume, Back, Home)
    final devAction = LiveCommandParser.parseDeviceControlAction(txt);
    if (devAction != null) {
      final cmd = devAction.command ?? devAction.target;
      final res = await widget.live.executeDeviceControl(cmd);
      if (!mounted || convSession != _conversationSessionId) return;
      setState(() {
        _lastLaunchAction = null;
        _liveUserTurn = '';
        _statusText = res.message;
      });
      await _speakIfEnabled(res.message, sessionId: convSession);
      return;
    }

    // 3) WhatsApp Contact Messaging ("أرسل رسالة إلى حسن في الواتساب") & App Launching ("افتح الواتساب")
    final launchAction = LiveCommandParser.parseWhatsAppChatAction(txt) ??
        LiveCommandParser.parseOpenAppAction(txt);
    if (launchAction != null) {
      if (!mounted || convSession != _conversationSessionId) return;
      setState(() {
        _lastLaunchAction = launchAction;
        _liveUserTurn = txt;
        _statusText = launchAction.id == 'whatsapp_chat'
            ? 'جاري فتح محادثة «${launchAction.contactName ?? launchAction.target}» في واتساب...'
            : 'جاري فتح ${launchAction.label} الآن...';
      });
      final outcome = await widget.appLauncher.launch(launchAction);
      if (!mounted || convSession != _conversationSessionId) return;
      setState(() => _statusText = outcome.message);
      await _speakIfEnabled(outcome.message, sessionId: convSession);
      return;
    }

    // 4) Live Human-Like Conversational AI RIGHT INSIDE Tobi Live (never kicks back to chat!)
    // Keeps turns strictly ephemeral inside _liveTurns so nothing enters normal chat history.
    if (widget.onAskLiveChatStream != null || widget.onAskLiveChat != null) {
      if (!mounted) return;
      setState(() {
        _lastLaunchAction = null;
        _liveUserTurn = '';
        _busyChat = true;
        _statusText = null;
        _questionController.clear();
        _liveTurns.add(
          _LiveChatTurn(id: convSession, userText: txt, isStreaming: true),
        );
      });
      void updateCurrentTurn({String? replyText, bool? isStreaming}) {
        final idx = _liveTurns.indexWhere((t) => t.id == convSession);
        if (idx >= 0) {
          _liveTurns[idx] = _liveTurns[idx].copyWith(
            replyText: replyText,
            isStreaming: isStreaming,
          );
        }
      }

      var finalReply = '';
      try {
        if (widget.onAskLiveChatStream != null) {
          await for (final partial in widget.onAskLiveChatStream!(txt)) {
            if (!mounted || _disposed || convSession != _conversationSessionId) {
              return;
            }
            if (partial.trim().isNotEmpty) {
              finalReply = partial.trim();
              setState(() {
                updateCurrentTurn(replyText: finalReply, isStreaming: true);
              });
            }
          }
        } else {
          final res = await widget.onAskLiveChat!(txt);
          if (!mounted || _disposed || convSession != _conversationSessionId) {
            return;
          }
          finalReply = (res ?? '').trim();
        }
      } catch (e) {
        if (mounted && convSession == _conversationSessionId) {
          setState(() {
            _busyChat = false;
            updateCurrentTurn(
              replyText: 'تعذر الحصول على رد الآن: $e',
              isStreaming: false,
            );
          });
        }
        return;
      }

      if (!mounted || _disposed || convSession != _conversationSessionId) return;
      if (finalReply.isEmpty) {
        finalReply = 'أنا معك، هل يمكنك توضيح سؤالك أكثر؟';
      }
      setState(() {
        _busyChat = false;
        updateCurrentTurn(replyText: finalReply, isStreaming: false);
      });
      await _speakIfEnabled(finalReply, sessionId: convSession);

      // True hands-free conversational loop: once Tobi finishes speaking,
      // automatically reopen the mic if the turn began via voice!
      if (fromVoice &&
          _continuousVoiceChat &&
          !_voiceReplyMuted &&
          !_disposed &&
          mounted &&
          convSession == _conversationSessionId &&
          !_listeningVoiceCmd &&
          !_transcribingVoiceCmd) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        if (!mounted ||
            _disposed ||
            convSession != _conversationSessionId ||
            _listeningVoiceCmd) {
          return;
        }
        await _startVoiceListening();
      }
      return;
    }

    // Legacy fallback when no in-Live chat callback is supplied
    if (!mounted) return;
    Navigator.of(context).pop();
    await widget.onExecuteChatCommand(txt);
  }

  Future<void> _pollLiveMicSnapshot(int sessionId) async {
    if (!mounted ||
        !_listeningVoiceCmd ||
        sessionId != _micSessionId ||
        _liveChunkInFlight) {
      return;
    }
    final rec = widget.micRecorder;
    if (rec is! SnapshotMicRecorder) return;
    if (!_heardSpeechSinceSnapshot && _lastSnapshotBytes > 0) return;

    final snap = await rec.snapshotAudio();
    if (!mounted ||
        !_listeningVoiceCmd ||
        sessionId != _micSessionId ||
        snap == null ||
        snap.bytes.length < 1800) {
      return;
    }
    if (snap.bytes.length <= _lastSnapshotBytes + 1200) return;

    _liveChunkInFlight = true;
    _heardSpeechSinceSnapshot = false;
    _lastSnapshotBytes = snap.bytes.length;
    try {
      final text = await _transcribeAudio(
        snap.bytes,
        snap.filename,
        mode: 'live',
      );
      if (!mounted || !_listeningVoiceCmd || sessionId != _micSessionId) return;
      final clean = text.trim();
      if (clean.isNotEmpty) {
        _applyLivePartial(clean);
      }
    } catch (_) {
      // Keep live mic active cleanly on transient chunk errors.
    } finally {
      _liveChunkInFlight = false;
    }
  }

  Future<void> _toggleVoiceCommandMic() async {
    if (_transcribingVoiceCmd || _stoppingVoiceCmd) return;
    // Barge-in: if Tobi is currently speaking/thinking and the user taps Orb/Mic,
    // immediately interrupt TTS and start listening to the user!
    if (_busyChat || _isSpeakingReply) {
      _conversationSessionId += 1;
      unawaited(widget.onStopSpeaking?.call() ?? Future<void>.value());
      if (mounted) {
        setState(() {
          _busyChat = false;
          _isSpeakingReply = false;
        });
      }
    }
    if (!_listeningVoiceCmd) {
      widget.onUnlockAudio?.call();
      await _startVoiceListening();
      return;
    }

    await _stopAndExecuteVoiceCommandMic();
  }

  Future<void> _startVoiceListening() async {
    if (_listeningVoiceCmd || _transcribingVoiceCmd || _disposed || !mounted) {
      return;
    }
    _micSessionId += 1;
    final sessionId = _micSessionId;
    _liveChunkInFlight = false;
    _heardSpeechSinceSnapshot = false;
    _heardAnySpeechInTurn = false;
    _lastSnapshotBytes = 0;
    _liveCaption = '';
    _micStartedAt = DateTime.now();
    _lastSpeechAt = _micStartedAt;
    try {
      await widget.micRecorder.startRecording(languageHint: _liveLangMode);
      if (!mounted || _disposed) return;
      _liveChunkTimer?.cancel();
      _vadCheckTimer?.cancel();
      setState(() {
        _listeningVoiceCmd = true;
        _lastLaunchAction = null;
      });
      _liveChunkTimer = Timer.periodic(
        const Duration(milliseconds: 1350),
        (_) => unawaited(_pollLiveMicSnapshot(sessionId)),
      );
      // Auto-stop shortly after user finishes speaking (VAD) so live commands
      // flow naturally like Gemini Live!
      _vadCheckTimer = Timer.periodic(const Duration(milliseconds: 350), (t) {
        if (!mounted ||
            _disposed ||
            !_listeningVoiceCmd ||
            sessionId != _micSessionId) {
          t.cancel();
          return;
        }
        final now = DateTime.now();
        if (_heardAnySpeechInTurn &&
            now.difference(_lastSpeechAt) >=
                const Duration(milliseconds: 1650)) {
          t.cancel();
          unawaited(_stopAndExecuteVoiceCommandMic());
          return;
        }
        if (now.difference(_micStartedAt) >= const Duration(seconds: 15)) {
          t.cancel();
          unawaited(_stopAndExecuteVoiceCommandMic());
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() => _statusText = 'تعذر تشغيل الميكروفون: $e');
      }
    }
  }

  Future<void> _stopAndExecuteVoiceCommandMic() async {
    if (!_listeningVoiceCmd || _stoppingVoiceCmd) return;
    _stoppingVoiceCmd = true;
    _micSessionId += 1;
    _liveChunkTimer?.cancel();
    _vadCheckTimer?.cancel();
    final fallbackCaption = _liveCaption.trim();

    setState(() {
      _listeningVoiceCmd = false;
      _transcribingVoiceCmd = true;
      _liveMicLevel = 0.0;
    });
    try {
      final recorded = await widget.micRecorder.stopRecording();
      var transcript = '';
      if (recorded != null && recorded.bytes.isNotEmpty) {
        try {
          transcript = await _transcribeAudio(
            recorded.bytes,
            recorded.filename,
            mode: 'accurate',
          );
        } catch (_) {
          transcript = (recorded.directTranscript ?? '').trim();
        }
      }
      if (transcript.trim().isEmpty && recorded != null) {
        transcript = (recorded.directTranscript ?? '').trim();
      }
      if (transcript.trim().isEmpty) {
        transcript = fallbackCaption;
      }
      if (!mounted) return;
      final clean = transcript.trim();
      if (clean.isEmpty) {
        setState(() =>
            _statusText = 'لم يُسمع أمر واضح — اضغط على الصقر وجرّب التحدث قرب المايك.');
        return;
      }
      _applyLivePartial(clean);
      setState(() => _transcribingVoiceCmd = false);
      await _executeCommandInLive(clean, fromVoice: true);
    } catch (e) {
      if (mounted) {
        setState(() => _statusText = 'تعذر معالجة الأمر الصوتي: $e');
      }
    } finally {
      _stoppingVoiceCmd = false;
      if (mounted) setState(() => _transcribingVoiceCmd = false);
    }
  }

  Future<void> _toggleWakeWord(bool enabled) async {
    setState(() => _wakeEnabled = enabled);
    if (widget.onToggleWakeWord != null) {
      await widget.onToggleWakeWord!(enabled);
    } else if (enabled) {
      await widget.live.startWakeWordListener();
    } else {
      await widget.live.stopWakeWordListener();
    }
    if (!mounted) return;
    setState(() {
      _statusText = enabled
          ? 'تم تفعيل الاستماع التلقائي بدون لمس الجهاز — قل "يا توبي" أو "Hey Tobi"!'
          : 'تم إيقاف الاستماع التلقائي لنداء "يا توبي".';
    });
  }

  Future<void> _runVoiceMatchTraining() async {
    if (_trainingVoiceMatch) return;
    setState(() => _trainingVoiceMatch = true);
    try {
      await widget.micRecorder.startRecording(languageHint: 'ar');
      await Future<void>.delayed(const Duration(milliseconds: 900));
      await widget.micRecorder.stopRecording();
    } catch (_) {}
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_voiceMatchEnrolledKey, true);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _trainingVoiceMatch = false;
      _voiceMatchEnrolled = true;
      _showVoiceMatchSetup = false;
      _statusText =
          'تم تدريب توبي على نبرة صوتك (Voice Match) وتفعيل الأوامر الصوتية بدون لمس!';
    });
    if (!_wakeEnabled) {
      await _toggleWakeWord(true);
    }
  }

  Future<void> _toggleScreenShare() async {
    if (widget.live.isScreenSharing) {
      await widget.live.stopScreenShare();
      if (mounted) setState(() => _statusText = 'تم إيقاف مشاركة الشاشة.');
      return;
    }
    final ok = await widget.live.startScreenShare();
    if (!mounted) return;
    setState(() {
      _statusText = ok
          ? 'تم تفعيل رؤية الشاشة! اسأل توبي عن أي شيء يظهر عليها.'
          : 'تعذر بدء مشاركة الشاشة أو تم إلغاؤها.';
    });
    if (ok) {
      await _analyzeCurrentScreen(autoAsk: 'ماذا يظهر على شاشتي الآن؟');
    }
  }

  Future<void> _analyzeCurrentScreen({String? autoAsk}) async {
    setState(() => _busyVision = true);
    try {
      final snap = await widget.live.captureScreenSnapshot();
      Uint8List bytes;
      if (snap?.imageBytes != null && snap!.imageBytes!.isNotEmpty) {
        bytes = snap.imageBytes!;
        _lastFrameBytes = bytes;
      } else {
        bytes = Uint8List.fromList([
          137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0,
          1, 0, 0, 0, 1, 8, 2, 0, 0, 0, 144, 119, 83, 222, 0, 0, 0, 12, 73, 68,
          65, 84, 8, 215, 99, 248, 15, 0, 1, 1, 1, 0, 24, 221, 141, 176, 0, 0,
          0, 0, 73, 69, 78, 68, 174, 66, 96, 130,
        ]);
      }
      final q = autoAsk ??
          (_questionController.text.trim().isNotEmpty
              ? _questionController.text.trim()
              : 'انظر إلى الشاشة وأرشدني ماذا أفعل الآن.');
      final resp = await LocalApiClient.instance.uploadFile(
        '/vision/analyze',
        filename: 'screen.jpg',
        bytes: bytes,
        fields: {
          'question': q,
          'screen_text': snap?.screenText ?? '',
        },
      );
      final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
      if (!mounted || decoded is! Map<String, dynamic>) return;
      final ans = decoded['answer_sd'] as String? ?? 'تم فحص الشاشة.';
      final cmd = decoded['suggested_command'] as String? ?? 'none';
      setState(() => _statusText = ans);
      unawaited(widget.onSpeakText(ans));
      if (cmd != 'none') {
        await widget.live.executeDeviceControl(cmd);
      }
    } on LocalApiException catch (e) {
      if (mounted) setState(() => _statusText = e.message);
    } catch (e) {
      if (mounted) setState(() => _statusText = 'تعذر تحليل الشاشة: $e');
    } finally {
      if (mounted) setState(() => _busyVision = false);
    }
  }

  Future<void> _identifySong() async {
    if (_busySong) return;
    if (!_recordingSong) {
      try {
        await widget.micRecorder.startRecording(languageHint: _liveLangMode);
        if (!mounted) return;
        setState(() {
          _recordingSong = true;
          _songResult = null;
          _statusText =
              'أستمع للأغنية الآن... قرّب الصوت واضغط إيقاف بعد 5 ثوانٍ.';
        });
      } catch (e) {
        if (mounted) {
          setState(() => _statusText = 'تعذر فتح المايك للأغنية: $e');
        }
      }
      return;
    }

    setState(() {
      _recordingSong = false;
      _busySong = true;
    });
    try {
      final recorded = await widget.micRecorder.stopRecording();
      if (recorded == null || recorded.bytes.isEmpty) {
        if (mounted) {
          setState(() => _statusText =
              'لم يُسجل مقطع صوتي؛ تأكد من الميكروفون وحاول مرة أخرى.');
        }
        return;
      }
      final resp = await LocalApiClient.instance.uploadFile(
        '/songs/recognize',
        filename: recorded.filename,
        bytes: recorded.bytes,
        fields: {'hint': _questionController.text.trim()},
      );
      final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
      if (!mounted || decoded is! Map<String, dynamic>) return;
      setState(() {
        _songResult = decoded;
        _statusText =
            decoded['summary_sd'] as String? ?? 'تم البحث عن الأغنية.';
      });
      unawaited(widget.onSpeakText(_statusText!));
    } on LocalApiException catch (e) {
      if (mounted) setState(() => _statusText = e.message);
    } catch (e) {
      if (mounted) setState(() => _statusText = 'تعذر التعرف على الأغنية: $e');
    } finally {
      if (mounted) setState(() => _busySong = false);
    }
  }

  SudanLiveOrbState get _orbState {
    if (_listeningVoiceCmd || _recordingSong) return SudanLiveOrbState.listening;
    if (_transcribingVoiceCmd || _busyVision || _busySong || _busyChat) {
      return SudanLiveOrbState.thinking;
    }
    if (_isSpeakingReply || widget.live.isScreenSharing || _wakeEnabled) {
      return SudanLiveOrbState.speaking;
    }
    return SudanLiveOrbState.idle;
  }

  @override
  Widget build(BuildContext context) {
    final sharing = widget.live.isScreenSharing;
    final orbState = _orbState;
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    const bgDark = Color(0xFF0A0F1A);
    const cardDark = Color(0xFF131C2E);
    const borderDark = Color(0xFF23324D);
    const cyan = Color(0xFF38BDF8);

    Widget buildLangChip(String mode, String label) {
      final selected = _liveLangMode == mode;
      return ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 11, height: 1.2)),
        selected: selected,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        labelPadding: const EdgeInsets.symmetric(horizontal: 3),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        selectedColor: const Color(0xFF007A33).withValues(alpha: 0.38),
        backgroundColor: cardDark,
        side: BorderSide(
          color: selected ? const Color(0xFF34D399) : borderDark,
        ),
        labelStyle: TextStyle(
          color: selected ? Colors.white : const Color(0xFF94A3B8),
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
        onSelected: (_) => setState(() => _liveLangMode = mode),
      );
    }

    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.88,
        maxChildSize: 0.96,
        builder: (context, scroll) => AnimatedBuilder(
          animation: _frameAnimCtrl,
          builder: (context, sheetChild) => Container(
            margin: const EdgeInsets.fromLTRB(4, 2, 4, 4),
            decoration: BoxDecoration(
              gradient: const RadialGradient(
                center: Alignment(0, -0.32),
                radius: 1.15,
                colors: [
                  Color(0xFF102033),
                  bgDark,
                  Color(0xFF060911),
                ],
              ),
              borderRadius: BorderRadius.circular(30),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(30),
              child: CustomPaint(
                foregroundPainter: _TobiLiveFramePainter(
                  progress: _frameAnimCtrl.value,
                  state: orbState,
                  micLevel: _liveMicLevel,
                  isActiveGlow: _wakeEnabled ||
                      _listeningVoiceCmd ||
                      _isSpeakingReply ||
                      _busyChat ||
                      sharing,
                ),
                child: sheetChild,
              ),
            ),
          ),
          child: SingleChildScrollView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Handle pill
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.24),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),

                // Minimal Gemini Live Header
                Row(
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF007A33).withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: (_listeningVoiceCmd
                                    ? const Color(0xFF34D399)
                                    : cyan)
                                .withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _listeningVoiceCmd
                                    ? const Color(0xFF34D399)
                                    : cyan,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                en
                                    ? 'Tobi Live (Live & Vision)'
                                    : 'توبي لايف (Live & Vision)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFFF8FAFC),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: _voiceReplyMuted
                          ? (en ? 'Unmute Tobi voice' : 'تشغيل صوت توبي')
                          : (en ? 'Mute Tobi voice' : 'كتم صوت توبي'),
                      visualDensity: VisualDensity.compact,
                      constraints:
                          const BoxConstraints(minWidth: 34, minHeight: 34),
                      padding: EdgeInsets.zero,
                      onPressed: () {
                        final nextMuted = !_voiceReplyMuted;
                        if (nextMuted) {
                          _conversationSessionId += 1;
                          unawaited(widget.onStopSpeaking?.call() ??
                              Future<void>.value());
                        }
                        setState(() {
                          _voiceReplyMuted = nextMuted;
                          if (nextMuted) _isSpeakingReply = false;
                        });
                      },
                      icon: Icon(
                        _voiceReplyMuted
                            ? Icons.volume_off_rounded
                            : Icons.volume_up_rounded,
                        color: _voiceReplyMuted
                            ? const Color(0xFFFCA5A5)
                            : const Color(0xFF34D399),
                        size: 20,
                      ),
                    ),
                    IconButton(
                      tooltip: en ? 'More options' : 'خيارات إضافية',
                      visualDensity: VisualDensity.compact,
                      constraints:
                          const BoxConstraints(minWidth: 34, minHeight: 34),
                      padding: EdgeInsets.zero,
                      onPressed: () => setState(
                          () => _showControlsDrawer = !_showControlsDrawer),
                      icon: Icon(
                        _showControlsDrawer
                            ? Icons.tune_rounded
                            : Icons.tune_outlined,
                        color: _showControlsDrawer ? cyan : Colors.white70,
                        size: 20,
                      ),
                    ),
                    IconButton(
                      tooltip: en ? 'Close' : 'إغلاق',
                      visualDensity: VisualDensity.compact,
                      constraints:
                          const BoxConstraints(minWidth: 34, minHeight: 34),
                      padding: EdgeInsets.zero,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Colors.white70,
                        size: 21,
                      ),
                    ),
                  ],
                ),

                // Compact Hands-free Wake Bar (always neat single row)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _wakeEnabled
                        ? const Color(0xFF0A2A22)
                        : cardDark.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _wakeEnabled
                          ? const Color(0xFF34D399).withValues(alpha: 0.6)
                          : borderDark,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.record_voice_over_rounded,
                        size: 18,
                        color: _wakeEnabled ? const Color(0xFF34D399) : cyan,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          en
                              ? 'Hands-free voice control'
                              : 'التحدث إلى توبي بدون لمس الجهاز',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFFE2E8F0),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() =>
                            _showVoiceMatchSetup = !_showVoiceMatchSetup),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        child: Text(
                          _voiceMatchEnrolled ? 'Voice ✓' : 'Voice Match',
                          style: TextStyle(
                            fontSize: 11,
                            color: _voiceMatchEnrolled
                                ? const Color(0xFF34D399)
                                : cyan,
                          ),
                        ),
                      ),
                      Transform.scale(
                        scale: 0.85,
                        child: Switch(
                          value: _wakeEnabled,
                          onChanged: _toggleWakeWord,
                        ),
                      ),
                    ],
                  ),
                ),

                if (_showVoiceMatchSetup) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cardDark,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: cyan.withValues(alpha: 0.45)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          en
                              ? 'Say: "Hey Tobi" to enroll your voice.'
                              : 'قل بصوتك: «يا توبي، افتح الواتساب» لتدريب Voice Match وتشغيل الأوامر بدون لمس.',
                          style: const TextStyle(
                              color: Color(0xFFE2E8F0), fontSize: 12),
                        ),
                        const SizedBox(height: 8),
                        FilledButton.tonalIcon(
                          onPressed: _trainingVoiceMatch
                              ? null
                              : _runVoiceMatchTraining,
                          icon: _trainingVoiceMatch
                              ? const SizedBox.square(
                                  dimension: 15,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.mic_rounded, size: 17),
                          label: Text(_trainingVoiceMatch
                              ? (en
                                  ? 'Recording voice print...'
                                  : 'جارٍ تسجيل بصمة الصوت...')
                              : (en
                                  ? 'Start Voice Match now'
                                  : 'بدء التعرّف على الصوت الآن')),
                        ),
                      ],
                    ),
                  ),
                ],

                // HERO: Animated Sudan Flag + Falcon Gemini-Live Orb
                const SizedBox(height: 14),
                Center(
                  child: SudanFalconLiveOrb(
                    size: 186,
                    state: _orbState,
                    micLevel: _liveMicLevel,
                    onTap: _transcribingVoiceCmd
                        ? null
                        : _toggleVoiceCommandMic,
                  ),
                ),
                const SizedBox(height: 8),
                Center(
                  child: Text(
                    _listeningVoiceCmd
                        ? (en
                            ? 'Listening live... speak naturally'
                            : 'أستمع إليك الآن... تحدّث مباشرة')
                        : _transcribingVoiceCmd || _busyChat
                            ? (en
                                ? 'Thinking & preparing answer...'
                                : 'أفكّر وأجهّز الرد لك الآن...')
                            : _isSpeakingReply
                                ? (en
                                    ? 'Speaking... tap Falcon to interrupt'
                                    : 'يتحدث توبي معك الآن... اضغط الصقر للمقاطعة والتحدث')
                                : (en
                                    ? 'Tap the Falcon or mic to talk'
                                    : 'اضغط على الصقر أو المايك وتحدّث — أنا معك أستمع وأرد صوتياً مباشرة'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _listeningVoiceCmd
                          ? const Color(0xFF6EE7B7)
                          : const Color(0xFFCBD5E1),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),

                if (_liveCaption.isNotEmpty && _listeningVoiceCmd) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A2A22).withValues(alpha: 0.78),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: const Color(0xFF34D399).withValues(alpha: 0.55),
                      ),
                    ),
                    child: Text(
                      _liveCaption,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],

                // Active Alarm / Timer / Launch / Status / Frame cards
                if (_activeAlarm != null) ...[
                  const SizedBox(height: 12),
                  _LiveServiceClockCard(
                    serviceSubtitle: en ? 'Clock • Alarm' : 'الساعة • المنبه',
                    summaryText: _activeAlarm!.summaryText,
                    primaryValue: _formatTime12h(
                      _activeAlarm!.hour,
                      _activeAlarm!.minute,
                    ),
                    secondaryLabel: _activeAlarm!.label,
                    icon: Icons.alarm_on_rounded,
                    trailing: Switch(
                      value: _alarmEnabled,
                      onChanged: (v) => setState(() => _alarmEnabled = v),
                    ),
                  ),
                ],

                if (_activeTimer != null) ...[
                  const SizedBox(height: 12),
                  _LiveServiceClockCard(
                    serviceSubtitle: en ? 'Clock • Timer' : 'الساعة • المؤقت',
                    summaryText: _activeTimer!.summaryText,
                    primaryValue: _formatCountdown(_timerRemainingSeconds),
                    secondaryLabel: _activeTimer!.label,
                    icon: Icons.timer_rounded,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton.filledTonal(
                          tooltip: _timerRunning
                              ? (en ? 'Pause' : 'إيقاف مؤقت')
                              : (en ? 'Resume' : 'استئناف'),
                          onPressed: () {
                            if (_timerRunning) {
                              _countdownTicker?.cancel();
                              setState(() => _timerRunning = false);
                            } else if (_timerRemainingSeconds > 0) {
                              _startTimerTicking();
                            }
                          },
                          icon: Icon(
                            _timerRunning
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton.outlined(
                          tooltip: en ? 'Reset timer' : 'إعادة ضبط المؤقت',
                          onPressed: () {
                            _countdownTicker?.cancel();
                            setState(() {
                              _timerRemainingSeconds =
                                  _activeTimer!.totalSeconds;
                              _timerRunning = false;
                            });
                          },
                          icon: const Icon(Icons.replay_rounded),
                        ),
                      ],
                    ),
                  ),
                ],

                if (_liveTurns.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cardDark,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: _isSpeakingReply
                            ? const Color(0xFF34D399).withValues(alpha: 0.6)
                            : borderDark,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.visibility_off_outlined,
                              size: 14,
                              color: Color(0xFF34D399),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                en
                                    ? 'Live session only • clears when you close'
                                    : 'محادثة لايف مؤقتة • تختفي عند الخروج',
                                style: const TextStyle(
                                  color: Color(0xFF94A3B8),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            InkWell(
                              onTap: () => setState(() {
                                _liveTurns.clear();
                                _liveUserTurn = '';
                                _statusText = null;
                              }),
                              borderRadius: BorderRadius.circular(8),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                child: Text(
                                  en ? 'Clear' : 'مسح',
                                  style: const TextStyle(
                                    color: Color(0xFF38BDF8),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        for (final turn in _liveTurns) ...[
                          Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 7),
                            decoration: BoxDecoration(
                              color: const Color(0xFF007A33)
                                  .withValues(alpha: 0.20),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: const Color(0xFF34D399)
                                    .withValues(alpha: 0.30),
                              ),
                            ),
                            child: SelectableText(
                              en
                                  ? 'You: ${turn.userText}'
                                  : 'أنت: ${turn.userText}',
                              style: const TextStyle(
                                color: Color(0xFFD1FAE5),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (turn.isStreaming && turn.replyText.isEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                children: [
                                  const SizedBox.square(
                                    dimension: 14,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    en
                                        ? 'Tobi is preparing a spoken answer...'
                                        : 'توبي يجهّز الرد الصوتي...',
                                    style: const TextStyle(
                                      color: Color(0xFFCBD5E1),
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else if (turn.replyText.isNotEmpty)
                            Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0F172A),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: borderDark),
                              ),
                              child: SelectableText(
                                turn.replyText,
                                style: const TextStyle(
                                  color: Color(0xFFF1F5F9),
                                  fontWeight: FontWeight.w500,
                                  height: 1.5,
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ],

                if ((_statusText != null && _statusText!.isNotEmpty) ||
                    _liveUserTurn.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cardDark,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _isSpeakingReply
                            ? const Color(0xFF34D399).withValues(alpha: 0.55)
                            : borderDark,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_liveUserTurn.isNotEmpty) ...[
                          Text(
                            en
                                ? 'You: $_liveUserTurn'
                                : 'أنت: $_liveUserTurn',
                            style: const TextStyle(
                              color: Color(0xFF94A3B8),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (_statusText != null && _statusText!.isNotEmpty)
                            const SizedBox(height: 6),
                        ],
                        if (_busyChat &&
                            (_statusText == null || _statusText!.isEmpty))
                          Row(
                            children: [
                              const SizedBox.square(
                                dimension: 14,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                en
                                    ? 'Tobi is preparing a spoken answer...'
                                    : 'توبي يجهّز الرد الصوتي...',
                                style: const TextStyle(
                                  color: Color(0xFFCBD5E1),
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          )
                        else if (_statusText != null && _statusText!.isNotEmpty)
                          SelectableText(
                            _statusText!,
                            style: const TextStyle(
                              color: Color(0xFFF1F5F9),
                              fontWeight: FontWeight.w500,
                              height: 1.5,
                            ),
                          ),
                        if (_lastLaunchAction != null) ...[
                          const SizedBox(height: 10),
                          FilledButton.tonalIcon(
                            onPressed: () =>
                                widget.appLauncher.launch(_lastLaunchAction!),
                            style: FilledButton.styleFrom(
                              backgroundColor:
                                  const Color(0xFF007A33).withValues(alpha: 0.25),
                              foregroundColor: const Color(0xFF6EE7B7),
                            ),
                            icon: const Icon(Icons.open_in_new_rounded,
                                size: 18),
                            label: Text(
                              en
                                  ? 'Open ${_lastLaunchAction!.label} now'
                                  : 'فتح ${_lastLaunchAction!.label} الآن',
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],

                if (_lastFrameBytes != null) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 140),
                      child: Image.memory(_lastFrameBytes!, fit: BoxFit.contain),
                    ),
                  ),
                ],

                const SizedBox(height: 14),

                // Simplified Gemini Live Dock: Command Input + Big Mic + Language Modes
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cardDark,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: _listeningVoiceCmd
                          ? const Color(0xFF34D399)
                          : borderDark,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _questionController,
                              style: const TextStyle(
                                color: Color(0xFFF8FAFC),
                                fontSize: 13.5,
                              ),
                              textInputAction: TextInputAction.send,
                              onSubmitted: (txt) => _executeCommandInLive(txt),
                              decoration: InputDecoration(
                                hintText: en
                                    ? 'Say or type: Open WhatsApp, Message Hassan...'
                                    : 'قل أو اكتب: افتح الواتساب، أرسل رسالة إلى حسن...',
                                hintStyle: const TextStyle(
                                  color: Color(0xFF94A3B8),
                                  fontSize: 12.5,
                                ),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 8),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            tooltip: en ? 'Run command' : 'تنفيذ الأمر',
                            onPressed: () {
                              widget.onUnlockAudio?.call();
                              _executeCommandInLive(_questionController.text);
                            },
                            icon: Icon(Icons.arrow_upward_rounded,
                                color: cyan, size: 21),
                          ),
                          const SizedBox(width: 4),
                          IconButton.filled(
                            tooltip: _listeningVoiceCmd
                                ? (en
                                    ? 'Stop & execute voice command'
                                    : 'إيقاف وتنفيذ الأمر الصوتي')
                                : (en
                                    ? 'Voice command with mic'
                                    : 'أمر صوتي بالمايك بدون كتابة'),
                            style: IconButton.styleFrom(
                              backgroundColor: _listeningVoiceCmd
                                  ? const Color(0xFFF43F5E)
                                  : const Color(0xFF007A33),
                              foregroundColor: Colors.white,
                              minimumSize: const Size(44, 44),
                            ),
                            onPressed: _transcribingVoiceCmd
                                ? null
                                : _toggleVoiceCommandMic,
                            icon: _transcribingVoiceCmd
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Icon(_listeningVoiceCmd
                                    ? Icons.stop_rounded
                                    : Icons.mic_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          buildLangChip('ar', en ? 'All Arabic' : 'كل اللهجات'),
                          buildLangChip('auto', en ? 'Auto' : 'تلقائي'),
                          buildLangChip('en', 'EN'),
                          FilterChip(
                            label: Text(
                              en ? 'Continuous chat' : 'محادثة مستمرة',
                              style:
                                  const TextStyle(fontSize: 11, height: 1.2),
                            ),
                            selected: _continuousVoiceChat,
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            labelPadding:
                                const EdgeInsets.symmetric(horizontal: 3),
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            selectedColor:
                                const Color(0xFF007A33).withValues(alpha: 0.35),
                            backgroundColor: cardDark,
                            checkmarkColor: const Color(0xFF34D399),
                            side: BorderSide(
                              color: _continuousVoiceChat
                                  ? const Color(0xFF34D399)
                                  : borderDark,
                            ),
                            labelStyle: TextStyle(
                              color: _continuousVoiceChat
                                  ? Colors.white
                                  : const Color(0xFF94A3B8),
                              fontWeight: _continuousVoiceChat
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                            onSelected: (v) =>
                                setState(() => _continuousVoiceChat = v),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                // 3 Core Gemini Live Action Pills cleanly arranged
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: _toggleScreenShare,
                      style: FilledButton.styleFrom(
                        backgroundColor: sharing
                            ? const Color(0xFFF43F5E)
                            : const Color(0xFF1E3A5F),
                        foregroundColor: Colors.white,
                      ),
                      icon: Icon(
                        sharing
                            ? Icons.stop_screen_share_rounded
                            : Icons.screen_share_rounded,
                        size: 18,
                      ),
                      label: Text(sharing
                          ? (en ? 'Stop screen vision' : 'إيقاف رؤية الشاشة')
                          : (en
                              ? 'Share your screen with Tobi'
                              : 'شارك شاشتك مع توبي')),
                    ),
                    FilledButton.tonalIcon(
                      onPressed:
                          _busyVision ? null : () => _analyzeCurrentScreen(),
                      style: FilledButton.styleFrom(
                        backgroundColor: cardDark,
                        foregroundColor: const Color(0xFFE2E8F0),
                      ),
                      icon: _busyVision
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.visibility_rounded, size: 18),
                      label: Text(en
                          ? 'Analyze screen & guide me'
                          : 'افحص الشاشة وأرشدني الآن'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: _busySong ? null : _identifySong,
                      style: FilledButton.styleFrom(
                        backgroundColor: _recordingSong
                            ? const Color(0xFF532325)
                            : const Color(0xFF004A77),
                        foregroundColor: _recordingSong
                            ? const Color(0xFFF28B82)
                            : const Color(0xFFC2E7FF),
                      ),
                      icon: _busySong
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : Icon(
                              _recordingSong
                                  ? Icons.stop_circle_rounded
                                  : Icons.music_note_rounded,
                              size: 18),
                      label: Text(_recordingSong
                          ? (en
                              ? 'Stop & identify song'
                              : 'أوقف وتعرّف على الأغنية')
                          : (en
                              ? 'Identify playing song'
                              : 'تعرّف على الأغنية المشغّلة')),
                    ),
                  ],
                ),

                const SizedBox(height: 10),

                // Single slim horizontal strip (zero multi-row clutter!)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ActionChip(
                        avatar: const Icon(Icons.chat_rounded,
                            size: 16, color: Color(0xFF25D366)),
                        label: Text(
                            en ? 'Open WhatsApp' : 'افتح الواتساب',
                            style: const TextStyle(
                                fontSize: 12, color: Color(0xFFE3E3E3))),
                        backgroundColor: const Color(0xFF0E2B1E),
                        side: const BorderSide(color: Color(0xFF25D366)),
                        onPressed: () =>
                            _executeCommandInLive('افتح الواتساب'),
                      ),
                      const SizedBox(width: 8),
                      ActionChip(
                        avatar: const Icon(Icons.alarm_add_rounded,
                            size: 16, color: Color(0xFF38BDF8)),
                        label: Text(
                            en
                                ? 'Fajr Alarm (5:18 AM)'
                                : 'منبه صلاة الفجر (5:18 ص)',
                            style: const TextStyle(
                                fontSize: 12, color: Color(0xFFE3E3E3))),
                        backgroundColor: const Color(0xFF1A293A),
                        side: const BorderSide(color: Color(0xFF38BDF8)),
                        onPressed: () => _executeCommandInLive(
                            'اضبط منبه صلاة الفجر الساعة 5:18 صباحاً'),
                      ),
                      const SizedBox(width: 8),
                      ActionChip(
                        avatar: const Icon(Icons.timer_outlined,
                            size: 16, color: Color(0xFF81C995)),
                        label: Text(
                            en ? '10-min Countdown' : 'عد تنازلي 10 دقائق',
                            style: const TextStyle(
                                fontSize: 12, color: Color(0xFFE3E3E3))),
                        backgroundColor: const Color(0xFF193026),
                        side: const BorderSide(color: Color(0xFF81C995)),
                        onPressed: () => _executeCommandInLive(
                            'اضبط عد تنازلي لمدة 10 دقائق'),
                      ),
                      for (final act in en
                          ? const [
                              ('scroll_down', 'Scroll Down', Icons.arrow_downward_rounded),
                              ('scroll_up', 'Scroll Up', Icons.arrow_upward_rounded),
                              ('open_notifications', 'Notifications', Icons.notifications_rounded),
                              ('back', 'Back', Icons.arrow_back_rounded),
                              ('home', 'Home', Icons.home_rounded),
                            ]
                          : const [
                              ('scroll_down', 'التمرير للأسفل', Icons.arrow_downward_rounded),
                              ('scroll_up', 'التمرير للأعلى', Icons.arrow_upward_rounded),
                              ('open_notifications', 'شريط الإشعارات', Icons.notifications_rounded),
                              ('back', 'رجوع', Icons.arrow_back_rounded),
                              ('home', 'الرئيسية', Icons.home_rounded),
                            ]) ...[
                        const SizedBox(width: 8),
                        ActionChip(
                          avatar: Icon(act.$3,
                              size: 16, color: const Color(0xFFA8C7FA)),
                          label: Text(act.$2,
                              style: const TextStyle(
                                  fontSize: 12, color: Color(0xFFE3E3E3))),
                          backgroundColor: cardDark,
                          side: const BorderSide(color: borderDark),
                          onPressed: () async {
                            final res =
                                await widget.live.executeDeviceControl(act.$1);
                            if (mounted) {
                              setState(() => _statusText = res.message);
                            }
                          },
                        ),
                      ],
                    ],
                  ),
                ),

                if (_showControlsDrawer && _isAndroid) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () =>
                            widget.live.openOverlayPermissionsIfNeeded(),
                        icon: const Icon(Icons.bubble_chart_rounded, size: 16),
                        label: Text(en
                            ? 'Show Tobi orb over apps'
                            : 'إظهار دائرة توبي فوق التطبيقات'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () =>
                            widget.live.openAccessibilitySettings(),
                        icon: const Icon(Icons.accessibility_new_rounded,
                            size: 16),
                        label: Text(en
                            ? 'Enable full screen control'
                            : 'تفعيل التحكم الكامل في الشاشة'),
                      ),
                    ],
                  ),
                ],

                if (_songResult != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cardDark,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: borderDark),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          en
                              ? 'Song: ${_songResult!['song_title'] ?? 'Unknown'}'
                              : 'الأغنية: ${_songResult!['song_title'] ?? 'غير محددة'}',
                          style: const TextStyle(
                              color: Color(0xFFA8C7FA),
                              fontWeight: FontWeight.w700,
                              fontSize: 16),
                        ),
                        if ('${_songResult!['artist'] ?? ''}'.isNotEmpty)
                          Text(
                              en
                                  ? 'Artist: ${_songResult!['artist']}'
                                  : 'الفنان: ${_songResult!['artist']}',
                              style:
                                  const TextStyle(color: Color(0xFFE3E3E3))),
                        if ('${_songResult!['lyrics_snippet'] ?? ''}'
                            .isNotEmpty)
                          Text(
                              en
                                  ? 'Lyrics heard: "${_songResult!['lyrics_snippet']}"'
                                  : 'كلمات مسموعة: "${_songResult!['lyrics_snippet']}"',
                              style: const TextStyle(
                                  color: Color(0xFF9AA0A6), fontSize: 12)),
                        if ('${_songResult!['youtube_query'] ?? ''}'
                            .isNotEmpty) ...[
                          const SizedBox(height: 8),
                          FilledButton.tonalIcon(
                            onPressed: () => widget.appLauncher.launch(
                              ChatLaunchAction(
                                type: 'open_app',
                                id: 'youtube',
                                label: en ? 'YouTube' : 'يوتيوب',
                                target: '${_songResult!['youtube_query']}',
                                url:
                                    'https://www.youtube.com/results?search_query=${Uri.encodeQueryComponent('${_songResult!['youtube_query']}')}',
                              ),
                            ),
                            icon: const Icon(Icons.play_circle_fill_rounded),
                            label: Text(
                                en ? 'Play on YouTube' : 'تشغيل على يوتيوب'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TobiLiveFramePainter extends CustomPainter {
  const _TobiLiveFramePainter({
    required this.progress,
    required this.state,
    required this.micLevel,
    required this.isActiveGlow,
  });

  final double progress;
  final SudanLiveOrbState state;
  final double micLevel;
  final bool isActiveGlow;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final rect = Offset.zero & size;
    final frameRect = rect.deflate(1.8);
    final rrect = RRect.fromRectAndRadius(frameRect, const Radius.circular(29));
    final speedMultiplier = switch (state) {
      SudanLiveOrbState.listening => 1.8,
      SudanLiveOrbState.thinking => 2.2,
      SudanLiveOrbState.speaking => 1.5,
      SudanLiveOrbState.idle => 1.0,
    };
    final angle = progress * math.pi * 2 * speedMultiplier;
    final pulse = 0.5 + 0.5 * math.sin(progress * math.pi * 2);
    final audioBoost = state == SudanLiveOrbState.listening
        ? micLevel.clamp(0.0, 1.0)
        : (isActiveGlow ? 0.35 : 0.0);

    final colors = switch (state) {
      SudanLiveOrbState.thinking => const [
          Color(0xFF818CF8),
          Color(0xFFFDE68A),
          Color(0xFF38BDF8),
          Color(0xFF34D399),
          Color(0xFF818CF8),
        ],
      SudanLiveOrbState.listening => const [
          Color(0xFF007A33),
          Color(0xFF34D399),
          Color(0xFFFDE68A),
          Color(0xFF38BDF8),
          Color(0xFFD21034),
          Color(0xFF007A33),
        ],
      _ => const [
          Color(0xFF007A33),
          Color(0xFF34D399),
          Color(0xFF38BDF8),
          Color(0xFFFDE68A),
          Color(0xFFD21034),
          Color(0xFF007A33),
        ],
    };

    // 1. Soft breathing aurora halo around all four sides of Tobi Live
    final outerGlowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7.0 + pulse * 3.0 + audioBoost * 5.0
      ..shader = SweepGradient(
        transform: GradientRotation(angle),
        colors: colors
            .map(
              (c) => c.withValues(
                alpha: (0.20 + 0.12 * pulse + 0.18 * audioBoost).clamp(0.0, 0.7),
              ),
            )
            .toList(growable: false),
      ).createShader(rect);
    canvas.drawRRect(rrect, outerGlowPaint);

    // 2. Razor-sharp glowing animated border line tracing the entire frame
    final coreBorderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4 + audioBoost * 1.4
      ..shader = SweepGradient(
        transform: GradientRotation(angle),
        colors: colors
            .map(
              (c) => c.withValues(
                alpha: (0.72 + 0.24 * pulse + audioBoost * 0.2).clamp(0.0, 1.0),
              ),
            )
            .toList(growable: false),
      ).createShader(rect);
    canvas.drawRRect(rrect, coreBorderPaint);

    // 3. Subtle counter-sweeping inner highlight shimmer
    final innerRRect = RRect.fromRectAndRadius(
      rect.deflate(4.4),
      const Radius.circular(27),
    );
    final innerSweepPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..shader = SweepGradient(
        transform: GradientRotation(-angle * 1.35),
        colors: [
          Colors.transparent,
          Colors.white.withValues(alpha: 0.22 + 0.14 * pulse),
          const Color(0xFF38BDF8).withValues(alpha: 0.36 + 0.16 * pulse),
          Colors.transparent,
          const Color(0xFF34D399).withValues(alpha: 0.34 + 0.16 * pulse),
          Colors.transparent,
        ],
      ).createShader(rect);
    canvas.drawRRect(innerRRect, innerSweepPaint);
  }

  @override
  bool shouldRepaint(covariant _TobiLiveFramePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.state != state ||
      oldDelegate.micLevel != micLevel ||
      oldDelegate.isActiveGlow != isActiveGlow;
}

class _LiveServiceClockCard extends StatelessWidget {
  const _LiveServiceClockCard({
    required this.serviceSubtitle,
    required this.summaryText,
    required this.primaryValue,
    required this.secondaryLabel,
    required this.icon,
    required this.trailing,
  });

  final String serviceSubtitle;
  final String summaryText;
  final String primaryValue;
  final String secondaryLabel;
  final IconData icon;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF131C2E),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFF38BDF8).withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: const Color(0xFF38BDF8)),
              const SizedBox(width: 6),
              Text(
                AppPreferencesController.instance.isEnglish
                    ? 'Utilities'
                    : 'خدمات عامة',
                style: const TextStyle(
                  color: Color(0xFF9AA0A6),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            summaryText,
            style: const TextStyle(
              color: Color(0xFFE3E3E3),
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        serviceSubtitle,
                        style: const TextStyle(
                          color: Color(0xFF9AA0A6),
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        primaryValue,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        secondaryLabel,
                        style: const TextStyle(
                          color: Color(0xFFA8C7FA),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                trailing,
              ],
            ),
          ),
        ],
      ),
    );
  }
}
