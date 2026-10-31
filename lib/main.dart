import 'package:flutter/material.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

import 'chat/chat_store.dart';
import 'file_tools.dart';
import 'local_api.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LocalApiClient.instance.initialize();
  runApp(const TobiApp());
}

class TobiApp extends StatelessWidget {
  const TobiApp({super.key, this.home = const AccountGate()});

  final Widget home;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF18242A);
    const accent = Color(0xFFB8492E);

    return MaterialApp(
      title: 'Tobi',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: accent,
          surface: const Color(0xFFF7F8FA),
          onSurface: ink,
        ),
        scaffoldBackgroundColor: const Color(0xFFF7F8FA),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF7F8FA),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFE1E5EB)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFE1E5EB)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFB8492E), width: 1.5),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFB33A32)),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFB33A32), width: 1.5),
          ),
        ),
      ),
      home: home,
    );
  }
}

class AccountGate extends StatelessWidget {
  const AccountGate({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: LocalApiClient.instance,
      builder: (context, _) {
        return TobiHomeScreen(user: LocalApiClient.instance.currentUser);
      },
    );
  }
}

class TobiHomeScreen extends StatefulWidget {
  const TobiHomeScreen({
    super.key,
    this.user,
    this.enable3D = true,
    this.chatService = const LocalChatService(),
  });

  final LocalUser? user;
  final bool enable3D;
  final ChatService chatService;

  @override
  State<TobiHomeScreen> createState() => _TobiHomeScreenState();
}

