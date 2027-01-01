import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../local_api.dart';

class UserMemoryItem {
  const UserMemoryItem({
    required this.id,
    required this.content,
    required this.category,
    required this.pinned,
    required this.updatedAt,
  });

  final String id;
  final String content;
  final String category;
  final bool pinned;
  final String updatedAt;

  factory UserMemoryItem.fromJson(Map<String, dynamic> j) => UserMemoryItem(
        id: '${j['id'] ?? ''}',
        content: '${j['content'] ?? ''}',
        category: '${j['category'] ?? 'general'}',
        pinned: j['pinned'] == true,
        updatedAt: '${j['updated_at'] ?? ''}',
      );
}

class AnnouncementItem {
  const AnnouncementItem({
    required this.id,
    required this.titleAr,
    required this.titleEn,
    required this.bodyAr,
    required this.bodyEn,
    required this.level,
  });

  final String id;
  final String titleAr;
  final String titleEn;
  final String bodyAr;
  final String bodyEn;
  final String level;

  String title(bool en) => en ? (titleEn.isNotEmpty ? titleEn : titleAr) : titleAr;
  String body(bool en) => en ? (bodyEn.isNotEmpty ? bodyEn : bodyAr) : bodyAr;

  factory AnnouncementItem.fromJson(Map<String, dynamic> j) => AnnouncementItem(
        id: '${j['id'] ?? ''}',
        titleAr: '${j['title_ar'] ?? ''}',
        titleEn: '${j['title_en'] ?? ''}',
        bodyAr: '${j['body_ar'] ?? ''}',
        bodyEn: '${j['body_en'] ?? ''}',
        level: '${j['level'] ?? 'info'}',
      );
}

class StudyStatsData {
  const StudyStatsData({
    required this.xp,
    required this.level,
    required this.streakDays,
    required this.longestStreak,
    required this.cardsReviewed,
    required this.quizzesTaken,
    required this.openMistakes,
  });

  final int xp;
  final int level;
  final int streakDays;
  final int longestStreak;
  final int cardsReviewed;
  final int quizzesTaken;
  final int openMistakes;

  factory StudyStatsData.fromJson(Map<String, dynamic> j) => StudyStatsData(
        xp: (j['xp'] as num?)?.toInt() ?? 0,
        level: (j['level'] as num?)?.toInt() ?? 1,
        streakDays: (j['streak_days'] as num?)?.toInt() ?? 0,
        longestStreak: (j['longest_streak'] as num?)?.toInt() ?? 0,
        cardsReviewed: (j['cards_reviewed'] as num?)?.toInt() ?? 0,
        quizzesTaken: (j['quizzes_taken'] as num?)?.toInt() ?? 0,
        openMistakes: (j['open_mistakes'] as num?)?.toInt() ?? 0,
      );
}

class MistakeVaultItem {
  const MistakeVaultItem({
    required this.id,
    required this.subject,
    required this.skillTag,
    required this.questionText,
    required this.options,
    required this.correctIndex,
    required this.selectedIndex,
    required this.explanationText,
    required this.timesMissed,
    required this.resolved,
  });

  final String id;
  final String subject;
  final String skillTag;
  final String questionText;
  final List<String> options;
  final int correctIndex;
  final int selectedIndex;
  final String explanationText;
  final int timesMissed;
  final bool resolved;

  factory MistakeVaultItem.fromJson(Map<String, dynamic> j) => MistakeVaultItem(
        id: '${j['id'] ?? ''}',
        subject: '${j['subject'] ?? 'general'}',
        skillTag: '${j['skill_tag'] ?? ''}',
        questionText: '${j['question_text'] ?? ''}',
        options: (j['options'] as List? ?? const []).map((e) => '$e').toList(),
        correctIndex: (j['correct_index'] as num?)?.toInt() ?? 0,
        selectedIndex: (j['selected_index'] as num?)?.toInt() ?? -1,
        explanationText: '${j['explanation_text'] ?? ''}',
        timesMissed: (j['times_missed'] as num?)?.toInt() ?? 1,
        resolved: j['resolved'] == true,
      );
}

