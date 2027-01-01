import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth/auth_gateway.dart';
import 'chat/bookmarks_sheet.dart';
import 'chat/chart_diagram_card.dart';
import 'chat/chat_store.dart';
import 'chat/code_sandbox_sheet.dart';
import 'chat/explain_selection_sheet.dart';
import 'chat/folders_bar.dart';
import 'chat/live_canvas.dart';
import 'chat/prompt_library_sheet.dart';
import 'chat/share_chat_dialog.dart';
import 'chat/slash_commands.dart';
import 'diagnostics/error_reporter.dart';
import 'features/features_api.dart';
import 'features/super_tools_api.dart';
import 'file_tools.dart';
import 'games/achievements_and_sudoku.dart';
import 'games/offline_games.dart';
import 'live/live_assistant_overlay.dart';
import 'local_api.dart';
import 'memory/memory_sheet.dart';
import 'platform/app_launcher.dart';
import 'platform/display_rate.dart';
import 'platform/file_saver.dart';
import 'platform/live_capabilities.dart';
import 'profile/profile_sheet.dart';
import 'settings/app_preferences.dart';
import 'settings/liquid_glass_mode_card.dart';
import 'settings/settings_hub_screen.dart';
import 'splash/tobi_splash_screen.dart';
import 'theme/theme_studio.dart';
import 'tools/tools_hub_sheet.dart';
import 'tutor/tutor_screen.dart';
import 'ui/announcement_banner.dart';
import 'ui/command_palette.dart';
import 'ui/glass_chrome.dart';
import 'ui/motion.dart';
import 'ui/notification_center_sheet.dart';
import 'ui/shortcuts_dialog.dart';
import 'ui/system_status_dialog.dart';
import 'voice/live_voice_mode_sheet.dart';
import 'voice/mic_recorder.dart';
import 'voice/voice_catalog.dart';
import 'voice/voice_player.dart';
import 'voice/voice_service.dart';
import 'voice/voice_sheets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  TobiErrorReporter.install();
  await LocalApiClient.instance.initialize();
  await AppPreferencesController.instance.load();
  runApp(const TobiApp());
}

class TobiApp extends StatelessWidget {
  const TobiApp({
    super.key,
    this.home = const AccountGate(),
    this.showSplash = true,
  });

  final Widget home;
  final bool showSplash;

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    const geminiCanvas = GeminiPalette.canvas;
    const geminiSurface = GeminiPalette.surface;
    const geminiSurfaceHigh = GeminiPalette.surfaceHigh;
    const geminiText = GeminiPalette.textPrimary;
    const geminiBlue = GeminiPalette.blueAccent;
    const geminiBlueInk = GeminiPalette.blueInk;

    final darkTheme = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: 'NotoSansArabic',
      colorScheme: ColorScheme.fromSeed(
        seedColor: geminiBlue,
        brightness: Brightness.dark,
        surface: geminiSurface,
        surfaceContainerHighest: geminiSurfaceHigh,
        onSurface: geminiText,
        primary: geminiBlue,
        onPrimary: geminiBlueInk,
        secondary: GeminiPalette.activePillInk,
        secondaryContainer: GeminiPalette.activePill,
        onSecondaryContainer: GeminiPalette.activePillInk,
      ),
      scaffoldBackgroundColor: geminiCanvas,
      dividerTheme: const DividerThemeData(
        color: GeminiPalette.hairline,
        thickness: 0.75,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: geminiSurfaceHigh,
        contentTextStyle: const TextStyle(
          color: geminiText,
          fontFamily: 'NotoSansArabic',
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: GeminiPalette.hairline),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: geminiSurface,
        selectedColor: GeminiPalette.activePill,
        labelStyle: const TextStyle(color: geminiText, height: 1.3),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        side: const BorderSide(color: GeminiPalette.hairline),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: geminiSurfaceHigh,
        labelStyle: const TextStyle(color: GeminiPalette.textMuted),
        hintStyle: const TextStyle(color: GeminiPalette.textMuted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: GeminiPalette.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: GeminiPalette.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: geminiBlue, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: GeminiPalette.coralRed),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: GeminiPalette.coralRed, width: 1.5),
        ),
      ),
    );

    final lightPalette = TobiSurfaceColors.of(true);
    final lightTheme = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: 'NotoSansArabic',
      colorScheme: ColorScheme.fromSeed(
        seedColor: lightPalette.accentOnLight,
        brightness: Brightness.light,
        surface: lightPalette.surface,
        surfaceContainerHighest: lightPalette.surfaceHigh,
        onSurface: lightPalette.textPrimary,
        primary: lightPalette.accentOnLight,
        onPrimary: Colors.white,
      ),
      scaffoldBackgroundColor: lightPalette.canvas,
      dividerTheme: DividerThemeData(
        color: lightPalette.hairline,
        thickness: 0.75,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: lightPalette.textPrimary,
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontFamily: 'NotoSansArabic',
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: lightPalette.chipFill,
        selectedColor: lightPalette.accentOnLight.withValues(alpha: 0.16),
        labelStyle: TextStyle(color: lightPalette.textPrimary, height: 1.3),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        side: BorderSide(color: lightPalette.hairline),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: lightPalette.surfaceHigh,
        labelStyle: TextStyle(color: lightPalette.textMuted),
        hintStyle: TextStyle(color: lightPalette.textMuted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: lightPalette.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: lightPalette.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: lightPalette.accentOnLight, width: 1.5),
        ),
      ),
    );

    return AnimatedBuilder(
      animation: prefs,
      builder: (context, _) {
        final activeFont = prefs.activeFontFamily;
        final fallbackFonts = prefs.activeFontFallback;
        final appliedDark = darkTheme.copyWith(
          textTheme: darkTheme.textTheme.apply(
            fontFamily: activeFont,
            fontFamilyFallback: fallbackFonts,
          ),
          primaryTextTheme: darkTheme.primaryTextTheme.apply(
            fontFamily: activeFont,
            fontFamilyFallback: fallbackFonts,
          ),
          chipTheme: darkTheme.chipTheme.copyWith(
            labelStyle: TextStyle(
              color: geminiText,
              fontFamily: activeFont,
              fontFamilyFallback: fallbackFonts,
              height: 1.3,
            ),
          ),
          snackBarTheme: darkTheme.snackBarTheme.copyWith(
            contentTextStyle: TextStyle(
              color: geminiText,
              fontFamily: activeFont,
              fontFamilyFallback: fallbackFonts,
            ),
          ),
        );
        final appliedLight = lightTheme.copyWith(
          textTheme: lightTheme.textTheme.apply(
            fontFamily: activeFont,
            fontFamilyFallback: fallbackFonts,
          ),
          primaryTextTheme: lightTheme.primaryTextTheme.apply(
            fontFamily: activeFont,
            fontFamilyFallback: fallbackFonts,
          ),
          chipTheme: lightTheme.chipTheme.copyWith(
            labelStyle: TextStyle(
              color: lightPalette.textPrimary,
              fontFamily: activeFont,
              fontFamilyFallback: fallbackFonts,
              height: 1.3,
            ),
          ),
          snackBarTheme: lightTheme.snackBarTheme.copyWith(
            contentTextStyle: TextStyle(
              color: Colors.white,
              fontFamily: activeFont,
              fontFamilyFallback: fallbackFonts,
            ),
          ),
        );
        return MaterialApp(
          title: prefs.isEnglish ? 'Tobi • AI' : 'توبي • Tobi',
          debugShowCheckedModeBanner: false,
          locale: prefs.locale,
          themeMode: prefs.themeMode,
          themeAnimationDuration: const Duration(milliseconds: 420),
          themeAnimationCurve: Curves.easeInOutCubic,
          scrollBehavior: const FluidScrollBehavior(),
          theme: appliedLight,
          darkTheme: appliedDark,
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(
                textScaler: TextScaler.linear(prefs.fontScale),
              ),
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: showSplash ? TobiSplashScreen(child: home) : home,
        );
      },
    );
  }
}

class AccountGate extends StatefulWidget {
  const AccountGate({super.key});

  @override
  State<AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends State<AccountGate> {
  bool _enteredAsGuest = false;

  static String? _extractInitialRoomToken(Uri uri) {
    for (final key in const ['room', 'share']) {
      final token = SharedChatInfo.extractToken(uri.queryParameters[key] ?? '');
      if (token != null) return token;
    }
    if (uri.fragment.isNotEmpty) {
      final token = SharedChatInfo.extractToken(uri.fragment);
      if (token != null) return token;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    if (_extractInitialRoomToken(Uri.base) != null) {
      _enteredAsGuest = true;
      unawaited(
        LocalApiClient.instance.ensureAccessToken().catchError((_) => ''),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: LocalApiClient.instance,
      builder: (context, _) {
        final user = LocalApiClient.instance.currentUser;
        final token = LocalApiClient.instance.token;
        final isRegistered = user != null && !user.isAnonymous;
        final hasSavedSession =
            user != null && token != null && token.isNotEmpty;
        final showHome = isRegistered || hasSavedSession || _enteredAsGuest;

        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 420),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) {
            final isHome =
                child.key?.toString().contains('home_') == true;
            final beginOffset =
                isHome ? const Offset(0, 0.14) : const Offset(0, -0.08);
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: beginOffset,
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            );
          },
          child: showHome
              ? TobiHomeScreen(
                  key: ValueKey(
                    isRegistered ? 'home_${user.uid}' : 'home_active_session',
                  ),
                  user: user,
                  onSwitchAccountRequested: () {
                    setState(() => _enteredAsGuest = false);
                  },
                )
              : TobiAuthGatewayScreen(
                  key: const ValueKey('auth_gateway'),
                  onContinueAsGuest: () {
                    unawaited(
                      LocalApiClient.instance
                          .ensureAccessToken()
                          .catchError((_) => ''),
                    );
                    setState(() => _enteredAsGuest = true);
                  },
                  onAuthenticated: () => setState(() {}),
                ),
        );
      },
    );
  }
}

class TobiHomeScreen extends StatefulWidget {
  const TobiHomeScreen({
    super.key,
    this.user,
    this.showCharacter = true,
    this.chatService = const LocalChatService(),
    this.voiceService = const LocalVoiceService(),
    this.voicePlayer,
    this.micRecorder,
    this.transcriptionService,
    this.appLauncher,
    this.liveCapabilities,
    this.onPickDirectMedia,
    this.onSwitchAccountRequested,
  });

  final LocalUser? user;
  final bool showCharacter;
  final ChatService chatService;
  final VoiceService voiceService;
  final VoicePlayer? voicePlayer;
  final MicRecorder? micRecorder;
  final TranscriptionService? transcriptionService;
  final AppLauncher? appLauncher;
  final LiveCapabilities? liveCapabilities;
  final Future<PlatformFile?> Function(bool isVideo)? onPickDirectMedia;
  final VoidCallback? onSwitchAccountRequested;

  @override
  State<TobiHomeScreen> createState() => _TobiHomeScreenState();
}

class _TobiHomeScreenState extends State<TobiHomeScreen> {
  final _messageController = TextEditingController();
  final _chatSearchController = TextEditingController();
  final _scrollController = ScrollController();
  final PageController _pageController = PageController();
  final _voiceStore = VoicePreferencesStore();
  final _themeStore = ThemePreferencesStore();
  final List<_ChatMessage> _messages = [];
  final Map<String, Uint8List> _thinkingCueCache = {};
  late final VoicePlayer _voicePlayer;
  late final bool _ownsVoicePlayer;
  late final MicRecorder _micRecorder;
  late final bool _ownsMicRecorder;
  late final AppLauncher _appLauncher;
  late final LiveCapabilities _live;
  late final bool _ownsLive;

  TobiThemeConfig _themeConfig = const TobiThemeConfig();
  bool _offlineDetected = false;
  bool _sidebarExpanded = false;
  String _activeNavId = 'chat';
  int _pageIndex = 0;
  StreamSubscription<String>? _wakeSubscription;

  String _selectedVoiceId = defaultVoiceOption.id;
  bool _autoSpeak = false;
  double _playbackRate = 1.0;

  bool _savingMessage = false;
  bool _isRecording = false;
  bool _transcribingMic = false;
  bool _micAutoSend = false;
  String _micLanguageMode = 'ar'; // 'ar' | 'auto' | 'en'
  int _recordingSeconds = 0;
  Timer? _recordingTimer;
  Timer? _liveChunkTimer;
  bool _liveChunkInFlight = false;
  bool _liveUpdatingBadge = false;
  bool _micHeardSpeechSinceSnapshot = false;
  int _lastLiveSnapshotByteCount = 0;
  int _micSessionId = 0;
  String _lastLiveTranscript = '';
  String _micBaseText = '';
  final ValueNotifier<double> _micLevelNotifier = ValueNotifier<double>(0.0);
  StreamSubscription<double>? _micLevelSubscription;
  StreamSubscription<String>? _liveTranscriptSubscription;
  String? _attachedFileName;
  String? _attachedFileFormat;
  String? _attachedFileContent;
  Uint8List? _attachedFileBytes;
  bool _attachEditMode = false;
  Uint8List? _lastWorkingImageBytes;
  String? _lastWorkingImageName;
  bool _readingAttachment = false;
  final Map<String, _ChatEditedArtifact> _artifactsByReplyText = {};
  final Map<String, ChatLaunchAction> _actionsByReplyText = {};
  final Map<String, List<_ChatMessage>> _localMediaTurnMessages = {};
  int _thinkingSessionId = 0;
  bool _playingThinkingCue = false;
  String? _pendingQuestion;
  String? _streamingReplyText;
  String? _selectedChatId;
  String _chatSearchQuery = '';
  int _chatsRefreshTick = 0;
  bool _exportingChatPdf = false;
  int? _synthesizingMessageKey;
  int? _playingMessageKey;
  String? _previewingVoiceId;
  bool _shownFallbackHint = false;
  bool _deepMode = false;
  bool _incognitoMode = false;
  bool _showJumpToBottom = false;
  bool _enhancingPrompt = false;
  String _activeFolderId = 'all';
  String _activeFolderHint = '';
  List<SlashCommandOption> _slashSuggestions = const [];
  String? _deepThinkingNote;
  SharedChatInfo? _activeSharedRoom;
  Timer? _sharedRoomPollTimer;
  bool _sharedRoomAskAi = true;
  String _sharedDisplayName = '';
  String? _watchedChatId;
  int _watchedChatTick = -1;
  Stream<List<StoredChatMessage>>? _watchedChatStream;
  final Map<String, List<_ChatMessage>> _cachedStoredMessagesByChatId = {};

  bool get _isGuest => widget.user == null || widget.user!.isAnonymous;

  bool get _canUsePersistentChatStore =>
      widget.chatService is LocalChatService || !_isGuest;

  LocalChatStore? get _chatStore =>
      _canUsePersistentChatStore ? LocalChatStore() : null;

  Stream<List<StoredChatMessage>> _streamForChat(String chatId) {
    if (_watchedChatStream == null ||
        _watchedChatId != chatId ||
        _watchedChatTick != _chatsRefreshTick) {
      _watchedChatId = chatId;
      _watchedChatTick = _chatsRefreshTick;
      _watchedChatStream = _chatStore!.watchMessages(chatId);
    }
    return _watchedChatStream!;
  }

  Color get _accentColor => _themeConfig.accent;

