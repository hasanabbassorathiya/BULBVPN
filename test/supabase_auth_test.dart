import 'dart:convert';

import 'package:bulbvpn/modules/auth/supabase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  SupabaseAuthService service(MockClient client) => SupabaseAuthService(
    client: client,
    baseUrl: 'https://proj.supabase.co/',
    anonKey: 'anon-key',
  );

  final userJson = <String, dynamic>{
    'id': 'user-1',
    'email': 'a@b.co',
    'created_at': '2026-01-01T00:00:00Z',
    'email_confirmed_at': '2026-01-01T00:00:05Z',
  };

  test('sign in posts grant_type=password and parses the session', () async {
    late http.Request seen;
    final svc = service(
      MockClient((request) async {
        seen = request;
        return http.Response(
          jsonEncode({
            'access_token': 'access',
            'refresh_token': 'refresh',
            'expires_in': 3600,
            'user': userJson,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final session = await svc.signInWithPassword(
      email: 'a@b.co',
      password: 'secret123',
    );
    expect(seen.method, 'POST');
    expect(seen.url.toString(), contains('/auth/v1/token?grant_type=password'));
    expect(seen.headers['apikey'], 'anon-key');
    expect(jsonDecode(seen.body), {
      'email': 'a@b.co',
      'password': 'secret123',
    });
    expect(session.accessToken, 'access');
    expect(session.refreshToken, 'refresh');
    expect(session.user.id, 'user-1');
    expect(session.user.emailConfirmed, isTrue);
  });

  test('wrong password maps to a plain message', () async {
    final svc = service(
      MockClient(
        (request) async => http.Response(
          jsonEncode({
            'error': 'invalid_grant',
            'error_code': 'invalid_credentials',
            'msg': 'Invalid login credentials',
          }),
          400,
        ),
      ),
    );
    expect(
      () => svc.signInWithPassword(email: 'a@b.co', password: 'bad'),
      throwsA(
        isA<SupabaseAuthException>().having(
          (e) => e.message,
          'message',
          'Incorrect email or password.',
        ),
      ),
    );
  });

  test('sign up without a session asks for email confirmation', () async {
    final svc = service(
      MockClient((request) async => http.Response(jsonEncode(userJson), 200)),
    );
    final outcome = await svc.signUp(email: 'a@b.co', password: 'secret123');
    expect(outcome.session, isNull);
    expect(outcome.needsEmailConfirmation, isTrue);
    expect(outcome.user?.id, 'user-1');
  });

  test('refresh posts the refresh token and returns a new session', () async {
    late http.Request seen;
    final svc = service(
      MockClient((request) async {
        seen = request;
        return http.Response(
          jsonEncode({
            'access_token': 'new-access',
            'refresh_token': 'new-refresh',
            'expires_in': 3600,
            'user': userJson,
          }),
          200,
        );
      }),
    );
    final session = await svc.refreshSession('old-refresh');
    expect(seen.url.queryParameters['grant_type'], 'refresh_token');
    expect(jsonDecode(seen.body), {'refresh_token': 'old-refresh'});
    expect(session.accessToken, 'new-access');
  });

  test('an unconfigured service refuses calls', () async {
    final svc = SupabaseAuthService(
      client: MockClient((_) async => http.Response('{}', 200)),
      baseUrl: '',
      anonKey: '',
    );
    expect(svc.isConfigured, isFalse);
    expect(
      () => svc.signInWithPassword(email: 'a@b.co', password: 'x'),
      throwsA(
        isA<SupabaseAuthException>().having(
          (e) => e.message,
          'message',
          contains('not configured'),
        ),
      ),
    );
  });
}