class _TobiHomeScreenState extends State<TobiHomeScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final List<_ChatMessage> _messages = [];
  bool _savingMessage = false;
  String? _selectedChatId;

  bool get _isGuest => widget.user == null || widget.user!.isAnonymous;

  LocalChatStore? get _chatStore => _isGuest ? null : LocalChatStore();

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
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _startNewChat() {
    setState(() {
      _selectedChatId = null;
      _messages.clear();
    });
    Navigator.of(context).maybePop();
  }

  void _openChat(String chatId) {
    setState(() => _selectedChatId = chatId);
    Navigator.of(context).maybePop();
  }

  Future<void> _handleAccountAction(String action) async {
    await LocalApiClient.instance.signOut();
  }

  Future<void> _signInWithFacebook() async {
    _showMessage(
        'تسجيل الدخول الاجتماعي غير متاح حاليًا؛ استخدم البريد الإلكتروني.');
  }

  void _openEmailSignIn() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const SignInScreen()),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    setState(() => _savingMessage = true);
    try {
      final isGuest = _isGuest;
      final history = isGuest
          ? _messages
              .map((message) => ChatHistoryMessage(
                    role: message.isUser ? 'user' : 'assistant',
                    text: message.text,
                  ))
              .toList(growable: false)
          : const <ChatHistoryMessage>[];
      final reply = await widget.chatService.sendMessage(
        chatId: isGuest ? null : _selectedChatId,
        text: text,
        persist: !isGuest,
        translationLanguage: 'Arabic',
        history: history,
      );

      if (mounted) {
        setState(() {
          _selectedChatId = reply.chatId ?? _selectedChatId;
          if (isGuest) {
            _messages
              ..add(_ChatMessage(text: text, isUser: true))
              ..add(_ChatMessage(
                text: reply.translation,
                isUser: false,
              ));
          }
          _messageController.clear();
        });
        _scrollToBottom();
      }
    } on LocalApiException catch (error) {
      if (mounted) {
        final message = error.code == 'not-configured'
            ? 'عنوان خادم Tobi غير مضبوط عند تشغيل التطبيق.'
            : error.message.contains('GROQ_API_KEY')
                ? 'مفتاح Groq غير مضبوط على الخادم. تواصل مع مدير الخدمة.'
                : error.message.contains('Groq API quota')
                    ? 'تحقق من حدود استخدام حساب Groq.'
                    : error.code == 'resource-exhausted'
                        ? 'وصلت للحد اليومي للرسائل. حاول بكرة.'
                        : error.code == 'unavailable' &&
                                error.message.contains('local Ollama')
                            ? 'خادم Tobi متصل، لكن Ollama غير متاح. ثبّته وشغّله، ثم نزّل نموذج llama3.2.'
                            : error.code == 'unavailable'
                                ? 'تعذر الاتصال بخادم Tobi. تحقق من عنوان الخادم.'
                                : error.message;
        _showMessage(message);
      }
    } catch (_) {
      if (mounted) {
        _showMessage('تعذر الاتصال بخادم Tobi. تحقق من عنوانه وحاول مجدداً.');
      }
    } finally {
      if (mounted) setState(() => _savingMessage = false);
    }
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

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          drawer: _buildDrawer(context),
          appBar: AppBar(
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            surfaceTintColor: Colors.transparent,
            titleSpacing: 4,
            title: const Row(
              children: [
                Icon(Icons.auto_awesome_rounded, color: Color(0xFFB8492E)),
                SizedBox(width: 9),
                Text('Tobi', style: TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
            actions:
                _isGuest ? _guestAccountActions() : _signedInAccountActions(),
          ),
          body: SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: Column(
                  children: [
                    Expanded(
                      child: _messages.isEmpty
                          ? _buildWelcome()
                          : _buildConversation(),
                    ),
                    _buildComposer(),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  Widget _buildDrawer(BuildContext context) => Drawer(
        backgroundColor: const Color(0xFFF0F2F6),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: IconButton(
                    tooltip: 'إغلاق القائمة',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.menu_open_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  onPressed: _startNewChat,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('محادثة جديدة'),
                ),
                const SizedBox(height: 28),
                Text('الأخيرة', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 10),
                Expanded(
                  child: _isGuest
                      ? const Align(
                          alignment: AlignmentDirectional.topStart,
                          child: Text(
                              'محادثات الضيف مؤقتة وتُحذف عند إغلاق الصفحة.'),
                        )
                      : _buildSavedChats(),
                ),
                if (!_isGuest) ...[
                  const Divider(height: 24),
                  AccountMenuPanel(
                    email: widget.user!.email ?? 'حساب Tobi',
                    onSwitchAccount: () => _handleAccountAction('switch'),
                    onSignOut: () => _handleAccountAction('signout'),
                  ),
                ],
              ],
            ),
          ),
        ),
      );

  List<Widget> _guestAccountActions() => [
        IconButton(
          tooltip: 'تسجيل الدخول بالبريد الإلكتروني',
          onPressed: _openEmailSignIn,
          icon: const Icon(Icons.email_outlined),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 12),
          child: IconButton(
            tooltip: 'تسجيل الدخول بفيسبوك',
            onPressed: _signInWithFacebook,
            icon: const Icon(Icons.facebook, color: Color(0xFF1877F2)),
          ),
        ),
      ];

  List<Widget> _signedInAccountActions() => [
        Builder(
          builder: (context) => IconButton(
            tooltip: 'فتح قائمة الحساب',
            onPressed: () => Scaffold.of(context).openDrawer(),
            icon: CircleAvatar(
              radius: 17,
              child: Text(_accountInitial),
            ),
          ),
        ),
        const SizedBox(width: 8),
      ];

  String get _accountInitial {
    final email = widget.user?.email;
    if (email == null || email.isEmpty) return 'T';
    return email.characters.first.toUpperCase();
  }

  Widget _buildSavedChats() => StreamBuilder<List<ChatSummary>>(
        stream: _chatStore!.watchChats(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Text('تعذر تحميل المحادثات المحفوظة.');
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final chats = snapshot.data ?? const <ChatSummary>[];
          if (chats.isEmpty) return const Text('ما عندك محادثات محفوظة لسه.');
          return ListView.builder(
            itemCount: chats.length,
            itemBuilder: (context, index) {
              final chat = chats[index];
              return ListTile(
                dense: true,
                selected: chat.id == _selectedChatId,
                leading: const Icon(Icons.chat_bubble_outline, size: 18),
                title: Text(chat.title,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () => _openChat(chat.id),
              );
            },
          );
        },
      );

  Widget _buildWelcome() => LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 620;
          final text = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'أهلاً، أنا توبي',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: const Color(0xFF5269C8),
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                'ورّيني بتفتش عن شنو؟',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: const Color(0xFF68717D),
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 10),
              Text(
                'رفيقك الذكي جاهز يساعدك.',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: const Color(0xFF68717D),
                    ),
              ),
            ],
          );

          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, compact ? 18 : 34, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, child) => Opacity(
                    opacity: value,
                    child: Transform.translate(
                      offset: Offset(0, 18 * (1 - value)),
                      child: child,
                    ),
                  ),
                  child: Container(
                    constraints: BoxConstraints(minHeight: compact ? 410 : 300),
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 22 : 34,
                      vertical: compact ? 20 : 16,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F2F6),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: const Color(0xFFE4E7EC)),
                    ),
                    child: Stack(
                      children: [
                        PositionedDirectional(
                          top: -124,
                          end: compact ? -90 : 120,
                          child: Container(
                            width: 300,
                            height: 300,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border:
                                  Border.all(color: const Color(0xFFDDE2ED)),
                            ),
                          ),
                        ),
                        PositionedDirectional(
                          top: -72,
                          end: compact ? -38 : 172,
                          child: Container(
                            width: 196,
                            height: 196,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border:
                                  Border.all(color: const Color(0xFFE1E5ED)),
                            ),
                          ),
                        ),
                        if (compact)
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                height: 218,
                                child:
                                    _AssistantVisual(enable3D: widget.enable3D),
                              ),
                              const SizedBox(height: 8),
                              Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: text,
                              ),
                            ],
                          )
                        else
                          Row(
                            children: [
                              Expanded(child: text),
                              SizedBox(
                                width: 330,
                                height: 276,
                                child:
                                    _AssistantVisual(enable3D: widget.enable3D),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                Text('جرّب تسألني عن',
                    style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    _SuggestionChip(
                      icon: Icons.school_outlined,
                      label: 'شرح فكرة صعبة ببساطة',
                      onTap: () => _useSuggestion('اشرح لي فكرة صعبة ببساطة'),
                    ),
                    _SuggestionChip(
                      icon: Icons.code_rounded,
                      label: 'مساعدة في البرمجة',
                      onTap: () => _useSuggestion('ساعدني في كتابة كود'),
                    ),
                    _SuggestionChip(
                      icon: Icons.translate_rounded,
                      label: 'ترجمة نص',
                      onTap: () => _useSuggestion('أريد ترجمة نص'),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      );

  Widget _buildConversation() {
    if (_isGuest) return _buildMessageList(_messages);
    final chatId = _selectedChatId;
    if (chatId == null) return _buildWelcome();

    return StreamBuilder<List<StoredChatMessage>>(
      stream: _chatStore!.watchMessages(chatId),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('تعذر تحميل رسائل المحادثة.'));
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final messages = (snapshot.data ?? const <StoredChatMessage>[])
            .map((message) => _ChatMessage(
                  text: message.text,
                  isUser: message.isUser,
                ))
            .toList(growable: false);
        return _buildMessageList(messages);
      },
    );
  }

  Widget _buildMessageList(List<_ChatMessage> messages) => ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
        itemCount: messages.length,
        itemBuilder: (context, index) {
          final message = messages[index];
          if (message.isUser) {
            return Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 620),
                margin: const EdgeInsets.only(bottom: 20),
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8EBF2),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Text(message.text),
              ),
            );
          }
          return Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 22),
                child: Row(
                  textDirection: TextDirection.ltr,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const CircleAvatar(
                      radius: 17,
                      backgroundColor: Color(0xFFFFE8D8),
                      child: Icon(Icons.auto_awesome_rounded,
                          size: 18, color: Color(0xFFB8492E)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        message.text,
                        textDirection: TextDirection.rtl,
                        textAlign: TextAlign.left,
                        style: Theme.of(context)
                            .textTheme
                            .bodyLarge
                            ?.copyWith(height: 1.6),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );

  Widget _buildComposer() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          children: [
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFEFF1F5),
                borderRadius: BorderRadius.circular(28),
              ),
              padding: const EdgeInsetsDirectional.only(
                  start: 20, end: 8, top: 8, bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      minLines: 1,
                      maxLines: 5,
                      textInputAction: TextInputAction.newline,
                      decoration: const InputDecoration(
                        hintText: 'اكتب رسالتك لتوبي',
                        border: InputBorder.none,
                        filled: false,
                        contentPadding: EdgeInsets.symmetric(vertical: 12),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'أدوات الملفات',
                    onPressed: _savingMessage
                        ? null
                        : () => Navigator.of(context).push<void>(
                              MaterialPageRoute<void>(
                                builder: (_) => const FileToolsScreen(),
                              ),
                            ),
                    icon: const Icon(Icons.attach_file_rounded),
                  ),
                  const SizedBox(width: 4),
                  IconButton.filled(
                    tooltip: 'إرسال',
                    onPressed: _savingMessage ? null : _sendMessage,
                    icon: const Icon(Icons.arrow_upward_rounded),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _isGuest
                  ? 'خادم Tobi جاهز للمساعدة.'
                  : 'محادثاتك تُحفظ على خادم Tobi.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Color(0xFF737B87)),
            ),
          ],
        ),
      );

  void _useSuggestion(String suggestion) {
    _messageController.text = suggestion;
    _messageController.selection = TextSelection.collapsed(
      offset: suggestion.length,
    );
    FocusScope.of(context).requestFocus(FocusNode());
  }
}

