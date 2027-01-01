import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class LocalUser {
  const LocalUser({
    required this.uid,
    required this.isAnonymous,
    this.email,
    this.displayName = '',
    this.avatarData = '',
  });

  final String uid;
  final bool isAnonymous;
  final String? email;
  final String displayName;
  final String avatarData;

  String get preferredName {
    final clean = displayName.trim();
    if (clean.isNotEmpty) return clean;
    final mail = email?.trim() ?? '';
    if (mail.contains('@')) return mail.split('@').first;
    return isAnonymous ? 'حساب ضيف' : 'حساب توبي';
  }

  Uint8List? get avatarBytes {
    final raw = avatarData.trim();
    if (raw.isEmpty) return null;
    try {
      final comma = raw.indexOf(',');
      final b64 = comma >= 0 ? raw.substring(comma + 1) : raw;
      return base64Decode(b64);
    } catch (_) {
      return null;
    }
  }
}

class FeedbackSubmitResult {
  const FeedbackSubmitResult({
    required this.comment,
    required this.savedToServer,
    required this.emailSent,
    required this.whatsappSent,
    required this.whatsappUrl,
    required this.mailtoUrl,
    this.officialLetterText = '',
    this.emailSubject = 'تطبيق توبي الرسمي | الشكوى والتقييم',
    this.cardImageBytes,
    this.rating,
    this.category = 'feedback',
    this.emailRecipient = LocalApiClient.defaultFeedbackEmail,
    this.whatsappNumber = LocalApiClient.defaultFeedbackWhatsapp,
  });

  final String comment;
  final bool savedToServer;
  final bool emailSent;
  final bool whatsappSent;
  final String whatsappUrl;
  final String mailtoUrl;
  final String officialLetterText;
  final String emailSubject;
  final Uint8List? cardImageBytes;
  final int? rating;
  final String category;
  final String emailRecipient;
  final String whatsappNumber;
}

class AuthSessionInfo {
  const AuthSessionInfo({
    required this.id,
    required this.userAgent,
    required this.createdAt,
    required this.expiresAt,
    required this.isCurrent,
  });

  final String id;
  final String userAgent;
  final int createdAt;
  final int expiresAt;
  final bool isCurrent;
}

class SseEvent {
  const SseEvent({required this.event, required this.data});

  final String event;
  final String data;
}

class LocalApiException implements Exception {
  const LocalApiException(this.code, this.message, {this.statusCode});

  final String code;
  final String message;
  final int? statusCode;
}

class LocalApiClient extends ChangeNotifier {
  LocalApiClient._();

  static final LocalApiClient instance = LocalApiClient._();

  static const defaultCloudBaseUrl = 'https://tobi-api-0m9s.onrender.com';
  static const defaultLocalBaseUrl = 'http://127.0.0.1:8000';
  static const defaultFeedbackEmail = '2499tobi@gmail.com';
  static const defaultFeedbackWhatsapp = '249909520542';
  static const _configuredBaseUrl = String.fromEnvironment(
    'TOBI_API_BASE_URL',
    defaultValue: defaultLocalBaseUrl,
  );
  static const _customBaseUrlKey = 'tobi.local.custom-base-url';
  static const _requestTimeout = Duration(seconds: 75);
  static const _uploadTimeout = Duration(seconds: 95);
  static const _tokenKey = 'tobi.local.access-token';
  static const _uidKey = 'tobi.local.uid';
  static const _emailKey = 'tobi.local.email';
  static const _displayNameKey = 'tobi.local.display-name';
  static const _avatarDataKey = 'tobi.local.avatar-data';
  static const _anonymousKey = 'tobi.local.anonymous';
  static const _deviceIdKey = 'tobi.local.device-id';

  final http.Client _http = http.Client();
  String? _accessToken;
  LocalUser? _currentUser;
  Future<String>? _guestSession;
  String? _customBaseUrl;

