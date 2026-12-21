import 'dart:convert';

import 'package:eve_core/eve_core.dart';
import 'package:eve_legion_app/data/eve_auth_presenter.dart';
import 'package:eve_legion_app/data/eve_auth_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

const _clientId = 'test-client';
const _redirectUri = 'eveauthlegion://sso/callback';
const _scopes = ['esi-characters.read_corporation_roles.v1'];

class _RecordingPresenter implements EveAuthPresenter {
  _RecordingPresenter(this.callback);

  final String? Function(Uri authorizationUri) callback;
  Uri? lastUri;
  String? lastCallbackScheme;

  @override
  Future<String?> present(
    Uri authorizationUri, {
    required String callbackScheme,
  }) async {
    lastUri = authorizationUri;
    lastCallbackScheme = callbackScheme;
    return callback(authorizationUri);
  }
}

class _TokenServer {
  int calls = 0;
  Map<String, String> form = {};

  late final EveOAuthClient client = EveOAuthClient(
    httpClient: MockClient((request) async {
      calls++;
      form = Uri.splitQueryString(request.body);
      return http.Response(
        jsonEncode({
          'access_token': 'access-123',
          'refresh_token': 'refresh-456',
          'expires_in': 3600,
          'token_type': 'Bearer',
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    }),
    now: () => DateTime.utc(2026, 1, 1),
  );
}

EveAuthService _service(_TokenServer server, _RecordingPresenter presenter) {
  return EveAuthService(
    clientId: _clientId,
    redirectUri: _redirectUri,
    presenter: presenter,
    oauth: server.client,
  );
}

void main() {
  test('in-app auth preserves PKCE and exchanges the callback code', () async {
    final server = _TokenServer();
    final presenter = _RecordingPresenter(
      (uri) =>
          '$_redirectUri?code=code-123&state=${uri.queryParameters['state']}',
    );

    final token = await _service(server, presenter).authorize(_scopes);

    expect(presenter.lastCallbackScheme, 'eveauthlegion');
    final authorization = presenter.lastUri!;
    expect(authorization.host, 'login.eveonline.com');
    expect(authorization.queryParameters['client_id'], _clientId);
    expect(authorization.queryParameters['redirect_uri'], _redirectUri);
    expect(
      authorization.queryParameters['scope'],
      'esi-characters.read_corporation_roles.v1',
    );
    expect(authorization.queryParameters['code_challenge_method'], 'S256');

    expect(server.calls, 1);
    expect(server.form['grant_type'], 'authorization_code');
    expect(server.form['code'], 'code-123');
    expect(server.form['client_id'], _clientId);
    expect(server.form['redirect_uri'], _redirectUri);
    final verifier = server.form['code_verifier']!;
    expect(
      pkceChallengeFor(verifier),
      authorization.queryParameters['code_challenge'],
    );

    expect(token.accessToken, 'access-123');
    expect(token.refreshToken, 'refresh-456');
    expect(token.expiresAt, DateTime.utc(2026, 1, 1, 1));
  });

  test('closing the in-app login cancels without a token exchange', () async {
    final server = _TokenServer();
    final presenter = _RecordingPresenter((_) => null);

    await expectLater(
      _service(server, presenter).authorize(_scopes),
      throwsA(
        isA<EveAuthException>().having(
          (error) => error.code,
          'code',
          'browser_cancelled',
        ),
      ),
    );
    expect(server.calls, 0);
  });

  test('a state mismatch is rejected before the token exchange', () async {
    final server = _TokenServer();
    final presenter = _RecordingPresenter(
      (_) => '$_redirectUri?code=code-123&state=wrong-state',
    );

    await expectLater(
      _service(server, presenter).authorize(_scopes),
      throwsA(
        isA<EveAuthException>().having(
          (error) => error.code,
          'code',
          'state_mismatch',
        ),
      ),
    );
    expect(server.calls, 0);
  });
}
