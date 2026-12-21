import 'dart:convert';

import 'package:cryptography/cryptography.dart';

class TokenCipher {
  TokenCipher(List<int> key) : _key = SecretKey(key) {
    if (key.length != 32) {
      throw ArgumentError.value(
        'tokenEncryptionKey',
        'key',
        'Token encryption key must contain exactly 32 bytes',
      );
    }
  }

  final SecretKey _key;
  final AesGcm _algorithm = AesGcm.with256bits();

  Future<String> encrypt(String plaintext) async {
    final box = await _algorithm.encrypt(
      utf8.encode(plaintext),
      secretKey: _key,
    );
    return jsonEncode({
      'v': 1,
      'nonce': base64UrlEncode(box.nonce),
      'ciphertext': base64UrlEncode(box.cipherText),
      'mac': base64UrlEncode(box.mac.bytes),
    });
  }

  Future<String> decrypt(String payload) async {
    final decoded = jsonDecode(payload);
    if (decoded is! Map<String, dynamic> || decoded['v'] != 1) {
      throw const FormatException('Unsupported token ciphertext payload');
    }
    final nonce = base64Url.decode(decoded['nonce'] as String);
    final cipherText = base64Url.decode(decoded['ciphertext'] as String);
    final mac = Mac(base64Url.decode(decoded['mac'] as String));
    final clear = await _algorithm.decrypt(
      SecretBox(cipherText, nonce: nonce, mac: mac),
      secretKey: _key,
    );
    return utf8.decode(clear);
  }
}