  String get _baseUrl {
    final override = _customBaseUrl?.trim();
    final chosen = (override != null && override.isNotEmpty)
        ? override
        : _configuredBaseUrl.trim();
    return chosen.replaceAll(RegExp(r'/+$'), '');
  }

  String get baseUrl => _baseUrl;
  String? get customBaseUrl => _customBaseUrl;
  String? get token => _accessToken;
  bool get isCloudServer => _baseUrl.startsWith('https://');
  LocalUser? get currentUser => _currentUser;

  Future<String> ensureSession() => ensureAccessToken();

  Future<void> initialize() async {
    final preferences = await SharedPreferences.getInstance();
    final savedUrl = preferences.getString(_customBaseUrlKey)?.trim();
    if (savedUrl != null && savedUrl.isNotEmpty) {
      _customBaseUrl = savedUrl.replaceAll(RegExp(r'/+$'), '');
    }
    _accessToken = preferences.getString(_tokenKey);
    final uid = preferences.getString(_uidKey);
    if (_accessToken != null && uid != null) {
      _currentUser = LocalUser(
        uid: uid,
        email: preferences.getString(_emailKey),
        displayName: preferences.getString(_displayNameKey) ?? '',
        avatarData: preferences.getString(_avatarDataKey) ?? '',
        isAnonymous: preferences.getBool(_anonymousKey) ?? true,
      );
      unawaited(refreshCurrentUser());
    }
    if (isCloudServer) {
      // Pre-warm cloud server DNS/TLS connection right on startup so first reply is fast.
      unawaited(checkHealth());
    }
  }