class _AnimatedAssistantModel extends StatefulWidget {
  const _AnimatedAssistantModel();

  @override
  State<_AnimatedAssistantModel> createState() =>
      _AnimatedAssistantModelState();
}

class _AssistantVisual extends StatelessWidget {
  const _AssistantVisual({required this.enable3D});

  final bool enable3D;

  @override
  Widget build(BuildContext context) {
    if (enable3D) return const _AnimatedAssistantModel();
    return const Center(
      child: Icon(
        Icons.smart_toy_outlined,
        size: 108,
        color: Color(0xFF5269C8),
      ),
    );
  }
}

class _AnimatedAssistantModelState extends State<_AnimatedAssistantModel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _floatController;
  late final Animation<double> _floatOffset;

  @override
  void initState() {
    super.initState();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);
    _floatOffset = Tween<double>(begin: -6, end: 6).animate(
      CurvedAnimation(parent: _floatController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _floatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
        alignment: Alignment.center,
        children: [
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: 116,
              height: 15,
              decoration: BoxDecoration(
                color: const Color(0xFFCDD3DF),
                borderRadius: BorderRadius.circular(100),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1C26364D),
                    blurRadius: 18,
                    spreadRadius: 4,
                  ),
                ],
              ),
            ),
          ),
          AnimatedBuilder(
            animation: _floatOffset,
            child: const ModelViewer(
              src: 'assets/3d/robot_expressive.glb',
              alt: 'رفيق Tobi الآلي ثلاثي الأبعاد',
              backgroundColor: Colors.transparent,
              cameraControls: true,
              disableZoom: true,
              disablePan: true,
              autoRotate: true,
              autoRotateDelay: 0,
              autoPlay: true,
              loading: Loading.eager,
              shadowIntensity: 0.65,
              interactionPrompt: InteractionPrompt.none,
            ),
            builder: (context, child) => Transform.translate(
              offset: Offset(0, _floatOffset.value),
              child: child,
            ),
          ),
        ],
      );
}

