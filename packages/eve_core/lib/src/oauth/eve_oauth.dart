import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'eve_sso.dart';

class EveTokenResponse {
  const EveTokenResponse({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.tokenType,
  });

  final String accessToken;

  /// EVE rotates refresh tokens; callers must persist this value.
  final String refreshToken;
  final DateTime expiresAt;
  final String tokenType;
}

/// Native public-client OAuth2 (PKCE) token exchange/refresh.
///
/// No client secret is used. The app performs these calls locally or hands the
/// resulting refresh token to a trusted host through its authenticated
/// channel. The host can refresh the same public-client grant with clientId,
/// so no secret is needed on the server either.
class EveOAuthClient {
  EveOAuthClient({
    http.Client? httpClient,
    this.tokenEndpoint = EveSsoEndpoints.token,
    DateTime Function()? now,
  }) : _http = httpClient ?? http.Client(),
       _now = now ?? DateTime.now;

  final http.Client _http;
  final String tokenEndpoint;
  final DateTime Function() _now;

  Future<EveTokenResponse> exchangeCode({
    required String clientId,
    required String code,
    required String codeVerifier,
    String? redirectUri,
  }) async {
    final form = <String, String>{
      'grant_type': 'authorization_code',
      'code': code,
      'client_id': clientId,
      'code_verifier': codeVerifier,
      if (redirectUri != null) 'redirect_uri': redirectUri,
    };
    return _tokenRequest(form);
  }

  Future<EveTokenResponse> refresh({
    required String clientId,
    required String refreshToken,
  }) async {
    return _tokenRequest({
      'grant_type': 'refresh_token',
      'refresh_token': refreshToken,
      'client_id': clientId,
    });
  }

  Future<EveTokenResponse> _tokenRequest(Map<String, String> form) async {
    final response = await _http
        .post(
          Uri.parse(tokenEndpoint),
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
            'Accept': 'application/json',
          },
          body: form,
        )
        .timeout(const Duration(seconds: 20));

    Object? decoded;
    if (response.body.isNotEmpty) {
      try {
        decoded = jsonDecode(response.body);
      } on FormatException {
        decoded = null;
      }
    }
    if (response.statusCode != 200) {
      final map = decoded is Map<String, dynamic> ? decoded : null;
      final code = map?['error'];
      final description = map?['error_description'];
      throw EveSsoException(
        code is String ? code : 'http_${response.statusCode}',
        description is String
            ? description
            : 'EVE token endpoint returned HTTP ${response.statusCode}',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const EveSsoException(
        'invalid_response',
        'EVE token endpoint returned an invalid response',
      );
    }

    final accessToken = decoded['access_token'];
    final refreshToken = decoded['refresh_token'];
    final expiresIn = decoded['expires_in'];
    if (accessToken is! String ||
        accessToken.isEmpty ||
        refreshToken is! String ||
        refreshToken.isEmpty ||
        expiresIn is! num) {
      throw const EveSsoException(
        'invalid_response',
        'EVE token response is missing required fields',
      );
    }
    final tokenType = decoded['token_type'];
    return EveTokenResponse(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: _now().toUtc().add(Duration(seconds: expiresIn.round())),
      tokenType: tokenType is String ? tokenType : 'Bearer',
    );
  }

  void close() => _http.close();
}
