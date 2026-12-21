import 'package:eve_core/eve_core.dart';
import 'package:test/test.dart';

void main() {
  test('authorization URI contains native PKCE parameters', () {
    final uri = const EveAuthorizationRequest(
      clientId: 'client-id',
      redirectUri: 'eveauthlegion://sso/callback',
      scopes: EveScopes.data,
      state: 'state-1',
      codeChallenge: 'challenge-1',
    ).toUri();

    expect(uri.host, 'login.eveonline.com');
    expect(uri.queryParameters['response_type'], 'code');
    expect(uri.queryParameters['client_id'], 'client-id');
    expect(uri.queryParameters['redirect_uri'], 'eveauthlegion://sso/callback');
    expect(uri.queryParameters['scope'], EveScopes.data.join(' '));
    expect(uri.queryParameters['state'], 'state-1');
    expect(uri.queryParameters['code_challenge'], 'challenge-1');
    expect(uri.queryParameters['code_challenge_method'], 'S256');
  });

  test('callback parses code and state', () {
    final callback = EveCallback.fromUri(
      Uri.parse('eveauthlegion://sso/callback?code=abc&state=xyz'),
    );
    expect(callback.code, 'abc');
    expect(callback.state, 'xyz');
  });

  test('callback surfaces EVE errors and rejects missing fields', () {
    expect(
      () => EveCallback.fromUri(
        Uri.parse('eveauthlegion://sso/callback?error=access_denied'),
      ),
      throwsA(isA<EveSsoException>()),
    );
    expect(
      () => EveCallback.fromUri(
        Uri.parse('eveauthlegion://sso/callback?code=abc'),
      ),
      throwsA(isA<EveSsoException>()),
    );
  });

  test('state helper produces unpadded base64url', () {
    final state = generateOAuthState(List<int>.generate(32, (i) => i));
    expect(state, isNot(contains('=')));
    expect(state, isNot(contains('+')));
    expect(state, isNot(contains('/')));
  });
}