class AudioOverviewSegment {
  const AudioOverviewSegment({
    required this.speaker,
    required this.speakerName,
    required this.text,
  });

  final String speaker;
  final String speakerName;
  final String text;

  factory AudioOverviewSegment.fromJson(Map<String, dynamic> j) =>
      AudioOverviewSegment(
        speaker: '${j['speaker'] ?? 'host'}',
        speakerName: '${j['speaker_name'] ?? ''}',
        text: '${j['text'] ?? ''}',
      );
}

class AudioOverviewData {
  const AudioOverviewData({
    required this.title,
    required this.durationLabel,
    required this.summary,
    required this.ragSource,
    required this.segments,
  });

  final String title;
  final String durationLabel;
  final String summary;
  final String ragSource;
  final List<AudioOverviewSegment> segments;

  factory AudioOverviewData.fromJson(Map<String, dynamic> j) =>
      AudioOverviewData(
        title: '${j['title'] ?? ''}',
        durationLabel: '${j['duration_label'] ?? ''}',
        summary: '${j['summary'] ?? ''}',
        ragSource: '${j['rag_source'] ?? ''}',
        segments: (j['segments'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(AudioOverviewSegment.fromJson)
            .toList(),
      );
}

class SharedRoomMessage {
  const SharedRoomMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.senderName,
    this.senderRole = 'owner',
    this.isNote = false,
    this.replyToName = '',
    this.createdAt = '',
  });

  final String id;
  final String role;
  final String content;
  final String senderName;
  final String senderRole;
  final bool isNote;
  final String replyToName;
  final String createdAt;

  bool get isUser => role != 'assistant';

  factory SharedRoomMessage.fromJson(Map<String, dynamic> j) =>
      SharedRoomMessage(
        id: '${j['id'] ?? ''}',
        role: '${j['role'] ?? 'user'}',
        content: '${j['content'] ?? ''}',
        senderName: '${j['sender_name'] ?? ''}',
        senderRole: '${j['sender_role'] ?? 'owner'}',
        isNote: j['is_note'] == true,
        replyToName: '${j['reply_to_name'] ?? ''}',
        createdAt: '${j['created_at'] ?? ''}',
      );
}

class SharedRoomStreamEvent {
  const SharedRoomStreamEvent({
    this.thinkingNote,
    this.deltaToken,
    this.translation,
    this.messages,
    this.participants,
    this.updatedAt,
  });

  final String? thinkingNote;
  final String? deltaToken;
  final String? translation;
  final List<SharedRoomMessage>? messages;
  final List<String>? participants;
  final String? updatedAt;
}

class SharedChatInfo {
  const SharedChatInfo({
    required this.id,
    required this.token,
    required this.title,
    required this.shareUrl,
    required this.qrUrl,
    this.qrPngUrl = '',
    this.qrSvgUrl = '',
    this.qrMatrix = const [],
    this.allowContinue = true,
    this.ownerName = '',
    this.participants = const [],
    this.messages = const [],
    this.updatedAt = '',
    this.viewCount = 0,
  });

  final String id;
  final String token;
  final String title;
  final String shareUrl;
  final String qrUrl;
  final String qrPngUrl;
  final String qrSvgUrl;
  final List<List<bool>> qrMatrix;
  final bool allowContinue;
  final String ownerName;
  final List<String> participants;
  final List<SharedRoomMessage> messages;
  final String updatedAt;
  final int viewCount;

  static String? extractToken(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return null;
    final roomParam =
        RegExp(r'[?&](?:room|share)=([A-Za-z0-9_-]{4,24})').firstMatch(trimmed);
    if (roomParam != null) return roomParam.group(1);
    final pathMatch = RegExp(r'/s/([A-Za-z0-9_-]{4,24})').firstMatch(trimmed);
    if (pathMatch != null) return pathMatch.group(1);
    final bare = RegExp(r'^[A-Za-z0-9_-]{4,24}$').firstMatch(trimmed);
    return bare?.group(0);
  }

