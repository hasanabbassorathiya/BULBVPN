import 'dart:async';
import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

/// Supabase project settings for account sign-in.
///
/// Reads `SUPABASE_URL` and `SUPABASE_ANON_KEY` from `.env` or from build-time
/// `--dart-define` values. Both are public client values; the anon key is the
/// same key Supabase tells clients to ship. An empty value leaves accounts in
/// an explicit "not configured" state instead of failing at runtime.
class SupabaseConfig {
  static String _dotenv(String key) {
    try {
      return dotenv.env[key]?.trim() ?? '';
    } catch (_) {
      return '';
    }
  }

  static String get url {
    const build = String.fromEnvironment('SUPABASE_URL');
    final env = _dotenv('SUPABASE_URL');
    var value = env.isEmpty ? build.trim() : env;
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value;
  }

  static String get anonKey {
    const build = String.fromEnvironment('SUPABASE_ANON_KEY');
    final env = _dotenv('SUPABASE_ANON_KEY');
    return env.isEmpty ? build.trim() : env;
  }

  static bool get isConfigured => url.isNotEmpty && anonKey.isNotEmpty;
}

class SupabaseAuthException implements Exception {
  const SupabaseAuthException(this.message, {this.statusCode, this.code});

  final String message;
  final int? statusCode;
  final String? code;

  @override
  String toString() => message;
}

class SupabaseUser {
  const SupabaseUser({
    required this.id,
    this.email,
    this.createdAt,
    this.emailConfirmed = false,
  });

  final String id;
  final String? email;
  final DateTime? createdAt;
  final bool emailConfirmed;

  factory SupabaseUser.fromJson(Map<String, dynamic> json) {
    final confirmed = json['email_confirmed_at'] ?? json['confirmed_at'];
    return SupabaseUser(
      id: json['id']?.toString() ?? '',
      email: json['email']?.toString(),
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()),
      emailConfirmed: confirmed != null && confirmed.toString().isNotEmpty,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    if (createdAt != null) 'created_at': createdAt!.toIso8601String(),
    if (emailConfirmed)
      'email_confirmed_at': createdAt?.toIso8601String() ?? 'confirmed',
  };
}

class SupabaseSession {
  const SupabaseSession({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.user,
  });

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final SupabaseUser user;

  bool get isExpired =>
      DateTime.now().isAfter(expiresAt.subtract(const Duration(seconds: 30)));

  factory SupabaseSession.fromJson(
    Map<String, dynamic> json, {
    SupabaseUser? user,
  }) {
    final rawUser = json['user'];
    final parsedUser =
        user ??
        (rawUser is Map
            ? SupabaseUser.fromJson(Map<String, dynamic>.from(rawUser))
            : null);
    if (parsedUser == null || parsedUser.id.isEmpty) {
      throw const SupabaseAuthException(
        'The sign-in response was incomplete. Try again.',
      );
    }
    final expiresIn = (json['expires_in'] as num?)?.toInt() ?? 3600;
    return SupabaseSession(
      accessToken: json['access_token']?.toString() ?? '',
      refreshToken: json['refresh_token']?.toString() ?? '',
      expiresAt: DateTime.now().add(Duration(seconds: expiresIn)),
      user: parsedUser,
    );
  }