  /// Updates the active Tobi backend URL (e.g. cloud Render URL vs laptop local server)
  /// and clears cached auth tokens from the previous server cleanly.
  Future<void> setServerBaseUrl(String? rawUrl) async {
    final preferences = await SharedPreferences.getInstance();
    final trimmed = rawUrl?.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmed == null || trimmed.isEmpty) {
      await preferences.remove(_customBaseUrlKey);
      _customBaseUrl = null;
    } else {
      final parsed = Uri.tryParse(trimmed);
      if (parsed == null ||
          !(parsed.isScheme('http') || parsed.isScheme('https')) ||
          parsed.host.isEmpty) {
        throw const LocalApiException(
          'invalid-url',
          'الرجاء إدخال رابط خادم صحيح يبدأ بـ https:// أو http://',
        );
      }
      await preferences.setString(_customBaseUrlKey, trimmed);
      _customBaseUrl = trimmed;
    }
    await preferences.remove(_tokenKey);
    await preferences.remove(_uidKey);
    await preferences.remove(_emailKey);
    await preferences.remove(_displayNameKey);
    await preferences.remove(_avatarDataKey);
    await preferences.remove(_anonymousKey);
    _accessToken = null;
    _currentUser = null;
    notifyListeners();
  }

  Future<String> ensureAccessToken() async {
    final token = _accessToken;
    if (token != null && token.isNotEmpty) return token;
    return _guestSession ??= _createGuestSession().whenComplete(() {
      _guestSession = null;
    });
  }

  Future<String> _createGuestSession() async {
    final preferences = await SharedPreferences.getInstance();
    var deviceId = preferences.getString(_deviceIdKey);
    if (deviceId == null) {
      final random = Random.secure();
      deviceId = List.generate(
        16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      await preferences.setString(_deviceIdKey, deviceId);
    }
    final data = await request(
      'POST',
      '/auth/guest',
      authenticated: false,
      body: {'device_id': deviceId},
    );
    return _saveSession(data);
  }

  Future<void> signIn(String email, String password) async {
    final data = await request(
      'POST',
      '/auth/login',
      authenticated: false,
      body: {'email': email, 'password': password},
    );
    await _saveSession(data);
  }

  Future<bool> isOtpEmailEnabled() async {
    try {
      final data = await request('GET', '/auth/capabilities', authenticated: false);
      return data['otp_email_enabled'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> sendOtp(
    String email, {
    String purpose = 'register',
  }) async {
    return request(
      'POST',
      '/auth/send-otp',
      authenticated: false,
      body: {'email': email, 'purpose': purpose},
    );
  }

  Future<void> register(
    String email,
    String password, {
    String displayName = '',
    String? otpCode,
  }) async {
    final body = <String, Object?>{
      'email': email,
      'password': password,
    };
    if (displayName.trim().isNotEmpty) {
      body['display_name'] = displayName.trim();
    }
    if (otpCode != null && otpCode.trim().isNotEmpty) {
      body['otp_code'] = otpCode.trim();
    }
    final data = await request(
      'POST',
      '/auth/register',
      authenticated: false,
      body: body,
    );
    await _saveSession(data);
  }

  Future<Map<String, dynamic>> requestPasswordReset(String email) {
    return request(
      'POST',
      '/auth/password-reset',
      authenticated: false,
      body: {'email': email},
    );
  }

  Future<void> resetPassword(String email) async {
    await requestPasswordReset(email);
  }

  Future<void> confirmPasswordReset({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    final data = await request(
      'POST',
      '/auth/password-reset/confirm',
      authenticated: false,
      body: {
        'email': email,
        'code': code.trim(),
        'new_password': newPassword,
      },
    );
    await _saveSession(data);
  }

  Future<Map<String, dynamic>> changePassword({
    required String currentPassword,
    required String newPassword,
    bool revokeOtherSessions = false,
  }) {
    return request(
      'POST',
      '/auth/change-password',
      body: {
        'current_password': currentPassword,
        'new_password': newPassword,
        'revoke_other_sessions': revokeOtherSessions,
      },
    );
  }

  Future<List<AuthSessionInfo>> listSessions() async {
    final data = await request('GET', '/auth/sessions');
    final raw = data['sessions'];
    if (raw is! List) return const [];
    return raw.whereType<Map<String, dynamic>>().map((item) {
      return AuthSessionInfo(
        id: item['id'] as String? ?? '',
        userAgent: item['user_agent'] as String? ?? 'جهاز متصل',
        createdAt: (item['created_at'] as num?)?.toInt() ?? 0,
        expiresAt: (item['expires_at'] as num?)?.toInt() ?? 0,
        isCurrent: item['is_current'] == true,
      );
    }).toList(growable: false);
  }

  Future<int> revokeSessions({
    bool keepCurrent = false,
    String? sessionId,
  }) async {
    final path = sessionId != null
        ? '/auth/sessions/${Uri.encodeComponent(sessionId)}'
        : '/auth/sessions?keep_current=$keepCurrent';
    final data = await request('DELETE', path);
    final revoked = (data['revoked'] as num?)?.toInt() ?? 0;
    if (!keepCurrent && sessionId == null) {
      await signOut();
    }
    return revoked;
  }

  String _resolveLocalCategory(String comment, int? rating, String? category) {
    if (category == 'rating' || category == 'complaint' || category == 'feedback') {
      return category!;
    }
    const complaintWords = [
      'مشكلة',
      'شكوى',
      'عطل',
      'خطأ',
      'فشل',
      'لا يعمل',
      'توقف',
      'بطيء',
      'سيئ',
      'رديء',
    ];
    final lower = comment.toLowerCase();
    if (complaintWords.any(lower.contains)) return 'complaint';
    if (rating != null) return rating <= 2 ? 'complaint' : 'rating';
    return 'feedback';
  }

  String _formatLocalOfficialLetter({
    required String comment,
    required int? rating,
    required String category,
    required String senderLabel,
  }) {
    final starText = rating != null
        ? '${'★' * rating}${'☆' * (5 - rating)} ($rating من 5 نجمات)'
        : '';
    final opening = switch (category) {
      'complaint' =>
        'السلام عليكم ورحمة الله وبركاته،،\n'
            'تحية احترام وتقدير من أسرة *تطبيق توبي الرسمي*.\n\n'
            'نرفع إلى عنايتكم *بلاغاً / شكوى رسمية* وردت من أحد مستخدمي التطبيق للمراجعة والمعالجة:',
      'rating' =>
        'السلام عليكم ورحمة الله وبركاته،،\n'
            'تحية طيبة مفعمة بالتقدير من أسرة *تطبيق توبي الرسمي*.\n\n'
            'يسعدنا إحاطتكم بورود *تقييم رسمي جديد* من أحد مستخدمي التطبيق:',
      _ =>
        'السلام عليكم ورحمة الله وبركاته،،\n'
            'تحية ودٍّ وتقدير من أسرة *تطبيق توبي الرسمي*.\n\n'
            'تفضّل أحد مستخدمي التطبيق بمشاركة هذه *الملاحظة الرسمية*:',
    };
    final kindTitle = switch (category) {
      'complaint' => 'شكوى رسمية / طلب متابعة',
      'rating' => 'تقييم مستخدم رسمي',
      _ => 'ملاحظة / اقتراح رسمي',
    };
    final lines = <String>[
      '╔══════════════════════════════╗',
      '   ✦ تطبيق توبي الرسمي • TOBI AI ✦',
      '╚══════════════════════════════╝',
      '🖼️ *الشعار:* توبي الرسمي (TOBI AI)',
      '',
      opening,
      '',
      '📌 *التصنيف:* $kindTitle',
      if (starText.isNotEmpty) '⭐ *التقييم الممنوح:* $starText',
      '📝 *نص الرسالة والملاحظة:*',
      '«$comment»',
      '',
      '👤 *المُرسِل:* $senderLabel',
      '📧 *البريد الرسمي:* $defaultFeedbackEmail',
      '📱 *واتساب الدعم:* +$defaultFeedbackWhatsapp',
      '🕒 *الوقت:* ${DateTime.now().toIso8601String()}',
      '',
      '*مع خالص التقدير، إدارة تطبيق توبي الرسمي — Tobi AI*',
    ];
    return lines.join('\n');
  }

  FeedbackSubmitResult _buildFeedbackResult(
    String cleaned, {
    required bool savedToServer,
    int? rating,
    String? category,
    String? clientCardBase64,
    Map<String, dynamic>? delivery,
  }) {
    final user = _currentUser;
    final hasEmail = user != null && (user.email?.trim().isNotEmpty ?? false);
    final senderLabel = hasEmail
        ? '${user.preferredName} (${user.email})'
        : (user?.preferredName ?? 'مستخدم تطبيق توبي');
    final resolvedCategory = _resolveLocalCategory(
      cleaned,
      rating ?? (delivery?['rating'] as num?)?.toInt(),
      category ?? (delivery?['category'] as String?),
    );
    final body = _formatLocalOfficialLetter(
      comment: cleaned,
      rating: rating,
      category: resolvedCategory,
      senderLabel: senderLabel,
    );
    final rawSubject = delivery?['email_subject'] as String?;
    final subject = (rawSubject != null && rawSubject.trim().isNotEmpty)
        ? rawSubject.trim()
        : switch (resolvedCategory) {
            'complaint' => 'تطبيق توبي الرسمي | شكوى وملاحظة رسمية',
            'rating' =>
              'تطبيق توبي الرسمي | تقييم رسمي${rating != null ? ' (${'★' * rating})' : ''}',
            _ => 'تطبيق توبي الرسمي | رسالة وملاحظة جديدة',
          };
    final rawEmail = delivery?['email_recipient'] as String?;
    final rawWa = delivery?['whatsapp_number'] as String?;
    final rawWaUrl = delivery?['whatsapp_url'] as String?;
    final rawMailUrl = delivery?['mailto_url'] as String?;
    final rawLetter = delivery?['letter_text'] as String?;
    final rawCardB64 = delivery?['card_image_b64'] as String? ?? clientCardBase64;
    Uint8List? cardBytes;
    if (rawCardB64 != null && rawCardB64.trim().isNotEmpty) {
      try {
        cardBytes = base64Decode(rawCardB64.trim());
      } catch (_) {}
    }
    final emailRecipient = (rawEmail != null && rawEmail.trim().isNotEmpty)
        ? rawEmail.trim()
        : defaultFeedbackEmail;
    final whatsappNumber = (rawWa != null && rawWa.trim().isNotEmpty)
        ? rawWa.trim()
        : defaultFeedbackWhatsapp;
    final effectiveLogoUrl = isCloudServer ? '$_baseUrl/brand/logo' : null;
    final finalBody = (rawLetter != null && rawLetter.trim().isNotEmpty)
        ? rawLetter.trim()
        : (effectiveLogoUrl != null
            ? body.replaceFirst(
                '🖼️ *الشعار:* توبي الرسمي (TOBI AI)',
                '🖼️ *شعار التطبيق:* $effectiveLogoUrl',
              )
            : body);
    final whatsappUrl = (rawWaUrl != null && rawWaUrl.trim().isNotEmpty)
        ? rawWaUrl.trim()
        : 'https://wa.me/$whatsappNumber?text=${Uri.encodeComponent(finalBody)}';
    final mailtoUrl = (rawMailUrl != null && rawMailUrl.trim().isNotEmpty)
        ? rawMailUrl.trim()
        : 'mailto:$emailRecipient'
            '?subject=${Uri.encodeComponent(subject)}'
            '&body=${Uri.encodeComponent(finalBody)}';
    return FeedbackSubmitResult(
      comment: cleaned,
      savedToServer: savedToServer,
      emailSent: delivery?['email_sent'] == true,
      whatsappSent: delivery?['whatsapp_sent'] == true,
      whatsappUrl: whatsappUrl,
      mailtoUrl: mailtoUrl,
      officialLetterText: finalBody,
      emailSubject: subject,
      cardImageBytes: cardBytes,
      rating: rating ?? (delivery?['rating'] as num?)?.toInt(),
      category: resolvedCategory,
      emailRecipient: emailRecipient,
      whatsappNumber: whatsappNumber,
    );
  }

  Future<FeedbackSubmitResult> submitFeedback(
    String comment, {
    int? rating,
    String? category,
    String? cardImageBase64,
  }) async {
    var cleaned = comment.trim();
    if (cleaned.isEmpty && rating == null) {
      return _buildFeedbackResult('', savedToServer: false);
    }
    if (cleaned.isEmpty && rating != null) {
      cleaned = 'تقييم التطبيق بـ $rating من 5 نجمات';
    }
    final resolvedCategory = _resolveLocalCategory(cleaned, rating, category);
    final payload = <String, Object?>{
      'comment': cleaned,
      if (rating != null) 'rating': rating,
      'category': resolvedCategory,
      if (cardImageBase64 != null && cardImageBase64.isNotEmpty)
        'card_image_b64': cardImageBase64,
    };

    try {
      final response = await request(
        'POST',
        '/feedback',
        body: payload,
      );
      final rawDelivery = response['delivery'];
      final delivery =
          rawDelivery is Map<String, dynamic> ? rawDelivery : null;
      return _buildFeedbackResult(
        cleaned,
        savedToServer: true,
        rating: rating,
        category: resolvedCategory,
        clientCardBase64: cardImageBase64,
        delivery: delivery,
      );
    } on LocalApiException {
      rethrow;
    } catch (_) {
      return _buildFeedbackResult(
        cleaned,
        savedToServer: false,
        rating: rating,
        category: resolvedCategory,
        clientCardBase64: cardImageBase64,
      );
    }
  }

  Future<LocalUser?> refreshCurrentUser() async {
    if (_accessToken == null || _accessToken!.isEmpty) return _currentUser;
    try {
      final data = await request('GET', '/auth/me');
      final userMap = data['user'];
      if (userMap is Map<String, dynamic>) {
        return await _saveUserObject(userMap);
      }
    } on LocalApiException catch (error) {
      if (error.statusCode == 401) {
        await signOut();
      }
    } catch (_) {}
    return _currentUser;
  }

  Future<LocalUser> updateProfile({
    String? displayName,
    bool clearAvatar = false,
  }) async {
    final body = <String, Object?>{'clear_avatar': clearAvatar};
    if (displayName != null) {
      body['display_name'] = displayName.trim();
    }
    final data = await request('PATCH', '/auth/profile', body: body);
    final userMap = data['user'];
    if (userMap is! Map<String, dynamic>) {
      throw const LocalApiException(
        'invalid-response',
        'لم يُرجع الخادم بيانات الملف الشخصي.',
      );
    }
    return _saveUserObject(userMap);
  }

  Future<LocalUser> uploadProfileAvatar({
    required String filename,
    required Uint8List bytes,
  }) async {
    final response = await uploadFile(
      '/auth/profile/avatar',
      filename: filename,
      bytes: bytes,
    );
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic> ||
        decoded['user'] is! Map<String, dynamic>) {
      throw const LocalApiException(
        'invalid-response',
        'لم يُرجع الخادم بيانات الصورة الشخصية.',
      );
    }
    return _saveUserObject(decoded['user'] as Map<String, dynamic>);
  }

  Future<void> signOut() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_tokenKey);
    await preferences.remove(_uidKey);
    await preferences.remove(_emailKey);
    await preferences.remove(_displayNameKey);
    await preferences.remove(_avatarDataKey);
    await preferences.remove(_anonymousKey);
    _accessToken = null;
    _currentUser = null;
    notifyListeners();
  }

  Future<bool> checkHealth([String? rawUrl]) async {
    final target = (rawUrl == null || rawUrl.trim().isEmpty)
        ? _baseUrl
        : rawUrl.trim().replaceAll(RegExp(r'/+$'), '');
    try {
      final response = await _http
          .get(Uri.parse('$target/health'))
          .timeout(const Duration(seconds: 20));
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, Object?>? body,
    bool authenticated = true,
  }) async {
    final headers = <String, String>{'accept': 'application/json'};
    if (body != null) headers['content-type'] = 'application/json';
    if (authenticated) {
      final token = await ensureAccessToken();
      headers['authorization'] = 'Bearer $token';
    }

    final uri = Uri.parse('$_baseUrl$path');
    final http.Response response;
    try {
      response = switch (method) {
        'GET' => await _http.get(uri, headers: headers).timeout(_requestTimeout),
        'POST' => await _http
            .post(
              uri,
              headers: headers,
              body: body == null ? null : jsonEncode(body),
            )
            .timeout(_requestTimeout),
        'PATCH' => await _http
            .patch(
              uri,
              headers: headers,
              body: body == null ? null : jsonEncode(body),
            )
            .timeout(_requestTimeout),
        'PUT' => await _http
            .put(
              uri,
              headers: headers,
              body: body == null ? null : jsonEncode(body),
            )
            .timeout(_requestTimeout),
        'DELETE' => await _http
            .delete(
              uri,
              headers: headers,
              body: body == null ? null : jsonEncode(body),
            )
            .timeout(_requestTimeout),
        _ =>
          throw ArgumentError.value(method, 'method', 'Unsupported HTTP method'),
      };
    } on TimeoutException {
      throw const LocalApiException(
        'timeout',
        'الخادم تأخر في الرد (قد يكون الخادم السحابي في وضع الاستيقاظ — انتظر لحظات وحاول مرة أخرى).',
        statusCode: 504,
      );
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw LocalApiException(
        'invalid-response',
        'أعاد خادم Tobi استجابة غير مفهومة.',
        statusCode: response.statusCode,
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw LocalApiException(
        'invalid-response',
        'أعاد خادم Tobi بيانات غير صالحة.',
        statusCode: response.statusCode,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _throwResponseError(response, fallback: 'تعذر إكمال الطلب من خادم Tobi.');
    }
    return decoded;
  }

  Future<Uint8List> postBinary(
    String path, {
    required Map<String, Object?> body,
    bool authenticated = true,
    String accept = 'audio/mpeg,audio/wav,*/*',
  }) async {
    final headers = <String, String>{
      'accept': accept,
      'content-type': 'application/json',
    };
    if (authenticated) {
      final token = await ensureAccessToken();
      headers['authorization'] = 'Bearer $token';
    }

    final uri = Uri.parse('$_baseUrl$path');
    final http.Response response;
    try {
      response = await _http
          .post(
            uri,
            headers: headers,
            body: jsonEncode(body),
          )
          .timeout(_requestTimeout);
    } on TimeoutException {
      throw const LocalApiException(
        'timeout',
        'تأخر استخراج الصوت من الخادم — حاول مرة أخرى بعد لحظات.',
        statusCode: 504,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _throwResponseError(response, fallback: 'تعذر توليد الصوت من خادم Tobi.');
    }
    return response.bodyBytes;
  }

  Future<Uint8List> exportFormattedPdf({
    required String title,
    String subtitle = '',
    String filename = 'tobi_notes',
    List<Map<String, String>> sections = const [],
    String bodyFallback = '',
  }) {
    return postBinary(
      '/export/pdf',
      accept: 'application/pdf,*/*',
      body: {
        'title': title,
        'subtitle': subtitle,
        'filename': filename,
        'sections': sections,
        'body_fallback': bodyFallback,
      },
    );
  }

  Stream<SseEvent> streamSse(
    String method,
    String path, {
    Map<String, Object?>? body,
    bool authenticated = true,
  }) async* {
    final request = http.Request(method, Uri.parse('$_baseUrl$path'));
    request.headers['accept'] = 'text/event-stream';
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    if (authenticated) {
      final token = await ensureAccessToken();
      request.headers['authorization'] = 'Bearer $token';
    }

    final http.StreamedResponse streamed;
    try {
      streamed = await _http.send(request).timeout(_requestTimeout);
    } on TimeoutException {
      throw const LocalApiException(
        'timeout',
        'تأخر الخادم في بدء البث المباشر — حاول مرة أخرى.',
        statusCode: 504,
      );
    }

    if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
      final textBody = await streamed.stream.bytesToString();
      _throwResponseError(
        http.Response(textBody, streamed.statusCode),
        fallback: 'تعذر بدء البث المباشر من خادم Tobi.',
      );
    }

    var eventName = 'message';
    final dataLines = <String>[];
    await for (final line
        in streamed.stream.transform(utf8.decoder).transform(const LineSplitter())) {
      if (line.isEmpty) {
        if (dataLines.isNotEmpty) {
          yield SseEvent(event: eventName, data: dataLines.join('\n'));
          eventName = 'message';
          dataLines.clear();
        }
        continue;
      }
      if (line.startsWith('event:')) {
        eventName = line.substring(6).trim();
      } else if (line.startsWith('data:')) {
        dataLines.add(line.substring(5).trimLeft());
      }
    }
    if (dataLines.isNotEmpty) {
      yield SseEvent(event: eventName, data: dataLines.join('\n'));
    }
  }

  String _extractErrorMessage(dynamic decoded, String fallback) {
    if (decoded is! Map<String, dynamic>) return fallback;
    final detail = decoded['detail'];
    final error = decoded['error'];
    if (detail is String && detail.trim().isNotEmpty) return detail;
    if (error is String && error.trim().isNotEmpty) return error;
    if (detail is Map<String, dynamic> && detail['message'] is String) {
      return detail['message'] as String;
    }
    if (detail is List && detail.isNotEmpty) {
      final first = detail.first;
      if (first is Map<String, dynamic> && first['msg'] is String) {
        return first['msg'] as String;
      }
      if (first is String && first.trim().isNotEmpty) return first;
    }
    return fallback;
  }

  Never _throwResponseError(
    http.Response response, {
    required String fallback,
  }) {
    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw LocalApiException(
        'invalid-response',
        'أعاد خادم Tobi استجابة غير مفهومة.',
        statusCode: response.statusCode,
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw LocalApiException(
        'invalid-response',
        'أعاد خادم Tobi بيانات غير صالحة.',
        statusCode: response.statusCode,
      );
    }
    final message = _extractErrorMessage(decoded, fallback);
    throw LocalApiException(
      decoded['code'] as String? ?? _codeForStatus(response.statusCode),
      message,
      statusCode: response.statusCode,
    );
  }

  Future<http.Response> uploadFile(
    String path, {
    required String filename,
    required Uint8List bytes,
    Map<String, String> fields = const {},
    Duration? timeout,
  }) async {
    final effectiveTimeout = timeout ?? _uploadTimeout;
    final token = await ensureAccessToken();
    final request = http.MultipartRequest('POST', Uri.parse('$_baseUrl$path'))
      ..headers['accept'] = '*/*'
      ..headers['authorization'] = 'Bearer $token'
      ..fields.addAll(fields)
      ..files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: filename),
      );
    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _http.send(request).timeout(effectiveTimeout),
      ).timeout(effectiveTimeout);
    } on TimeoutException {
      throw const LocalApiException(
        'timeout',
        'تأخر رفع أو معالجة الملف على الخادم — حاول مرة أخرى.',
        statusCode: 504,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      dynamic decoded;
      try {
        decoded = jsonDecode(response.body);
      } on FormatException {
        throw LocalApiException(
          'invalid-response',
          'أعاد خادم Tobi استجابة غير مفهومة.',
          statusCode: response.statusCode,
        );
      }
      final message =
          _extractErrorMessage(decoded, 'تعذر معالجة الملف على خادم Tobi.');
      throw LocalApiException(
        _codeForStatus(response.statusCode),
        message,
        statusCode: response.statusCode,
      );
    }
    return response;
  }

  Future<String> _saveSession(Map<String, dynamic> data) async {
    final token = data['access_token'] as String? ?? data['token'] as String?;
    final userData = data['user'] is Map<String, dynamic>
        ? data['user'] as Map<String, dynamic>
        : data;
    final uid = userData['uid'] as String? ?? userData['id'] as String?;
    if (token == null || token.isEmpty || uid == null || uid.isEmpty) {
      throw const LocalApiException(
        'invalid-response',
        'لم يُرجع خادم Tobi جلسة مستخدم صالحة.',
      );
    }

    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_tokenKey, token);
    _accessToken = token;
    await _saveUserObject(userData);
    return token;
  }

  Future<LocalUser> _saveUserObject(Map<String, dynamic> userData) async {
    final uid = userData['uid'] as String? ??
        userData['id'] as String? ??
        _currentUser?.uid ??
        '';
    final email = userData['email'] as String?;
    final displayName = userData['display_name'] as String? ??
        userData['displayName'] as String? ??
        '';
    final avatarData = userData['avatar_data'] as String? ??
        userData['avatarData'] as String? ??
        '';
    final anonymous = userData['is_anonymous'] as bool? ??
        userData['isAnonymous'] as bool? ??
        false;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_uidKey, uid);
    if (email == null) {
      await preferences.remove(_emailKey);
    } else {
      await preferences.setString(_emailKey, email);
    }
    await preferences.setString(_displayNameKey, displayName);
    await preferences.setString(_avatarDataKey, avatarData);
    await preferences.setBool(_anonymousKey, anonymous);
    final updated = LocalUser(
      uid: uid,
      email: email,
      displayName: displayName,
      avatarData: avatarData,
      isAnonymous: anonymous,
    );
    _currentUser = updated;
    notifyListeners();
    return updated;
  }

  String _codeForStatus(int statusCode) => switch (statusCode) {
        401 => 'unauthenticated',
        404 => 'not-found',
        409 => 'already-exists',
        422 => 'invalid-argument',
        429 => 'resource-exhausted',
        501 => 'password-reset-disabled',
        503 => 'service-unavailable',
        >= 500 => 'unavailable',
        _ => 'request-failed',
      };
}
