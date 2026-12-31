import 'dart:convert';

import 'package:http/http.dart' as http;

import '../local_api.dart';

class SuperToolsApi {
  SuperToolsApi._();
  static final SuperToolsApi instance = SuperToolsApi._();

  String get _base => LocalApiClient.instance.baseUrl;

  Future<Map<String, String>> _authHeaders() async {
    String? token;
    try {
      token = await LocalApiClient.instance.ensureAccessToken();
    } catch (_) {
      token = LocalApiClient.instance.token;
    }
    return {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  Future<Map<String, dynamic>?> fetchStatus() async {
    try {
      final sw = Stopwatch()..start();
      final res = await http
          .get(Uri.parse('$_base/status'))
          .timeout(const Duration(seconds: 5));
      sw.stop();
      if (res.statusCode != 200) return null;
      final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      data['latency_ms'] = sw.elapsedMilliseconds;
      return data;
    } catch (_) {
      return null;
    }
  }

  Future<String?> enhancePrompt({
    required String prompt,
    required bool isEnglish,
    String style = 'detailed',
  }) async {
    try {
      final res = await http.post(
        Uri.parse('$_base/chat/enhance-prompt'),
        headers: await _authHeaders(),
        body: jsonEncode({
          'prompt': prompt,
          'language': isEnglish ? 'en' : 'ar',
          'style': style,
        }),
      ).timeout(const Duration(seconds: 25));
      if (res.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      return '${j['enhanced'] ?? ''}'.trim();
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> generateMindMap({
    required String topic,
    String lessonContext = '',
    String ragDocId = '',
    required bool isEnglish,
  }) async {
    try {
      final res = await http.post(
        Uri.parse('$_base/tutor/mindmap'),
        headers: await _authHeaders(),
        body: jsonEncode({
          'topic': topic,
          'lesson_context': lessonContext,
          'rag_doc_id': ragDocId,
          'language': isEnglish ? 'en' : 'ar',
        }),
      ).timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) return null;
      return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> generateSlideDeck({
    required String topic,
    int slideCount = 6,
    String lessonContext = '',
    String ragDocId = '',
    required bool isEnglish,
  }) async {
    try {
      final res = await http.post(
        Uri.parse('$_base/tutor/slide-deck'),
        headers: await _authHeaders(),
        body: jsonEncode({
          'topic': topic,
          'slide_count': slideCount,
          'lesson_context': lessonContext,
          'rag_doc_id': ragDocId,
          'language': isEnglish ? 'en' : 'ar',
        }),
      ).timeout(const Duration(seconds: 35));
      if (res.statusCode != 200) return null;
      return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> evaluateFeynman({
    required String topic,
    required String explanation,
    required bool isEnglish,
  }) async {
    try {
      final res = await http.post(
        Uri.parse('$_base/tutor/feynman'),
        headers: await _authHeaders(),
        body: jsonEncode({
          'topic': topic,
          'explanation': explanation,
          'language': isEnglish ? 'en' : 'ar',
        }),
      ).timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) return null;
      return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> generateCheatSheet({
    required String topic,
    String lessonContext = '',
    String ragDocId = '',
    required bool isEnglish,
  }) async {
    try {
      final res = await http.post(
        Uri.parse('$_base/tutor/cheatsheet'),
        headers: await _authHeaders(),
        body: jsonEncode({
          'topic': topic,
          'lesson_context': lessonContext,
          'rag_doc_id': ragDocId,
          'language': isEnglish ? 'en' : 'ar',
        }),
      ).timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) return null;
      return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> queryMultiRag({
    required List<String> docIds,
    required String query,
  }) async {
    try {
      final res = await http.post(
        Uri.parse('$_base/tutor/rag/query-multi'),
        headers: await _authHeaders(),
        body: jsonEncode({'doc_ids': docIds, 'query': query}),
      ).timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return null;
      return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }
}
