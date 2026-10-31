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
  });

  final String uid;
  final bool isAnonymous;
  final String? email;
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

  static const _configuredBaseUrl = String.fromEnvironment(
    'TOBI_API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );
  static const _tokenKey = 'tobi.local.access-token';
  static const _uidKey = 'tobi.local.uid';
  static const _emailKey = 'tobi.local.email';
  static const _anonymousKey = 'tobi.local.anonymous';
  static const _deviceIdKey = 'tobi.local.device-id';

  final http.Client _http = http.Client();
  String? _accessToken;
  LocalUser? _currentUser;
  Future<String>? _guestSession;

  String get _baseUrl =>
      _configuredBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
  LocalUser? get currentUser => _currentUser;

  Future<void> initialize() async {
    final preferences = await SharedPreferences.getInstance();
    _accessToken = preferences.getString(_tokenKey);
    final uid = preferences.getString(_uidKey);
    if (_accessToken != null && uid != null) {
      _currentUser = LocalUser(
        uid: uid,
        email: preferences.getString(_emailKey),
        isAnonymous: preferences.getBool(_anonymousKey) ?? true,
      );
    }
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

  Future<void> register(String email, String password) async {
    final data = await request(
      'POST',
      '/auth/register',
      authenticated: false,
      body: {'email': email, 'password': password},
    );
    await _saveSession(data);
  }

  Future<void> resetPassword(String email) async {
    await request(
      'POST',
      '/auth/password-reset',
      authenticated: false,
      body: {'email': email},
    );
  }

  Future<void> signOut() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_tokenKey);
    await preferences.remove(_uidKey);
    await preferences.remove(_emailKey);
    await preferences.remove(_anonymousKey);
    _accessToken = null;
    _currentUser = null;
    notifyListeners();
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
    final response = switch (method) {
      'GET' => await _http.get(uri, headers: headers),
      'POST' => await _http.post(
          uri,
          headers: headers,
          body: body == null ? null : jsonEncode(body),
        ),
      _ =>
        throw ArgumentError.value(method, 'method', 'Unsupported HTTP method'),
    };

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
      final detail = decoded['detail'];
      final error = decoded['error'];
      final message = detail is String
          ? detail
          : error is String
              ? error
              : detail is Map<String, dynamic> && detail['message'] is String
                  ? detail['message'] as String
                  : 'تعذر إكمال الطلب من خادم Tobi.';
      throw LocalApiException(
        decoded['code'] as String? ?? _codeForStatus(response.statusCode),
        message,
        statusCode: response.statusCode,
      );
    }
    return decoded;
  }

  Future<http.Response> uploadFile(
    String path, {
    required String filename,
    required Uint8List bytes,
    Map<String, String> fields = const {},
  }) async {
    final token = await ensureAccessToken();
    final request = http.MultipartRequest('POST', Uri.parse('$_baseUrl$path'))
      ..headers['accept'] = '*/*'
      ..headers['authorization'] = '******'
      ..fields.addAll(fields)
      ..files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: filename),
      );
    request.headers['authorization'] = 'Bearer $token';
    final response = await http.Response.fromStream(await _http.send(request));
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
      final detail = decoded is Map<String, dynamic> ? decoded['detail'] : null;
      final message = detail is String
          ? detail
          : detail is Map<String, dynamic> && detail['message'] is String
              ? detail['message'] as String
              : 'تعذر معالجة الملف على خادم Tobi.';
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

    final email = userData['email'] as String?;
    final anonymous = userData['is_anonymous'] as bool? ??
        userData['isAnonymous'] as bool? ??
        false;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_tokenKey, token);
    await preferences.setString(_uidKey, uid);
    if (email == null) {
      await preferences.remove(_emailKey);
    } else {
      await preferences.setString(_emailKey, email);
    }
    await preferences.setBool(_anonymousKey, anonymous);
    _accessToken = token;
    _currentUser = LocalUser(uid: uid, email: email, isAnonymous: anonymous);
    notifyListeners();
    return token;
  }

  String _codeForStatus(int statusCode) => switch (statusCode) {
        401 => 'unauthenticated',
        404 => 'not-found',
        409 => 'already-exists',
        422 => 'invalid-argument',
        429 => 'resource-exhausted',
        501 => 'password-reset-disabled',
        >= 500 => 'unavailable',
        _ => 'request-failed',
      };
}
