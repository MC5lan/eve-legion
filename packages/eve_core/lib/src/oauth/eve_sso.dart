import 'dart:convert';

/// Official EVE SSO v2 endpoints.
abstract final class EveSsoEndpoints {
  static const authorization = 'https://login.eveonline.com/v2/oauth/authorize';
  static const token = 'https://login.eveonline.com/v2/oauth/token';
  static const metadata =
      'https://login.eveonline.com/.well-known/oauth-authorization-server';
  static const jwks = 'https://login.eveonline.com/oauth/jwks';
  static const issuer = 'https://login.eveonline.com/';
  static const issuerWithoutTrailingSlash = 'https://login.eveonline.com';
}

/// Parameters required to start an EVE native authorization-code flow.
class EveAuthorizationRequest {
  const EveAuthorizationRequest({
    required this.clientId,
    required this.redirectUri,
    required this.scopes,
    required this.state,
    required this.codeChallenge,
    this.authorizationEndpoint = EveSsoEndpoints.authorization,
  });

  final String clientId;
  final String redirectUri;
  final List<String> scopes;
  final String state;
  final String codeChallenge;
  final String authorizationEndpoint;

  Uri toUri() {
    return Uri.parse(authorizationEndpoint).replace(
      queryParameters: {
        'response_type': 'code',
        'client_id': clientId,
        'redirect_uri': redirectUri,
        'scope': scopes.join(' '),
        'state': state,
        'code_challenge': codeChallenge,
        'code_challenge_method': 'S256',
      },
    );
  }
}

/// A validated callback shape from EVE SSO.
///
/// State checking is the caller's responsibility: compare [state] with the
/// state saved when the authorization request was created before using [code].
class EveCallback {
  const EveCallback({required this.code, required this.state});

  final String code;
  final String state;

  /// Parses the callback URI and throws [EveSsoException] for an error
  /// response or a callback without both code and state.
  factory EveCallback.fromUri(Uri uri) {
    final error = uri.queryParameters['error'];
    if (error != null) {
      final description = uri.queryParameters['error_description'];
      throw EveSsoException(
        error,
        description == null ? error : '$error: $description',
      );
    }

    final code = uri.queryParameters['code'];
    final state = uri.queryParameters['state'];
    if (code == null || code.isEmpty || state == null || state.isEmpty) {
      throw const EveSsoException(
        'invalid_callback',
        'EVE SSO callback is missing code or state',
      );
    }
    return EveCallback(code: code, state: state);
  }
}

/// Opaque state value for CSRF protection in the OAuth flow.
String generateOAuthState(List<int> randomBytes) =>
    base64Url.encode(randomBytes).replaceAll('=', '');

class EveSsoException implements Exception {
  const EveSsoException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'EveSsoException($code): $message';
}