  factory SharedChatInfo.fromJson(Map<String, dynamic> j) {
    final rawMatrix = j['qr_matrix'];
    final matrix = <List<bool>>[];
    if (rawMatrix is List) {
      for (final row in rawMatrix) {
        if (row is List) {
          matrix.add([for (final cell in row) cell == true]);
        }
      }
    }
    final rawMsgs = j['messages'];
    final msgs = <SharedRoomMessage>[
      if (rawMsgs is List)
        for (final item in rawMsgs)
          if (item is Map<String, dynamic>) SharedRoomMessage.fromJson(item),
    ];
    final rawParts = j['participants'];
    final parts = <String>[
      if (rawParts is List)
        for (final p in rawParts)
          if ('$p'.trim().isNotEmpty) '$p'.trim(),
    ];
    final qrPng = '${j['qr_png_url'] ?? j['qr_url'] ?? ''}';
    return SharedChatInfo(
      id: '${j['id'] ?? ''}',
      token: '${j['token'] ?? ''}',
      title: '${j['title'] ?? ''}',
      shareUrl: '${j['share_url'] ?? ''}',
      qrUrl: qrPng,
      qrPngUrl: qrPng,
      qrSvgUrl: '${j['qr_svg_url'] ?? ''}',
      qrMatrix: matrix,
      allowContinue: j['allow_continue'] != false,
      ownerName: '${j['owner_name'] ?? ''}',
      participants: parts,
      messages: msgs,
      updatedAt: '${j['updated_at'] ?? j['created_at'] ?? ''}',
      viewCount: (j['view_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class FeaturesApi {
  FeaturesApi._();

  static final FeaturesApi instance = FeaturesApi._();

  String get _base => LocalApiClient.instance.baseUrl;

  Map<String, String> _headers() {
    final token = LocalApiClient.instance.token;
    return {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  Future<bool> _ensureAuth() async {
    try {
      await LocalApiClient.instance.ensureSession();
      return true;
    } catch (_) {
      return false;
    }
  }

  // ---- Smart Memory (#1) ----
  Future<List<UserMemoryItem>> listMemories() async {
    if (!await _ensureAuth()) return const [];
    final res = await http.get(Uri.parse('$_base/memory'), headers: _headers());
    if (res.statusCode != 200) return const [];
    final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    return (j['memories'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(UserMemoryItem.fromJson)
        .toList();
  }

  Future<UserMemoryItem?> addMemory({
    required String content,
    String category = 'general',
    bool pinned = false,
  }) async {
    if (!await _ensureAuth()) return null;
    final res = await http.post(
      Uri.parse('$_base/memory'),
      headers: _headers(),
      body: jsonEncode({'content': content, 'category': category, 'pinned': pinned}),
    );
    if (res.statusCode != 201) return null;
    final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    return UserMemoryItem.fromJson(j['memory'] as Map<String, dynamic>);
  }

  Future<void> togglePinMemory(String id, bool pinned) async {
    if (!await _ensureAuth()) return;
    await http.patch(
      Uri.parse('$_base/memory/$id'),
      headers: _headers(),
      body: jsonEncode({'pinned': pinned}),
    );
  }

  Future<void> deleteMemory(String id) async {
    if (!await _ensureAuth()) return;
    await http.delete(Uri.parse('$_base/memory/$id'), headers: _headers());
  }

  // ---- Announcements (#15) ----
  Future<List<AnnouncementItem>> fetchActiveAnnouncements() async {
    try {
      final res = await http
          .get(Uri.parse('$_base/announcements/active'))
          .timeout(const Duration(seconds: 4));
      if (res.statusCode != 200) return const [];
      final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      return (j['announcements'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(AnnouncementItem.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  // ---- Study Stats & Mistake Vault (#6 & #8) ----
  Future<StudyStatsData?> fetchStudyStats() async {
    if (!await _ensureAuth()) return null;
    try {
      final res =
          await http.get(Uri.parse('$_base/study/stats'), headers: _headers());
      if (res.statusCode != 200) return null;
      return StudyStatsData.fromJson(
          jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<StudyStatsData?> logStudyActivity({
    int xpGain = 10,
    int cardsReviewed = 0,
    int quizzesTaken = 0,
  }) async {
    if (!await _ensureAuth()) return null;
    try {
      final res = await http.post(
        Uri.parse('$_base/study/activity'),
        headers: _headers(),
        body: jsonEncode({
          'xp_gain': xpGain,
          'cards_reviewed': cardsReviewed,
          'quizzes_taken': quizzesTaken,
        }),
      );
      if (res.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      return StudyStatsData.fromJson(j['stats'] as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<List<MistakeVaultItem>> listMistakes({
    bool includeResolved = false,
  }) async {
    if (!await _ensureAuth()) return const [];
    final res = await http.get(
      Uri.parse('$_base/study/mistakes?include_resolved=$includeResolved'),
      headers: _headers(),
    );
    if (res.statusCode != 200) return const [];
    final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    return (j['mistakes'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(MistakeVaultItem.fromJson)
        .toList();
  }

  Future<void> markMistakeResolved(String id, bool resolved) async {
    if (!await _ensureAuth()) return;
    await http.patch(
      Uri.parse('$_base/study/mistakes/$id'),
      headers: _headers(),
      body: jsonEncode({'resolved': resolved}),
    );
  }

  Future<void> deleteMistake(String id) async {
    if (!await _ensureAuth()) return;
    await http.delete(Uri.parse('$_base/study/mistakes/$id'), headers: _headers());
  }

  // ---- Audio Overview Podcast (#9) ----
  Future<AudioOverviewData?> generateAudioOverview({
    required String topic,
    String subjectLabel = '',
    String lessonContext = '',
    String ragDocId = '',
    String language = 'ar',
  }) async {
    if (!await _ensureAuth()) return null;
    final res = await http.post(
      Uri.parse('$_base/tutor/audio-overview'),
      headers: _headers(),
      body: jsonEncode({
        'topic': topic,
        'subject_label': subjectLabel,
        'lesson_context': lessonContext,
        'rag_doc_id': ragDocId,
        'language': language,
      }),
    );
    if (res.statusCode != 200) return null;
    return AudioOverviewData.fromJson(
        jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>);
  }

  // ---- Chunked 100MB RAG Upload with Live Progress (#10) ----
  Future<Map<String, dynamic>> uploadRagChunked({
    required String filename,
    required Uint8List bytes,
    required void Function(double progress, int sentBytes, int totalBytes, double mbPerSec)
        onProgress,
    bool Function()? isCancelled,
  }) async {
    if (!await _ensureAuth()) {
      throw const LocalApiException('auth-required', 'Authentication required');
    }
    const chunkSize = 2 * 1024 * 1024; // 2 MB chunks
    final totalChunks = math.max(1, (bytes.length + chunkSize - 1) ~/ chunkSize);
    final initRes = await http.post(
      Uri.parse('$_base/tutor/rag/upload/init'),
      headers: _headers(),
      body: jsonEncode({
        'filename': filename,
        'total_size': bytes.length,
        'total_chunks': totalChunks,
      }),
    );
    if (initRes.statusCode != 200) {
      throw LocalApiException('upload-init', 'Failed to initialize upload (${initRes.statusCode})');
    }
    final initJson = jsonDecode(utf8.decode(initRes.bodyBytes)) as Map<String, dynamic>;
    final uploadId = '${initJson['upload_id']}';
    final token = LocalApiClient.instance.token;
    final sw = Stopwatch()..start();
    var sent = 0;

    for (var i = 0; i < totalChunks; i++) {
      if (isCancelled?.call() == true) {
        await http.delete(
          Uri.parse('$_base/tutor/rag/upload/$uploadId'),
          headers: _headers(),
        );
        throw const LocalApiException('cancelled', 'Upload cancelled');
      }
      final start = i * chunkSize;
      final end = math.min(bytes.length, start + chunkSize);
      final part = bytes.sublist(start, end);
      final req = http.MultipartRequest('POST', Uri.parse('$_base/tutor/rag/upload/chunk'))
        ..fields['upload_id'] = uploadId
        ..fields['chunk_index'] = '$i'
        ..files.add(http.MultipartFile.fromBytes('file', part, filename: 'part_$i.bin'));
      if (token != null && token.isNotEmpty) {
        req.headers['Authorization'] = 'Bearer $token';
      }
      final streamed = await req.send();
      if (streamed.statusCode != 200) {
        throw LocalApiException('upload-chunk', 'Chunk $i failed (${streamed.statusCode})');
      }
      sent = end;
      final secs = math.max(0.05, sw.elapsedMilliseconds / 1000.0);
      final speed = (sent / (1024 * 1024)) / secs;
      onProgress(sent / math.max(1, bytes.length), sent, bytes.length, speed);
    }

    final completeReq =
        http.MultipartRequest('POST', Uri.parse('$_base/tutor/rag/upload/complete'))
          ..fields['upload_id'] = uploadId;
    if (token != null && token.isNotEmpty) {
      completeReq.headers['Authorization'] = 'Bearer $token';
    }
    final completeStream = await completeReq.send();
    final completeBody = await completeStream.stream.bytesToString();
    if (completeStream.statusCode != 200) {
      throw LocalApiException('upload-complete', completeBody);
    }
    final decoded = jsonDecode(completeBody) as Map<String, dynamic>;
    return decoded['document'] as Map<String, dynamic>;
  }

  // ---- Share Chat Link + Collaborative Room + Real QR (#17) ----
  Future<SharedChatInfo?> shareChat({
    required String chatId,
    required String title,
    required List<Map<String, String>> messages,
    bool allowContinue = true,
    String senderName = '',
  }) async {
    if (!await _ensureAuth()) return null;
    final res = await http.post(
      Uri.parse('$_base/chats/$chatId/share'),
      headers: _headers(),
      body: jsonEncode({
        'title': title,
        'messages': messages,
        'allow_continue': allowContinue,
        if (senderName.trim().isNotEmpty) 'sender_name': senderName.trim(),
      }),
    );
    if (res.statusCode != 201) return null;
    final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    return SharedChatInfo.fromJson(j['share'] as Map<String, dynamic>);
  }

  Future<SharedChatInfo?> fetchSharedRoom(
    String token, {
    bool poll = false,
  }) async {
    final uri = Uri.parse(
      '$_base/shared/${Uri.encodeComponent(token)}${poll ? '?poll=1' : ''}',
    );
    final res = await http.get(uri, headers: {'Accept': 'application/json'});
    if (res.statusCode != 200) return null;
    final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    return SharedChatInfo.fromJson(j);
  }

  Future<SharedChatInfo?> updateSharedRoom(
    String token, {
    bool? allowContinue,
    String? title,
  }) async {
    if (!await _ensureAuth()) return null;
    final body = <String, dynamic>{};
    if (allowContinue != null) body['allow_continue'] = allowContinue;
    if (title != null && title.trim().isNotEmpty) body['title'] = title.trim();
    final res = await http.patch(
      Uri.parse('$_base/shared/${Uri.encodeComponent(token)}'),
      headers: _headers(),
      body: jsonEncode(body),
    );
    if (res.statusCode != 200) return null;
    final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final rawShare = j['share'];
    if (rawShare is! Map<String, dynamic>) return null;
    return SharedChatInfo.fromJson(rawShare);
  }

  Future<SharedChatInfo?> postSharedRoomMessage({
    required String token,
    required String message,
    required String senderName,
    String mode = 'fast',
    bool askAi = true,
  }) async {
    final res = await http.post(
      Uri.parse('$_base/shared/${Uri.encodeComponent(token)}/messages'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'message': message,
        'sender_name': senderName,
        'mode': mode == 'deep' ? 'deep' : 'fast',
        'ask_ai': askAi,
        'translationLanguage': 'Arabic',
      }),
    );
    if (res.statusCode != 201 && res.statusCode != 200) return null;
    final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final existing = await fetchSharedRoom(token, poll: true);
    if (existing == null) return null;
    final rawMsgs = j['messages'];
    final msgs = <SharedRoomMessage>[
      if (rawMsgs is List)
        for (final m in rawMsgs)
          if (m is Map<String, dynamic>) SharedRoomMessage.fromJson(m),
    ];
    final rawParts = j['participants'];
    final parts = <String>[
      if (rawParts is List)
        for (final p in rawParts)
          if ('$p'.trim().isNotEmpty) '$p'.trim(),
    ];
    return SharedChatInfo(
      id: existing.id,
      token: existing.token,
      title: existing.title,
      shareUrl: existing.shareUrl,
      qrUrl: existing.qrUrl,
      qrPngUrl: existing.qrPngUrl,
      qrSvgUrl: existing.qrSvgUrl,
      qrMatrix: existing.qrMatrix,
      allowContinue: existing.allowContinue,
      ownerName: existing.ownerName,
      participants: parts.isEmpty ? existing.participants : parts,
      messages: msgs.isEmpty ? existing.messages : msgs,
      updatedAt: '${j['updated_at'] ?? existing.updatedAt}',
      viewCount: existing.viewCount,
    );
  }

  Stream<SharedRoomStreamEvent> streamSharedRoomMessage({
    required String token,
    required String message,
    required String senderName,
    String mode = 'fast',
    bool askAi = true,
  }) async* {
    final uri = Uri.parse(
      '$_base/shared/${Uri.encodeComponent(token)}/messages/stream',
    );
    final client = http.Client();
    try {
      final req = http.Request('POST', uri)
        ..headers['Content-Type'] = 'application/json'
        ..headers['Accept'] = 'text/event-stream'
        ..body = jsonEncode({
          'message': message,
          'sender_name': senderName,
          'mode': mode == 'deep' ? 'deep' : 'fast',
          'ask_ai': askAi,
          'translationLanguage': 'Arabic',
        });
      final streamed = await client.send(req).timeout(
            const Duration(seconds: 75),
          );
      if (streamed.statusCode >= 400) {
        final body = await streamed.stream.bytesToString();
        var msg = 'تعذر الإرسال إلى الغرفة المشتركة.';
        try {
          final parsed = jsonDecode(body);
          if (parsed is Map<String, dynamic> && parsed['detail'] is String) {
            msg = parsed['detail'] as String;
          }
        } catch (_) {}
        throw LocalApiException('shared-error', msg, statusCode: streamed.statusCode);
      }

      var currentEvent = 'message';
      final dataLines = <String>[];
      SharedRoomStreamEvent? parseEvent() {
        if (dataLines.isEmpty) return null;
        final rawData = dataLines.join('\n');
        dataLines.clear();
        Map<String, dynamic> decoded = const {};
        try {
          final r = jsonDecode(rawData);
          if (r is Map<String, dynamic>) decoded = r;
        } catch (_) {}
        if (currentEvent == 'thinking') {
          return SharedRoomStreamEvent(thinkingNote: decoded['label'] as String?);
        } else if (currentEvent == 'delta') {
          return SharedRoomStreamEvent(deltaToken: decoded['token'] as String?);
        } else if (currentEvent == 'error') {
          throw LocalApiException(
            'stream-error',
            decoded['message'] as String? ?? 'حدث خطأ أثناء البث المباشر.',
          );
        } else if (currentEvent == 'done') {
          final rawMsgs = decoded['messages'];
          final msgs = <SharedRoomMessage>[
            if (rawMsgs is List)
              for (final m in rawMsgs)
                if (m is Map<String, dynamic>) SharedRoomMessage.fromJson(m),
          ];
          final rawParts = decoded['participants'];
          final parts = <String>[
            if (rawParts is List)
              for (final p in rawParts)
                if ('$p'.trim().isNotEmpty) '$p'.trim(),
          ];
          return SharedRoomStreamEvent(
            translation: decoded['translation'] as String?,
            messages: msgs,
            participants: parts,
            updatedAt: decoded['updated_at'] as String?,
          );
        }
        return null;
      }

      await for (final line in streamed.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())) {
        if (line.isEmpty) {
          final evt = parseEvent();
          if (evt != null) yield evt;
          currentEvent = 'message';
        } else if (line.startsWith('event:')) {
          currentEvent = line.substring(6).trim();
        } else if (line.startsWith('data:')) {
          dataLines.add(line.substring(5).trimLeft());
        }
      }
      final tail = parseEvent();
      if (tail != null) yield tail;
    } finally {
      client.close();
    }
  }

  Future<void> revokeShare(String token) async {
    if (!await _ensureAuth()) return;
    await http.delete(Uri.parse('$_base/shared/$token'), headers: _headers());
  }
}
