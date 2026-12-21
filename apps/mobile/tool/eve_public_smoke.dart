import 'dart:io';

import 'package:eve_core/eve_core.dart';
import 'package:eve_legion_app/core/config/app_config.dart';
import 'package:http/http.dart' as http;

/// Manual integration smoke for the real EVE developer application.
///
/// It checks the configured client id/callback against EVE's authorize
/// endpoint, reads real public ESI names, and loads the real EVE JWKS.
/// It never uses a client secret and never performs an interactive login.
Future<void> main() async {
  const config = AppConfig();
  if (config.eveClientId.trim().isEmpty) {
    throw StateError('EVE_CLIENT_ID is not configured.');
  }

  final esi = EsiClient(userAgent: 'EveLegionSmoke/0.1');
  try {
    final response = await esi.request(
      'POST',
      '/universe/names/',
      jsonBody: [30000142, 34],
    );
    if (response.statusCode != 200 || response.body is! List) {
      throw StateError('Real ESI names request failed: ${response.statusCode}');
    }
    final names = {
      for (final raw in response.body as List)
        if (raw is Map && raw['id'] is int && raw['name'] is String)
          raw['id'] as int: raw['name'] as String,
    };
    if (names[30000142] != 'Jita') {
      throw StateError('Real ESI names response did not contain Jita.');
    }
    stdout.writeln('real ESI names: Jita / ${names[34]}');
  } finally {
    esi.close();
  }

  final jwks = EveJwksClient();
  try {
    final keys = await jwks.load();
    if (keys.keys.isEmpty) {
      throw StateError('EVE JWKS returned no keys.');
    }
    stdout.writeln('real EVE JWKS keys: ${keys.keys.length}');
  } finally {
    jwks.close();
  }

  final pkce = generatePkcePair();
  final request = EveAuthorizationRequest(
    clientId: config.eveClientId,
    redirectUri: config.eveRedirectUri,
    scopes: EveScopes.login,
    state: generateOAuthState([1, 2, 3, 4, 5, 6, 7, 8]),
    codeChallenge: pkce.challenge,
  );
  final httpRequest = http.Request('GET', request.toUri())
    ..followRedirects = false;
  final client = http.Client();
  try {
    final response = await client.send(httpRequest);
    final location = response.headers['location'] ?? '';
    if (response.statusCode != 302 ||
        !location.startsWith('https://login.eveonline.com/account/logon')) {
      throw StateError(
        'EVE did not accept the client id/callback configuration '
        '(HTTP ${response.statusCode}).',
      );
    }
    stdout.writeln('real EVE authorize config accepted: redirects to login');
  } finally {
    client.close();
  }
}
