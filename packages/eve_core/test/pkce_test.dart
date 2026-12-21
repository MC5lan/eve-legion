import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:eve_core/eve_core.dart';
import 'package:test/test.dart';

void main() {
  test('PKCE pair uses 32 random bytes and S256 challenge', () {
    final pair = generatePkcePair(random: Random(7));
    expect(base64Url.decode(base64Url.normalize(pair.verifier)), hasLength(32));
    expect(pair.verifier, isNot(contains('=')));
    expect(pair.challenge, isNot(contains('=')));
    expect(pair.challenge, pkceChallengeFor(pair.verifier));
    expect(
      pair.challenge,
      base64Url
          .encode(sha256.convert(utf8.encode(pair.verifier)).bytes)
          .replaceAll('=', ''),
    );
  });

  test('two generated verifiers differ', () {
    expect(generatePkcePair().verifier, isNot(generatePkcePair().verifier));
  });

  test('verifier length bounds are enforced', () {
    expect(() => pkceChallengeFor('short'), throwsArgumentError);
    expect(pkceChallengeFor('a' * 43), isNotEmpty);
    expect(pkceChallengeFor('a' * 128), isNotEmpty);
  });
}
