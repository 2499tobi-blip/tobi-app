import 'dart:convert';

import 'package:tobi/local_api.dart';

class ChatSummary {
  const ChatSummary({
    required this.id,
    required this.title,
    this.isPinned = false,
    this.updatedAt = '',
  });

  final String id;
  final String title;
  final bool isPinned;
  final String updatedAt;
}

class ChatStreamEvent {
  const ChatStreamEvent({
    this.deltaToken,
    this.reply,
    this.chatId,
    this.errorMessage,
    this.thinkingNote,
  });

  final String? deltaToken;
  final ChatReply? reply;
  final String? chatId;
  final String? errorMessage;
  final String? thinkingNote;
}

class StoredChatMessage {
  const StoredChatMessage({
    required this.text,
    required this.isUser,
  });

  final String text;
  final bool isUser;
}

class ChatLaunchAction {
  const ChatLaunchAction({
    required this.type,
    required this.id,
    required this.label,
    required this.target,
    this.url,
    this.androidPackages = const [],
    this.windowsExecutable,
    this.supportsLocal = false,
    this.hour,
    this.minute,
    this.seconds,
    this.command,
    this.contactName,
    this.phone,
    this.prefillText,
  });

  final String type;
  final String id;
  final String label;
  final String target;
  final String? url;
  final List<String> androidPackages;
  final String? windowsExecutable;
  final bool supportsLocal;
  final int? hour;
  final int? minute;
  final int? seconds;
  final String? command;
  final String? contactName;
  final String? phone;
  final String? prefillText;

  factory ChatLaunchAction.fromJson(Map<String, dynamic> json) {
    final rawPackages = json['android_packages'];
    final packages = rawPackages is List
        ? rawPackages.whereType<String>().toList(growable: false)
        : const <String>[];
    return ChatLaunchAction(
      type: json['type'] as String? ?? 'open_app',
      id: json['id'] as String? ?? 'custom',
      label: json['label'] as String? ?? (json['target'] as String? ?? 'التطبيق'),
      target: json['target'] as String? ?? '',
      url: json['url'] as String?,
      androidPackages: packages,
      windowsExecutable: json['windows_executable'] as String?,
      supportsLocal: json['supports_local'] == true,
      hour: (json['hour'] as num?)?.toInt(),
      minute: (json['minute'] as num?)?.toInt(),
      seconds: (json['seconds'] as num?)?.toInt(),
      command: json['command'] as String?,
      contactName: json['contact_name'] as String?,
      phone: json['phone'] as String?,
      prefillText: json['prefill_text'] as String?,
    );
  }
}

class ChatReply {
  const ChatReply({
    required this.translation,
    required this.emotion,
    this.chatId,
    this.action,
    this.affectionScore,
    this.sentiment,
  });

  final String translation;
  final String emotion;
  final String? chatId;
  final ChatLaunchAction? action;
  final int? affectionScore;
  final String? sentiment;
}

class ChatHistoryMessage {
  const ChatHistoryMessage({required this.role, required this.text});

  final String role;
  final String text;
}

abstract interface class ChatService {
  Future<ChatReply> sendMessage({
    String? chatId,
    required String text,
    required bool persist,
    required String translationLanguage,
    List<ChatHistoryMessage> history = const [],
  });
}

abstract interface class PersonaChatService implements ChatService {
  Future<ChatReply> sendPersonaMessage({
    String? chatId,
    required String text,
    required bool persist,
    required String translationLanguage,
    List<ChatHistoryMessage> history = const [],
    String? characterId,
    String? characterName,
    String? characterPrompt,
  });
}

class LocalChatService implements PersonaChatService {
  const LocalChatService();

  @override
  Future<ChatReply> sendMessage({
    String? chatId,
    required String text,
    required bool persist,
    required String translationLanguage,
    List<ChatHistoryMessage> history = const [],
  }) =>
      sendPersonaMessage(
        chatId: chatId,
        text: text,
        persist: persist,
        translationLanguage: translationLanguage,
        history: history,
      );

