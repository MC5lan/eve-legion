import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:jose/jose.dart';

import 'eve_sso.dart';

/// Validated identity and scopes from an EVE SSO access token.
class EveTokenClaims {
  const EveTokenClaims({
    required this.characterId,
    required this.characterName,
    required this.scopes,
    required this.expiresAt,
  });

  final int characterId;
  final String? characterName;
  final Set<String> scopes;
  final DateTime expiresAt;

  bool hasScope(String scope) => scopes.contains(scope);
}

class EveTokenException implements Exception {
  const EveTokenException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'EveTokenException($code): $message';
}

/// Anything that can validate an EVE SSO access token into trusted claims.
abstract interface class EveTokenVerifier {
  Future<EveTokenClaims> validate(String rawToken);
}

/// Validates EVE SSO JWTs against the SSO JWKS and the application's client id.
///
/// The token is used once as a login proof: the app performs the native PKCE
/// exchange, then presents the short-lived access token to a host. The host
/// validates the signature and claims before issuing its own opaque session.
/// Apps must not use this as a substitute for TLS or for validating the
/// callback state.
class EveJwtValidator implements EveTokenVerifier {
  EveJwtValidator({
    required this.clientId,
    required this.loadJwks,
    this.clockSkew = const Duration(seconds: 30),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final String clientId;
  final Future<JsonWebKeySet> Function() loadJwks;
  final Duration clockSkew;
  final DateTime Function() _now;

  Future<EveTokenClaims> validate(String rawToken) async {
    try {
      final compact = rawToken.split('.');
      if (compact.length != 3) {
        throw const EveTokenException(
          'invalid_token',
          'Access token is not a compact JWS',
        );
      }

      final jws = JsonWebSignature.fromCompactSerialization(rawToken);
      final algorithm = jws.recipients.first.header.algorithm;
      if (algorithm != 'RS256') {
        throw const EveTokenException(
          'unsupported_algorithm',
          'EVE access tokens must use RS256',
        );
      }

      final keySet = await loadJwks();
      final keyStore = JsonWebKeyStore()..addKeySet(keySet);
      final token = await JsonWebToken.decodeAndVerify(rawToken, keyStore);
      final claims = token.claims;

      final issuer = claims.issuer?.toString();
      if (issuer != EveSsoEndpoints.issuer &&
          issuer != EveSsoEndpoints.issuerWithoutTrailingSlash) {
        throw const EveTokenException(
          'invalid_issuer',
          'Token issuer is not EVE SSO',
        );
      }

      final audience = claims.audience ?? const <String>[];
      if (!audience.contains(clientId) || !audience.contains('EVE Online')) {
        throw const EveTokenException(
          'invalid_audience',
          'Token audience does not include this application and EVE Online',
        );
      }

      final expiry = claims.expiry;
      if (expiry == null) {
        throw const EveTokenException('missing_expiry', 'Token has no expiry');
      }
      if (_now().isAfter(expiry.add(clockSkew))) {
        throw const EveTokenException('token_expired', 'Token has expired');
      }
      final notBefore = claims.notBefore;
      if (notBefore != null && notBefore.isAfter(_now().add(clockSkew))) {
        throw const EveTokenException(
          'token_not_yet_valid',
          'Token is not yet valid',
        );
      }

      final subject = claims.subject;
      final subjectMatch = subject == null
          ? null
          : RegExp(r'^CHARACTER:EVE:(\d+)$').firstMatch(subject);
      if (subjectMatch == null) {
        throw const EveTokenException(
          'invalid_subject',
          'Token subject is not an EVE character',
        );
      }
      final characterId = int.tryParse(subjectMatch.group(1)!);
      if (characterId == null) {
        throw const EveTokenException(
          'invalid_subject',
          'Token character id is invalid',
        );
      }

      final scopes = _parseScopes(claims['scp']);
      final name = claims['name'];
      return EveTokenClaims(
        characterId: characterId,
        characterName: name is String ? name : null,
        scopes: scopes,
        expiresAt: expiry,
      );
    } on EveTokenException {
      rethrow;
    } on Object catch (error) {
      // Do not reflect token contents or crypto internals to clients.
      throw EveTokenException(
        'invalid_token',
        'Access token could not be validated (${error.runtimeType})',
      );
    }
  }
}

Set<String> _parseScopes(Object? raw) {
  if (raw is String) {
    return raw.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toSet();
  }
  if (raw is List) {
    return raw.whereType<String>().toSet();
  }
  return const {};
}

/// Fetches EVE SSO metadata/JWKS with a short-lived in-memory cache.
class EveJwksClient {
  EveJwksClient({
    http.Client? httpClient,
    Uri? metadataUri,
    this.cacheTtl = const Duration(minutes: 5),
    DateTime Function()? now,
  }) : _http = httpClient ?? http.Client(),
       metadataUri = metadataUri ?? Uri.parse(EveSsoEndpoints.metadata),
       _now = now ?? DateTime.now;

  final http.Client _http;
  final Uri metadataUri;
  final Duration cacheTtl;
  final DateTime Function() _now;

  JsonWebKeySet? _cached;
  DateTime? _cachedAt;

  Future<JsonWebKeySet> load() async {
    final cached = _cached;
    final cachedAt = _cachedAt;
    if (cached != null &&
        cachedAt != null &&
        _now().difference(cachedAt) < cacheTtl) {
      return cached;
    }

    final metadataResponse = await _http
        .get(metadataUri)
        .timeout(const Duration(seconds: 15));
    if (metadataResponse.statusCode != 200) {
      throw EveTokenException(
        'jwks_metadata_unavailable',
        'SSO metadata returned HTTP ${metadataResponse.statusCode}',
      );
    }
    final metadata = jsonDecode(metadataResponse.body);
    final jwksUriRaw = metadata is Map<String, dynamic>
        ? metadata['jwks_uri']
        : null;
    if (jwksUriRaw is! String) {
      throw const EveTokenException(
        'jwks_metadata_invalid',
        'SSO metadata has no jwks_uri',
      );
    }

    final jwksResponse = await _http
        .get(Uri.parse(jwksUriRaw))
        .timeout(const Duration(seconds: 15));
    if (jwksResponse.statusCode != 200) {
      throw EveTokenException(
        'jwks_unavailable',
        'SSO JWKS returned HTTP ${jwksResponse.statusCode}',
      );
    }
    final decoded = jsonDecode(jwksResponse.body);
    if (decoded is! Map<String, dynamic>) {
      throw const EveTokenException(
        'jwks_invalid',
        'SSO JWKS response is not a JSON object',
      );
    }
    final keySet = JsonWebKeySet.fromJson(decoded);
    _cached = keySet;
    _cachedAt = _now();
    return keySet;
  }

  void close() => _http.close();
}
