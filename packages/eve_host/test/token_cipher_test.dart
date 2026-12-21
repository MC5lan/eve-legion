import 'package:eve_host/eve_host.dart';
import 'package:test/test.dart';

void main() {
  final key = List<int>.generate(32, (i) => i);
  final otherKey = List<int>.generate(32, (i) => 255 - i);

  test('AES-GCM round trip and randomized nonces', () async {
    final cipher = TokenCipher(key);
    final first = await cipher.encrypt('refresh-token-value');
    final second = await cipher.encrypt('refresh-token-value');
    expect(first, isNot(second));
    expect(first, isNot(contains('refresh-token-value')));
    expect(await cipher.decrypt(first), 'refresh-token-value');
    expect(await cipher.decrypt(second), 'refresh-token-value');
  });

  test('wrong key cannot decrypt and bad keys are rejected', () async {
    final cipher = TokenCipher(key);
    final encrypted = await cipher.encrypt('secret');
    await expectLater(
      TokenCipher(otherKey).decrypt(encrypted),
      throwsA(anything),
    );
    expect(() => TokenCipher([1, 2, 3]), throwsArgumentError);
  });
}