  TobiSurfaceColors get _sp =>
      TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode);

  /// Picks reading direction from the content so English replies are never
  /// mangled by a forced RTL layout (and Arabic stays natural).
  TextDirection _dirFor(String text) =>
      RegExp(r'[\u0600-\u06FF]').hasMatch(text)
          ? TextDirection.rtl
          : TextDirection.ltr;

  VoiceOption get _selectedVoice => findVoiceById(_selectedVoiceId);

  TranscriptionService get _transcriptionService {
    if (widget.transcriptionService != null) {
      return widget.transcriptionService!;
    }
    final voiceSvc = widget.voiceService;
    if (voiceSvc is TranscriptionService) {
      return voiceSvc as TranscriptionService;
    }
    return const LocalVoiceService();
  }

  @override
  void initState() {
    super.initState();
    _ownsVoicePlayer = widget.voicePlayer == null;
    _voicePlayer = widget.voicePlayer ?? createPlatformVoicePlayer();
    _ownsMicRecorder = widget.micRecorder == null;
    _micRecorder = widget.micRecorder ?? createPlatformMicRecorder();
    _micLevelSubscription = _micRecorder.levelStream.listen((level) {
      _micLevelNotifier.value = level;
      if (_isRecording && level >= 0.055) {
        _micHeardSpeechSinceSnapshot = true;
      }
    });
    _liveTranscriptSubscription = _micRecorder.liveTranscriptStream.listen((live) {
      if (!_isRecording || !mounted) return;
      final cleanLive = live.trim();
      if (cleanLive.isEmpty) return;
      _applyLiveTranscriptToComposer(cleanLive);
    });
    _appLauncher = widget.appLauncher ?? createPlatformAppLauncher();
    _ownsLive = widget.liveCapabilities == null;
    _live = widget.liveCapabilities ?? createPlatformLiveCapabilities();
    _wakeSubscription = _live.wakeCommandStream.listen(_handleWakeOrAlarmEvent);
    _messageController.addListener(_onMessageChanged);
    _scrollController.addListener(_onScrollChanged);
    _loadPreferences();
    unawaited(_checkInitialRoomFromUri());
  }

  void _onScrollChanged() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final far = pos.maxScrollExtent - pos.pixels > 260;
    if (far == _showJumpToBottom) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && far != _showJumpToBottom) {
        setState(() => _showJumpToBottom = far);
      }
    });
  }

  KeyEventResult _handleComposerKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.enter &&
        key != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    if (HardwareKeyboard.instance.isShiftPressed) return KeyEventResult.ignored;
    final composing = _messageController.value.composing;
    if (composing.isValid && !composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    if (_savingMessage) return KeyEventResult.handled;
    if (_slashSuggestions.isNotEmpty) {
      _applySlashCommand(_slashSuggestions.first);
      return KeyEventResult.handled;
    }
    final hasContent = _messageController.text.trim().isNotEmpty ||
        _attachedFileBytes != null ||
        _attachedFileContent != null;
    if (!hasContent) return KeyEventResult.ignored;
    _sendMessage();
    return KeyEventResult.handled;
  }

  void _onMessageChanged() {
    final next = filterSlashCommands(_messageController.text);
    final changed = next.length != _slashSuggestions.length ||
        (next.isNotEmpty &&
            _slashSuggestions.isNotEmpty &&
            next.first.commandEn != _slashSuggestions.first.commandEn);
    if (changed && mounted) {
      setState(() => _slashSuggestions = next);
    }
  }

  void _applySlashCommand(SlashCommandOption cmd) {
    final en = AppPreferencesController.instance.isEnglish;
    final prompt = cmd.prompt(en);
    _messageController.value = TextEditingValue(
      text: prompt,
      selection: TextSelection.collapsed(offset: prompt.length),
    );
    if (mounted) setState(() => _slashSuggestions = const []);
  }

  Future<void> _openCommandPalette() async {
    final prefs = AppPreferencesController.instance;
    await showTobiCommandPalette(
      context,
      actions: [
        CommandPaletteAction(
          id: 'new_chat',
          titleAr: 'محادثة جديدة',
          titleEn: 'New Chat',
          icon: Icons.add_comment_rounded,
          shortcut: 'N',
          onRun: _startNewChat,
        ),
        CommandPaletteAction(
          id: 'chat',
          titleAr: 'الانتقال إلى المحادثة',
          titleEn: 'Go to Chat',
          icon: Icons.chat_bubble_rounded,
          onRun: () => _switchTab(0, navId: 'chat'),
        ),
        CommandPaletteAction(
          id: 'studio',
          titleAr: 'استوديو الوسائط والملفات',
          titleEn: 'Media & Files Studio',
          icon: Icons.auto_fix_high_rounded,
          onRun: () => _switchTab(1, navId: 'studio'),
        ),
        CommandPaletteAction(
          id: 'tutor',
          titleAr: 'الأستاذ الخصوصي و RAG',
          titleEn: 'Private Tutor & RAG',
          icon: Icons.school_rounded,
          onRun: () => _switchTab(2, navId: 'tutor'),
        ),
        CommandPaletteAction(
          id: 'games',
          titleAr: 'الألعاب الأوفلاين (10 ألعاب)',
          titleEn: 'Offline Games Arcade',
          icon: Icons.sports_esports_rounded,
          onRun: () => _switchTab(3, navId: 'games'),
        ),
        CommandPaletteAction(
          id: 'team',
          titleAr: 'غرفة المشروع المشتركة',
          titleEn: 'Shared Team Room',
          icon: Icons.groups_rounded,
          onRun: () => _switchTab(4, navId: 'team'),
        ),
        CommandPaletteAction(
          id: 'settings',
          titleAr: 'الإعدادات والخطوط',
          titleEn: 'Settings & Fonts',
          icon: Icons.tune_rounded,
          onRun: () => _switchTab(5, navId: 'settings'),
        ),
        CommandPaletteAction(
          id: 'memory',
          titleAr: 'ذاكرة توبي الذكية',
          titleEn: 'Smart Memory',
          icon: Icons.psychology_rounded,
          onRun: () => showSmartMemorySheet(context),
        ),
        CommandPaletteAction(
          id: 'super_tools',
          titleAr: 'منصة الأدوات المتقدمة (15 أداة)',
          titleEn: 'Super Tools Suite (15 Tools)',
          icon: Icons.widgets_rounded,
          shortcut: 'Ctrl+Shift+T',
          onRun: _openSuperToolsHub,
        ),
        CommandPaletteAction(
          id: 'prompts',
          titleAr: 'مكتبة القوالب والبرومبتات',
          titleEn: 'Prompt Library',
          icon: Icons.auto_stories_rounded,
          shortcut: 'Ctrl+Shift+P',
          onRun: _openPromptLibrary,
        ),
        CommandPaletteAction(
          id: 'bookmarks',
          titleAr: 'الإجابات المثبتة والمحفوظات',
          titleEn: 'Saved Bookmarks',
          icon: Icons.bookmarks_rounded,
          onRun: () => showBookmarksSheet(context),
        ),
        CommandPaletteAction(
          id: 'incognito',
          titleAr: _incognitoMode ? 'إيقاف الوضع الخاص (Incognito)' : 'تشغيل المحادثة الخاصة (Incognito)',
          titleEn: _incognitoMode ? 'Exit Incognito Chat' : 'Start Incognito Chat',
          icon: Icons.visibility_off_rounded,
          onRun: () => _toggleIncognitoMode(!_incognitoMode),
        ),
        CommandPaletteAction(
          id: 'notifications',
          titleAr: 'مركز الإشعارات والتذكيرات',
          titleEn: 'Notification Center',
          icon: Icons.notifications_active_rounded,
          onRun: () => showNotificationCenterSheet(context),
        ),
        CommandPaletteAction(
          id: 'badges',
          titleAr: 'الشارات والإنجازات',
          titleEn: 'Badges & Achievements',
          icon: Icons.emoji_events_rounded,
          onRun: () => showAchievementsSheet(context),
        ),
        CommandPaletteAction(
          id: 'shortcuts',
          titleAr: 'اختصارات لوحة المفاتيح',
          titleEn: 'Keyboard Shortcuts',
          icon: Icons.keyboard_rounded,
          onRun: () => showShortcutsDialog(context),
        ),
        CommandPaletteAction(
          id: 'status',
          titleAr: 'حالة النظام المباشرة',
          titleEn: 'System Status',
          icon: Icons.monitor_heart_rounded,
          onRun: () => showSystemStatusDialog(context),
        ),
        CommandPaletteAction(
          id: 'voice_mode',
          titleAr: 'وضع المحادثة الصوتية المباشرة',
          titleEn: 'Live Voice Mode',
          icon: Icons.graphic_eq_rounded,
          onRun: _openLiveVoiceMode,
        ),
        CommandPaletteAction(
          id: 'voices',
          titleAr: 'استوديو الأصوات',
          titleEn: 'Voice Studio',
          icon: Icons.record_voice_over_rounded,
          onRun: _openVoiceSettings,
        ),
        CommandPaletteAction(
          id: 'theme',
          titleAr: 'استوديو السمات والألوان',
          titleEn: 'Theme Studio',
          icon: Icons.palette_rounded,
          onRun: _openThemeStudio,
        ),
        CommandPaletteAction(
          id: 'deep_mode',
          titleAr: _deepMode ? 'التبديل إلى الوضع السريع' : 'تفعيل التفكير العميق',
          titleEn: _deepMode ? 'Switch to Fast Mode' : 'Enable Deep Thinking Mode',
          icon: Icons.psychology_alt_rounded,
          onRun: () => setState(() => _deepMode = !_deepMode),
        ),
        CommandPaletteAction(
          id: 'theme_mode',
          titleAr: prefs.isLightMode ? 'تفعيل الوضع الداكن' : 'تفعيل الوضع الفاتح',
          titleEn: prefs.isLightMode ? 'Switch to Dark Mode' : 'Switch to Light Mode',
          icon: prefs.isLightMode ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
          onRun: () => prefs.setLightMode(!prefs.isLightMode),
        ),
        CommandPaletteAction(
          id: 'lang',
          titleAr: prefs.isEnglish ? 'التبديل إلى العربية' : 'التبديل إلى الإنجليزية',
          titleEn: prefs.isEnglish ? 'Switch to Arabic' : 'Switch to English',
          icon: Icons.translate_rounded,
          onRun: () => prefs.setLanguageCode(prefs.isEnglish ? 'ar' : 'en'),
        ),
      ],
    );
  }

  Future<void> _openLiveVoiceMode() async {
    await _stopSpeaking();
    if (!mounted) return;
    final en = AppPreferencesController.instance.isEnglish;
    await showLiveVoiceModeSheet(
      context,
      onListenOnce: () async {
        StreamSubscription<double>? levelSub;
        try {
          await _micRecorder.startRecording(languageHint: _micLanguageMode);
          final startedAt = DateTime.now();
          var heardSpeech = false;
          var lastSpeechAt = startedAt;
          levelSub = _micRecorder.levelStream.listen((level) {
            if (level >= 0.075) {
              heardSpeech = true;
              lastSpeechAt = DateTime.now();
            }
          });
          while (_micRecorder.isRecording) {
            await Future<void>.delayed(const Duration(milliseconds: 200));
            if (!_micRecorder.isRecording) break;
            final now = DateTime.now();
            if (heardSpeech &&
                now.difference(lastSpeechAt) >=
                    const Duration(milliseconds: 1600)) {
              break;
            }
            if (!heardSpeech &&
                now.difference(startedAt) >= const Duration(seconds: 7)) {
              break;
            }
            if (now.difference(startedAt) >= const Duration(seconds: 12)) {
              break;
            }
          }
          final recorded = await _micRecorder.stopRecording();
          if (recorded == null) return null;
          if (recorded.bytes.isNotEmpty) {
            try {
              final t = (await _transcriptionService.transcribe(
                audioBytes: recorded.bytes,
                filename: recorded.filename,
                language: _micLanguageMode,
              ))
                  .trim();
              if (t.isNotEmpty) return t;
            } catch (_) {}
          }
          final direct = (recorded.directTranscript ?? '').trim();
          return direct.isEmpty ? null : direct;
        } catch (_) {
          return null;
        } finally {
          await levelSub?.cancel();
        }
      },
      onAskTobi: (userText) async {
        final service = widget.chatService;
        final isGuest = _isGuest;
        final history = isGuest
            ? _messages
                .map((m) => ChatHistoryMessage(
                      role: m.isUser ? 'user' : 'assistant',
                      text: m.text,
                    ))
                .toList(growable: false)
            : const <ChatHistoryMessage>[];
        final reply = service is LocalChatService
            ? await service.sendPersonaMessage(
                chatId: isGuest ? null : _selectedChatId,
                text: userText,
                persist: !isGuest,
                translationLanguage: en ? 'English' : 'Arabic',
                history: history,
                mode: _deepMode ? 'deep' : 'fast',
              )
            : await service.sendMessage(
                chatId: isGuest ? null : _selectedChatId,
                text: userText,
                persist: !isGuest,
                translationLanguage: en ? 'English' : 'Arabic',
                history: history,
              );
        if (mounted) {
          setState(() {
            _selectedChatId = reply.chatId ?? _selectedChatId;
            if (isGuest) {
              _messages
                ..add(_ChatMessage(text: userText, isUser: true))
                ..add(_ChatMessage(text: reply.translation, isUser: false));
            } else {
              _chatsRefreshTick += 1;
            }
          });
        }
        return reply.translation;
      },
      onSpeakReply: (replyText) => _speakMessage(replyText.hashCode, replyText),
      onStopAudio: () {
        unawaited(_stopSpeaking());
        unawaited(_micRecorder.cancelRecording());
      },
    );
  }

  void _openSuperToolsHub() {
    final en = AppPreferencesController.instance.isEnglish;
    showSuperToolsHubSheet(
      context,
      onUsePromptInChat: (prompt) {
        _messageController.value = TextEditingValue(
          text: prompt,
          selection: TextSelection.collapsed(offset: prompt.length),
        );
        _switchTab(0, navId: 'chat');
      },
      onRewriteTone: (tone, text) async {
        try {
          final service = widget.chatService;
          final inst = en
              ? 'Rewrite the following text in a $tone tone:\n\n$text'
              : 'أعد صياغة النص التالي بنبرة ($tone) واضحة ومرتبة:\n\n$text';
          final reply = service is LocalChatService
              ? await service.sendPersonaMessage(
                  text: inst,
                  persist: false,
                  translationLanguage: en ? 'English' : 'Arabic',
                )
              : await service.sendMessage(
                  text: inst,
                  persist: false,
                  translationLanguage: en ? 'English' : 'Arabic',
                );
          return reply.translation;
        } catch (_) {
          return null;
        }
      },
    );
  }

  void _openPromptLibrary() {
    showPromptLibrarySheet(
      context,
      onUsePrompt: (prompt) {
        _messageController.value = TextEditingValue(
          text: prompt,
          selection: TextSelection.collapsed(offset: prompt.length),
        );
        _switchTab(0, navId: 'chat');
      },
    );
  }

  void _toggleIncognitoMode(bool enabled) {
    setState(() {
      _incognitoMode = enabled;
      if (enabled) {
        _selectedChatId = null;
        _messages.clear();
      }
    });
    _showMessage(
      AppPreferencesController.instance.isEnglish
          ? (enabled ? 'Incognito Chat enabled — messages won’t be saved.' : 'Incognito Chat turned off.')
          : (enabled ? 'تم تفعيل الوضع الخاص — لن تُحفظ هذه المحادثة.' : 'تم إيقاف الوضع الخاص.'),
    );
  }

  Future<void> _enhanceComposerPrompt() async {
    final raw = _messageController.text.trim();
    if (raw.isEmpty || _enhancingPrompt) return;
    setState(() => _enhancingPrompt = true);
    try {
      final enhanced = await SuperToolsApi.instance.enhancePrompt(
        prompt: raw,
        isEnglish: AppPreferencesController.instance.isEnglish,
      );
      if (enhanced != null && enhanced.isNotEmpty && mounted) {
        _messageController.value = TextEditingValue(
          text: enhanced,
          selection: TextSelection.collapsed(offset: enhanced.length),
        );
      }
    } finally {
      if (mounted) setState(() => _enhancingPrompt = false);
    }
  }

  Future<void> _openLiveCanvas(String title, String content) async {
    final en = AppPreferencesController.instance.isEnglish;
    await showLiveCanvasSheet(
      context,
      title: title,
      initialContent: content,
      onRefineWithAi: (instruction, currentText) async {
        try {
          final service = widget.chatService;
          final prompt = '$instruction\n\n$currentText';
          final reply = service is LocalChatService
              ? await service.sendPersonaMessage(
                  text: prompt,
                  persist: false,
                  translationLanguage: en ? 'English' : 'Arabic',
                  mode: _deepMode ? 'deep' : 'fast',
                )
              : await service.sendMessage(
                  text: prompt,
                  persist: false,
                  translationLanguage: en ? 'English' : 'Arabic',
                );
          return reply.translation;
        } catch (e) {
          if (mounted) _showMessage('$e');
          return null;
        }
      },
      onExportPdf: (canvasTitle, canvasContent) => _exportTextAsPdf(
        title: canvasTitle,
        filename: 'tobi_canvas',
        sections: [
          {
            'heading': canvasTitle,
            'expression': '',
            'body': canvasContent,
          },
        ],
      ),
    );
  }

  Future<void> _handleWakeOrAlarmEvent(String event) async {
    if (!mounted) return;
    if (event.startsWith('__ALARM_RING__:')) {
      final label = event.substring('__ALARM_RING__:'.length);
      _showMessage('⏰ $label');
      unawaited(_speakMessage(label.hashCode, 'تنبيه! حان موعد المنبه الآن.'));
      return;
    }
    final cmd = event.trim();
    if (cmd.length > 2) {
      _messageController.text = cmd;
      await _sendMessage();
    } else if (!_isRecording) {
      await _toggleMicRecording();
    }
  }

  Future<void> _loadPreferences() async {
    unawaited(DisplayRateController.instance.init());
    try {
      final voicePrefs = await _voiceStore.load();
      final themeCfg = await _themeStore.load();
      if (!mounted) return;
      setState(() {
        _selectedVoiceId = voicePrefs.voiceId;
        _autoSpeak = voicePrefs.autoSpeak;
        _playbackRate = voicePrefs.playbackRate;
        _themeConfig = themeCfg;
      });
      if (themeCfg.wakeWordEnabled) {
        unawaited(_live.startWakeWordListener());
      }
    } catch (_) {
      // Ignore storage errors in isolated widget tests without platform channels.
    }
  }

  @override
  void didUpdateWidget(covariant TobiHomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user?.uid != widget.user?.uid) {
      _selectedChatId = null;
      _messages.clear();
    }
  }

  @override
  void dispose() {
    _recordingTimer?.cancel();
    _liveChunkTimer?.cancel();
    _sharedRoomPollTimer?.cancel();
    DisplayRateController.instance.cancelPendingTimers();
    unawaited(_micLevelSubscription?.cancel());
    unawaited(_liveTranscriptSubscription?.cancel());
    unawaited(_wakeSubscription?.cancel());
    _micLevelNotifier.dispose();
    _messageController.removeListener(_onMessageChanged);
    _scrollController.removeListener(_onScrollChanged);
    _messageController.dispose();
    _chatSearchController.dispose();
    _scrollController.dispose();
    _pageController.dispose();
    if (_ownsVoicePlayer) {
      _voicePlayer.dispose();
    }
    if (_ownsMicRecorder) {
      _micRecorder.dispose();
    }
    if (_ownsLive) {
      _live.dispose();
    }
    super.dispose();
  }

  void _switchTab(int index, {String? navId}) {
    final target = index.clamp(0, 5);
    DisplayRateController.instance.notifyInteraction();
    final resolvedId = navId ??
        switch (target) {
          0 => 'chat',
          1 => 'studio',
          2 => 'tutor',
          3 => 'games',
          4 => 'team',
          _ => 'settings',
        };
    setState(() {
      _pageIndex = target;
      _activeNavId = resolvedId;
    });
    if (_pageController.hasClients) {
      unawaited(
        _pageController.animateToPage(
          target,
          duration: const Duration(milliseconds: 340),
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  String get _currentSenderLabel {
    final custom = _sharedDisplayName.trim();
    if (custom.isNotEmpty) return custom;
    final pref = widget.user?.preferredName.trim() ?? '';
    if (pref.isNotEmpty && pref != 'حساب ضيف') return pref;
    return AppPreferencesController.instance.isEnglish ? 'Me' : 'أحمد';
  }

  Color _senderBadgeColor(String name) {
    const palette = [
      Color(0xFF2563EB),
      Color(0xFF059669),
      Color(0xFF7C3AED),
      Color(0xFFD97706),
      Color(0xFFDB2777),
      Color(0xFF0891B2),
    ];
    var h = 0;
    for (final code in name.runes) {
      h = (h * 31 + code) & 0x7FFFFFFF;
    }
    return palette[h % palette.length];
  }

  Future<void> _checkInitialRoomFromUri() async {
    final token = _AccountGateState._extractInitialRoomToken(Uri.base);
    if (token == null) return;
    final room = await FeaturesApi.instance.fetchSharedRoom(token);
    if (!mounted || room == null) return;
    _activateSharedRoom(room);
  }

  void _activateSharedRoom(SharedChatInfo room) {
    _sharedRoomPollTimer?.cancel();
    setState(() {
      _activeSharedRoom = room;
      _sharedRoomAskAi = true;
    });
    _sharedRoomPollTimer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => unawaited(_pollActiveSharedRoom()),
    );
    _switchTab(0, navId: 'chat');
    _scrollToBottom();
  }

  void _leaveSharedRoom() {
    _sharedRoomPollTimer?.cancel();
    _sharedRoomPollTimer = null;
    if (!mounted) return;
    setState(() {
      _activeSharedRoom = null;
      _sharedRoomAskAi = true;
    });
  }

  Future<void> _pollActiveSharedRoom() async {
    final current = _activeSharedRoom;
    if (current == null || _savingMessage || !mounted) return;
    final fresh = await FeaturesApi.instance.fetchSharedRoom(
      current.token,
      poll: true,
    );
    if (!mounted || fresh == null || _activeSharedRoom?.token != current.token) {
      return;
    }
    final changed = fresh.messages.length != current.messages.length ||
        fresh.updatedAt != current.updatedAt ||
        fresh.allowContinue != current.allowContinue ||
        fresh.title != current.title;
    if (!changed) return;
    final hadMore = fresh.messages.length > current.messages.length;
    setState(() => _activeSharedRoom = fresh);
    if (hadMore) _scrollToBottom();
  }

  Future<void> _joinSharedRoomByPrompt() async {
    final room = await showJoinSharedRoomDialog(context);
    if (!mounted || room == null) return;
    _activateSharedRoom(room);
    _showMessage(
      AppPreferencesController.instance.isEnglish
          ? 'Joined shared room: ${room.title}'
          : 'تم الانضمام للغرفة المشتركة: ${room.title}',
    );
  }

  Future<void> _editSharedNameDialog() async {
    final en = AppPreferencesController.instance.isEnglish;
    final ctrl = TextEditingController(text: _sharedDisplayName);
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: en ? TextDirection.ltr : TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: _sp.surface,
          title: Text(en ? 'Your Name in Room' : 'اسمك في الغرفة المشتركة'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            maxLength: 40,
            decoration: InputDecoration(
              hintText: en ? 'e.g. Ahmed, Sara...' : 'مثال: أحمد، سارة، محمد...',
            ),
            onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(en ? 'Cancel' : 'إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
              child: Text(en ? 'Save' : 'حفظ'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (res == null || !mounted) return;
    setState(() => _sharedDisplayName = res);
  }

  void _startNewChat() {
    _sharedRoomPollTimer?.cancel();
    _sharedRoomPollTimer = null;
    setState(() {
      _activeSharedRoom = null;
      _selectedChatId = null;
      _messages.clear();
    });
    _switchTab(0, navId: 'chat');
    Navigator.of(context).maybePop();
  }

  void _openChat(String chatId) {
    _sharedRoomPollTimer?.cancel();
    _sharedRoomPollTimer = null;
    setState(() {
      _activeSharedRoom = null;
      _selectedChatId = chatId;
      _messages.clear();
      _incognitoMode = false;
      _chatsRefreshTick += 1;
    });
    _switchTab(0, navId: 'chat');
    Navigator.of(context).maybePop();
  }

  Future<void> _handleAccountAction(String action) async {
    await LocalApiClient.instance.signOut();
    widget.onSwitchAccountRequested?.call();
  }

  void _openInAppAuth(AuthEntryMode mode) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SignInScreen(initialMode: mode),
      ),
    );
  }

  Future<void> _openProfileSheet() async {
    final activeUser = widget.user ?? LocalApiClient.instance.currentUser;
    if (activeUser == null || activeUser.isAnonymous) {
      _openInAppAuth(AuthEntryMode.choose);
      return;
    }
    await showTobiProfileSheet(
      context,
      user: activeUser,
      onSwitchAccount: () => _openInAppAuth(AuthEntryMode.signIn),
      onSignIn: () => _openInAppAuth(AuthEntryMode.signIn),
      onCreateAccount: () => _openInAppAuth(AuthEntryMode.createAccount),
      onSignOut: () => _handleAccountAction('signout'),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _openVoiceSettings() async {
    await showVoiceSettingsSheet(
      context: context,
      selectedVoiceId: _selectedVoiceId,
      autoSpeak: _autoSpeak,
      playbackRate: _playbackRate,
      previewingVoiceId: _previewingVoiceId,
      onSelectVoice: (voiceId) async {
        setState(() => _selectedVoiceId = voiceId);
        try {
          await _voiceStore.saveVoiceId(voiceId);
        } catch (_) {}
      },
      onToggleAutoSpeak: (enabled) async {
        setState(() => _autoSpeak = enabled);
        try {
          await _voiceStore.saveAutoSpeak(enabled);
        } catch (_) {}
      },
      onChangeRate: (rate) async {
        setState(() => _playbackRate = rate);
        try {
          await _voiceStore.savePlaybackRate(rate);
        } catch (_) {}
      },
      onPreviewVoice: _previewVoice,
    );
  }

  Future<void> _previewVoice(VoiceOption voice) async {
    await _stopSpeaking();
    setState(() => _previewingVoiceId = voice.id);
    final sample = voice.language == 'ar'
        ? 'مرحباً بك! أنا ${voice.name}، مستعد لقراءة الردود بالعربية الفصحى بوضوح.'
        : 'Hello! I am ${voice.englishName}, ready to read your AI replies.';
    try {
      await _playWithFallback(text: sample, voice: voice);
    } finally {
      if (mounted) setState(() => _previewingVoiceId = null);
    }
  }

  Future<void> _playThinkingCueIfEnabled(
    VoiceOption voice,
    int sessionId,
  ) async {
    if (!_autoSpeak) return;
    final service = widget.voiceService;
    if (service is! ThinkingVoiceService) return;
    try {
      var bytes = _thinkingCueCache[voice.id];
      if (bytes == null) {
        bytes = await service.synthesizeThinkingCue(voiceId: voice.id);
        _thinkingCueCache[voice.id] = bytes;
      }
      if (!mounted || sessionId != _thinkingSessionId || !_savingMessage) {
        return;
      }
      _playingThinkingCue = true;
      await _voicePlayer.playWavBytes(bytes, playbackRate: _playbackRate);
    } catch (_) {
      // Thinking audio cue is best-effort and never blocks chat replies.
    } finally {
      _playingThinkingCue = false;
    }
  }

  Future<void> _stopSpeaking() async {
    _thinkingSessionId += 1;
    _playingThinkingCue = false;
    await _voicePlayer.stop();
    if (mounted) {
      setState(() {
        _synthesizingMessageKey = null;
        _playingMessageKey = null;
      });
    }
  }

  Future<void> _toggleSpeakMessage(int messageKey, String text) async {
    if (_playingMessageKey == messageKey ||
        _synthesizingMessageKey == messageKey) {
      await _stopSpeaking();
      return;
    }
    await _speakMessage(messageKey, text);
  }

  Future<void> _speakMessage(int messageKey, String text) async {
    await _stopSpeaking();
    if (!mounted) return;
    setState(() => _synthesizingMessageKey = messageKey);
    try {
      await _playWithFallback(
        text: text,
        voice: _selectedVoice,
        messageKey: messageKey,
      );
    } finally {
      if (mounted &&
          (_synthesizingMessageKey == messageKey ||
              _playingMessageKey == messageKey)) {
        setState(() {
          _synthesizingMessageKey = null;
          _playingMessageKey = null;
        });
      }
    }
  }

  Future<void> _playWithFallback({
    required String text,
    required VoiceOption voice,
    int? messageKey,
  }) async {
    try {
      final audioBytes = await widget.voiceService.synthesize(
        text: text,
        voiceId: voice.id,
      );
      if (!mounted) return;
      if (messageKey != null) {
        setState(() {
          _synthesizingMessageKey = null;
          _playingMessageKey = messageKey;
        });
      }
      await _voicePlayer.playWavBytes(
        audioBytes,
        playbackRate: _playbackRate,
      );
    } on LocalApiException catch (error) {
      if (!mounted) return;
      if (messageKey != null) {
        setState(() {
          _synthesizingMessageKey = null;
          _playingMessageKey = messageKey;
        });
      }
      await _tryFallbackSpeech(text: text, voice: voice, reason: error.message);
    } catch (_) {
      if (!mounted) return;
      if (messageKey != null) {
        setState(() {
          _synthesizingMessageKey = null;
          _playingMessageKey = messageKey;
        });
      }
      await _tryFallbackSpeech(text: text, voice: voice);
    }
  }

  Future<void> _tryFallbackSpeech({
    required String text,
    required VoiceOption voice,
    String? reason,
  }) async {
    try {
      if (!_shownFallbackHint && mounted) {
        _shownFallbackHint = true;
        final note = (reason != null && reason.contains('Orpheus'))
            ? 'تم استخدام صوت الجهاز؛ فعّل نموذج Orpheus في Groq Console للحصول على الأصوات السحابية.'
            : 'تم استخدام صوت الجهاز لقراءة الرد.';
        _showMessage(note);
      }
      await _voicePlayer.speakFallback(
        text: text,
        voice: voice,
        playbackRate: _playbackRate,
      );
    } catch (_) {
      if (mounted) {
        _showMessage(AppPreferencesController.instance.isEnglish
            ? 'Could not play audio on this device.'
            : 'تعذر تشغيل الصوت على هذا الجهاز.');
      }
    }
  }

  void _applyLiveTranscriptToComposer(String cleanLive) {
    _lastLiveTranscript = cleanLive;
    final combined =
        _micBaseText.isEmpty ? cleanLive : '$_micBaseText $cleanLive';
    _messageController.value = TextEditingValue(
      text: combined,
      selection: TextSelection.collapsed(offset: combined.length),
    );
  }

  void _setMicLanguageMode(String mode) {
    if (_micLanguageMode == mode) return;
    setState(() => _micLanguageMode = mode);
    if (_isRecording) {
      _lastLiveSnapshotByteCount = 0;
      _micHeardSpeechSinceSnapshot = true;
    }
  }

  Future<void> _pollLiveVoiceSnapshot(int sessionId) async {
    if (!mounted ||
        !_isRecording ||
        sessionId != _micSessionId ||
        _liveChunkInFlight) {
      return;
    }
    final recorder = _micRecorder;
    if (recorder is! SnapshotMicRecorder) return;
    if (!_micHeardSpeechSinceSnapshot && _lastLiveSnapshotByteCount > 0) {
      return;
    }
    final snap = await recorder.snapshotAudio();
    if (!mounted ||
        !_isRecording ||
        sessionId != _micSessionId ||
        snap == null ||
        snap.bytes.length < 1800) {
      return;
    }
    if (snap.bytes.length <= _lastLiveSnapshotByteCount + 1200) {
      return;
    }
    _liveChunkInFlight = true;
    _micHeardSpeechSinceSnapshot = false;
    _lastLiveSnapshotByteCount = snap.bytes.length;
    if (mounted) {
      setState(() => _liveUpdatingBadge = true);
    }
    try {
      final svc = _transcriptionService;
      final lang = _micLanguageMode;
      final text = svc is LiveTranscriptionService
          ? await svc.transcribeWithMode(
              audioBytes: snap.bytes,
              filename: snap.filename,
              language: lang,
              mode: 'live',
            )
          : await svc.transcribe(
              audioBytes: snap.bytes,
              filename: snap.filename,
              language: lang,
            );
      if (!mounted || !_isRecording || sessionId != _micSessionId) return;
      final clean = text.trim();
      if (clean.isNotEmpty) {
        _applyLiveTranscriptToComposer(clean);
      }
    } catch (_) {
      // Ignore transient live errors so recording never interrupts mid-speech.
    } finally {
      _liveChunkInFlight = false;
      if (mounted && sessionId == _micSessionId && _liveUpdatingBadge) {
        setState(() => _liveUpdatingBadge = false);
      }
    }
  }

  Future<void> _toggleMicRecording() async {
    if (_transcribingMic) return;
    if (_isRecording) {
      await _stopMicAndFinalize();
      return;
    }

    await _stopSpeaking();
    _micBaseText = _messageController.text.trim();
    _micSessionId += 1;
    final sessionId = _micSessionId;
    _lastLiveSnapshotByteCount = 0;
    _micHeardSpeechSinceSnapshot = false;
    _lastLiveTranscript = '';
    _liveChunkInFlight = false;
    _liveUpdatingBadge = false;
    try {
      await _micRecorder.startRecording(languageHint: _micLanguageMode);
      if (!mounted) return;
      _recordingTimer?.cancel();
      _liveChunkTimer?.cancel();
      setState(() {
        _isRecording = true;
        _recordingSeconds = 0;
      });
      _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || !_isRecording) return;
        setState(() => _recordingSeconds += 1);
      });
      _liveChunkTimer = Timer.periodic(
        const Duration(milliseconds: 1400),
        (_) => unawaited(_pollLiveVoiceSnapshot(sessionId)),
      );
    } catch (error) {
      _showMessage(AppPreferencesController.instance.isEnglish
          ? 'Could not start microphone: $error'
          : 'تعذر تشغيل الميكروفون: $error');
    }
  }

  Future<void> _stopMicAndFinalize({bool autoSendOverride = false}) async {
    if (!_isRecording || _transcribingMic) return;
    _micSessionId += 1;
    _recordingTimer?.cancel();
    _liveChunkTimer?.cancel();
    final fallbackLive = _lastLiveTranscript.trim();
    setState(() {
      _isRecording = false;
      _transcribingMic = true;
      _liveUpdatingBadge = false;
    });
    try {
      final recorded = await _micRecorder.stopRecording();
      if (recorded == null) {
        if (fallbackLive.isEmpty) {
          _showMessage(AppPreferencesController.instance.isEnglish
              ? 'No clear voice detected, please try again.'
              : 'لم يُلتقط صوت واضح، حاول مرة أخرى.');
          return;
        }
      }
      String transcript = '';
      if (recorded != null && recorded.bytes.isNotEmpty) {
        try {
          transcript = (await _transcriptionService.transcribe(
            audioBytes: recorded.bytes,
            filename: recorded.filename,
            language: _micLanguageMode,
          ))
              .trim();
        } catch (_) {
          transcript = (recorded.directTranscript ?? '').trim();
          if (transcript.isEmpty) {
            transcript = fallbackLive;
          }
          if (transcript.isEmpty) rethrow;
        }
      }
      if (transcript.isEmpty && recorded != null) {
        transcript = (recorded.directTranscript ?? '').trim();
      }
      if (transcript.isEmpty) {
        transcript = fallbackLive;
      }
      if (transcript.isEmpty) {
        _showMessage(AppPreferencesController.instance.isEnglish
            ? 'Could not hear a clear voice, speak closer to the mic.'
            : 'لم نتمكن من سماع صوت واضح، تحدّث بالقرب من الميكروفون.');
        return;
      }
      if (!mounted) return;
      final combined =
          _micBaseText.isEmpty ? transcript : '$_micBaseText $transcript';
      _messageController.value = TextEditingValue(
        text: combined,
        selection: TextSelection.collapsed(offset: combined.length),
      );
      _micLevelNotifier.value = 0.0;
      _lastLiveTranscript = '';
      if ((autoSendOverride || _micAutoSend) && combined.isNotEmpty) {
        if (mounted) {
          setState(() {
            _transcribingMic = false;
            _recordingSeconds = 0;
          });
        }
        await _sendMessage();
        return;
      }
    } on LocalApiException catch (error) {
      _showMessage(error.message);
    } catch (error) {
      _showMessage(AppPreferencesController.instance.isEnglish
          ? 'Could not transcribe voice: $error'
          : 'تعذر تحويل الصوت لكتابة: $error');
    } finally {
      if (mounted) {
        setState(() {
          _transcribingMic = false;
          _recordingSeconds = 0;
          _liveUpdatingBadge = false;
        });
      }
    }
  }

  Future<void> _cancelMicRecording() async {
    _micSessionId += 1;
    _recordingTimer?.cancel();
    _liveChunkTimer?.cancel();
    _liveChunkInFlight = false;
    _lastLiveTranscript = '';
    await _micRecorder.cancelRecording();
    if (mounted) {
      _messageController.value = TextEditingValue(
        text: _micBaseText,
        selection: TextSelection.collapsed(offset: _micBaseText.length),
      );
      setState(() {
        _isRecording = false;
        _recordingSeconds = 0;
        _liveUpdatingBadge = false;
      });
    }
  }

  static const _chatImageExtensions = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'bmp',
    'tif',
    'tiff',
    'gif',
    'ico',
  };
  static const _chatVideoExtensions = {
    'mp4',
    'mov',
    'mkv',
    'webm',
    'avi',
    'm4v',
    '3gp',
  };

  bool get _isAttachedImage =>
      _chatImageExtensions.contains((_attachedFileFormat ?? '').toLowerCase());

  bool get _isAttachedVideo =>
      _chatVideoExtensions.contains((_attachedFileFormat ?? '').toLowerCase());

  bool _looksLikeEditInstruction(String text) {
    final lower = text.toLowerCase();
    const keywords = [
      'عدل',
      'عدّل',
      'تعديل',
      'غير',
      'غيّر',
      'تغيير',
      'بدل',
      'بدّل',
      'اضف',
      'أضف',
      'احذف',
      'ازل',
      'أزل',
      'ازالة',
      'إزالة',
      'شيل',
      'امسح',
      'عزل',
      'بورتريه',
      'خلفية',
      'خلفيه',
      'قص',
      'لون',
      'لوّن',
      'فلتر',
      'ابيض واسود',
      'أبيض وأسود',
      'ضباب',
      'كرتون',
      'انمي',
      'أنمي',
      'رسم',
      'قلم رصاص',
      'زيت',
      'نيون',
      'سينما',
      'hd',
      'دقة',
      'جودة',
      'وضح',
      'حسن',
      'حسّن',
      'دائر',
      'شعار',
      'لوغو',
      'إطار',
      'اطار',
      'ترجم الملف',
      'صحح',
      'صحّح',
      'نسق',
      'نسّق',
      'حوّل',
      'حول',
      'اكتب عليه',
      'اكتب على',
      'بطئ',
      'سرّع',
      'سرع',
      'اكتم',
      'صغّر',
      'كبّر',
      'حجم',
      'صورة',
      'الصورة',
      'edit',
      'modify',
      'rewrite',
      'crop',
      'filter',
      'grayscale',
      'blur',
      'trim',
      'mute',
      'bg',
      'background',
      'remove',
      'cutout',
      'cartoon',
      'sketch',
      'oil',
      'neon',
      'hdr',
      'bokeh',
      'portrait',
      'enhance',
      'upscale',
    ];
    return keywords.any(lower.contains);
  }

  Future<void> _launchReplyAction(
    ChatLaunchAction action, {
    bool notifySuccess = false,
  }) async {
    if (action.type == 'set_alarm') {
      final res = await _live.setAlarm(
        hour: action.hour ?? 7,
        minute: action.minute ?? 0,
        label: action.label,
      );
      if (mounted && (!res.success || notifySuccess)) {
        _showMessage(res.message);
      }
      return;
    }
    if (action.type == 'set_timer') {
      final res = await _live.setTimer(
        seconds: action.seconds ?? 60,
        label: action.label,
      );
      if (mounted && (!res.success || notifySuccess)) {
        _showMessage(res.message);
      }
      return;
    }
    if (action.type == 'device_control') {
      final cmd = action.command ?? action.target;
      if (cmd == 'inspect_screen') {
        _openLiveAssistant();
        return;
      }
      if (cmd == 'scroll_down' && _scrollController.hasClients) {
        _scrollController.animateTo(
          (_scrollController.offset + 280)
              .clamp(0.0, _scrollController.position.maxScrollExtent),
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      } else if (cmd == 'scroll_up' && _scrollController.hasClients) {
        _scrollController.animateTo(
          (_scrollController.offset - 280)
              .clamp(0.0, _scrollController.position.maxScrollExtent),
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      }
      final res = await _live.executeDeviceControl(cmd);
      if (mounted && (!res.success || notifySuccess)) {
        _showMessage(res.message);
      }
      return;
    }

    final outcome = await _appLauncher.launch(action);
    if (!mounted) return;
    if (!outcome.launched || notifySuccess) {
      _showMessage(outcome.message);
    }
  }

  void _openThemeStudio() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ThemeCustomizationSheet(
        initialTheme: _themeConfig,
        onChanged: (next) async {
          final wakeChanged = next.wakeWordEnabled != _themeConfig.wakeWordEnabled;
          final orbChanged = next.showFloatingOrb != _themeConfig.showFloatingOrb;
          setState(() => _themeConfig = next);
          await _themeStore.save(next);
          if (orbChanged) {
            unawaited(_live.setNativeOverlayOrb(next.showFloatingOrb));
          }
          if (wakeChanged) {
            if (next.wakeWordEnabled) {
              await _live.startWakeWordListener();
            } else {
              await _live.stopWakeWordListener();
            }
          }
        },
      ),
    );
  }

  Future<void> _setWakeWordEnabled(bool enabled) async {
    final next = _themeConfig.copyWith(wakeWordEnabled: enabled);
    if (mounted) {
      setState(() => _themeConfig = next);
    }
    await _themeStore.save(next);
    if (enabled) {
      await _live.startWakeWordListener();
    } else {
      await _live.stopWakeWordListener();
    }
  }

  Stream<String> _askTobiFromLiveStream(String userText) async* {
    final service = widget.chatService;
    final en = AppPreferencesController.instance.isEnglish;
    final usePersist = !_incognitoMode && _canUsePersistentChatStore;
    final history = !usePersist
        ? _messages
            .map((m) => ChatHistoryMessage(
                  role: m.isUser ? 'user' : 'assistant',
                  text: m.text,
                ))
            .toList(growable: false)
        : const <ChatHistoryMessage>[];

    late ChatReply finalReply;
    if (service is LocalChatService) {
      final buffer = StringBuffer();
      ChatReply? done;
      await for (final evt in service.streamPersonaMessage(
        chatId: usePersist ? _selectedChatId : null,
        text: userText,
        persist: usePersist,
        translationLanguage: en ? 'English' : 'Arabic',
        history: history,
        mode: _deepMode ? 'deep' : 'fast',
      )) {
        if (evt.chatId != null && usePersist && mounted) {
          _selectedChatId = evt.chatId;
        }
        if (evt.deltaToken != null && evt.deltaToken!.isNotEmpty) {
          buffer.write(evt.deltaToken);
          yield buffer.toString();
        }
        if (evt.reply != null) {
          done = evt.reply;
        }
      }
      finalReply = done ??
          ChatReply(
            translation: buffer.toString().trim(),
            emotion: 'helpful',
            chatId: _selectedChatId,
          );
    } else {
      finalReply = await service.sendMessage(
        chatId: usePersist ? _selectedChatId : null,
        text: userText,
        persist: usePersist,
        translationLanguage: en ? 'English' : 'Arabic',
        history: history,
      );
    }

    if (mounted) {
      setState(() {
        _selectedChatId =
            usePersist ? (finalReply.chatId ?? _selectedChatId) : null;
        if (!usePersist) {
          _messages
            ..add(_ChatMessage(text: userText, isUser: true))
            ..add(_ChatMessage(text: finalReply.translation, isUser: false));
        } else {
          final persistedCid = _selectedChatId;
          if (persistedCid != null) {
            final existingCached = _cachedStoredMessagesByChatId[persistedCid] ??
                const <_ChatMessage>[];
            _cachedStoredMessagesByChatId[persistedCid] = [
              ...existingCached,
              _ChatMessage(text: userText, isUser: true),
              _ChatMessage(text: finalReply.translation, isUser: false),
            ];
          }
          _chatsRefreshTick += 1;
        }
      });
    }
    yield finalReply.translation;
  }

  void _openLiveAssistant() {
    final vp = _voicePlayer;
    if (vp is UnlockableVoicePlayer) {
      vp.unlockFromGesture();
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => LiveAssistantDialog(
        live: _live,
        micRecorder: _micRecorder,
        appLauncher: _appLauncher,
        initialWakeEnabled: _themeConfig.wakeWordEnabled,
        onToggleWakeWord: _setWakeWordEnabled,
        onUnlockAudio: () {
          final player = _voicePlayer;
          if (player is UnlockableVoicePlayer) {
            player.unlockFromGesture();
          }
        },
        onStopSpeaking: _stopSpeaking,
        onTranscribeAudio: (bytes, filename) =>
            _transcriptionService.transcribe(
          audioBytes: bytes,
          filename: filename,
          language: _micLanguageMode,
        ),
        onTranscribeAudioWithMode: (
          bytes,
          filename, {
          required String language,
          required String mode,
        }) {
          final svc = _transcriptionService;
          if (svc is LiveTranscriptionService) {
            return svc.transcribeWithMode(
              audioBytes: bytes,
              filename: filename,
              language: language,
              mode: mode,
            );
          }
          return svc.transcribe(
            audioBytes: bytes,
            filename: filename,
            language: language,
          );
        },
        onSpeakText: (txt) async {
          await _speakMessage(txt.hashCode, txt);
        },
        onAskLiveChatStream: _askTobiFromLiveStream,
        onExecuteChatCommand: (cmd) async {
          _messageController.text = cmd;
          await _sendMessage();
        },
      ),
    );
  }

  Future<void> _saveArtifactBytes(_ChatEditedArtifact artifact) async {
    await FilePicker.platform.saveFile(
      fileName: artifact.filename,
      bytes: artifact.bytes,
    );
  }

  Future<void> _openStudioSheet() async {
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: GeminiPalette.canvas,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.92,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: FileToolsScreen(
            onSendExtractedToChat: (filename, format, content) {
              setState(() {
                _attachedFileName = filename;
                _attachedFileFormat = format.toUpperCase();
                _attachedFileContent = content;
              });
              _switchTab(0, navId: 'chat');
            },
            onSendEditedToChat: (outName, outBytes, isImg, summary) {
              setState(() {
                _attachedFileName = outName;
                _attachedFileFormat = isImg ? 'PNG' : 'MP4';
                _attachedFileBytes = outBytes;
                _attachedFileContent = isImg
                    ? '[صورة معدّلة جاهزة للمتابعة: $outName]'
                    : '[فيديو معدّل جاهز للمتابعة: $outName]';
                _attachEditMode = true;
                if (isImg) {
                  _lastWorkingImageBytes = outBytes;
                  _lastWorkingImageName = outName;
                }
              });
              _showMessage(
                'تم تجهيز النتيجة ($outName) في المحادثة لمواصلة العمل عليها!',
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _openDirectMediaEditor({required bool isVideo}) async {
    if (_readingAttachment || _savingMessage) return;
    try {
      final PlatformFile? file;
      if (widget.onPickDirectMedia != null) {
        file = await widget.onPickDirectMedia!(isVideo);
      } else {
        final picked = await FilePicker.platform.pickFiles(
          type: isVideo ? FileType.video : FileType.image,
          withData: true,
        );
        file = (picked == null || picked.files.isEmpty)
            ? null
            : picked.files.single;
      }
      if (file == null) return;
      if (file.bytes == null) {
        _showMessage(AppPreferencesController.instance.isEnglish
            ? 'Could not read the file. Please select it again.'
            : 'تعذر قراءة الملف. حاول اختياره مرة أخرى.');
        return;
      }
      final maxBytes = isVideo ? 80 * 1024 * 1024 : 15 * 1024 * 1024;
      if (file.size > maxBytes) {
        _showMessage(AppPreferencesController.instance.isEnglish
            ? 'File size exceeds the current limit.'
            : 'حجم الملف أكبر من الحد المسموح حالياً.');
        return;
      }
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: GeminiPalette.canvas,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        builder: (_) => FractionallySizedBox(
          heightFactor: 0.92,
          child: ClipRRect(
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(28)),
            child: FileToolsScreen(
              initialFile: file,
              onSendEditedToChat: (outName, outBytes, isImg, summary) {
                setState(() {
                  _attachedFileName = outName;
                  _attachedFileFormat = isImg ? 'PNG' : 'MP4';
                  _attachedFileBytes = outBytes;
                  _attachedFileContent = isImg
                      ? '[صورة معدّلة جاهزة للمتابعة: $outName]'
                      : '[فيديو معدّل جاهز للمتابعة: $outName]';
                  _attachEditMode = true;
                  if (isImg) {
                    _lastWorkingImageBytes = outBytes;
                    _lastWorkingImageName = outName;
                  }
                });
                _showMessage(
                  AppPreferencesController.instance.isEnglish
                      ? 'Prepared result ($outName) in chat to keep editing!'
                      : 'تم تجهيز النتيجة ($outName) في المحادثة لمواصلة العمل عليها!',
                );
              },
            ),
          ),
        ),
      );
    } on LocalApiException catch (error) {
      _showMessage(error.message);
    } catch (error) {
      _showMessage(AppPreferencesController.instance.isEnglish
          ? 'Could not open editor: $error'
          : 'تعذر فتح المحرر: $error');
    }
  }

  Future<void> _pickAndAttachAnyFile() async {
    if (_readingAttachment || _savingMessage) return;
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;
      final file = picked.files.single;
      final bytes = file.bytes;
      if (bytes == null) {
        _showMessage(AppPreferencesController.instance.isEnglish
            ? 'Could not read the file. Please select it again.'
            : 'تعذر قراءة الملف. حاول اختياره مرة أخرى.');
        return;
      }
      final ext = (file.extension ?? '').toLowerCase();
      final isImg = _chatImageExtensions.contains(ext);
      final isVid = _chatVideoExtensions.contains(ext);
      final maxBytes = isVid
          ? 80 * 1024 * 1024
          : isImg
              ? 15 * 1024 * 1024
              : 25 * 1024 * 1024;
      if (file.size > maxBytes) {
        _showMessage(AppPreferencesController.instance.isEnglish
            ? 'File size exceeds the current limit.'
            : 'حجم الملف أكبر من الحد المسموح حالياً.');
        return;
      }

      if (isImg || isVid) {
        setState(() {
          _attachedFileName = file.name;
          _attachedFileFormat = (ext.isEmpty ? (isImg ? 'PNG' : 'MP4') : ext).toUpperCase();
          _attachedFileBytes = bytes;
          _attachedFileContent = isImg
              ? '[صورة جاهزة للتعديل بالذكاء الاصطناعي: ${file.name}]'
              : '[فيديو جاهز للتعديل بالذكاء الاصطناعي: ${file.name}]';
          _attachEditMode = true;
          if (isImg) {
            _lastWorkingImageBytes = bytes;
            _lastWorkingImageName = file.name;
          }
        });
        _showMessage(
          AppPreferencesController.instance.isEnglish
              ? 'Attached "${file.name}"! Tell Tobi what AI edit you want.'
              : 'تم إرفاق "${file.name}"! اكتب لتوبي التعديل الذي تريده بالذكاء الاصطناعي.',
        );
        return;
      }

      setState(() => _readingAttachment = true);
      final response = await LocalApiClient.instance.uploadFile(
        '/documents/read',
        filename: file.name,
        bytes: bytes,
      );
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (!mounted) return;
      if (decoded is! Map<String, dynamic> || decoded['text'] is! String) {
        throw LocalApiException(
          'invalid-response',
          AppPreferencesController.instance.isEnglish
              ? 'Could not extract file content.'
              : 'تعذر استخراج محتوى الملف.',
        );
      }
      setState(() {
        _attachedFileName = decoded['filename'] as String? ?? file.name;
        _attachedFileFormat =
            (decoded['format'] as String? ?? file.extension ?? 'file')
                .toUpperCase();
        _attachedFileContent = decoded['text'] as String;
        _attachedFileBytes = bytes;
        _attachEditMode = false;
      });
      _showMessage(
        AppPreferencesController.instance.isEnglish
            ? 'Uploaded "${file.name}"! Ask about it or request an AI edit.'
            : 'تم رفع "${file.name}"! اسأل عنه أو اطلب تعديله بالذكاء الاصطناعي.',
      );
    } on LocalApiException catch (error) {
      _showMessage(error.message);
    } catch (error) {
      _showMessage(AppPreferencesController.instance.isEnglish
          ? 'Could not upload file: $error'
          : 'تعذر رفع الملف: $error');
    } finally {
      if (mounted) setState(() => _readingAttachment = false);
    }
  }

  void _clearAttachment() {
    setState(() {
      _attachedFileName = null;
      _attachedFileFormat = null;
      _attachedFileContent = null;
      _attachedFileBytes = null;
      _attachEditMode = false;
    });
  }

  Future<void> _sendMessage() async {
    if (_isRecording) {
      await _stopMicAndFinalize(autoSendOverride: true);
      return;
    }
    final rawText = _messageController.text.trim();
    var attachedName = _attachedFileName;
    var attachedFormat = _attachedFileFormat;
    final attachedContent = _attachedFileContent;
    var attachedBytes = _attachedFileBytes;
    var isImgAttachment = _isAttachedImage;
    final isVidAttachment = _isAttachedVideo;

    final useLastImageForFollowup = attachedBytes == null &&
        _lastWorkingImageBytes != null &&
        rawText.isNotEmpty &&
        _looksLikeEditInstruction(rawText);
    if (useLastImageForFollowup) {
      attachedBytes = _lastWorkingImageBytes;
      attachedName = _lastWorkingImageName ?? 'image.png';
      attachedFormat = 'PNG';
      isImgAttachment = true;
    }

    final shouldAiEdit = attachedBytes != null &&
        attachedName != null &&
        (isImgAttachment ||
            _attachEditMode ||
            (rawText.isNotEmpty && _looksLikeEditInstruction(rawText)));

    if (rawText.isEmpty && attachedContent == null && attachedBytes == null) {
      return;
    }

    final displayQuestion = rawText.isNotEmpty
        ? rawText
        : isImgAttachment
            ? 'حسّن إضاءة وألوان الصورة وأضف لمسة جمالية'
            : isVidAttachment
                ? 'حسّن ألوان الفيديو واخرج نسخة جاهزة'
                : 'لخّص لي الملف المرفق ($attachedName) واشرح لي أهم ما فيه بالعربية الفصحى.';
    final folderPrefix = (_activeFolderHint.isNotEmpty && !_incognitoMode)
        ? '[توجيه مساحة العمل: $_activeFolderHint]\n'
        : '';
    final promptForAi = attachedContent == null
        ? '$folderPrefix$displayQuestion'
        : '$folderPrefix$displayQuestion\n\n[محتوى الملف المرفق: $attachedName ($attachedFormat)]\n$attachedContent';

    final activeVoice = _selectedVoice;
    _thinkingSessionId += 1;
    final sessionId = _thinkingSessionId;
    setState(() {
      _savingMessage = true;
      _pendingQuestion = displayQuestion;
    });
    DisplayRateController.instance.notifyInteraction();
    _scrollToBottom();
    unawaited(_playThinkingCueIfEnabled(activeVoice, sessionId));
    try {
      final usePersist = !_incognitoMode && _canUsePersistentChatStore;
      if (shouldAiEdit) {
        late final String replyText;
        late final _ChatEditedArtifact artifact;
        if (isImgAttachment) {
          final resp = await LocalApiClient.instance.uploadFile(
            '/images/ai-edit',
            filename: attachedName,
            bytes: attachedBytes,
            fields: {'instruction': displayQuestion},
          );
          final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
          if (decoded is! Map<String, dynamic> ||
              decoded['image_base64'] is! String) {
            throw const LocalApiException(
              'invalid-response',
              'أعاد الخادم نتيجة صورة غير مكتملة.',
            );
          }
          replyText = decoded['summary'] as String? ??
              'تم تعديل الصورة بالذكاء الاصطناعي بنجاح.';
          artifact = _ChatEditedArtifact(
            filename: decoded['filename'] as String? ?? 'image_ai.png',
            bytes: base64Decode(decoded['image_base64'] as String),
            mimeType: decoded['mime_type'] as String? ?? 'image/png',
            isImage: true,
          );
        } else if (isVidAttachment) {
          final resp = await LocalApiClient.instance.uploadFile(
            '/video/ai-edit',
            filename: attachedName,
            bytes: attachedBytes,
            fields: {'instruction': displayQuestion},
          );
          var summary = 'تم إنهاء مونتاج الفيديو بالذكاء الاصطناعي بنجاح.';
          final summaryB64 = resp.headers['x-edit-summary-b64'];
          if (summaryB64 != null && summaryB64.isNotEmpty) {
            try {
              summary = utf8.decode(base64Decode(summaryB64));
            } catch (_) {}
          }
          final stem = attachedName.replaceFirst(RegExp(r'\.[^.]+$'), '');
          replyText = summary;
          artifact = _ChatEditedArtifact(
            filename: '${stem}_ai.mp4',
            bytes: resp.bodyBytes,
            mimeType: 'video/mp4',
            isVideo: true,
          );
        } else {
          final resp = await LocalApiClient.instance.uploadFile(
            '/documents/ai-edit-preview',
            filename: attachedName,
            bytes: attachedBytes,
            fields: {'instruction': displayQuestion},
          );
          final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
          if (decoded is! Map<String, dynamic> ||
              decoded['file_base64'] is! String) {
            throw const LocalApiException(
              'invalid-response',
              'أعاد الخادم نتيجة ملف غير مكتملة.',
            );
          }
          replyText = decoded['summary'] as String? ??
              'تم تعديل الملف بالذكاء الاصطناعي بنجاح.';
          artifact = _ChatEditedArtifact(
            filename: decoded['filename'] as String? ?? 'document_edited.pdf',
            bytes: base64Decode(decoded['file_base64'] as String),
            mimeType: decoded['mime_type'] as String? ?? 'application/pdf',
            previewText: decoded['preview_text'] as String?,
          );
        }

        _thinkingSessionId += 1;
        if (_playingThinkingCue) {
          _playingThinkingCue = false;
          await _voicePlayer.stop();
        }
        int? speakKey;
        if (mounted) {
          setState(() {
            _savingMessage = false;
            _pendingQuestion = null;
            _attachedFileName = null;
            _attachedFileFormat = null;
            _attachedFileContent = null;
            _attachedFileBytes = null;
            _attachEditMode = false;
            if (artifact.isImage) {
              _lastWorkingImageBytes = artifact.bytes;
              _lastWorkingImageName = artifact.filename;
            }
            _artifactsByReplyText[replyText] = artifact;
            final userMsg = _ChatMessage(
              text: displayQuestion,
              isUser: true,
              attachmentLabel: '$attachedName • ${attachedFormat ?? ""}'.trim(),
            );
            final aiMsg = _ChatMessage(
              text: replyText,
              isUser: false,
              editedArtifact: artifact,
            );
            if (!usePersist || _selectedChatId == null) {
              _messages..add(userMsg)..add(aiMsg);
              speakKey = _messages.length - 1;
            } else {
              final bucket = _localMediaTurnMessages.putIfAbsent(
                _selectedChatId!,
                () => [],
              );
              bucket..add(userMsg)..add(aiMsg);
              speakKey = replyText.hashCode;
            }
            _messageController.clear();
          });
          _scrollToBottom();
          if (_autoSpeak && speakKey != null) {
            await _speakMessage(speakKey!, replyText);
          }
        }
        return;
      }

      final activeRoom = _activeSharedRoom;
      if (activeRoom != null) {
        if (!activeRoom.allowContinue) {
          throw const LocalApiException(
            'room-locked',
            'هذه الغرفة للعرض فقط حالياً.',
          );
        }
        String finalReply = '';
        List<SharedRoomMessage>? nextMsgs;
        List<String>? nextParts;
        String? nextUpdated;
        var gotFirstToken = false;
        setState(() => _deepThinkingNote = _deepMode
            ? (AppPreferencesController.instance.isEnglish
                ? 'Thinking deeply with team context...'
                : 'يحلل سياق الفريق ويفكر بعمق...')
            : null);

        await for (final evt in FeaturesApi.instance.streamSharedRoomMessage(
          token: activeRoom.token,
          message: promptForAi,
          senderName: _currentSenderLabel,
          mode: _deepMode ? 'deep' : 'fast',
          askAi: _sharedRoomAskAi,
        )) {
          if (evt.thinkingNote != null && evt.thinkingNote!.isNotEmpty && mounted) {
            setState(() => _deepThinkingNote = evt.thinkingNote);
          }
          if (evt.deltaToken != null && evt.deltaToken!.isNotEmpty) {
            if (!gotFirstToken) {
              gotFirstToken = true;
              _thinkingSessionId += 1;
              if (_playingThinkingCue) {
                _playingThinkingCue = false;
                unawaited(_voicePlayer.stop());
              }
            }
            if (mounted) {
              setState(() {
                _streamingReplyText =
                    '${_streamingReplyText ?? ''}${evt.deltaToken}';
              });
              _scrollToBottom();
            }
          }
          if (evt.translation != null) {
            finalReply = evt.translation!;
          }
          if (evt.messages != null) {
            nextMsgs = evt.messages;
          }
          if (evt.participants != null) {
            nextParts = evt.participants;
          }
          if (evt.updatedAt != null) {
            nextUpdated = evt.updatedAt;
          }
        }

        _thinkingSessionId += 1;
        if (_playingThinkingCue) {
          _playingThinkingCue = false;
          await _voicePlayer.stop();
        }
        final refreshed = nextMsgs == null
            ? await FeaturesApi.instance.fetchSharedRoom(
                activeRoom.token,
                poll: true,
              )
            : null;
        if (mounted) {
          setState(() {
            _savingMessage = false;
            _offlineDetected = false;
            _pendingQuestion = null;
            _streamingReplyText = null;
            _attachedFileName = null;
            _attachedFileFormat = null;
            _attachedFileContent = null;
            _attachedFileBytes = null;
            _attachEditMode = false;
            _messageController.clear();
            if (nextMsgs != null) {
              _activeSharedRoom = SharedChatInfo(
                id: activeRoom.id,
                token: activeRoom.token,
                title: activeRoom.title,
                shareUrl: activeRoom.shareUrl,
                qrUrl: activeRoom.qrUrl,
                qrPngUrl: activeRoom.qrPngUrl,
                qrSvgUrl: activeRoom.qrSvgUrl,
                qrMatrix: activeRoom.qrMatrix,
                allowContinue: activeRoom.allowContinue,
                ownerName: activeRoom.ownerName,
                participants: nextParts ?? activeRoom.participants,
                messages: nextMsgs,
                updatedAt: nextUpdated ?? activeRoom.updatedAt,
                viewCount: activeRoom.viewCount,
              );
            } else if (refreshed != null) {
              _activeSharedRoom = refreshed;
            }
          });
          _scrollToBottom();
          if (_autoSpeak && finalReply.trim().isNotEmpty) {
            await _speakMessage(finalReply.hashCode, finalReply);
          }
        }
        return;
      }

      final history = !usePersist
          ? _messages
              .map((message) => ChatHistoryMessage(
                    role: message.isUser ? 'user' : 'assistant',
                    text: message.text,
                  ))
              .toList(growable: false)
          : const <ChatHistoryMessage>[];
      final service = widget.chatService;
      late final ChatReply reply;
      if (service is LocalChatService) {
        ChatReply? doneReply;
        var gotFirstToken = false;
        setState(() => _deepThinkingNote = _deepMode
            ? (AppPreferencesController.instance.isEnglish
                ? 'Thinking deeply...'
                : 'يفكر بعمق ويحلل السؤال...')
            : null);
        await for (final evt in service.streamPersonaMessage(
          chatId: usePersist ? _selectedChatId : null,
          text: promptForAi,
          persist: usePersist,
          translationLanguage: 'Arabic',
          history: history,
          mode: _deepMode ? 'deep' : 'fast',
        )) {
          if (evt.chatId != null && usePersist && mounted) {
            _selectedChatId = evt.chatId;
          }
          if (evt.thinkingNote != null && evt.thinkingNote!.isNotEmpty && mounted) {
            setState(() => _deepThinkingNote = evt.thinkingNote);
          }
          if (evt.deltaToken != null && evt.deltaToken!.isNotEmpty) {
            if (!gotFirstToken) {
              gotFirstToken = true;
              _thinkingSessionId += 1;
              if (_playingThinkingCue) {
                _playingThinkingCue = false;
                unawaited(_voicePlayer.stop());
              }
            }
            if (mounted) {
              setState(() {
                _streamingReplyText =
                    '${_streamingReplyText ?? ''}${evt.deltaToken}';
              });
              _scrollToBottom();
            }
          }
          if (evt.reply != null) {
            doneReply = evt.reply;
          }
        }
        reply = doneReply ??
            ChatReply(
              translation: (_streamingReplyText ?? '').trim().isNotEmpty
                  ? _streamingReplyText!.trim()
                  : 'تم استقبال الرد.',
              emotion: 'helpful',
              chatId: _selectedChatId,
            );
      } else {
        reply = await service.sendMessage(
          chatId: usePersist ? _selectedChatId : null,
          text: promptForAi,
          persist: usePersist,
          translationLanguage: 'Arabic',
          history: history,
        );
      }

      _thinkingSessionId += 1;
      if (_playingThinkingCue) {
        _playingThinkingCue = false;
        await _voicePlayer.stop();
      }

      int? speakKey;
      if (mounted) {
        setState(() {
          _savingMessage = false;
          _offlineDetected = false;
          _pendingQuestion = null;
          _streamingReplyText = null;
          _chatsRefreshTick += 1;
          _attachedFileName = null;
          _attachedFileFormat = null;
          _attachedFileContent = null;
          _attachedFileBytes = null;
          _attachEditMode = false;
          _selectedChatId = usePersist ? (reply.chatId ?? _selectedChatId) : null;
          if (reply.action != null) {
            _actionsByReplyText[reply.translation] = reply.action!;
          }
          if (!usePersist) {
            _messages
              ..add(_ChatMessage(
                text: displayQuestion,
                isUser: true,
                attachmentLabel: attachedName != null
                    ? '$attachedName • ${attachedFormat ?? ""}'.trim()
                    : null,
              ))
              ..add(_ChatMessage(
                text: reply.translation,
                isUser: false,
                launchAction: reply.action,
              ));
            speakKey = _messages.length - 1;
          } else {
            final persistedCid = _selectedChatId;
            if (persistedCid != null) {
              final existingCached = _cachedStoredMessagesByChatId[persistedCid] ??
                  const <_ChatMessage>[];
              _cachedStoredMessagesByChatId[persistedCid] = [
                ...existingCached,
                _ChatMessage(
                  text: displayQuestion,
                  isUser: true,
                  attachmentLabel: attachedName != null
                      ? '$attachedName • ${attachedFormat ?? ""}'.trim()
                      : null,
                ),
                _ChatMessage(
                  text: reply.translation,
                  isUser: false,
                  launchAction: reply.action,
                ),
              ];
            }
            speakKey = reply.translation.hashCode;
          }
          _messageController.clear();
        });
        _scrollToBottom();
        if (reply.action != null) {
          unawaited(_launchReplyAction(reply.action!));
        }
        if (_autoSpeak && speakKey != null) {
          await _speakMessage(speakKey!, reply.translation);
        }
      }
    } on LocalApiException catch (error) {
      if (mounted) {
        final message = _friendlyChatError(error);
        if (error.code == 'unavailable' &&
            !error.message.contains('Ollama') &&
            !error.message.contains('GROQ_API_KEY')) {
          setState(() => _offlineDetected = true);
        }
        _showMessage(message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _offlineDetected = true);
        _showMessage(AppPreferencesController.instance.isEnglish
            ? 'Connection lost — you can still play the offline games.'
            : 'انقطع الاتصال — يمكنك لعب الألعاب الأوفلاين.');
      }
    } finally {
      _thinkingSessionId += 1;
      if (mounted) {
        setState(() {
          _savingMessage = false;
          _pendingQuestion = null;
          _streamingReplyText = null;
          _deepThinkingNote = null;
        });
      }
    }
  }

  String _friendlyChatError(LocalApiException error) {
    if (error.code == 'not-configured') {
      return 'عنوان الخادم المحلي غير مضبوط عند تشغيل التطبيق.';
    }
    if (error.code == 'resource-exhausted') {
      return 'وصلت إلى الحد اليومي للرسائل. حاول غداً.';
    }
    if (error.code == 'unavailable') {
      if (error.message.contains('Ollama')) {
        return 'خادم Tobi متصل، لكن Ollama غير متاح. ثبّته وشغّله، ثم نزّل نموذج llama3.2.';
      }
      if (error.message.contains('GROQ_API_KEY')) {
        return 'أنشئ مفتاح Groq من console.groq.com/keys، وضعه في ملف local_backend/.env باسم GROQ_API_KEY، ثم أعد تشغيل الخادم.';
      }
      return AppPreferencesController.instance.isEnglish
          ? 'Could not reach the server right now.'
          : 'تعذر الاتصال بالخادم حالياً.';
    }
    return error.message;
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      }
    });
  }

  List<BottomDockItem> get _dockItems {
    final en = AppPreferencesController.instance.isEnglish;
    return [
      BottomDockItem(
        id: 'chat',
        icon: Icons.chat_bubble_rounded,
        label: en ? 'Chat' : 'المحادثة',
        accentColor: _accentColor,
      ),
      BottomDockItem(
        id: 'studio',
        icon: Icons.auto_fix_high_rounded,
        label: en ? 'Media' : 'الوسائط',
        accentColor: const Color(0xFF2DD4BF),
      ),
      BottomDockItem(
        id: 'tutor',
        icon: Icons.school_rounded,
        label: en ? 'Tutor' : 'الأستاذ',
        accentColor: const Color(0xFF4ADE80),
      ),
      BottomDockItem(
        id: 'games',
        icon: Icons.sports_esports_rounded,
        label: en ? 'Games' : 'الألعاب',
        accentColor: const Color(0xFFF5B841),
      ),
      BottomDockItem(
        id: 'team',
        icon: Icons.groups_rounded,
        label: en ? 'Team' : 'الغرفة',
        accentColor: const Color(0xFF38BDF8),
      ),
      BottomDockItem(
        id: 'settings',
        icon: Icons.tune_rounded,
        label: en ? 'Settings' : 'الإعدادات',
        accentColor: const Color(0xFFA78BFA),
      ),
    ];
  }

  List<SidebarNavItem> _buildSidebarItems(BuildContext context, {bool fromDrawer = false}) {
    final en = AppPreferencesController.instance.isEnglish;
    void goTab(int tabIdx, String id) {
      if (fromDrawer) Navigator.pop(context);
      _switchTab(tabIdx, navId: id);
    }

    void goAction(String id, VoidCallback action) {
      setState(() => _activeNavId = id);
      if (fromDrawer) Navigator.pop(context);
      action();
    }

    return [
      SidebarNavItem(
        id: 'chat',
        icon: Icons.chat_bubble_rounded,
        label: en ? 'Chat' : 'المحادثة',
        section: en ? 'Main' : 'الرئيسية',
        accentColor: _accentColor,
        onTap: () => goTab(0, 'chat'),
      ),
      SidebarNavItem(
        id: 'history',
        icon: Icons.history_rounded,
        label: en ? 'Chat History' : 'سجل المحادثات',
        section: en ? 'Main' : 'الرئيسية',
        accentColor: const Color(0xFFA78BFA),
        onTap: () => goAction('history', _openSavedChatsManagerDialog),
      ),
      SidebarNavItem(
        id: 'join_room',
        icon: Icons.groups_rounded,
        label: en ? 'Join Team Room' : 'غرفة مشروع مشتركة',
        section: en ? 'Main' : 'الرئيسية',
        accentColor: const Color(0xFF38BDF8),
        onTap: () => goAction('join_room', _joinSharedRoomByPrompt),
      ),
      SidebarNavItem(
        id: 'attach_file',
        icon: Icons.upload_file_rounded,
        label: en ? 'Upload PDF or file' : 'رفع PDF أو ملف',
        section: en ? 'Tools' : 'الأدوات',
        accentColor: const Color(0xFF38BDF8),
        onTap: () => goAction('attach_file', _pickAndAttachAnyFile),
      ),
      SidebarNavItem(
        id: 'edit_image',
        icon: Icons.auto_fix_high_rounded,
        label: en ? 'Edit Photos' : 'تعديل الصور',
        section: en ? 'Tools' : 'الأدوات',
        accentColor: const Color(0xFFA78BFA),
        onTap: () => goAction('edit_image', () => _openDirectMediaEditor(isVideo: false)),
      ),
      SidebarNavItem(
        id: 'edit_video',
        icon: Icons.video_library_rounded,
        label: en ? 'Edit Videos' : 'تعديل الفيديوهات',
        section: en ? 'Tools' : 'الأدوات',
        accentColor: const Color(0xFF2DD4BF),
        onTap: () => goAction('edit_video', () => _openDirectMediaEditor(isVideo: true)),
      ),
      SidebarNavItem(
        id: 'tutor',
        icon: Icons.school_rounded,
        label: en ? 'Private Tutor' : 'الأستاذ الخصوصي',
        section: en ? 'Tools' : 'الأدوات',
        accentColor: const Color(0xFF4ADE80),
        onTap: () => goTab(2, 'tutor'),
      ),
      SidebarNavItem(
        id: 'games',
        icon: Icons.sports_esports_rounded,
        label: en ? 'Offline Games' : 'الألعاب الأوفلاين',
        badge: '10',
        section: en ? 'Tools' : 'الأدوات',
        accentColor: const Color(0xFFF5B841),
        onTap: () => goTab(3, 'games'),
      ),
      SidebarNavItem(
        id: 'live',
        icon: Icons.bubble_chart_rounded,
        label: en ? 'Tobi Live & Songs' : 'توبي لايف والأغاني',
        section: en ? 'Controls' : 'التحكم والصوت',
        accentColor: const Color(0xFF38BDF8),
        onTap: () => goAction('live', _openLiveAssistant),
      ),
      SidebarNavItem(
        id: 'settings',
        icon: Icons.tune_rounded,
        label: en ? 'Settings' : 'الإعدادات',
        section: en ? 'Controls' : 'التحكم والصوت',
        accentColor: const Color(0xFFA78BFA),
        onTap: () => goTab(5, 'settings'),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final voice = _selectedVoice;
    final prefs = AppPreferencesController.instance;

    return AnimatedBuilder(
      animation: prefs,
      builder: (context, _) {
        final surfaceColors = TobiSurfaceColors.of(prefs.isLightMode);
        final en = prefs.isEnglish;
        return Directionality(
          textDirection: prefs.textDirection,
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) => DisplayRateController.instance.notifyInteraction(),
            onPointerMove: (_) => DisplayRateController.instance.notifyInteraction(),
            onPointerSignal: (_) => DisplayRateController.instance.notifyInteraction(),
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.keyK, control: true):
                    _openCommandPalette,
                const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
                    _openCommandPalette,
                const SingleActivator(LogicalKeyboardKey.keyT, control: true, shift: true):
                    _openSuperToolsHub,
                const SingleActivator(LogicalKeyboardKey.keyP, control: true, shift: true):
                    _openPromptLibrary,
              },
              child: Focus(
                autofocus: false,
                child: Scaffold(
              backgroundColor: surfaceColors.canvas,
              drawer: _buildDrawer(context),
              appBar: AppBar(
                backgroundColor: surfaceColors.canvas,
                foregroundColor: surfaceColors.textPrimary,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                titleSpacing: 4,
                title: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const GeminiSparkleIcon(size: 26),
                    const SizedBox(width: 9),
                    Flexible(
                      child: Text(
                        en ? 'Tobi • AI' : 'توبي • Tobi',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 17,
                          color: surfaceColors.textPrimary,
                        ),
                      ),
                    ),
                    if (MediaQuery.sizeOf(context).width >= 520) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: surfaceColors.surface,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: surfaceColors.hairline.withValues(alpha: 0.7),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: _offlineDetected
                                      ? const Color(0xFFFDD663)
                                      : GeminiPalette.green,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  _savingMessage
                                      ? (en ? 'Typing...' : 'يكتب...')
                                      : (_isRecording
                                          ? (en ? 'Listening...' : 'يستمع إليك...')
                                          : (en ? 'English' : 'العربية الفصحى')),
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    color: surfaceColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
            actions: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Center(
                  child: LiquidGlassModePill(
                    isLightMode: prefs.isLightMode,
                    onChanged: (light) => prefs.setLightMode(light),
                  ),
                ),
              ),
              if (MediaQuery.sizeOf(context).width >= 600)
                IconButton(
                  tooltip: en ? 'Super Tools Suite (Ctrl+Shift+T)' : 'منصة الأدوات المتقدمة (Ctrl+Shift+T)',
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                  onPressed: _openSuperToolsHub,
                  icon: Icon(
                    Icons.widgets_rounded,
                    size: 20,
                    color: surfaceColors.textSecondary,
                  ),
                ),
              if (MediaQuery.sizeOf(context).width >= 520)
                IconButton(
                  tooltip: en ? 'Command Palette (Ctrl+K)' : 'لوحة الأوامر السريعة (Ctrl+K)',
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                  onPressed: _openCommandPalette,
                  icon: Icon(
                    Icons.search_rounded,
                    size: 20,
                    color: surfaceColors.textSecondary,
                  ),
                ),
              IconButton(
                tooltip: en ? 'Notifications' : 'الإشعارات والتذكيرات',
                padding: const EdgeInsets.symmetric(horizontal: 6),
                constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                onPressed: () => showNotificationCenterSheet(context),
                icon: Icon(
                  Icons.notifications_outlined,
                  size: 20,
                  color: surfaceColors.textSecondary,
                ),
              ),
              if (MediaQuery.sizeOf(context).width >= 480)
                IconButton(
                  tooltip: en
                      ? 'AI Voice (${voice.localizedName(true)})'
                      : 'اختيار صوت الذكاء الاصطناعي (${voice.name})',
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                  onPressed: _openVoiceSettings,
                  icon: Icon(
                    Icons.record_voice_over_rounded,
                    size: 20,
                    color: surfaceColors.textSecondary,
                  ),
                ),
              if (_chatStore != null)
                IconButton(
                  tooltip: en
                      ? 'Chat History & Search'
                      : 'سجل المحادثات والبحث والإدارة',
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  constraints:
                      const BoxConstraints(minWidth: 38, minHeight: 38),
                  onPressed: _openSavedChatsManagerDialog,
                  icon: const Icon(
                    Icons.history_rounded,
                    size: 20,
                    color: GeminiPalette.textSecondary,
                  ),
                ),
              if (MediaQuery.sizeOf(context).width >= 480)
                IconButton(
                  tooltip: _autoSpeak
                      ? (en ? 'Mute auto-speak' : 'إيقاف النطق التلقائي')
                      : (en
                          ? 'Auto-speak replies'
                          : 'تشغيل الردود صوتيًا تلقائيًا'),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                  onPressed: () async {
                    final next = !_autoSpeak;
                    setState(() => _autoSpeak = next);
                    if (!next) await _stopSpeaking();
                    try {
                      await _voiceStore.saveAutoSpeak(next);
                    } catch (_) {}
                  },
                  icon: Icon(
                    _autoSpeak
                        ? Icons.volume_up_rounded
                        : Icons.volume_off_outlined,
                    size: 20,
                    color: _autoSpeak
                        ? GeminiPalette.blueAccent
                        : GeminiPalette.textMuted,
                  ),
                ),
              ...(_isGuest ? _guestAccountActions() : _signedInAccountActions()),
            ],
          ),
          body: Stack(
            children: [
              Positioned.fill(
                child: prefs.isLightMode
                    ? const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Color(0xFFF4F7FC), Color(0xFFEAF0FA)],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                        ),
                      )
                    : TobiThemedBackdrop(
                        theme: _themeConfig,
                        child: const SizedBox.expand(),
                      ),
              ),
              SafeArea(
                top: false,
                child: LayoutBuilder(
                  builder: (context, layout) {
                    return _buildWorkspaceBody(
                      layout,
                      showGlassSidebar: layout.maxWidth >= 880,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildWorkspaceBody(BoxConstraints layout, {required bool showGlassSidebar}) {
                  final chatTab = Column(
                    children: [
                      if (_offlineDetected)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
                          child: GlassSurface(
                            borderRadius: 16,
                            tintColor: const Color(0xFF281D0A),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.wifi_off_rounded,
                                    color: _accentColor, size: 18),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    AppPreferencesController.instance.isEnglish
                                        ? 'Offline Mode'
                                        : 'وضع أوفلاين',
                                    style: const TextStyle(
                                        color: Color(0xFFF8FAFC), fontSize: 12),
                                  ),
                                ),
                                FilledButton.tonal(
                                  onPressed: () => _switchTab(3, navId: 'games'),
                                  child: Text(
                                    AppPreferencesController.instance.isEnglish
                                        ? '10 Games'
                                        : '10 ألعاب',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      Expanded(
                        child: (_messages.isEmpty &&
                                _activeSharedRoom == null &&
                                _selectedChatId == null &&
                                !_savingMessage)
                            ? _buildWelcome()
                            : _buildConversation(),
                      ),
                      _buildComposer(),
                    ],
                  );

                  final workspacePages = PageView(
                    controller: _pageController,
                    physics: const BouncingScrollPhysics(),
                    onPageChanged: (idx) {
                      DisplayRateController.instance.notifyInteraction();
                      final navId = switch (idx) {
                        0 => 'chat',
                        1 => 'studio',
                        2 => 'tutor',
                        3 => 'games',
                        4 => 'team',
                        _ => 'settings',
                      };
                      setState(() {
                        _pageIndex = idx;
                        _activeNavId = navId;
                      });
                    },
                    children: [
                      chatTab,
                      FileToolsScreen(
                        embedded: true,
                        onSendExtractedToChat: (filename, format, content) {
                          setState(() {
                            _attachedFileName = filename;
                            _attachedFileFormat = format.toUpperCase();
                            _attachedFileContent = content;
                          });
                          _switchTab(0, navId: 'chat');
                        },
                      ),
                      TutorScreen(
                        embedded: true,
                        voiceService: widget.voiceService,
                        voicePlayer: _voicePlayer,
                      ),
                      OfflineGamesHubScreen(
                        embedded: true,
                        isOffline: _offlineDetected,
                      ),
                      _buildTeamRoomTab(context),
                      _buildSettingsTab(context),
                    ],
                  );

                  final mainColumn = Column(
                    children: [
                      const AnnouncementBanner(),
                      Expanded(child: workspacePages),
                      if (!showGlassSidebar)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
                          child: GlassBottomDock(
                            items: _dockItems,
                            pageController: _pageController,
                            activeIndex: _pageIndex,
                            accentColor: _accentColor,
                            onSelect: (idx) => _switchTab(idx),
                          ),
                        ),
                    ],
                  );

                  return Stack(
                    children: [
                      Row(
                        children: [
                          if (showGlassSidebar)
                            AiGlassSidebar(
                              expanded: _sidebarExpanded,
                              onToggleExpanded: () {
                                DisplayRateController.instance.notifyInteraction();
                                setState(
                                    () => _sidebarExpanded = !_sidebarExpanded);
                              },
                              activeId: _activeNavId,
                              items: _buildSidebarItems(context),
                              accentColor: _accentColor,
                              onAskOrbTap: _openLiveAssistant,
                              userLabel: _isGuest
                                  ? (AppPreferencesController.instance.isEnglish
                                      ? 'Guest Account'
                                      : 'حساب ضيف')
                                  : (widget.user?.preferredName ?? 'Tobi Account'),
                              userSubtitle: _offlineDetected
                                  ? (AppPreferencesController.instance.isEnglish
                                      ? 'Offline Mode'
                                      : 'وضع أوفلاين')
                                  : (_isGuest
                                      ? (AppPreferencesController.instance.isEnglish
                                          ? 'Ready • English'
                                          : 'العربية الفصحى بطلاقة')
                                      : (widget.user?.email ??
                                          (AppPreferencesController.instance.isEnglish
                                              ? 'Ready • English'
                                              : 'العربية الفصحى بطلاقة'))),
                              isGuest: _isGuest,
                              avatarBytes: _isGuest
                                  ? null
                                  : widget.user?.avatarBytes,
                              onAccountTap: _openProfileSheet,
                              onSubmitFeedback:
                                  LocalApiClient.instance.submitFeedback,
                              onOpenFeedbackUrl: _appLauncher.openExternalUrl,
                              onShareWhatsApp: _appLauncher.shareToWhatsApp,
                              onShareEmail: _appLauncher.shareToEmail,
                            ),
                          Expanded(
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 1080),
                                child: mainColumn,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_themeConfig.showFloatingOrb && _pageIndex == 0)
                        DraggableFloatingTobiOrb(
                          accentColor: _accentColor,
                          isListening:
                              _live.isWakeListening || _live.isScreenSharing,
                          onTap: _openLiveAssistant,
                        ),
                    ],
                  );
  }

  Widget _buildDrawer(BuildContext context) => Drawer(
        backgroundColor: Colors.transparent,
        elevation: 0,
        width: 296,
        child: GlassSurface(
          borderRadius: 28,
          blurSigma: 26,
          tintColor: const Color(0xFF171822),
          opacity: 0.78,
          borderOpacity: 0.18,
          margin: const EdgeInsets.fromLTRB(8, 12, 8, 12),
          padding: const EdgeInsets.all(14),
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, drawerBox) {
                final compactHeight = drawerBox.maxHeight < 480;
                final en = AppPreferencesController.instance.isEnglish;
                final header = Row(
                  children: [
                    IconButton(
                      tooltip: en ? 'Close Menu' : 'إغلاق القائمة',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(
                        Icons.menu_open_rounded,
                        color: GeminiPalette.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const GeminiSparkleIcon(size: 28),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        en ? 'Tobi • AI' : 'توبي • Tobi',
                        style: const TextStyle(
                          color: GeminiPalette.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ],
                );
                final menuSection = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: _startNewChat,
                      style: FilledButton.styleFrom(
                        backgroundColor: GeminiPalette.surfaceHigh,
                        foregroundColor: GeminiPalette.textPrimary,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                        alignment: AlignmentDirectional.centerStart,
                      ),
                      icon: const Icon(Icons.edit_square,
                          size: 18, color: GeminiPalette.blueAccent),
                      label: Text(en ? 'New Chat' : 'محادثة جديدة'),
                    ),
                    const SizedBox(height: 10),
                    for (final entry in <(IconData, String, VoidCallback)>[
                      (
                        Icons.groups_rounded,
                        en ? 'Join Team Room' : 'غرفة مشروع مشتركة',
                        () {
                          Navigator.pop(context);
                          _joinSharedRoomByPrompt();
                        },
                      ),
                      (
                        Icons.upload_file_rounded,
                        en ? 'Upload PDF or file' : 'رفع PDF أو ملف',
                        () {
                          Navigator.pop(context);
                          _pickAndAttachAnyFile();
                        },
                      ),
                      (
                        Icons.auto_fix_high_rounded,
                        en ? 'Edit Photos' : 'تعديل الصور',
                        () {
                          Navigator.pop(context);
                          _openDirectMediaEditor(isVideo: false);
                        },
                      ),
                      (
                        Icons.video_library_rounded,
                        en ? 'Edit Videos' : 'تعديل الفيديوهات',
                        () {
                          Navigator.pop(context);
                          _openDirectMediaEditor(isVideo: true);
                        },
                      ),
                      (
                        Icons.sports_esports_rounded,
                        en ? 'Offline Games (10)' : 'ألعاب أوفلاين (10 ألعاب)',
                        () {
                          Navigator.pop(context);
                          _switchTab(3, navId: 'games');
                        },
                      ),
                      (
                        Icons.school_rounded,
                        en
                            ? 'Private Tutor'
                            : 'الأستاذ الخصوصي (رياضيات وإنجليزي)',
                        () {
                          Navigator.pop(context);
                          _switchTab(2, navId: 'tutor');
                        },
                      ),
                      (
                        Icons.bubble_chart_rounded,
                        en ? 'Tobi Live (Screen & Voice)' : 'توبي لايف (الشاشة والأغاني)',
                        () {
                          Navigator.pop(context);
                          _openLiveAssistant();
                        },
                      ),
                      (
                        Icons.palette_rounded,
                        en ? 'Themes & Wallpapers' : 'السمات والألوان والخلفيات',
                        () {
                          Navigator.pop(context);
                          _openThemeStudio();
                        },
                      ),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: TextButton.icon(
                          onPressed: entry.$3,
                          style: TextButton.styleFrom(
                            foregroundColor: GeminiPalette.textPrimary,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                            ),
                            alignment: AlignmentDirectional.centerStart,
                          ),
                          icon: Icon(entry.$1,
                              size: 19,
                              color: GeminiPalette.textSecondary),
                          label: Text(
                            entry.$2,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                  ],
                );
                final recentsSection = _chatStore == null
                    ? Align(
                        alignment: AlignmentDirectional.topStart,
                        child: Text(
                          en
                              ? 'No saved chats yet.'
                              : 'لا توجد محادثات محفوظة حالياً.',
                          style: const TextStyle(color: GeminiPalette.textMuted),
                        ),
                      )
                    : _buildSavedChats();
                final feedbackWidget = SidebarFeedbackField(
                  compact: false,
                  accentColor: _accentColor,
                  onSubmitFeedback: LocalApiClient.instance.submitFeedback,
                  onOpenUrl: _appLauncher.openExternalUrl,
                  onShareWhatsApp: _appLauncher.shareToWhatsApp,
                  onShareEmail: _appLauncher.shareToEmail,
                );

                if (compactHeight) {
                  return SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        header,
                        const SizedBox(height: 12),
                        menuSection,
                        const Divider(height: 20),
                        Text(
                          en ? 'Chat History' : 'سجل المحادثات',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                color: GeminiPalette.textMuted,
                              ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(height: 140, child: recentsSection),
                        if (!_isGuest) ...[
                          const Divider(height: 20),
                          AccountMenuPanel(
                            email: widget.user!.email ??
                                (en ? 'Tobi Account' : 'حساب Tobi'),
                            displayName: widget.user!.displayName,
                            avatarBytes: widget.user!.avatarBytes,
                            onEditProfile: () {
                              Navigator.pop(context);
                              _openProfileSheet();
                            },
                            onSwitchAccount: () => _handleAccountAction('switch'),
                            onSignOut: () => _handleAccountAction('signout'),
                          ),
                        ],
                        const SizedBox(height: 10),
                        feedbackWidget,
                      ],
                    ),
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    const SizedBox(height: 14),
                    Expanded(
                      flex: 2,
                      child: SingleChildScrollView(child: menuSection),
                    ),
                    const Divider(height: 20),
                    Text(
                      en ? 'Chat History' : 'سجل المحادثات',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: GeminiPalette.textMuted,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(flex: 2, child: recentsSection),
                    if (!_isGuest) ...[
                      const Divider(height: 20),
                      AccountMenuPanel(
                        email: widget.user!.email ??
                            (en ? 'Tobi Account' : 'حساب Tobi'),
                        displayName: widget.user!.displayName,
                        avatarBytes: widget.user!.avatarBytes,
                        onEditProfile: () {
                          Navigator.pop(context);
                          _openProfileSheet();
                        },
                        onSwitchAccount: () => _handleAccountAction('switch'),
                        onSignOut: () => _handleAccountAction('signout'),
                      ),
                    ],
                    const SizedBox(height: 10),
                    feedbackWidget,
                  ],
                );
              },
            ),
          ),
        ),
      );

  List<Widget> _guestAccountActions() {
    final en = AppPreferencesController.instance.isEnglish;
    return [
      IconButton(
        tooltip: en ? 'Account & Sign In' : 'الحساب وتسجيل الدخول',
        onPressed: _openProfileSheet,
        icon: const Icon(Icons.account_circle_outlined),
      ),
      const SizedBox(width: 8),
    ];
  }

  List<Widget> _signedInAccountActions() {
    final en = AppPreferencesController.instance.isEnglish;
    final avatarBytes = widget.user?.avatarBytes;
    return [
      IconButton(
        tooltip: en ? 'Profile & Account' : 'الملف الشخصي والحساب',
        onPressed: _openProfileSheet,
        icon: CircleAvatar(
          radius: 17,
          backgroundColor: GeminiPalette.activePill,
          backgroundImage: avatarBytes != null ? MemoryImage(avatarBytes) : null,
          child: avatarBytes == null
              ? Text(
                  _accountInitial,
                  style: const TextStyle(
                    color: GeminiPalette.activePillInk,
                    fontWeight: FontWeight.w700,
                  ),
                )
              : null,
        ),
      ),
      const SizedBox(width: 8),
    ];
  }

  String get _accountInitial {
    final name = widget.user?.preferredName;
    if (name != null && name.isNotEmpty) {
      return name.characters.first.toUpperCase();
    }
    final email = widget.user?.email;
    if (email == null || email.isEmpty) return 'T';
    return email.characters.first.toUpperCase();
  }

  Future<void> _renameChatDialog(ChatSummary chat) async {
    final en = AppPreferencesController.instance.isEnglish;
    final controller = TextEditingController(text: chat.title);
    final newTitle = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: en ? TextDirection.ltr : TextDirection.rtl,
        child: AlertDialog(
          title: Text(en ? 'Rename Chat' : 'إعادة تسمية المحادثة'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: en ? 'New chat title' : 'عنوان المحادثة الجديد',
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (val) => Navigator.of(ctx).pop(val.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(en ? 'Cancel' : 'إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
              child: Text(en ? 'Save' : 'حفظ'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (newTitle == null || newTitle.isEmpty || newTitle == chat.title) return;
    try {
      await _chatStore!.renameChat(chat.id, newTitle);
      if (mounted) {
        setState(() => _chatsRefreshTick += 1);
        _showMessage(en ? 'Chat renamed.' : 'تم تحديث اسم المحادثة.');
      }
    } on LocalApiException catch (e) {
      _showMessage(e.message);
    }
  }

  Future<void> _togglePinChat(ChatSummary chat) async {
    final en = AppPreferencesController.instance.isEnglish;
    try {
      await _chatStore!.setChatPinned(chat.id, !chat.isPinned);
      if (mounted) {
        setState(() => _chatsRefreshTick += 1);
        _showMessage(chat.isPinned
            ? (en ? 'Chat unpinned.' : 'تم إلغاء تثبيت المحادثة.')
            : (en ? 'Chat pinned to top.' : 'تم تثبيت المحادثة في الأعلى.'));
      }
    } on LocalApiException catch (e) {
      _showMessage(e.message);
    }
  }

  Future<void> _deleteChatConfirmed(ChatSummary chat) async {
    final en = AppPreferencesController.instance.isEnglish;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: en ? TextDirection.ltr : TextDirection.rtl,
        child: AlertDialog(
          title: Text(en ? 'Delete Chat' : 'حذف المحادثة'),
          content: Text(en
              ? 'Permanently delete "${chat.title}"?'
              : 'هل تريد حذف «${chat.title}» نهائياً؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(en ? 'Cancel' : 'إلغاء'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(en ? 'Delete' : 'حذف'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await _chatStore!.deleteChat(chat.id);
      if (!mounted) return;
      setState(() {
        if (_selectedChatId == chat.id) {
          _selectedChatId = null;
          _messages.clear();
        }
        _cachedStoredMessagesByChatId.remove(chat.id);
        _chatsRefreshTick += 1;
      });
      _showMessage(en ? 'Chat deleted.' : 'تم حذف المحادثة.');
    } on LocalApiException catch (e) {
      _showMessage(e.message);
    }
  }

  Future<void> _openSavedChatsManagerDialog() async {
    final en = AppPreferencesController.instance.isEnglish;
    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: en ? TextDirection.ltr : TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: GeminiPalette.surface,
          title: Row(
            children: [
              const Icon(Icons.history_rounded, color: GeminiPalette.blueAccent),
              const SizedBox(width: 8),
              Text(en ? 'Chat History & Search' : 'سجل المحادثات والبحث'),
            ],
          ),
          content: SizedBox(
            width: 440,
            height: 420,
            child: StatefulBuilder(
              builder: (ctx, setModalState) {
                if (_chatStore == null) {
                  return Center(
                    child: Text(
                      en
                          ? 'No saved chats yet.'
                          : 'لا توجد محادثات محفوظة بعد.',
                      style: const TextStyle(color: GeminiPalette.textMuted),
                    ),
                  );
                }
                return _buildSavedChats(
                  onChanged: () => setModalState(() {}),
                  closeOnSelect: true,
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(en ? 'Close' : 'إغلاق'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _exportTextAsPdf({
    required String title,
    required String filename,
    required List<Map<String, String>> sections,
  }) async {
    if (_exportingChatPdf) return;
    setState(() => _exportingChatPdf = true);
    final en = AppPreferencesController.instance.isEnglish;
    try {
      final bytes = await LocalApiClient.instance.exportFormattedPdf(
        title: title,
        subtitle: en ? 'Official Tobi Export • TOBI AI' : 'تطبيق توبي الرسمي • TOBI AI',
        filename: filename,
        sections: sections,
      );
      final saved = await saveBinaryFile(
        fileName: '$filename.pdf',
        bytes: bytes,
        mimeType: 'application/pdf',
      );
      if (mounted) {
        _showMessage(
          AppPreferencesController.instance.isEnglish
              ? (saved
                  ? 'PDF exported successfully.'
                  : 'Could not download PDF from the browser.')
              : (saved
                  ? 'تم تصدير ملف PDF بنجاح.'
                  : 'تعذر تنزيل ملف PDF من المتصفح.'),
        );
      }
    } on LocalApiException catch (e) {
      _showMessage(e.message);
    } catch (_) {
      _showMessage(AppPreferencesController.instance.isEnglish
          ? 'Could not export PDF right now.'
          : 'تعذر تصدير ملف PDF الآن.');
    } finally {
      if (mounted) setState(() => _exportingChatPdf = false);
    }
  }

  Widget _buildSavedChats({
    VoidCallback? onChanged,
    bool closeOnSelect = false,
  }) {
    final en = AppPreferencesController.instance.isEnglish;
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _chatSearchController,
            style:
                const TextStyle(color: GeminiPalette.textPrimary, fontSize: 12.5),
            decoration: InputDecoration(
              hintText: en ? 'Search chats...' : 'ابحث في المحادثات...',
              hintStyle:
                  const TextStyle(color: GeminiPalette.textMuted, fontSize: 12),
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              suffixIcon: _chatSearchQuery.isNotEmpty
                  ? IconButton(
                      tooltip: en ? 'Clear search' : 'مسح البحث',
                      icon: const Icon(Icons.close_rounded, size: 16),
                      onPressed: () {
                        _chatSearchController.clear();
                        setState(() {
                          _chatSearchQuery = '';
                          _chatsRefreshTick += 1;
                        });
                        onChanged?.call();
                      },
                    )
                  : null,
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              filled: true,
              fillColor: GeminiPalette.surfaceHigh,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: (val) {
              setState(() {
                _chatSearchQuery = val.trim();
                _chatsRefreshTick += 1;
              });
              onChanged?.call();
            },
          ),
          const SizedBox(height: 6),
          Expanded(
            child: FutureBuilder<List<ChatSummary>>(
              key: ValueKey('$_chatSearchQuery-$_chatsRefreshTick'),
              future: _chatStore!.loadChats(query: _chatSearchQuery),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  final offlineGuestEmpty = !LocalApiClient.instance.isCloudServer &&
                      (LocalApiClient.instance.token ?? '').isEmpty &&
                      _isGuest;
                  return Align(
                    alignment: AlignmentDirectional.topStart,
                    child: Text(
                      offlineGuestEmpty
                          ? (en
                              ? 'No saved chats yet.'
                              : 'لا توجد محادثات محفوظة بعد.')
                          : (en
                              ? 'Could not load saved chats.'
                              : 'تعذر تحميل المحادثات المحفوظة.'),
                      style: const TextStyle(
                        color: GeminiPalette.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                  );
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final chats = snapshot.data ?? const <ChatSummary>[];
                if (chats.isEmpty) {
                  return Text(
                    _chatSearchQuery.isEmpty
                        ? (en
                            ? 'No saved chats yet.'
                            : 'لا توجد محادثات محفوظة بعد.')
                        : (en
                            ? 'No matching chats found.'
                            : 'لا توجد محادثات مطابقة للبحث.'),
                  );
                }
                return ListView.builder(
                  itemCount: chats.length,
                  itemBuilder: (context, index) {
                    final chat = chats[index];
                    return ListTile(
                      dense: true,
                      contentPadding: const EdgeInsetsDirectional.only(
                          start: 8, end: 0),
                      selected: chat.id == _selectedChatId,
                      leading: Icon(
                        chat.isPinned
                            ? Icons.push_pin_rounded
                            : Icons.chat_bubble_outline,
                        size: 17,
                        color: chat.isPinned
                            ? _accentColor
                            : GeminiPalette.textSecondary,
                      ),
                      title: Text(
                        chat.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: en ? 'Delete chat' : 'حذف المحادثة',
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 17,
                              color: Color(0xFFF28B82),
                            ),
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(
                              minWidth: 30,
                              minHeight: 30,
                            ),
                            onPressed: () async {
                              await _deleteChatConfirmed(chat);
                              onChanged?.call();
                            },
                          ),
                          PopupMenuButton<String>(
                            tooltip: en ? 'Manage chat' : 'إدارة المحادثة',
                            icon: const Icon(Icons.more_vert_rounded, size: 17),
                            onSelected: (action) async {
                              if (action == 'continue') {
                                if (closeOnSelect) Navigator.of(context).pop();
                                _openChat(chat.id);
                                return;
                              } else if (action == 'pin') {
                                await _togglePinChat(chat);
                              } else if (action == 'rename') {
                                await _renameChatDialog(chat);
                              } else if (action == 'delete') {
                                await _deleteChatConfirmed(chat);
                              }
                              onChanged?.call();
                            },
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: 'continue',
                                child: Text(en
                                    ? 'Continue chat'
                                    : 'مواصلة المحادثة'),
                              ),
                              PopupMenuItem(
                                value: 'pin',
                                child: Text(chat.isPinned
                                    ? (en ? 'Unpin' : 'إلغاء التثبيت')
                                    : (en ? 'Pin to top' : 'تثبيت في الأعلى')),
                              ),
                              PopupMenuItem(
                                value: 'rename',
                                child: Text(en ? 'Rename' : 'إعادة التسمية'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text(
                                  en ? 'Delete chat' : 'حذف المحادثة',
                                  style: const TextStyle(color: Color(0xFFF28B82)),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      onTap: () {
                        if (closeOnSelect) Navigator.of(context).pop();
                        _openChat(chat.id);
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      );
  }

  Widget _buildWelcome() {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final isLight = palette.isLight;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutCubic,
            builder: (context, value, child) => Opacity(
              opacity: value,
              child: Transform.translate(
                offset: Offset(0, 14 * (1 - value)),
                child: child,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const GeminiSparkleIcon(size: 52, glow: true),
                const SizedBox(height: 18),
                ShaderMask(
                  shaderCallback: (bounds) => LinearGradient(
                    colors: isLight
                        ? const [
                            Color(0xFF1D4ED8),
                            Color(0xFF6D28D9),
                            Color(0xFF0E7490),
                          ]
                        : const [
                            Color(0xFF38BDF8),
                            Color(0xFFA78BFA),
                            Color(0xFFF472B6),
                            Color(0xFFA8C7FA),
                          ],
                  ).createShader(bounds),
                  child: Text(
                    en ? "Welcome, I'm Tobi" : 'مرحباً بك، أنا توبي',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          height: 1.25,
                        ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  en
                      ? (DateTime.now().hour < 12
                          ? 'Good morning — what shall we build or learn today?'
                          : DateTime.now().hour < 18
                              ? 'How can I help you today?'
                              : 'Good evening — ready for a calm focus session?')
                      : (DateTime.now().hour < 12
                          ? 'صباح الخير — ماذا ننجز أو نتعلم اليوم؟'
                          : DateTime.now().hour < 18
                              ? 'كيف يمكنني مساعدتك اليوم؟'
                              : 'مساء الخير — جاهز لجلسة إنجاز أو مراجعة هادئة؟'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w500,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildConversation() {
    final activeRoom = _activeSharedRoom;
    if (activeRoom != null) {
      final sharedMsgs = activeRoom.messages
          .map((m) => _ChatMessage(
                text: m.content,
                isUser: m.isUser,
                senderName: m.senderName,
                isNote: m.isNote,
                replyToName: m.replyToName,
              ))
          .toList(growable: false);
      return _buildMessageList(sharedMsgs);
    }
    final chatId = _selectedChatId;
    if (_chatStore == null || chatId == null) {
      return (_messages.isEmpty && !_savingMessage)
          ? _buildWelcome()
          : _buildMessageList(_messages);
    }

    return StreamBuilder<List<StoredChatMessage>>(
      stream: _streamForChat(chatId),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          final fallbackCached = _cachedStoredMessagesByChatId[chatId];
          if (fallbackCached != null) {
            return _buildMessageList([
              ...fallbackCached,
              ...(_localMediaTurnMessages[chatId] ?? const <_ChatMessage>[]),
            ]);
          }
          return Center(
            child: Text(AppPreferencesController.instance.isEnglish
                ? 'Could not load chat messages.'
                : 'تعذر تحميل رسائل المحادثة.'),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          final cached = _cachedStoredMessagesByChatId[chatId];
          if (cached != null) {
            return _buildMessageList([
              ...cached,
              ...(_localMediaTurnMessages[chatId] ?? const <_ChatMessage>[]),
            ]);
          }
          if (_savingMessage) {
            return _buildMessageList(
              _localMediaTurnMessages[chatId] ?? const <_ChatMessage>[],
            );
          }
          return const Center(child: CircularProgressIndicator());
        }
        final stored = (snapshot.data ?? const <StoredChatMessage>[])
            .map((message) => _ChatMessage(
                  text: message.text,
                  isUser: message.isUser,
                ))
            .toList();
        _cachedStoredMessagesByChatId[chatId] = stored;
        final extra = _localMediaTurnMessages[chatId] ?? const <_ChatMessage>[];
        final messages = [...stored, ...extra];
        return _buildMessageList(messages);
      },
    );
  }

  Widget _buildMessageList(List<_ChatMessage> messages) {
    final showPending = _savingMessage && _pendingQuestion != null;
    final extraCount = showPending ? (_sharedRoomAskAi || _activeSharedRoom == null ? 2 : 1) : 0;
    final activeRoom = _activeSharedRoom;
    final en = AppPreferencesController.instance.isEnglish;
    return Column(
      children: [
        if (activeRoom != null)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 2),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: _sp.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: _accentColor.withValues(alpha: 0.45),
              ),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: activeRoom.allowContinue
                            ? GeminiPalette.green
                            : _sp.textMuted,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        en
                            ? 'Live Room: ${activeRoom.title}'
                            : 'غرفة مشتركة: ${activeRoom.title}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: _sp.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final p in activeRoom.participants.take(4))
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: _sp.chipFill,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: _sp.hairline),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: _senderBadgeColor(p),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              p,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: _sp.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ActionChip(
                      avatar: Icon(Icons.person_rounded, size: 14, color: _accentColor),
                      label: Text(
                        en ? 'Name: $_currentSenderLabel' : 'اسمي: $_currentSenderLabel',
                        style: TextStyle(fontSize: 11, color: _sp.textPrimary),
                      ),
                      backgroundColor: _sp.surfaceHigh,
                      side: BorderSide(color: _sp.hairline),
                      visualDensity: VisualDensity.compact,
                      onPressed: _editSharedNameDialog,
                    ),
                    ActionChip(
                      avatar: Icon(Icons.close_rounded, size: 14, color: _sp.textMuted),
                      label: Text(
                        en ? 'Exit Sync' : 'خروج من الغرفة',
                        style: TextStyle(fontSize: 11, color: _sp.textSecondary),
                      ),
                      backgroundColor: _sp.surfaceHigh,
                      side: BorderSide(color: _sp.hairline),
                      visualDensity: VisualDensity.compact,
                      onPressed: _leaveSharedRoom,
                    ),
                  ],
                ),
              ],
            ),
          ),
        if (messages.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.end,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () {
                      final en = AppPreferencesController.instance.isEnglish;
                      showShareChatDialog(
                        context,
                        chatId: _selectedChatId ?? 'local_${DateTime.now().millisecondsSinceEpoch}',
                        title: activeRoom?.title ?? (en ? 'Tobi Conversation' : 'محادثة توبي'),
                        senderName: _currentSenderLabel,
                        existingShare: activeRoom,
                        onActivateRoom: _activateSharedRoom,
                        onRevoked: _leaveSharedRoom,
                        messages: [
                          for (final m in messages)
                            {
                              'role': m.isUser ? 'user' : 'assistant',
                              'content': m.text,
                              if (m.senderName != null && m.senderName!.isNotEmpty)
                                'sender_name': m.senderName!,
                            },
                        ],
                      );
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: _sp.surfaceHigh,
                      foregroundColor: _accentColor,
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.qr_code_2_rounded, size: 16),
                    label: Text(
                      activeRoom != null
                          ? (en ? 'Team QR & Link' : 'QR ودعوة الفريق')
                          : (en ? 'Share + QR' : 'مشاركة + QR'),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: _exportingChatPdf
                        ? null
                        : () => _exportTextAsPdf(
                              title: AppPreferencesController.instance.isEnglish
                                  ? 'Tobi Chat Transcript'
                                  : 'سجل محادثة توبي',
                              filename: 'tobi_conversation',
                              sections: [
                                for (var i = 0; i < messages.length; i++)
                                  {
                                    'heading': messages[i].isUser
                                        ? (AppPreferencesController.instance.isEnglish
                                            ? 'User Question #${i + 1}'
                                            : 'سؤال المستخدم #${i + 1}')
                                        : (AppPreferencesController.instance.isEnglish
                                            ? 'Tobi Answer'
                                            : 'إجابة توبي'),
                                    'expression': '',
                                    'body': messages[i].text,
                                  },
                              ],
                            ),
                    style: FilledButton.styleFrom(
                      backgroundColor: GeminiPalette.surfaceHigh,
                      foregroundColor: GeminiPalette.blueAccent,
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                    label: Text(_exportingChatPdf
                        ? (AppPreferencesController.instance.isEnglish
                            ? 'Exporting...'
                            : 'جارٍ التصدير...')
                        : (AppPreferencesController.instance.isEnglish
                            ? 'Export PDF'
                            : 'تصدير المحادثة PDF')),
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
          ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            itemCount: messages.length + extraCount,
            itemBuilder: (context, index) => FadeSlideIn(
              key: ValueKey('chat_msg_$index'),
              animate: index >= messages.length - 2,
              duration: const Duration(milliseconds: 260),
              offset: const Offset(0, 12),
              child: Builder(builder: (context) {
              if (showPending && index == messages.length) {
                return Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 620),
                    margin: const EdgeInsets.only(bottom: 18),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 13),
                    decoration: BoxDecoration(
                      color: _sp.surfaceHigh,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _pendingQuestion!,
                      style: TextStyle(color: _sp.textPrimary),
                    ),
                  ),
                );
              }
              if (showPending && index == messages.length + 1) {
                final liveText = _streamingReplyText;
                if (liveText != null && liveText.isNotEmpty) {
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 740),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 22),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        decoration: BoxDecoration(
                          color: _sp.isLight
                              ? Colors.white
                              : GeminiPalette.surface.withValues(alpha: 0.72),
                          borderRadius:
                              BorderRadius.circular(_themeConfig.bubbleRadius),
                          border: Border.all(
                            color: _accentColor.withValues(alpha: 0.55),
                          ),
                        ),
                        child: Row(
                          textDirection: TextDirection.ltr,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(top: 2),
                              child: GeminiSparkleIcon(size: 26),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    AppPreferencesController.instance.isEnglish
                                        ? 'Tobi is writing live...'
                                        : 'توبي يكتب مباشرة...',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: _accentColor,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '$liveText ▋',
                                    textDirection: _dirFor(liveText),
                                    textAlign: TextAlign.start,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyLarge
                                        ?.copyWith(
                                          height: 1.68,
                                          color: _sp.textPrimary,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }
                return _AssistantThinkingTile(accentColor: _accentColor);
              }

              final message = messages[index];
        if (message.isUser) {
          return Align(
            alignment: AlignmentDirectional.centerStart,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 620),
              margin: EdgeInsets.only(bottom: AppPreferencesController.instance.compactMessages ? 10 : 18),
              padding: EdgeInsets.symmetric(
                horizontal: AppPreferencesController.instance.compactMessages ? 14 : 18,
                vertical: AppPreferencesController.instance.compactMessages ? 9 : 13,
              ),
              decoration: BoxDecoration(
                color: TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode).surfaceHigh,
                borderRadius: BorderRadius.circular(_themeConfig.bubbleRadius),
                border: Border.all(
                  color: TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode).hairline.withValues(alpha: 0.65),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (message.senderName != null &&
                      message.senderName!.trim().isNotEmpty) ...[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(
                          radius: 9,
                          backgroundColor:
                              _senderBadgeColor(message.senderName!),
                          child: Text(
                            message.senderName!.trim().characters.first.toUpperCase(),
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          message.senderName!.trim(),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: _accentColor,
                          ),
                        ),
                        if (message.isNote) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: _sp.surface,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: _sp.hairline),
                            ),
                            child: Text(
                              AppPreferencesController.instance.isEnglish
                                  ? 'Team note'
                                  : 'ملاحظة للفريق',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: _sp.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                  ],
                  if (message.attachmentLabel != null) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: GeminiPalette.surface,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.description_rounded,
                            size: 14,
                            color: GeminiPalette.blueAccent,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              message.attachmentLabel!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: GeminiPalette.blueAccent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  Text(
                    message.text,
                    style: TextStyle(
                      color: TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode).textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        final isSynthesizing = _synthesizingMessageKey == index;
        final isPlaying = _playingMessageKey == index;

        return Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 740),
            child: Container(
              margin: const EdgeInsets.only(bottom: 22),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: _sp.isLight
                    ? Colors.white
                    : GeminiPalette.surface.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(_themeConfig.bubbleRadius),
                border: Border.all(
                  color: _sp.hairline.withValues(alpha: _sp.isLight ? 0.9 : 0.45),
                ),
                boxShadow: _sp.isLight
                    ? [
                        BoxShadow(
                          color: const Color(0xFF0F172A).withValues(alpha: 0.05),
                          blurRadius: 14,
                          offset: const Offset(0, 5),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                textDirection: TextDirection.ltr,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: GeminiSparkleIcon(size: 26),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'توبي',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: GeminiPalette.blueAccent,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: GeminiPalette.green,
                                shape: BoxShape.circle,
                              ),
                            ),
                            if (message.replyToName != null &&
                                message.replyToName!.trim().isNotEmpty) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: _sp.surfaceHigh,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: _sp.hairline),
                                ),
                                child: Text(
                                  AppPreferencesController.instance.isEnglish
                                      ? 'For: ${message.replyToName}'
                                      : 'ردّاً على: ${message.replyToName}',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: _sp.textMuted,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          message.text,
                          textDirection: _dirFor(message.text),
                          textAlign: TextAlign.start,
                          style: Theme.of(context)
                              .textTheme
                              .bodyLarge
                              ?.copyWith(
                                height: 1.68,
                                color: _sp.textPrimary,
                              ),
                        ),
                        const SizedBox(height: 10),
                        Builder(
                          builder: (context) {
                            final artifact = message.editedArtifact ??
                                _artifactsByReplyText[message.text];
                            final launchAction = message.launchAction ??
                                _actionsByReplyText[message.text];
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (artifact != null) ...[
                                  if (artifact.isImage)
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(14),
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(maxHeight: 280),
                                        child: Image.memory(
                                          artifact.bytes,
                                          fit: BoxFit.contain,
                                        ),
                                      ),
                                    ),
                                  if (artifact.previewText != null &&
                                      artifact.previewText!.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      constraints: const BoxConstraints(maxHeight: 150),
                                      decoration: BoxDecoration(
                                        color: GeminiPalette.canvas,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: GeminiPalette.hairline,
                                        ),
                                      ),
                                      child: SingleChildScrollView(
                                        child: SelectableText(
                                          artifact.previewText!,
                                          textDirection: TextDirection.rtl,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: GeminiPalette.textSecondary,
                                            height: 1.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  Directionality(
                                    textDirection: TextDirection.rtl,
                                    child: Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        FilledButton.tonalIcon(
                                          onPressed: () => _saveArtifactBytes(artifact),
                                          style: FilledButton.styleFrom(
                                            backgroundColor: GeminiPalette.activePill,
                                            foregroundColor: GeminiPalette.activePillInk,
                                          ),
                                          icon: const Icon(Icons.download_rounded, size: 17),
                                          label: Text('تنزيل (${artifact.filename})'),
                                        ),
                                        if (artifact.isImage)
                                          OutlinedButton.icon(
                                            onPressed: () {
                                              setState(() {
                                                _attachedFileName = artifact.filename;
                                                _attachedFileFormat = 'PNG';
                                                _attachedFileBytes = artifact.bytes;
                                                _attachedFileContent =
                                                    '[صورة جاهزة للتعديل: ${artifact.filename}]';
                                                _attachEditMode = true;
                                              });
                                              _showMessage(
                                                'تم تجهيز الصورة لمواصلة التعديل عليها!',
                                              );
                                            },
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: GeminiPalette.blueAccent,
                                              side: const BorderSide(
                                                color: GeminiPalette.hairline,
                                              ),
                                            ),
                                            icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                                            label: const Text('تعديل إضافي عليها'),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                ],
                                if (launchAction != null) ...[
                                  Directionality(
                                    textDirection: TextDirection.rtl,
                                    child: Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        FilledButton.icon(
                                          onPressed: () => _launchReplyAction(
                                            launchAction,
                                            notifySuccess: true,
                                          ),
                                          style: FilledButton.styleFrom(
                                            backgroundColor: GeminiPalette.blueAccent,
                                            foregroundColor: GeminiPalette.blueInk,
                                          ),
                                          icon: Icon(
                                            launchAction.type == 'set_alarm' ||
                                                    launchAction.type == 'set_timer'
                                                ? Icons.alarm_rounded
                                                : launchAction.type == 'device_control'
                                                    ? Icons.touch_app_rounded
                                                    : Icons.open_in_new_rounded,
                                            size: 17,
                                          ),
                                          label: Text(
                                            launchAction.type == 'set_alarm' ||
                                                    launchAction.type == 'set_timer'
                                                ? (launchAction.label.startsWith('ضبط')
                                                    ? '${launchAction.label} الآن'
                                                    : 'ضبط ${launchAction.label} الآن')
                                                : launchAction.type == 'device_control'
                                                    ? 'تنفيذ: ${launchAction.label}'
                                                    : 'افتح ${launchAction.label} الآن',
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                ],
                              ],
                            );
                          },
                        ),
                        Directionality(
                          textDirection: TextDirection.rtl,
                          child: Wrap(
                            spacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              ActionChip(
                                avatar: isSynthesizing
                                    ? const SizedBox.square(
                                        dimension: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Icon(
                                        isPlaying
                                            ? Icons.stop_circle_rounded
                                            : Icons.volume_up_rounded,
                                        size: 16,
                                        color: GeminiPalette.blueAccent,
                                      ),
                                label: Text(
                                  isSynthesizing
                                      ? (AppPreferencesController.instance.isEnglish
                                          ? 'Preparing...'
                                          : 'جارٍ التحضير...')
                                      : isPlaying
                                          ? (AppPreferencesController.instance.isEnglish
                                              ? 'Stop'
                                              : 'إيقاف')
                                          : (AppPreferencesController.instance.isEnglish
                                              ? 'Listen (${_selectedVoice.localizedName(true)})'
                                              : 'استماع (${_selectedVoice.name})'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: _sp.textPrimary,
                                  ),
                                ),
                                backgroundColor: _sp.surfaceHigh,
                                side: BorderSide(
                                  color: _sp.hairline,
                                ),
                                onPressed: () =>
                                    _toggleSpeakMessage(index, message.text),
                              ),
                              ActionChip(
                                avatar: const Icon(
                                  Icons.picture_as_pdf_rounded,
                                  size: 16,
                                  color: GeminiPalette.blueAccent,
                                ),
                                label: Text(
                                  AppPreferencesController.instance.isEnglish
                                      ? 'Export PDF'
                                      : 'تصدير PDF',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: _sp.textPrimary,
                                  ),
                                ),
                                backgroundColor: _sp.surfaceHigh,
                                side: BorderSide(
                                  color: _sp.hairline,
                                ),
                                onPressed: _exportingChatPdf
                                    ? null
                                    : () => _exportTextAsPdf(
                                          title: AppPreferencesController.instance.isEnglish
                                              ? 'Tobi Formatted Answer'
                                              : 'إجابة توبي المنسّقة',
                                          filename: 'tobi_reply',
                                          sections: [
                                            {
                                              'heading': AppPreferencesController
                                                      .instance.isEnglish
                                                  ? 'Answer & Explanation'
                                                  : 'نص الشرح والإجابة',
                                              'expression': '',
                                              'body': message.text,
                                            },
                                          ],
                                        ),
                              ),
                              ActionChip(
                                avatar: Icon(
                                  Icons.edit_note_rounded,
                                  size: 16,
                                  color: _accentColor,
                                ),
                                label: Text(
                                  AppPreferencesController.instance.isEnglish
                                      ? 'Canvas'
                                      : 'الكانفاس',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode).textPrimary,
                                  ),
                                ),
                                backgroundColor: TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode).surfaceHigh,
                                side: BorderSide(
                                  color: TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode).hairline,
                                ),
                                onPressed: () => _openLiveCanvas(
                                  AppPreferencesController.instance.isEnglish
                                      ? 'Tobi Answer Canvas'
                                      : 'تحرير إجابة توبي',
                                  message.text,
                                ),
                              ),
                              ActionChip(
                                avatar: const Icon(Icons.bookmark_add_outlined, size: 15, color: Color(0xFFF59E0B)),
                                label: Text(
                                  AppPreferencesController.instance.isEnglish ? 'Save' : 'حفظ',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode).textPrimary,
                                  ),
                                ),
                                backgroundColor: TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode).surfaceHigh,
                                side: BorderSide(color: TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode).hairline),
                                onPressed: () async {
                                  await BookmarksStore.add(message.text);
                                  if (mounted) {
                                    _showMessage(AppPreferencesController.instance.isEnglish ? 'Pinned to Bookmarks!' : 'تم تثبيت الإجابة في المحفوظات!');
                                  }
                                },
                              ),
                              ActionChip(
                                avatar: const Icon(Icons.menu_book_rounded, size: 15, color: Color(0xFF38BDF8)),
                                label: Text(
                                  AppPreferencesController.instance.isEnglish ? 'Explain' : 'قاموس',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode).textPrimary,
                                  ),
                                ),
                                backgroundColor: TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode).surfaceHigh,
                                side: BorderSide(color: TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode).hairline),
                                onPressed: () => showExplainSelectionSheet(
                                  context,
                                  selectedText: message.text,
                                  onAskInChat: (q) {
                                    _messageController.text = q;
                                    _sendMessage();
                                  },
                                  onSpeak: (t) => _speakMessage(t.hashCode, t),
                                ),
                              ),
                              if (extractCodeBlocks(message.text).isNotEmpty)
                                ActionChip(
                                  avatar: const Icon(Icons.code_rounded, size: 15, color: Color(0xFF10B981)),
                                  label: Text(
                                    AppPreferencesController.instance.isEnglish ? 'Code' : 'الأكواد',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode).textPrimary,
                                    ),
                                  ),
                                  backgroundColor: TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode).surfaceHigh,
                                  side: BorderSide(color: TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode).hairline),
                                  onPressed: () => showCodeSandboxSheet(
                                    context,
                                    blocks: extractCodeBlocks(message.text),
                                  ),
                                ),
                              if (extractChartDataFromText(message.text).isNotEmpty)
                                ActionChip(
                                  avatar: const Icon(Icons.bar_chart_rounded, size: 15, color: Color(0xFF818CF8)),
                                  label: Text(
                                    AppPreferencesController.instance.isEnglish ? 'Chart' : 'رسم بياني',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode).textPrimary,
                                    ),
                                  ),
                                  backgroundColor: TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode).surfaceHigh,
                                  side: BorderSide(color: TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode).hairline),
                                  onPressed: () => showChartDialog(
                                    context,
                                    extractChartDataFromText(message.text),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
            })),
          ),
          PositionedDirectional(
            end: 18,
            bottom: 10,
            child: IgnorePointer(
              ignoring: !_showJumpToBottom,
              child: AnimatedScale(
                scale: _showJumpToBottom ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutBack,
                child: IconButton.filledTonal(
                  tooltip: AppPreferencesController.instance.isEnglish
                      ? 'Jump to latest'
                      : 'الانتقال لآخر رسالة',
                  onPressed: _scrollToBottom,
                  icon: const Icon(Icons.arrow_downward_rounded),
                ),
              ),
            ),
          ),
            ],
          ),
        ),
      ],
    );
  }

  PopupMenuItem<String> _composerMenuItem(
    String value,
    IconData icon,
    String label,
    TobiSurfaceColors palette,
  ) =>
      PopupMenuItem<String>(
        value: value,
        child: Row(
          children: [
            Icon(icon, size: 18, color: _accentColor),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _buildComposerMoreMenu() {
    final en = AppPreferencesController.instance.isEnglish;
    final palette = TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode);
    return PopupMenuButton<String>(
      tooltip: en ? 'More options' : 'خيارات إضافية',
      color: palette.surface,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.hairline),
      ),
      onSelected: (v) {
        switch (v) {
          case 'prompts':
            _openPromptLibrary();
          case 'tools':
            _openSuperToolsHub();
          case 'slash':
            _messageController.value = const TextEditingValue(
              text: '/',
              selection: TextSelection.collapsed(offset: 1),
            );
          case 'incognito':
            _toggleIncognitoMode(!_incognitoMode);
        }
      },
      itemBuilder: (_) => [
        _composerMenuItem('prompts', Icons.auto_stories_rounded,
            en ? 'Prompt Library' : 'مكتبة القوالب', palette),
        _composerMenuItem('tools', Icons.widgets_rounded,
            en ? 'Super Tools Suite' : 'منصة الأدوات المتقدمة', palette),
        _composerMenuItem('slash', Icons.keyboard_command_key_rounded,
            en ? 'Slash commands (/)' : 'أوامر سريعة (/)', palette),
        const PopupMenuDivider(),
        CheckedPopupMenuItem<String>(
          value: 'incognito',
          checked: _incognitoMode,
          child: Text(
            en ? 'Incognito chat' : 'محادثة خاصة (لا تُحفظ)',
            style: TextStyle(color: palette.textPrimary, fontSize: 13),
          ),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: _incognitoMode
                ? const Color(0xFF818CF8).withValues(alpha: 0.7)
                : palette.hairline,
          ),
          color: _incognitoMode
              ? const Color(0xFF818CF8).withValues(alpha: 0.16)
              : Colors.transparent,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _incognitoMode ? Icons.visibility_off_rounded : Icons.more_horiz_rounded,
              size: 15,
              color: _incognitoMode ? const Color(0xFF818CF8) : palette.textSecondary,
            ),
            const SizedBox(width: 5),
            Text(
              en ? 'More' : 'المزيد',
              style: TextStyle(fontSize: 11, color: palette.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildComposerVoiceOrEnhance() {
    final en = AppPreferencesController.instance.isEnglish;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _messageController,
      builder: (context, value, _) {
        final hasText = value.text.trim().isNotEmpty;
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: ScaleTransition(scale: anim, child: child),
          ),
          child: hasText
              ? IconButton(
                  key: const ValueKey('composer_enhance'),
                  tooltip: en
                      ? 'Enhance prompt with AI'
                      : 'تحسين السؤال بالذكاء الاصطناعي',
                  visualDensity: VisualDensity.compact,
                  color: _accentColor,
                  onPressed: _enhancingPrompt ? null : _enhanceComposerPrompt,
                  icon: _enhancingPrompt
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_fix_high_rounded, size: 20),
                )
              : IconButton(
                  key: const ValueKey('composer_live'),
                  tooltip: en
                      ? 'Live Voice Mode'
                      : 'وضع الصوت المباشر التفاعلي',
                  visualDensity: VisualDensity.compact,
                  color: _accentColor,
                  onPressed: _savingMessage ? null : _openLiveVoiceMode,
                  icon: const Icon(Icons.graphic_eq_rounded, size: 21),
                ),
        );
      },
    );
  }

  Widget _buildComposer() {
    final mins = (_recordingSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (_recordingSeconds % 60).toString().padLeft(2, '0');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_isRecording || _transcribingMic)
            Builder(
              builder: (context) {
                final en = AppPreferencesController.instance.isEnglish;
                Widget buildLangChip(String mode, String label) {
                  final selected = _micLanguageMode == mode;
                  return ChoiceChip(
                    label: Text(
                      label,
                      style: const TextStyle(fontSize: 11, height: 1.25),
                    ),
                    selected: selected,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 1),
                    labelPadding: const EdgeInsets.symmetric(horizontal: 3),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    selectedColor: _accentColor.withValues(alpha: 0.28),
                    backgroundColor: Colors.white.withValues(alpha: 0.06),
                    side: BorderSide(
                      color: selected
                          ? _accentColor.withValues(alpha: 0.75)
                          : Colors.white.withValues(alpha: 0.14),
                    ),
                    labelStyle: TextStyle(
                      color: selected
                          ? Colors.white
                          : const Color(0xFFCBD5E1),
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                    onSelected: (_) => _setMicLanguageMode(mode),
                  );
                }

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: _isRecording
                        ? const Color(0xFF2D1521)
                        : const Color(0xFF17243F),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: _isRecording
                          ? const Color(0xFFF43F5E).withValues(alpha: 0.65)
                          : _accentColor.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            _isRecording
                                ? Icons.mic_rounded
                                : Icons.auto_awesome_rounded,
                            size: 18,
                            color: _isRecording
                                ? const Color(0xFFF43F5E)
                                : _accentColor,
                          ),
                          const SizedBox(width: 8),
                          if (_isRecording) ...[
                            ValueListenableBuilder<double>(
                              valueListenable: _micLevelNotifier,
                              builder: (context, level, _) {
                                const factors = [
                                  0.35,
                                  0.65,
                                  0.9,
                                  1.0,
                                  0.78,
                                  0.95,
                                  0.68,
                                  0.85,
                                  0.52,
                                  0.38,
                                ];
                                return Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    for (final f in factors)
                                      AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 90),
                                        width: 3,
                                        height: 5 +
                                            (level * f * 17)
                                                .clamp(1.0, 18.0),
                                        margin: const EdgeInsets.symmetric(
                                            horizontal: 1.2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF43F5E),
                                          borderRadius:
                                              BorderRadius.circular(99),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: Text(
                              _isRecording
                                  ? 'أستمع إليك وأكتب مباشرة... ($mins:$secs)'
                                  : (en
                                      ? 'Refining accuracy & inserting text...'
                                      : 'جارٍ تحسين الدقة وإدراج النص...'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.2,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFF8FAFC),
                              ),
                            ),
                          ),
                          if (_isRecording && _liveUpdatingBadge)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFF064E3B),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(
                                  color: const Color(0xFF34D399)
                                      .withValues(alpha: 0.7),
                                ),
                              ),
                              child: Text(
                                en ? 'Live' : 'يكتب...',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF6EE7B7),
                                ),
                              ),
                            )
                          else if (!_isRecording)
                            const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                        ],
                      ),
                      if (_isRecording) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          alignment: WrapAlignment.spaceBetween,
                          children: [
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                buildLangChip(
                                    'ar', en ? 'All Arabic' : 'كل اللهجات'),
                                buildLangChip('auto', en ? 'Auto' : 'تلقائي'),
                                buildLangChip('en', 'EN'),
                                FilterChip(
                                  label: Text(
                                    en ? 'Auto-send' : 'إرسال تلقائي',
                                    style: const TextStyle(
                                        fontSize: 11, height: 1.25),
                                  ),
                                  selected: _micAutoSend,
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 1),
                                  labelPadding:
                                      const EdgeInsets.symmetric(horizontal: 3),
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  selectedColor: const Color(0xFF19352B),
                                  checkmarkColor: const Color(0xFF4ADE80),
                                  onSelected: (v) =>
                                      setState(() => _micAutoSend = v),
                                ),
                              ],
                            ),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                TextButton(
                                  onPressed: _cancelMicRecording,
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 6),
                                  ),
                                  child: Text(
                                    en ? 'Cancel' : 'إلغاء',
                                    style: const TextStyle(
                                        color: Color(0xFFFCA5A5)),
                                  ),
                                ),
                                FilledButton.tonal(
                                  onPressed: _toggleMicRecording,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFFF43F5E),
                                    foregroundColor: Colors.white,
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 6),
                                  ),
                                  child: Text(
                                    en ? 'Stop & Insert' : 'إيقاف وإدراج النص',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          if (_attachedFileName != null || _readingAttachment)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF15223B),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: _accentColor.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                children: [
                  if (_attachedFileBytes != null && _isAttachedImage)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.memory(
                          _attachedFileBytes!,
                          width: 34,
                          height: 34,
                          fit: BoxFit.cover,
                        ),
                      ),
                    )
                  else
                    Icon(
                      _isAttachedVideo
                          ? Icons.movie_creation_rounded
                          : Icons.description_rounded,
                      size: 18,
                      color: _accentColor,
                    ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _readingAttachment
                          ? (AppPreferencesController.instance.isEnglish
                              ? 'Reading and preparing file...'
                              : 'جاري قراءة وتجهيز الملف...')
                          : '$_attachedFileName (${_attachedFileFormat ?? "FILE"})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFFF8FAFC),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (!_readingAttachment && _attachedFileBytes != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: FilterChip(
                        label: Text(
                          AppPreferencesController.instance.isEnglish
                              ? 'AI Edit'
                              : 'تعديل بالـ AI',
                          style: const TextStyle(fontSize: 11.5, height: 1.3),
                        ),
                        selected: _attachEditMode,
                        selectedColor: const Color(0xFF19352B),
                        checkmarkColor: const Color(0xFF4ADE80),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onSelected: (v) => setState(() => _attachEditMode = v),
                      ),
                    ),
                  if (_readingAttachment)
                    const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    IconButton(
                      tooltip: AppPreferencesController.instance.isEnglish
                          ? 'Remove file'
                          : 'إزالة الملف',
                      visualDensity: VisualDensity.compact,
                      onPressed: _clearAttachment,
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                ],
              ),
            ),
          if (_deepThinkingNote != null && _savingMessage)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Icon(Icons.psychology_alt_rounded, size: 15, color: _accentColor),
                  const SizedBox(width: 6),
                  Text(
                    _deepThinkingNote!,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: _accentColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          if (_slashSuggestions.isNotEmpty)
            SlashCommandPopup(
              commands: _slashSuggestions,
              onSelect: _applySlashCommand,
            ),
          if (_incognitoMode)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF818CF8).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF818CF8).withValues(alpha: 0.45)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.visibility_off_rounded, size: 15, color: Color(0xFF818CF8)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      AppPreferencesController.instance.isEnglish
                          ? 'Incognito Chat — ephemeral & not saved to history'
                          : 'محادثة خاصة — مؤقتة ولا تُحفظ في السجل',
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF818CF8), fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          if (!_incognitoMode && _messages.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: ChatFoldersBar(
                activeFolderId: _activeFolderId,
                onSelectFolder: (f) => setState(() {
                  _activeFolderId = f.id;
                  _activeFolderHint = f.systemPromptHint;
                }),
              ),
            ),
          GlassSurface(
            borderRadius: 28,
            tintColor: TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode).surface,
            highlightColor: _isRecording
                ? GeminiPalette.coralRed
                : TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode).hairline,
            opacity: 1.0,
            borderOpacity: _isRecording ? 0.85 : 0.78,
            padding: const EdgeInsetsDirectional.only(
                start: 16, end: 10, top: 8, bottom: 8),
            child: Builder(
              builder: (context) {
                final palette = TobiSurfaceColors.of(
                    AppPreferencesController.instance.isLightMode);
                final textField = Focus(
                  onKeyEvent: _handleComposerKey,
                  child: TextField(
                    controller: _messageController,
                    style: TextStyle(color: palette.textPrimary),
                    minLines: 1,
                    maxLines: 5,
                    textInputAction: TextInputAction.newline,
                    decoration: InputDecoration(
                      hintText: AppPreferencesController.instance.isEnglish
                          ? 'Type or talk to Tobi...'
                          : 'اكتب أو تحدّث مع توبي بالعربية الفصحى...',
                      hintStyle: TextStyle(color: palette.textMuted),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                );
                final attachBtn = IconButton(
                  tooltip: AppPreferencesController.instance.isEnglish
                      ? 'Upload PDF or any file'
                      : 'رفع PDF أو أي ملف للشات',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                  color: _attachedFileName != null
                      ? _accentColor
                      : palette.textSecondary,
                  onPressed: _savingMessage ? null : _pickAndAttachAnyFile,
                  icon: const Icon(Icons.add_photo_alternate_outlined, size: 21),
                );
                final toolsBtn = IconButton(
                  tooltip: AppPreferencesController.instance.isEnglish
                      ? 'File Tools'
                      : 'أدوات الملفات',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                  color: palette.textSecondary,
                  onPressed: _savingMessage ? null : _openStudioSheet,
                  icon: const Icon(Icons.tune_rounded, size: 20),
                );
                final modePill = ChoiceChip(
                  avatar: Icon(
                    _deepMode ? Icons.psychology_alt_rounded : Icons.bolt_rounded,
                    size: 13.5,
                    color: _deepMode ? _accentColor : palette.textSecondary,
                  ),
                  label: Text(
                    _deepMode
                        ? (AppPreferencesController.instance.isEnglish
                            ? 'Deep Thinking'
                            : 'تفكير عميق')
                        : (AppPreferencesController.instance.isEnglish
                            ? 'Fast Mode'
                            : 'سريع'),
                    style: const TextStyle(fontSize: 11.2, height: 1.3),
                  ),
                  selected: _deepMode,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  labelPadding: const EdgeInsets.symmetric(horizontal: 3),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  selectedColor: _accentColor.withValues(alpha: 0.2),
                  side: BorderSide(
                    color: _deepMode
                        ? _accentColor.withValues(alpha: 0.6)
                        : palette.hairline,
                  ),
                  onSelected: (v) => setState(() => _deepMode = v),
                );
                final teamAiPill = _activeSharedRoom != null
                    ? ChoiceChip(
                        avatar: Icon(
                          _sharedRoomAskAi
                              ? Icons.auto_awesome_rounded
                              : Icons.groups_rounded,
                          size: 13.5,
                          color: _sharedRoomAskAi
                              ? _accentColor
                              : palette.textSecondary,
                        ),
                        label: Text(
                          _sharedRoomAskAi
                              ? (AppPreferencesController.instance.isEnglish
                                  ? 'Ask Tobi (Team)'
                                  : 'اسأل توبي مع الفريق')
                              : (AppPreferencesController.instance.isEnglish
                                  ? 'Team Note Only'
                                  : 'رسالة للفريق فقط'),
                          style: const TextStyle(fontSize: 11.2, height: 1.3),
                        ),
                        selected: !_sharedRoomAskAi,
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        labelPadding: const EdgeInsets.symmetric(horizontal: 3),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        selectedColor: _accentColor.withValues(alpha: 0.2),
                        side: BorderSide(color: palette.hairline),
                        onSelected: (v) => setState(() => _sharedRoomAskAi = !v),
                      )
                    : null;
                final voiceOrEnhanceBtn = _buildComposerVoiceOrEnhance();
                final micBtn = IconButton(
                  tooltip: _isRecording
                      ? (AppPreferencesController.instance.isEnglish
                          ? 'Stop & transcribe'
                          : 'إيقاف وكتابة الصوت')
                      : (AppPreferencesController.instance.isEnglish
                          ? 'Record voice'
                          : 'تسجيل الصوت بالمايك'),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                  color: _isRecording
                      ? GeminiPalette.coralRed
                      : palette.textSecondary,
                  onPressed: _savingMessage ? null : _toggleMicRecording,
                  icon: Icon(
                    _isRecording
                        ? Icons.stop_circle_rounded
                        : Icons.mic_none_rounded,
                    size: 21,
                  ),
                );
                final sendBtn = IconButton.filled(
                  tooltip: AppPreferencesController.instance.isEnglish
                      ? 'Send'
                      : 'إرسال',
                  style: IconButton.styleFrom(
                    backgroundColor: GeminiPalette.blueAccent,
                    foregroundColor: GeminiPalette.blueInk,
                  ),
                  onPressed: _savingMessage ? null : _sendMessage,
                  icon: const Icon(Icons.arrow_upward_rounded),
                );
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    textField,
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                attachBtn,
                                const SizedBox(width: 2),
                                toolsBtn,
                                const SizedBox(width: 6),
                                modePill,
                                const SizedBox(width: 6),
                                _buildComposerMoreMenu(),
                                if (teamAiPill != null) ...[
                                  const SizedBox(width: 6),
                                  teamAiPill,
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        voiceOrEnhanceBtn,
                        micBtn,
                        const SizedBox(width: 4),
                        sendBtn,
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTeamRoomTab(BuildContext context) {
    final en = AppPreferencesController.instance.isEnglish;
    final p = _sp;
    final activeRoom = _activeSharedRoom;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: p.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF38BDF8).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.groups_rounded,
                        color: Color(0xFF38BDF8),
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            en
                                ? 'Collaborative Team Room'
                                : 'غرفة العمل المشتركة',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: p.textPrimary,
                            ),
                          ),
                          Text(
                            en
                                ? 'Work with classmates or partners together in one Tobi chat'
                                : 'تحدّث مع زميلك وتوبي في محادثة واحدة متزامنة عبر الرابط أو QR',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: p.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                if (activeRoom != null) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: p.surfaceHigh,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _accentColor.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.circle,
                              size: 9,
                              color: GeminiPalette.green,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                activeRoom.title,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: p.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final member in activeRoom.participants)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  member,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: p.textPrimary,
                                  ),
                                ),
                                backgroundColor: p.chipFill,
                                side: BorderSide(color: p.hairline),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              onPressed: () => _switchTab(0, navId: 'chat'),
                              icon: const Icon(Icons.chat_bubble_rounded, size: 17),
                              label: Text(
                                en ? 'Open Room Chat' : 'فتح محادثة الغرفة',
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => showShareChatDialog(
                                context,
                                chatId: _selectedChatId ?? 'room_${activeRoom.token}',
                                title: activeRoom.title,
                                senderName: _currentSenderLabel,
                                existingShare: activeRoom,
                                onActivateRoom: _activateSharedRoom,
                                onRevoked: _leaveSharedRoom,
                                messages: const [],
                              ),
                              icon: const Icon(Icons.qr_code_2_rounded, size: 17),
                              label: Text(en ? 'QR & Invite' : 'QR ودعوة'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                FilledButton.icon(
                  onPressed: _joinSharedRoomByPrompt,
                  icon: const Icon(Icons.login_rounded, size: 18),
                  label: Text(
                    en
                        ? 'Join a Room via Link or Code'
                        : 'انضمام لغرفة عبر الرابط أو الرمز',
                  ),
                ),
                if (_messages.isNotEmpty || _selectedChatId != null) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () {
                      showShareChatDialog(
                        context,
                        chatId: _selectedChatId ??
                            'local_${DateTime.now().millisecondsSinceEpoch}',
                        title: en ? 'Team Project Chat' : 'محادثة مشروع مشتركة',
                        senderName: _currentSenderLabel,
                        existingShare: activeRoom,
                        onActivateRoom: _activateSharedRoom,
                        onRevoked: _leaveSharedRoom,
                        messages: [
                          for (final m in _messages)
                            {
                              'role': m.isUser ? 'user' : 'assistant',
                              'content': m.text,
                            },
                        ],
                      );
                    },
                    icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                    label: Text(
                      en
                          ? 'Share Current Chat as Room + QR'
                          : 'مشاركة المحادثة الحالية كغرفة + QR',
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

  Widget _buildSettingsTab(BuildContext context) {
    return TobiSettingsHub(
      accentColor: _accentColor,
      selectedVoiceId: _selectedVoiceId,
      autoSpeak: _autoSpeak,
      playbackRate: _playbackRate,
      previewingVoiceId: _previewingVoiceId,
      wakeWordEnabled: _themeConfig.wakeWordEnabled,
      isGuest: _isGuest,
      user: widget.user,
      onSelectVoice: (voiceId) async {
        setState(() => _selectedVoiceId = voiceId);
        try {
          await _voiceStore.saveVoiceId(voiceId);
        } catch (_) {}
      },
      onToggleAutoSpeak: (enabled) async {
        setState(() => _autoSpeak = enabled);
        try {
          await _voiceStore.saveAutoSpeak(enabled);
        } catch (_) {}
      },
      onChangeRate: (rate) async {
        setState(() => _playbackRate = rate);
        try {
          await _voiceStore.savePlaybackRate(rate);
        } catch (_) {}
      },
      onPreviewVoice: _previewVoice,
      onOpenThemeStudio: _openThemeStudio,
      onOpenLiveAssistant: _openLiveAssistant,
      onToggleWakeWord: _setWakeWordEnabled,
      onOpenProfile: _openProfileSheet,
      onOpenUrl: _appLauncher.openExternalUrl,
      onShareWhatsApp: _appLauncher.shareToWhatsApp,
      onShareEmail: _appLauncher.shareToEmail,
    );
  }
}

class _AssistantThinkingTile extends StatelessWidget {
  const _AssistantThinkingTile({required this.accentColor});

  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: GlassSurface(
          margin: const EdgeInsets.only(bottom: 18),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          borderRadius: 20,
          tintColor: GeminiPalette.surface,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            textDirection: TextDirection.rtl,
            children: [
              const GeminiSparkleIcon(size: 22, glow: true),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  AppPreferencesController.instance.isEnglish
                      ? 'Tobi is writing the reply...'
                      : 'يكتب الرد بالعربية الفصحى...',
                  style: TextStyle(
                    color: GeminiPalette.blueAccent,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              const TypingDots(color: GeminiPalette.blueAccent, size: 6),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChatEditedArtifact {
  const _ChatEditedArtifact({
    required this.filename,
    required this.bytes,
    required this.mimeType,
    this.isImage = false,
    this.isVideo = false,
    this.previewText,
  });

  final String filename;
  final Uint8List bytes;
  final String mimeType;
  final bool isImage;
  final bool isVideo;
  final String? previewText;
}

class _ChatMessage {
  const _ChatMessage({
    required this.text,
    required this.isUser,
    this.attachmentLabel,
    this.launchAction,
    this.editedArtifact,
    this.senderName,
    this.isNote = false,
    this.replyToName,
  });

  final String text;
  final bool isUser;
  final String? attachmentLabel;
  final ChatLaunchAction? launchAction;
  final _ChatEditedArtifact? editedArtifact;
  final String? senderName;
  final bool isNote;
  final String? replyToName;
}

class AccountMenuPanel extends StatelessWidget {
  const AccountMenuPanel({
    super.key,
    required this.email,
    required this.onSwitchAccount,
    required this.onSignOut,
    this.displayName = '',
    this.avatarBytes,
    this.onEditProfile,
  });

  final String email;
  final VoidCallback onSwitchAccount;
  final VoidCallback onSignOut;
  final String displayName;
  final Uint8List? avatarBytes;
  final VoidCallback? onEditProfile;

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final en = prefs.isEnglish;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border.all(color: palette.hairline),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            en ? 'Current Account' : 'الحساب الحالي',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: palette.textMuted,
                  fontWeight: FontWeight.w700,
                ),
          ),
            const SizedBox(height: 12),
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: const Color(0xFF1D2C4D),
                  backgroundImage:
                      avatarBytes != null ? MemoryImage(avatarBytes!) : null,
                  child: avatarBytes == null
                      ? const Icon(Icons.person_outline_rounded,
                          color: Color(0xFF6C8CFF))
                      : null,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (displayName.trim().isNotEmpty)
                        Text(
                          displayName.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            color: Color(0xFFF8FAFC),
                          ),
                        ),
                      Text(
                        email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textDirection: TextDirection.ltr,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                              color: displayName.trim().isNotEmpty
                                  ? const Color(0xFF94A3B8)
                                  : const Color(0xFFF8FAFC),
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (onEditProfile != null) ...[
              FilledButton.tonalIcon(
                onPressed: onEditProfile,
                icon: const Icon(Icons.manage_accounts_rounded),
                label: Text(AppPreferencesController.instance.isEnglish
                    ? 'Profile'
                    : 'الملف الشخصي'),
                style: FilledButton.styleFrom(
                    alignment: AlignmentDirectional.centerStart),
              ),
              const SizedBox(height: 6),
            ],
            FilledButton.tonalIcon(
              onPressed: onSwitchAccount,
              icon: const Icon(Icons.switch_account_outlined),
              label: Text(AppPreferencesController.instance.isEnglish
                  ? 'Switch Account'
                  : 'تبديل الحساب'),
              style: FilledButton.styleFrom(
                  alignment: AlignmentDirectional.centerStart),
            ),
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: onSignOut,
              icon: const Icon(Icons.logout_rounded),
              label: Text(AppPreferencesController.instance.isEnglish
                  ? 'Sign Out'
                  : 'تسجيل الخروج'),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFF87171),
                alignment: AlignmentDirectional.centerStart,
              ),
            ),
          ],
        ),
      );
  }
}

class SignInScreen extends StatelessWidget {
  const SignInScreen({
    super.key,
    this.initialMode = AuthEntryMode.choose,
  });

  final AuthEntryMode initialMode;

  @override
  Widget build(BuildContext context) {
    return TobiAuthGatewayScreen(
      initialMode: initialMode,
      onContinueAsGuest: () => Navigator.of(context).pop(),
      onAuthenticated: () => Navigator.of(context).pop(),
    );
  }
}