  @override
  Future<ChatReply> sendPersonaMessage({
    String? chatId,
    required String text,
    required bool persist,
    required String translationLanguage,
    List<ChatHistoryMessage> history = const [],
    String? characterId,
    String? characterName,
    String? characterPrompt,
    int affectionScore = 70,
    String mode = 'fast',
  }) async {
    final prepared = await _prepareChatRequest(
      chatId: chatId,
      text: text,
      persist: persist,
      translationLanguage: translationLanguage,
      history: history,
      characterId: characterId,
      characterName: characterName,
      characterPrompt: characterPrompt,
      affectionScore: affectionScore,
      mode: mode,
    );
    final data = await LocalApiClient.instance.request(
      'POST',
      prepared.path,
      body: prepared.body,
    );
    return _parseChatReply(
      data,
      persist ? prepared.chatId : null,
    );
  }

  Stream<ChatStreamEvent> streamPersonaMessage({
    String? chatId,
    required String text,
    required bool persist,
    required String translationLanguage,
    List<ChatHistoryMessage> history = const [],
    String? characterId,
    String? characterName,
    String? characterPrompt,
    int affectionScore = 70,
    String mode = 'fast',
  }) async* {
    final prepared = await _prepareChatRequest(
      chatId: chatId,
      text: text,
      persist: persist,
      translationLanguage: translationLanguage,
      history: history,
      characterId: characterId,
      characterName: characterName,
      characterPrompt: characterPrompt,
      affectionScore: affectionScore,
      mode: mode,
    );
    final streamPath = '${prepared.path}/stream';
    if (persist && prepared.chatId != null) {
      yield ChatStreamEvent(chatId: prepared.chatId);
    }

    await for (final evt in LocalApiClient.instance.streamSse(
      'POST',
      streamPath,
      body: prepared.body,
    )) {
      Map<String, dynamic> decoded = const {};
      try {
        final raw = jsonDecode(evt.data);
        if (raw is Map<String, dynamic>) decoded = raw;
      } catch (_) {}

      if (evt.event == 'start') {
        final cid = decoded['chat_id'] as String? ?? prepared.chatId;
        if (cid != null) {
          yield ChatStreamEvent(chatId: cid);
        }
      } else if (evt.event == 'thinking') {
        final note = decoded['label'] as String? ?? decoded['message'] as String? ?? '';
        if (note.isNotEmpty) {
          yield ChatStreamEvent(thinkingNote: note);
        }
      } else if (evt.event == 'delta') {
        final tok = decoded['token'] as String? ?? '';
        if (tok.isNotEmpty) {
          yield ChatStreamEvent(deltaToken: tok);
        }
      } else if (evt.event == 'error') {
        final msg = decoded['message'] as String? ?? 'تعذر إتمام البث المباشر.';
        throw LocalApiException('stream-error', msg);
      } else if (evt.event == 'done') {
        yield ChatStreamEvent(
          reply: _parseChatReply(decoded, persist ? prepared.chatId : null),
          chatId: persist ? prepared.chatId : null,
        );
      }
    }
  }

  Future<({String path, String? chatId, Map<String, Object?> body})>
      _prepareChatRequest({
    String? chatId,
    required String text,
    required bool persist,
    required String translationLanguage,
    required List<ChatHistoryMessage> history,
    String? characterId,
    String? characterName,
    String? characterPrompt,
    required int affectionScore,
    String mode = 'fast',
  }) async {
    final api = LocalApiClient.instance;
    var targetChatId = chatId;
    if (persist && targetChatId == null) {
      final created = await api.request(
        'POST',
        '/chats',
        body: {'title': _titleFor(text)},
      );
      final chat = created['chat'];
      if (chat is! Map<String, dynamic> || chat['id'] is! String) {
        throw const LocalApiException(
          'invalid-response',
          'لم يُرجع خادم Tobi معرّف المحادثة.',
        );
      }
      targetChatId = chat['id'] as String;
    }

    final path = persist
        ? '/chats/${Uri.encodeComponent(targetChatId!)}/messages'
        : '/chat';
    final body = <String, Object?>{
      'message': text,
      'translationLanguage': translationLanguage,
      'affectionScore': affectionScore.clamp(0, 100),
      'mode': mode == 'deep' ? 'deep' : 'fast',
    };
    if (characterId != null && characterId.isNotEmpty) {
      body['characterId'] = characterId;
    }
    if (characterName != null && characterName.trim().isNotEmpty) {
      body['characterName'] = characterName.trim();
    }
    if (characterPrompt != null && characterPrompt.trim().isNotEmpty) {
      body['characterPrompt'] = characterPrompt.trim();
    }
    if (!persist) {
      body['history'] = history
          .map((message) => {
                'role': message.role == 'model' ? 'assistant' : message.role,
                'content': message.text,
              })
          .toList(growable: false);
    }
    return (path: path, chatId: targetChatId, body: body);
  }

