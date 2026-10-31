import 'package:tobi/local_api.dart';

class ChatSummary {
  const ChatSummary({required this.id, required this.title});

  final String id;
  final String title;
}

class StoredChatMessage {
  const StoredChatMessage({
    required this.text,
    required this.isUser,
  });

  final String text;
  final bool isUser;
}

class ChatReply {
  const ChatReply({
    required this.translation,
    required this.emotion,
    this.chatId,
  });

  final String translation;
  final String emotion;
  final String? chatId;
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

class LocalChatService implements ChatService {
  const LocalChatService();

  @override
  Future<ChatReply> sendMessage({
    String? chatId,
    required String text,
    required bool persist,
    required String translationLanguage,
    List<ChatHistoryMessage> history = const [],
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
    };
    if (!persist) {
      body['history'] = history
          .map((message) => {
                'role': message.role == 'model' ? 'assistant' : message.role,
                'content': message.text,
              })
          .toList(growable: false);
    }
    final data = await api.request('POST', path, body: body);
    final translation = data['translation'];
    final emotion = data['emotion'];
    if (translation is! String || emotion is! String) {
      throw const LocalApiException(
        'invalid-response',
        'أعاد خادم Tobi إجابة غير مكتملة.',
      );
    }

    return ChatReply(
      translation: translation,
      emotion: emotion,
      chatId: persist ? targetChatId : null,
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

  Stream<List<ChatSummary>> watchChats() => Stream.fromFuture(_loadChats());

  Future<List<ChatSummary>> _loadChats() async {
    final data = await _api.request('GET', '/chats');
    final chats = data['chats'];
    if (chats is! List) {
      throw const LocalApiException(
        'invalid-response',
        'أعاد خادم Tobi قائمة محادثات غير صالحة.',
      );
    }
    return chats.map((item) {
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
      return ChatSummary(id: id, title: title);
    }).toList(growable: false);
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
