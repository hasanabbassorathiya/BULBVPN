import 'dart:async';
import 'dart:convert';

import 'package:bulbvpn/core/data/local/secure_storage/flutter_secure_storage_provider.dart';
import 'package:bulbvpn/modules/auth/supabase_auth.dart';
import 'package:bulbvpn/shared/services/firebase_analytics_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

enum AuthStatus { unconfigured, restoring, signedOut, signedIn }

class AuthState {
  const AuthState({this.status = AuthStatus.restoring, this.user, this.notice});

  final AuthStatus status;
  final SupabaseUser? user;

  /// One-time message such as "confirmation link sent" or "reset link sent".
  final String? notice;

  bool get isSignedIn => status == AuthStatus.signedIn && user != null;
  bool get isConfigured => status != AuthStatus.unconfigured;
  bool get isRestoring => status == AuthStatus.restoring;
  String? get userId => user?.id;

  AuthState copyWith({
    AuthStatus? status,
    SupabaseUser? user,
    String? notice,
    bool clearNotice = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      notice: clearNotice ? null : (notice ?? this.notice),
    );
  }
}

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier({
    required SupabaseAuthService service,
    FlutterSecureStorage? storage,
    FirebaseAnalyticsService? analytics,
  }) : _service = service,
       _storage = storage ?? const FlutterSecureStorage(),
       _analytics = analytics ?? FirebaseAnalyticsService(),
       super(const AuthState()) {
    unawaited(_restore());
  }

  static const _sessionKey = 'bulb_supabase_session_v1';

  final SupabaseAuthService _service;
  final FlutterSecureStorage _storage;
  final FirebaseAnalyticsService _analytics;
  SupabaseSession? _session;
  bool _busy = false;

  bool get isBusy => _busy;

  Future<void> _restore() async {
    if (!_service.isConfigured) {
      state = const AuthState(status: AuthStatus.unconfigured);
      return;
    }
    state = const AuthState(status: AuthStatus.restoring);
    try {
      final raw = await _storage.read(key: _sessionKey);
      if (raw == null || raw.trim().isEmpty) {
        state = const AuthState(status: AuthStatus.signedOut);
        return;
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map) throw const FormatException('session');
      var session = SupabaseSession.fromStoredJson(
        Map<String, dynamic>.from(decoded),
      );
      if (session.isExpired) {
        if (session.refreshToken.isEmpty) {
          throw const SupabaseAuthException('Stored session has no refresh.');
        }
        session = await _service.refreshSession(session.refreshToken);
        await _persist(session);
      }
      _session = session;
      state = AuthState(status: AuthStatus.signedIn, user: session.user);
      await _analytics.setUserId(session.user.id);
      await _analytics.setUserProperty('account_status', 'signed_in');
    } catch (error) {
      debugPrint('[Auth] restore failed: $error');
      _session = null;
      await _clearStorage();
      state = const AuthState(status: AuthStatus.signedOut);
    }
  }

  Future<void> _persist(SupabaseSession session) async {
    try {
      await _storage.write(key: _sessionKey, value: jsonEncode(session.toJson()));
    } catch (error) {
      // A storage failure must not lose the in-memory session for this run.
      debugPrint('[Auth] session persist failed: $error');
    }
  }

  Future<void> _clearStorage() async {
    try {
      await _storage.delete(key: _sessionKey);
    } catch (error) {
      debugPrint('[Auth] session clear failed: $error');
    }
  }

  Future<void> _adopt(SupabaseSession session, {required bool newAccount}) async {
    _session = session;
    await _persist(session);
    state = AuthState(status: AuthStatus.signedIn, user: session.user);
    await _analytics.setUserId(session.user.id);
    await _analytics.setUserProperty('account_status', 'signed_in');
    if (newAccount) {
      await _analytics.logSignUp();
    } else {
      await _analytics.logLogin();
    }
  }

  /// Returns null on success, otherwise a message for the form.
  Future<String?> signIn({required String email, required String password}) async {
    if (_busy) return null;
    final cleanEmail = email.trim().toLowerCase();
    if (!_service.isConfigured) {
      return 'Accounts are not configured in this build.';
    }
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      return 'Enter a valid email address.';
    }
    if (password.isEmpty) return 'Enter your password.';
    _busy = true;
    try {
      final session = await _service.signInWithPassword(
        email: cleanEmail,
        password: password,
      );
      await _adopt(session, newAccount: false);
      return null;
    } on SupabaseAuthException catch (error) {
      return error.message;
    } catch (_) {
      return 'Sign in failed. Try again.';
    } finally {
      _busy = false;
    }
  }

  Future<String?> signUp({required String email, required String password}) async {
    if (_busy) return null;
    final cleanEmail = email.trim().toLowerCase();
    if (!_service.isConfigured) {
      return 'Accounts are not configured in this build.';
    }
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      return 'Enter a valid email address.';
    }
    if (password.length < 6) {
      return 'Use at least 6 characters for your password.';
    }
    _busy = true;
    try {
      final outcome = await _service.signUp(
        email: cleanEmail,
        password: password,
      );
      final session = outcome.session;
      if (session != null) {
        await _adopt(session, newAccount: true);
        return null;
      }
      state = AuthState(
        status: AuthStatus.signedOut,
        notice:
            'We sent a confirmation link to $cleanEmail. Open it, then sign in here.',
      );
      return null;
    } on SupabaseAuthException catch (error) {
      return error.message;
    } catch (_) {
      return 'Could not create the account. Try again.';
    } finally {
      _busy = false;
    }
  }

  Future<String?> sendPasswordReset(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (!_service.isConfigured) {
      return 'Accounts are not configured in this build.';
    }
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      return 'Enter your email address first.';
    }
    try {
      await _service.requestPasswordReset(cleanEmail);
      state = AuthState(
        status: AuthStatus.signedOut,
        notice: 'A password reset link was sent to $cleanEmail.',
      );
      return null;
    } on SupabaseAuthException catch (error) {
      return error.message;
    } catch (_) {
      return 'Could not send the reset link. Try again.';
    }
  }

  Future<void> signOut() async {
    final token = _session?.accessToken;
    _session = null;
    if (_service.isConfigured && token != null && token.isNotEmpty) {
      try {
        await _service.signOut(token);
      } catch (_) {}
    }
    await _clearStorage();
    state = AuthState(
      status: _service.isConfigured
          ? AuthStatus.signedOut
          : AuthStatus.unconfigured,
    );
    try {
      await _analytics.setUserId(null);
      await _analytics.setUserProperty('account_status', 'signed_out');
      await _analytics.logAccountSignedOut();
    } catch (_) {}
  }

  void clearNotice() {
    if (state.notice != null) state = state.copyWith(clearNotice: true);
  }
}

final supabaseAuthServiceProvider = Provider<SupabaseAuthService>(
  (ref) => SupabaseAuthService(),
);

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(
    service: ref.watch(supabaseAuthServiceProvider),
    storage: ref.watch(flutterSecureStorageProvider),
  );
});
