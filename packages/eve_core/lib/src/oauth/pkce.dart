import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// An RFC 7636 PKCE verifier and its S256 challenge.
///
/// EVE SSO native applications must use PKCE. The verifier stays on the
/// device; only the challenge is sent to the authorization endpoint.
class PkcePair {
  const PkcePair({required this.verifier, required this.challenge});

  final String verifier;
  final String challenge;
}

/// Generates a 32-byte random verifier, Base64url encoded without padding.
///
/// The S256 challenge is the unpadded Base64url encoding of the SHA-256 hash
/// of the verifier's UTF-8 bytes, as described by RFC 7636 and EVE's native
/// SSO documentation.
PkcePair generatePkcePair({Random? random}) {
  final rng = random ?? Random.secure();
  final bytes = List<int>.generate(32, (_) => rng.nextInt(256));
  final verifier = _base64UrlNoPadding(bytes);
  final challenge = _base64UrlNoPadding(
    sha256.convert(utf8.encode(verifier)).bytes,
  );
  return PkcePair(verifier: verifier, challenge: challenge);
}

/// Builds the S256 challenge for a caller-supplied verifier.
String pkceChallengeFor(String verifier) {
  if (verifier.length < 43 || verifier.length > 128) {
    throw ArgumentError.value(
      verifier,
      'verifier',
      'PKCE verifier must be between 43 and 128 characters',
    );
  }
  return _base64UrlNoPadding(sha256.convert(utf8.encode(verifier)).bytes);
}

String _base64UrlNoPadding(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');
