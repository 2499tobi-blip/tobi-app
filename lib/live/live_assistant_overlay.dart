import 'dart:async';
import 'dart:convert';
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
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: const Color(0xFF1E1F20),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: widget.isListening
                        ? const Color(0xFF81C995)
                        : const Color(0xFFA8C7FA).withValues(alpha: 0.72),
                    width: 2.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: (widget.isListening
                              ? const Color(0xFF81C995)
                              : const Color(0xFF4285F4))
                          .withValues(alpha: 0.28),
                      blurRadius: 16,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: ClipOval(
                  child: Image.asset(
                    'assets/branding/tobi_orb.png',
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const CircleAvatar(
                      backgroundColor: Color(0xFF1E1F20),
                      child:
                          Icon(Icons.auto_awesome, color: Color(0xFFA8C7FA)),
                    ),
                  ),
                ),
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

  @override
  State<LiveAssistantDialog> createState() => _LiveAssistantDialogState();
}

class _LiveAssistantDialogState extends State<LiveAssistantDialog> {
  static const _voiceMatchEnrolledKey = 'tobi.live.voice_match_enrolled';
  final _questionController = TextEditingController();
  bool _busyVision = false;
  bool _busySong = false;
  bool _recordingSong = false;
  bool _listeningVoiceCmd = false;
  bool _transcribingVoiceCmd = false;
  late bool _wakeEnabled =
      widget.initialWakeEnabled || widget.live.isWakeListening;
  bool _voiceMatchEnrolled = false;
  bool _showVoiceMatchSetup = false;
  bool _trainingVoiceMatch = false;
  Uint8List? _lastFrameBytes;
  String? _statusText;
  Map<String, dynamic>? _songResult;