class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ActionChip(
        onPressed: onTap,
        avatar: Icon(icon, size: 18),
        label: Text(label),
        backgroundColor: Colors.white,
        side: const BorderSide(color: Color(0xFFE4E7EC)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      );
}

class _ChatMessage {
  const _ChatMessage({required this.text, required this.isUser});

  final String text;
  final bool isUser;
}

class AccountMenuPanel extends StatelessWidget {
  const AccountMenuPanel({
    super.key,
    required this.email,
    required this.onSwitchAccount,
    required this.onSignOut,
  });

  final String email;
  final VoidCallback onSwitchAccount;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: const Color(0xFFE3E6EB)),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'الحساب الحالي',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: const Color(0xFF68717D),
                  ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const CircleAvatar(
                  backgroundColor: Color(0xFFE8ECFA),
                  child: Icon(Icons.person_outline_rounded,
                      color: Color(0xFF5269C8)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.ltr,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            FilledButton.tonalIcon(
              onPressed: onSwitchAccount,
              icon: const Icon(Icons.switch_account_outlined),
              label: const Text('تبديل الحساب'),
              style: FilledButton.styleFrom(
                  alignment: AlignmentDirectional.centerStart),
            ),
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: onSignOut,
              icon: const Icon(Icons.logout_rounded),
              label: const Text('تسجيل الخروج'),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFB33A32),
                alignment: AlignmentDirectional.centerStart,
              ),
            ),
          ],
        ),
      );
}

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _creatingAccount = false;
  bool _passwordVisible = false;
  bool _busy = false;
  bool _resetBusy = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      if (_creatingAccount) {
        await LocalApiClient.instance.register(
          _emailController.text.trim(),
          _passwordController.text,
        );
        if (mounted) {
          _showMessage('تم إنشاء حسابك.');
          Navigator.of(context).pop();
        }
      } else {
        await LocalApiClient.instance.signIn(
          _emailController.text.trim(),
          _passwordController.text,
        );
        if (mounted) Navigator.of(context).pop();
      }
    } on LocalApiException catch (error) {
      if (mounted) {
        setState(() => _error = _authMessage(error.code, error.message));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'تعذر الاتصال بخادم Tobi. تحقق من عنوانه.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetPassword() async {
    final email = _emailController.text.trim();
    if (!_validEmail(email)) {
      setState(() => _error = 'اكتب بريدك الإلكتروني بصورة صحيحة أولاً.');
      return;
    }
    setState(() {
      _resetBusy = true;
      _error = null;
    });
    try {
      await LocalApiClient.instance.resetPassword(email);
      if (mounted) {
        _showMessage('تم إرسال طلب استعادة كلمة المرور إلى خادم Tobi.');
      }
    } on LocalApiException catch (error) {
      if (mounted) {
        setState(() => _error = _authMessage(error.code, error.message));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'تعذر الاتصال بخادم Tobi. تحقق من عنوانه.');
      }
    } finally {
      if (mounted) setState(() => _resetBusy = false);
    }
  }

  bool _validEmail(String email) =>
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email);

  void _setAccountMode(bool creatingAccount) {
    final email = _emailController.value;
    final password = _passwordController.value;
    setState(() {
      _creatingAccount = creatingAccount;
      _passwordVisible = false;
      _error = null;
    });
    _formKey.currentState?.reset();
    _emailController.value = email;
    _passwordController.value = password;
  }

  String _authMessage(String code, String message) => switch (code) {
        'email-already-in-use' => 'هذا البريد مسجل مسبقاً.',
        'invalid-email' => 'صيغة البريد الإلكتروني غير صحيحة.',
        'weak-password' => 'اختر كلمة مرور أقوى (8 أحرف على الأقل).',
        'user-not-found' ||
        'wrong-password' ||
        'invalid-credential' ||
        'unauthenticated' =>
          'البريد أو كلمة المرور غير صحيحة.',
        'too-many-requests' => 'محاولات كثيرة. انتظر قليلاً ثم حاول.',
        'unavailable' => 'تعذر الاتصال بخادم Tobi. تحقق من عنوانه.',
        'password-reset-disabled' =>
          'خدمة استعادة كلمة المرور بالبريد غير مفعلة؛ تواصل مع مدير الخادم.',
        _ => message.isEmpty ? 'تعذر إكمال الطلب ($code).' : message,
      };

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF4F5F8),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFE7E9ED)),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0C18242A),
                      blurRadius: 30,
                      offset: Offset(0, 12),
                    ),
                  ],
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFE8DE),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.auto_awesome_rounded,
                            color: Color(0xFFB8492E),
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      Text(
                        'أهلاً بك في Tobi',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF18242A),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _creatingAccount
                            ? 'أنشئ حساباً لتحفظ محادثاتك وتعود إليها لاحقاً.'
                            : 'سجّل دخولك للمتابعة إلى محادثاتك.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: const Color(0xFF68717D),
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 24),
                      SegmentedButton<bool>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: false,
                            label: Text('تسجيل الدخول'),
                          ),
                          ButtonSegment(
                            value: true,
                            label: Text('إنشاء حساب'),
                          ),
                        ],
                        selected: {_creatingAccount},
                        onSelectionChanged: _busy
                            ? null
                            : (selection) => _setAccountMode(selection.first),
                      ),
                      const SizedBox(height: 22),
                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: 'البريد الإلكتروني',
                          hintText: 'name@example.com',
                          prefixIcon: Icon(Icons.mail_outline_rounded),
                        ),
                        validator: (value) {
                          if (value == null || !_validEmail(value.trim())) {
                            return 'أدخل بريداً إلكترونياً صالحاً.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _passwordController,
                        obscureText: !_passwordVisible,
                        textInputAction: TextInputAction.done,
                        autofillHints: [
                          _creatingAccount
                              ? AutofillHints.newPassword
                              : AutofillHints.password,
                        ],
                        decoration: InputDecoration(
                          labelText: 'كلمة المرور',
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: IconButton(
                            tooltip: _passwordVisible
                                ? 'إخفاء كلمة المرور'
                                : 'إظهار كلمة المرور',
                            onPressed: () => setState(
                              () => _passwordVisible = !_passwordVisible,
                            ),
                            icon: Icon(
                              _passwordVisible
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                            ),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'أدخل كلمة المرور.';
                          }
                          if (_creatingAccount && value.length < 8) {
                            return 'استخدم 8 أحرف على الأقل.';
                          }
                          return null;
                        },
                        onFieldSubmitted: (_) => _submit(),
                      ),
                      if (_creatingAccount) ...[
                        const SizedBox(height: 8),
                        Text(
                          'كلمة المرور يجب أن تحتوي على 8 أحرف على الأقل.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: const Color(0xFF68717D),
                          ),
                        ),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF1EF),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                size: 20,
                                color: Color(0xFFB33A32),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: const TextStyle(
                                    color: Color(0xFF922F29),
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: _busy
                            ? const SizedBox.square(
                                dimension: 20,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(_creatingAccount
                                ? 'إنشاء الحساب'
                                : 'تسجيل الدخول'),
                      ),
                      if (!_creatingAccount) ...[
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed:
                              _resetBusy || _busy ? null : _resetPassword,
                          child: _resetBusy
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Text(
                                  'نسيت كلمة المرور؟ أرسل رابط استعادة'),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Center(
                        child: TextButton.icon(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.arrow_back_rounded, size: 18),
                          label: const Text('العودة إلى المحادثة كضيف'),
                        ),
                      ),
                    ],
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