  ChatReply _parseChatReply(Map<String, dynamic> data, String? chatId) {
    final translation = data['translation'];
    final emotion = data['emotion'];
    if (translation is! String || emotion is! String) {
      throw const LocalApiException(
        'invalid-response',
        'أعاد خادم Tobi إجابة غير مكتملة.',
      );
    }

    final rawAction = data['action'];
    final action = rawAction is Map<String, dynamic>
        ? ChatLaunchAction.fromJson(rawAction)
        : null;

    return ChatReply(
      translation: translation,
      emotion: emotion,
      chatId: chatId,
      action: action,
      affectionScore: (data['affectionScore'] as num?)?.toInt(),
      sentiment: data['sentiment'] as String?,
    );
  }

  String _titleFor(String text) {
    final normalized = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return normalized.length <= 42
        ? normalized
        : '${normalized.substring(0, 42)}...';
  }
}

class LocalChatStore {
  LocalApiClient get _api => LocalApiClient.instance;

  Stream<List<ChatSummary>> watchChats({String query = ''}) =>
      Stream.fromFuture(loadChats(query: query));

  Future<List<ChatSummary>> loadChats({String query = ''}) async {
    final cleanQuery = query.trim();
    final path = cleanQuery.isEmpty
        ? '/chats'
        : '/chats?q=${Uri.encodeQueryComponent(cleanQuery)}';
    final data = await _api.request('GET', path);
    final chats = data['chats'];
    if (chats is! List) {
      throw const LocalApiException(
        'invalid-response',
        'أعاد خادم Tobi قائمة محادثات غير صالحة.',
      );
    }
    return chats.map(_parseChatSummary).toList(growable: false);
  }

  Future<ChatSummary> renameChat(String chatId, String title) async {
    final data = await _api.request(
      'PATCH',
      '/chats/${Uri.encodeComponent(chatId)}',
      body: {'title': title.trim()},
    );
    return _parseChatSummary(data['chat']);
  }

  Future<ChatSummary> setChatPinned(String chatId, bool pinned) async {
    final data = await _api.request(
      'PATCH',
      '/chats/${Uri.encodeComponent(chatId)}',
      body: {'pinned': pinned},
    );
    return _parseChatSummary(data['chat']);
  }

  Future<void> deleteChat(String chatId) async {
    await _api.request('DELETE', '/chats/${Uri.encodeComponent(chatId)}');
  }

  ChatSummary _parseChatSummary(dynamic item) {
    if (item is! Map<String, dynamic>) {
      throw const LocalApiException(
        'invalid-response',
        'تحتوي قائمة المحادثات على عنصر غير صالح.',
      );
    }
    final id = item['id'];
    final title = item['title'];
    if (id is! String || title is! String) {
      throw const LocalApiException(
        'invalid-response',
        'تحتوي قائمة المحادثات على بيانات ناقصة.',
      );
    }
    return ChatSummary(
      id: id,
      title: title,
      isPinned: item['pinned'] == true,
      updatedAt: item['updated_at'] as String? ?? '',
    );
  }

  Stream<List<StoredChatMessage>> watchMessages(String chatId) =>
      Stream.fromFuture(_loadMessages(chatId));

  Future<List<StoredChatMessage>> _loadMessages(String chatId) async {
    const pageSize = 500;
    final messages = <StoredChatMessage>[];
    var offset = 0;
    while (true) {
      final data = await _api.request(
        'GET',
        '/chats/${Uri.encodeComponent(chatId)}/messages'
            '?limit=$pageSize&offset=$offset',
      );
      final page = data['messages'];
      if (page is! List) {
        throw const LocalApiException(
          'invalid-response',
          'أعاد خادم Tobi قائمة رسائل غير صالحة.',
        );
      }
      messages.addAll(page.map((item) {
        if (item is! Map<String, dynamic> ||
            (item['content'] is! String && item['text'] is! String)) {
          throw const LocalApiException(
            'invalid-response',
            'تحتوي المحادثة على رسالة غير صالحة.',
          );
        }
        return StoredChatMessage(
          text: item['content'] as String? ?? item['text'] as String,
          isUser: item['role'] == 'user',
        );
      }));
      if (page.length < pageSize) break;
      offset += page.length;
    }
    return messages;
  }
}