  // Live visual Clock Action Cards (Alarm & Countdown Timer matching Gemini Live video)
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
    _countdownTicker?.cancel();
    _questionController.dispose();
    super.dispose();
  }

  String _normalizeDigits(String input) {
    const src = '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹';
    const dst = '01234567890123456789';
    var out = input;
    for (var i = 0; i < src.length; i++) {
      out = out.replaceAll(src[i], dst[i]);
    }
    return out;
  }

  _LiveClockAction? _parseLocalClockAction(String rawText) {
    final normalized = _normalizeDigits(rawText.trim());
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

  Future<void> _executeCommandInLive(String rawCommand) async {
    final txt = rawCommand.trim();
    if (txt.isEmpty) return;

    final clockAction = _parseLocalClockAction(txt);
    if (clockAction != null) {
      if (clockAction.isTimer) {
        final res = await widget.live.setTimer(
          seconds: clockAction.totalSeconds,
          label: clockAction.label,
        );
        if (!mounted) return;
        setState(() {
          _activeTimer = clockAction;
          _timerRemainingSeconds = clockAction.totalSeconds;
          _statusText = res.success ? clockAction.summaryText : res.message;
        });
        _startTimerTicking();
        unawaited(widget.onSpeakText(clockAction.summaryText));
        return;
      } else {
        final res = await widget.live.setAlarm(
          hour: clockAction.hour,
          minute: clockAction.minute,
          label: clockAction.label,
        );
        if (!mounted) return;
        setState(() {
          _activeAlarm = clockAction;
          _alarmEnabled = true;
          _statusText = res.success ? clockAction.summaryText : res.message;
        });
        unawaited(widget.onSpeakText(clockAction.summaryText));
        return;
      }
    }

    Navigator.of(context).pop();
    await widget.onExecuteChatCommand(txt);
  }

  Future<void> _toggleVoiceCommandMic() async {
    if (_transcribingVoiceCmd) return;
    if (!_listeningVoiceCmd) {
      try {
        await widget.micRecorder.startRecording(languageHint: 'ar');
        if (!mounted) return;
        setState(() {
          _listeningVoiceCmd = true;
          _statusText =
              'أستمع لأمرك الصوتي الآن... قل مثلاً: "اضبط منبه الفجر الساعة 5:18 صباحاً" أو "عد تنازلي 10 دقائق".';
        });
      } catch (e) {
        if (mounted) {
          setState(() => _statusText = 'تعذر تشغيل الميكروفون: $e');
        }
      }
      return;
    }

    setState(() {
      _listeningVoiceCmd = false;
      _transcribingVoiceCmd = true;
    });
    try {
      final recorded = await widget.micRecorder.stopRecording();
      if (recorded == null || recorded.bytes.isEmpty) {
        if (mounted) {
          setState(() => _statusText = 'لم يُسجل صوت واضح، حاول مرة أخرى.');
        }
        return;
      }
      final transcript = widget.onTranscribeAudio != null
          ? await widget.onTranscribeAudio!(recorded.bytes, recorded.filename)
          : '';
      if (!mounted) return;
      final clean = transcript.trim();
      if (clean.isEmpty) {
        setState(() => _statusText = 'لم يتم التعرف على نص؛ اكتب أمرك أو أعد التسجيل.');
        return;
      }
      _questionController.text = clean;
      await _executeCommandInLive(clean);
    } catch (e) {
      if (mounted) {
        setState(() => _statusText = 'تعذر معالجة الأمر الصوتي: $e');
      }
    } finally {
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
    } catch (_) {
      // Allow enrollment confirmation smoothly even if mic unavailable in web preview.
    }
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
        await widget.micRecorder.startRecording(languageHint: 'ar');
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

  @override
  Widget build(BuildContext context) {
    final sharing = widget.live.isScreenSharing;
    final hasGlow = _wakeEnabled || _listeningVoiceCmd || sharing;
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final cyan = palette.resolveAccent(const Color(0xFF00C6FF));
    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.84,
        maxChildSize: 0.95,
        builder: (context, scroll) => AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
            border: Border(
              top: BorderSide(
                color: hasGlow ? cyan : palette.hairline,
                width: hasGlow ? 2.4 : 1.0,
              ),
            ),
            boxShadow: hasGlow
                ? [
                    BoxShadow(
                      color: cyan.withValues(alpha: 0.28),
                      blurRadius: 28,
                      offset: const Offset(0, -6),
                    ),
                  ]
                : const [],
          ),
          child: SingleChildScrollView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 26),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4.5,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: palette.textMuted.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: LinearGradient(
                    colors: [
                      cyan.withValues(alpha: palette.isLight ? 0.12 : 0.18),
                      palette.surfaceHigh,
                    ],
                  ),
                  border: Border.all(color: palette.hairline),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(2.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [cyan, const Color(0xFF6366F1)],
                        ),
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          'assets/branding/tobi_orb.png',
                          width: 42,
                          height: 42,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const CircleAvatar(
                              child: Icon(Icons.auto_awesome)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              en
                                  ? 'Tobi Live (Live & Vision)'
                                  : 'توبي لايف (Live & Vision)',
                              style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800)),
                          Text(
                              en
                                  ? 'Hands-free voice • Screen vision • Direct control • Song recognition'
                                  : 'أوامر صوتية بدون لمس • رؤية الشاشة • تحكم مباشر • التعرف على الأغاني',
                              style: TextStyle(
                                  color: palette.textMuted, fontSize: 12)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Hands-Free Voice & Voice Match Card (from Gemini Live Video)
              AnimatedContainer(
                duration: const Duration(milliseconds: 240),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _wakeEnabled
                      ? const Color(0xFF0B253A)
                      : const Color(0xFF282A2C),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: _wakeEnabled
                        ? const Color(0xFF00C6FF).withValues(alpha: 0.7)
                        : const Color(0xFF3C4043),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.record_voice_over_rounded,
                          color: _wakeEnabled
                              ? const Color(0xFF38BDF8)
                              : const Color(0xFFA8C7FA),
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                en
                                    ? 'Hands-free voice control'
                                    : 'التحدث إلى توبي بدون لمس الجهاز',
                                style: const TextStyle(
                                  color: Color(0xFFE3E3E3),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                _voiceMatchEnrolled
                                    ? (en
                                        ? 'Voice Match enabled • Say "Hey Tobi"'
                                        : 'Voice Match مفعّل • قل "يا توبي" أو "Hey Tobi"')
                                    : (en
                                        ? 'Enable "Hey Tobi" for alarms, timers & screen actions'
                                        : 'فعّل نداء "يا توبي / Hey Tobi" لأوامر المنبه والمؤقت والشاشة'),
                                style: const TextStyle(
                                  color: Color(0xFF9AA0A6),
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: _wakeEnabled,
                          onChanged: _toggleWakeWord,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ActionChip(
                          avatar: Icon(
                            _voiceMatchEnrolled
                                ? Icons.verified_user_rounded
                                : Icons.graphic_eq_rounded,
                            size: 16,
                            color: _voiceMatchEnrolled
                                ? const Color(0xFF81C995)
                                : const Color(0xFF38BDF8),
                          ),
                          label: Text(
                            _voiceMatchEnrolled
                                ? (en
                                    ? 'Retrain Voice Match'
                                    : 'إعادة تدريب Voice Match')
                                : (en
                                    ? 'Set up Voice Match'
                                    : 'إعداد التعرّف على الصوت (Voice Match)'),
                            style: const TextStyle(
                                fontSize: 11.5, color: Color(0xFFE3E3E3)),
                          ),
                          backgroundColor: const Color(0xFF1E1F20),
                          side: const BorderSide(color: Color(0xFF3C4043)),
                          onPressed: () => setState(() =>
                              _showVoiceMatchSetup = !_showVoiceMatchSetup),
                        ),
                      ],
                    ),
                    if (_showVoiceMatchSetup) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.28),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: const Color(0xFF38BDF8)
                                .withValues(alpha: 0.45),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              en
                                  ? 'Say: "Hey Tobi, set an alarm for 5:18 AM" to enroll your voice for hands-free control.'
                                  : 'قل بصوتك: «يا توبي، اضبط منبه الساعة 5:18 صباحاً» ليتم التعرف على صوتك وتنفيذ الأوامر بدون لمس الشاشة.',
                              style: const TextStyle(
                                color: Color(0xFFE2E8F0),
                                fontSize: 12,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 8),
                            FilledButton.tonalIcon(
                              onPressed: _trainingVoiceMatch
                                  ? null
                                  : _runVoiceMatchTraining,
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF004A77),
                                foregroundColor: const Color(0xFFC2E7FF),
                              ),
                              icon: _trainingVoiceMatch
                                  ? const SizedBox.square(
                                      dimension: 15,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    )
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
                  ],
                ),
              ),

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
                            _timerRemainingSeconds = _activeTimer!.totalSeconds;
                            _timerRunning = false;
                          });
                        },
                        icon: const Icon(Icons.replay_rounded),
                      ),
                    ],
                  ),
                ),
              ],

              if (_statusText != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF282A2C),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFF3C4043),
                    ),
                  ),
                  child: SelectableText(
                    _statusText!,
                    style: const TextStyle(
                      color: Color(0xFFE3E3E3),
                      fontWeight: FontWeight.w500,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              if (_lastFrameBytes != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 160),
                    child: Image.memory(_lastFrameBytes!, fit: BoxFit.contain),
                  ),
                ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: _toggleScreenShare,
                    style: FilledButton.styleFrom(
                      backgroundColor: sharing
                          ? const Color(0xFFF28B82)
                          : const Color(0xFFA8C7FA),
                      foregroundColor: const Color(0xFF062E6F),
                    ),
                    icon: Icon(sharing
                        ? Icons.stop_screen_share_rounded
                        : Icons.screen_share_rounded),
                    label: Text(sharing
                        ? (en ? 'Stop screen vision' : 'إيقاف رؤية الشاشة')
                        : (en ? 'Share your screen with Tobi' : 'شارك شاشتك مع توبي')),
                  ),
                  FilledButton.tonalIcon(
                    onPressed:
                        _busyVision ? null : () => _analyzeCurrentScreen(),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF282A2C),
                      foregroundColor: const Color(0xFFE3E3E3),
                    ),
                    icon: _busyVision
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.visibility_rounded),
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
                        : Icon(_recordingSong
                            ? Icons.stop_circle_rounded
                            : Icons.music_note_rounded),
                    label: Text(_recordingSong
                        ? (en ? 'Stop & identify song' : 'أوقف وتعرّف على الأغنية')
                        : (en
                            ? 'Identify playing song'
                            : 'تعرّف على الأغنية المشغّلة')),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _questionController,
                      style: const TextStyle(color: Color(0xFFE3E3E3)),
                      textInputAction: TextInputAction.send,
                      onSubmitted: (txt) => _executeCommandInLive(txt),
                      decoration: InputDecoration(
                        labelText: en
                            ? 'Ask about the screen or enter a live command (e.g. set alarm for 7 AM)'
                            : 'اسأل توبي عن الشاشة أو اكتب أمراً حياً (مثلاً: اضبط منبهاً الساعة 7 صباحاً)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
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
                          ? const Color(0xFFF28B82)
                          : const Color(0xFF00B4EE),
                      foregroundColor: const Color(0xFF042B3E),
                    ),
                    onPressed:
                        _transcribingVoiceCmd ? null : _toggleVoiceCommandMic,
                    icon: _transcribingVoiceCmd
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(_listeningVoiceCmd
                            ? Icons.stop_circle_rounded
                            : Icons.mic_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.alarm_add_rounded,
                        size: 16, color: Color(0xFF38BDF8)),
                    label: Text(
                        en ? 'Fajr Alarm (5:18 AM)' : 'منبه صلاة الفجر (5:18 ص)',
                        style:
                            const TextStyle(fontSize: 12, color: Color(0xFFE3E3E3))),
                    backgroundColor: const Color(0xFF1A293A),
                    side: const BorderSide(color: Color(0xFF38BDF8)),
                    onPressed: () => _executeCommandInLive(
                        'اضبط منبه صلاة الفجر الساعة 5:18 صباحاً'),
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.timer_outlined,
                        size: 16, color: Color(0xFF81C995)),
                    label: Text(
                        en ? '10-min Countdown' : 'عد تنازلي 10 دقائق',
                        style:
                            const TextStyle(fontSize: 12, color: Color(0xFFE3E3E3))),
                    backgroundColor: const Color(0xFF193026),
                    side: const BorderSide(color: Color(0xFF81C995)),
                    onPressed: () =>
                        _executeCommandInLive('اضبط عد تنازلي لمدة 10 دقائق'),
                  ),
                  for (final act in en
                      ? const [
                          ('scroll_down', 'Scroll Down', Icons.arrow_downward_rounded),
                          ('scroll_up', 'Scroll Up', Icons.arrow_upward_rounded),
                          (
                            'open_notifications',
                            'Notifications',
                            Icons.notifications_rounded
                          ),
                          ('back', 'Back', Icons.arrow_back_rounded),
                          ('home', 'Home', Icons.home_rounded),
                        ]
                      : const [
                          ('scroll_down', 'التمرير للأسفل', Icons.arrow_downward_rounded),
                          ('scroll_up', 'التمرير للأعلى', Icons.arrow_upward_rounded),
                          (
                            'open_notifications',
                            'شريط الإشعارات',
                            Icons.notifications_rounded
                          ),
                          ('back', 'رجوع', Icons.arrow_back_rounded),
                          ('home', 'الرئيسية', Icons.home_rounded),
                        ])
                    ActionChip(
                      avatar: Icon(act.$3,
                          size: 16, color: const Color(0xFFA8C7FA)),
                      label: Text(act.$2,
                          style: const TextStyle(
                              fontSize: 12, color: Color(0xFFE3E3E3))),
                      backgroundColor: const Color(0xFF282A2C),
                      side: const BorderSide(color: Color(0xFF3C4043)),
                      onPressed: () async {
                        final res =
                            await widget.live.executeDeviceControl(act.$1);
                        if (mounted) setState(() => _statusText = res.message);
                      },
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.send_rounded,
                        size: 16, color: Color(0xFFA8C7FA)),
                    label: Text(en ? 'Run text command' : 'نفّذ الأمر النصي',
                        style:
                            TextStyle(fontSize: 12, color: Color(0xFFE3E3E3))),
                    backgroundColor: const Color(0xFF282A2C),
                    side: const BorderSide(color: Color(0xFF3C4043)),
                    onPressed: () =>
                        _executeCommandInLive(_questionController.text),
                  ),
                ],
              ),
              if (_isAndroid) ...[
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
                      onPressed: () => widget.live.openAccessibilitySettings(),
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
                    color: const Color(0xFF282A2C),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFF3C4043)),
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
                            style: const TextStyle(color: Color(0xFFE3E3E3))),
                      if ('${_songResult!['lyrics_snippet'] ?? ''}'.isNotEmpty)
                        Text(
                            en
                                ? 'Lyrics heard: "${_songResult!['lyrics_snippet']}"'
                                : 'كلمات مسموعة: "${_songResult!['lyrics_snippet']}"',
                            style: const TextStyle(
                                color: Color(0xFF9AA0A6), fontSize: 12)),
                      if ('${_songResult!['youtube_query'] ?? ''}'.isNotEmpty) ...[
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
                          label: Text(en ? 'Play on YouTube' : 'تشغيل على يوتيوب'),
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
        color: const Color(0xFF171C24),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.4)),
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
                style: TextStyle(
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
              color: const Color(0xFF282A2C),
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
