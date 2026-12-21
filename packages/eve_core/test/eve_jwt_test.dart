import 'dart:convert';

import 'package:eve_core/eve_core.dart';
import 'package:jose/jose.dart';
import 'package:test/test.dart';

import 'fixtures/test_keys.dart';

JsonWebKeySet _testKeySet() =>
    JsonWebKeySet.fromJson(jsonDecode(testJwksJson) as Map<String, dynamic>);

JsonWebKey _testPrivateKey() =>
    JsonWebKey.fromJson(jsonDecode(testPrivateJwkJson) as Map<String, dynamic>);

String _token({
  String issuer = 'https://login.eveonline.com/',
  List<String> audience = const ['test-client', 'EVE Online'],
  String subject = 'CHARACTER:EVE:90000001',
  String? name = 'Test Pilot',
  List<String> scopes = const [EveScopes.corporationRoles],
  DateTime? expiresAt,
}) {
  final builder = JsonWebSignatureBuilder();
  builder.jsonContent = {
    'iss': issuer,
    'aud': audience,
    'sub': subject,
    if (name != null) 'name': name,
    'scp': scopes,
    'exp':
        (expiresAt ?? DateTime.now().add(const Duration(minutes: 15)))
            .millisecondsSinceEpoch ~/
        1000,
    'iat': DateTime.now().millisecondsSinceEpoch ~/ 1000,
  };
  builder.addRecipient(_testPrivateKey(), algorithm: 'RS256');
  return builder.build().toCompactSerialization();
}

void main() {
  final validator = EveJwtValidator(
    clientId: 'test-client',
    loadJwks: () async => _testKeySet(),
  );

  test('valid EVE access token yields character and scopes', () async {
    final token = await validator.validate(
      _token(
        scopes: [EveScopes.corporationRoles, EveScopes.corporationWallets],
      ),
    );
    expect(token.characterId, 90000001);
    expect(token.characterName, 'Test Pilot');
    expect(token.scopes, {
      EveScopes.corporationRoles,
      EveScopes.corporationWallets,
    });
  });

  test('rejects a different audience, including missing EVE Online', () async {
    await expectLater(
      validator.validate(_token(audience: ['someone-else', 'EVE Online'])),
      throwsA(isA<EveTokenException>()),
    );
    await expectLater(
      validator.validate(_token(audience: ['test-client'])),
      throwsA(isA<EveTokenException>()),
    );
  });

  test(
    'rejects expired tokens and tokens without a character subject',
    () async {
      await expectLater(
        validator.validate(
          _token(
            expiresAt: DateTime.now().subtract(const Duration(minutes: 5)),
          ),
        ),
        throwsA(isA<EveTokenException>()),
      );
      await expectLater(
        validator.validate(_token(subject: 'not-a-character')),
        throwsA(isA<EveTokenException>()),
      );
    },
  );

  test('rejects wrong issuer and a tampered signature', () async {
    await expectLater(
      validator.validate(_token(issuer: 'https://evil.example/')),
      throwsA(isA<EveTokenException>()),
    );
    final valid = _token();
    final tampered = '${valid.substring(0, valid.length - 2)}AA';
    await expectLater(
      validator.validate(tampered),
      throwsA(isA<EveTokenException>()),
    );
  });

  test('rejects non-RS256 tokens', () async {
    final builder = JsonWebSignatureBuilder();
    builder.jsonContent = {
      'iss': 'https://login.eveonline.com/',
      'aud': ['test-client', 'EVE Online'],
      'sub': 'CHARACTER:EVE:1',
      'exp':
          DateTime.now()
              .add(const Duration(minutes: 5))
              .millisecondsSinceEpoch ~/
          1000,
    };
    builder.addRecipient(
      JsonWebKey.fromJson({'kty': 'oct', 'k': 'c2VjcmV0'}),
      algorithm: 'HS256',
    );
    final token = builder.build().toCompactSerialization();
    await expectLater(
      validator.validate(token),
      throwsA(isA<EveTokenException>()),
    );
  });
}
