import 'dart:convert';

import 'package:eve_core/eve_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

void main() {
  test(
    'PKCE code exchange sends verifier and client id without secret',
    () async {
      late String sentBody;
      final client = EveOAuthClient(
        httpClient: MockClient((request) async {
          expect(request.url.host, 'login.eveonline.com');
          expect(
            request.headers['content-type'],
            'application/x-www-form-urlencoded',
          );
          sentBody = request.body;
          return http.Response(
            jsonEncode({
              'access_token': 'access-1',
              'refresh_token': 'refresh-1',
              'expires_in': 1199,
              'token_type': 'Bearer',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final token = await client.exchangeCode(
        clientId: 'client-id',
        code: 'code-1',
        codeVerifier: 'verifier-1',
        redirectUri: 'eveauthlegion://sso/callback',
      );
      final fields = Uri.splitQueryString(sentBody);
      expect(fields['grant_type'], 'authorization_code');
      expect(fields['code'], 'code-1');
      expect(fields['client_id'], 'client-id');
      expect(fields['code_verifier'], 'verifier-1');
      expect(fields['redirect_uri'], 'eveauthlegion://sso/callback');
      expect(fields.containsKey('client_secret'), isFalse);
      expect(token.accessToken, 'access-1');
      expect(token.refreshToken, 'refresh-1');
      expect(token.expiresAt.isAfter(DateTime.now().toUtc()), isTrue);
    },
  );

  test('refresh returns a rotated refresh token', () async {
    late String sentBody;
    final client = EveOAuthClient(
      httpClient: MockClient((request) async {
        sentBody = request.body;
        return http.Response(
          jsonEncode({
            'access_token': 'access-2',
            'refresh_token': 'refresh-2',
            'expires_in': 1199,
            'token_type': 'Bearer',
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final token = await client.refresh(
      clientId: 'client-id',
      refreshToken: 'refresh-1',
    );
    final fields = Uri.splitQueryString(sentBody);
    expect(fields['grant_type'], 'refresh_token');
    expect(fields['refresh_token'], 'refresh-1');
    expect(fields['client_id'], 'client-id');
    expect(token.refreshToken, 'refresh-2');
  });

  test('token endpoint errors become EveSsoException', () async {
    final client = EveOAuthClient(
      httpClient: MockClient((_) async {
        return http.Response(
          jsonEncode({
            'error': 'invalid_grant',
            'error_description': 'bad token',
          }),
          400,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await expectLater(
      client.refresh(clientId: 'client-id', refreshToken: 'bad'),
      throwsA(
        isA<EveSsoException>()
            .having((e) => e.code, 'code', 'invalid_grant')
            .having((e) => e.message, 'message', 'bad token'),
      ),
    );
  });
}