  factory SupabaseSession.fromStoredJson(Map<String, dynamic> json) {
    final rawUser = json['user'];
    final user = rawUser is Map
        ? SupabaseUser.fromJson(Map<String, dynamic>.from(rawUser))
        : null;
    if (user == null || user.id.isEmpty) {
      throw const SupabaseAuthException('Stored session is incomplete.');
    }
    return SupabaseSession(
      accessToken: json['access_token']?.toString() ?? '',
      refreshToken: json['refresh_token']?.toString() ?? '',
      expiresAt:
          DateTime.tryParse(json['expires_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      user: user,
    );
  }

  Map<String, dynamic> toJson() => {
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'expires_at': expiresAt.toIso8601String(),
    'user': user.toJson(),
  };
}

class SignUpOutcome {
  const SignUpOutcome({
    this.session,
    this.user,
    this.needsEmailConfirmation = false,
  });

  final SupabaseSession? session;
  final SupabaseUser? user;
  final bool needsEmailConfirmation;
}

/// Minimal Supabase Auth (GoTrue) REST client.
///
/// Uses the public `/auth/v1` endpoints directly so the app does not need the
/// Supabase Flutter plugin or a native SDK. Endpoints used:
/// `POST /signup`, `POST /token?grant_type=password|refresh_token`,
/// `POST /logout`, `POST /recover`, `GET /user`.
class SupabaseAuthService {
  SupabaseAuthService({
    http.Client? client,
    String? baseUrl,
    String? anonKey,
  }) : _client = client ?? http.Client(),
       _baseUrl = _trim(baseUrl ?? SupabaseConfig.url),
       _anonKey = anonKey ?? SupabaseConfig.anonKey;

  static String _trim(String value) {
    var v = value.trim();
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    return v;
  }

  final http.Client _client;
  final String _baseUrl;
  final String _anonKey;

  bool get isConfigured => _baseUrl.isNotEmpty && _anonKey.isNotEmpty;

  Future<SignUpOutcome> signUp({
    required String email,
    required String password,
  }) async {
    _ensureConfigured();
    final map =
        await _request(
          'POST',
          '/signup',
          body: {'email': email, 'password': password},
        ) ??
        const <String, dynamic>{};
    if (map['access_token'] != null) {
      return SignUpOutcome(session: SupabaseSession.fromJson(map));
    }
    final rawUser = map['user'] ?? map;
    final user = rawUser is Map
        ? SupabaseUser.fromJson(Map<String, dynamic>.from(rawUser))
        : null;
    return SignUpOutcome(user: user, needsEmailConfirmation: true);
  }

  Future<SupabaseSession> signInWithPassword({
    required String email,
    required String password,
  }) async {
    _ensureConfigured();
    final map = await _request(
      'POST',
      '/token',
      query: const {'grant_type': 'password'},
      body: {'email': email, 'password': password},
    );
    return SupabaseSession.fromJson(map ?? const <String, dynamic>{});
  }

  Future<SupabaseSession> refreshSession(String refreshToken) async {
    _ensureConfigured();
    final map = await _request(
      'POST',
      '/token',
      query: const {'grant_type': 'refresh_token'},
      body: {'refresh_token': refreshToken},
    );
    return SupabaseSession.fromJson(map ?? const <String, dynamic>{});
  }

  Future<SupabaseUser> getUser(String accessToken) async {
    _ensureConfigured();
    final map = await _request('GET', '/user', accessToken: accessToken);
    return SupabaseUser.fromJson(map ?? const <String, dynamic>{});
  }

  Future<void> signOut(String accessToken) async {
    if (!isConfigured || accessToken.isEmpty) return;
    await _request('POST', '/logout', accessToken: accessToken);
  }

  Future<void> requestPasswordReset(String email) async {
    _ensureConfigured();
    await _request('POST', '/recover', body: {'email': email});
  }

  void _ensureConfigured() {
    if (!isConfigured) {
      throw const SupabaseAuthException(
        'Accounts are not configured in this build.',
      );
    }
  }

  Future<Map<String, dynamic>?> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    String? accessToken,
  }) async {
    final uri = Uri.parse('$_baseUrl/auth/v1$path').replace(
      queryParameters: query,
    );
    final headers = <String, String>{
      'apikey': _anonKey,
      'accept': 'application/json',
      if (body != null || method == 'POST')
        'content-type': 'application/json',
      if (accessToken != null && accessToken.isNotEmpty)
        'authorization': 'Bearer $accessToken',
    };
    http.Response response;
    try {
      final request = http.Request(method, uri)..headers.addAll(headers);
      if (body != null) request.body = jsonEncode(body);
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 15));
      response = await http.Response.fromStream(
        streamed,
      ).timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const SupabaseAuthException(
        'The server took too long to answer. Try again.',
      );
    } on SupabaseAuthException {
      rethrow;
    } catch (_) {
      throw const SupabaseAuthException(
        "Can't reach the server. Check your connection and try again.",
      );
    }
    Map<String, dynamic> decoded = const {};
    if (response.body.trim().isNotEmpty) {
      try {
        final raw = jsonDecode(response.body);
        if (raw is Map) decoded = Map<String, dynamic>.from(raw);
      } catch (_) {}
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _errorFor(response.statusCode, decoded);
    }
    return decoded;
  }

  SupabaseAuthException _errorFor(int status, Map<String, dynamic> body) {
    final code = (body['error_code'] ?? body['error'] ?? '').toString();
    final raw =
        (body['msg'] ??
                body['error_description'] ??
                body['message'] ??
                body['error'] ??
                '')
            .toString()
            .trim();
    final lower = raw.toLowerCase();
    String? message;
    if (code == 'invalid_credentials' ||
        lower.contains('invalid login credentials')) {
      message = 'Incorrect email or password.';
    } else if (code == 'email_not_confirmed' ||
        lower.contains('email not confirmed')) {
      message = 'Confirm your email first, then sign in.';
    } else if (code == 'user_already_exists' ||
        code == 'email_exists' ||
        lower.contains('already registered') ||
        lower.contains('already been registered')) {
      message = 'An account with this email already exists. Try signing in.';
    } else if (code == 'weak_password' ||
        lower.contains('password should be') ||
        lower.contains('password is too weak') ||
        lower.contains('least 6 characters')) {
      message = raw.isNotEmpty
          ? _sentence(raw)
          : 'Choose a stronger password (at least 8 characters).';
    } else if (status == 429 ||
        code.contains('rate_limit') ||
        lower.contains('rate limit') ||
        lower.contains('too many')) {
      message = 'Too many attempts. Wait a minute and try again.';
    } else if (status == 422) {
      message = raw.isNotEmpty
          ? _sentence(raw)
          : 'Check your email and password.';
    } else if (raw.isNotEmpty) {
      message = _sentence(raw);
    }
    return SupabaseAuthException(
      message ??
          (status >= 500
              ? 'The accounts service is unavailable. Try again shortly.'
              : 'Something went wrong. Try again.'),
      statusCode: status,
      code: code.isEmpty ? null : code,
    );
  }

  String _sentence(String raw) {
    if (raw.isEmpty) return raw;
    final capitalized = '${raw[0].toUpperCase()}${raw.substring(1)}';
    return capitalized.endsWith('.') ? capitalized : '$capitalized.';
  }
}
