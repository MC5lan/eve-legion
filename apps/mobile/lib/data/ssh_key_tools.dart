import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:pinenacl/ed25519.dart' as ed25519;

class GeneratedSshKey {
  const GeneratedSshKey({
    required this.privateKeyPem,
    required this.publicKeyOpenSsh,
  });

  final String privateKeyPem;
  final String publicKeyOpenSsh;
}

/// Generates an Ed25519 key pair in OpenSSH format for the host allow-list.
///
/// The private key is written only to platform secure storage by the caller.
class SshKeyTools {
  const SshKeyTools._();

  static GeneratedSshKey generateEd25519({String comment = 'eve-legion-app'}) {
    final signingKey = ed25519.SigningKey.generate();
    final publicBytes = Uint8List.fromList(signingKey.verifyKey.asTypedList);
    final privateBytes = Uint8List.fromList(signingKey.asTypedList);
    final pair = OpenSSHEd25519KeyPair(publicBytes, privateBytes, comment);
    final publicBlob = pair.toPublicKey().encode();
    return GeneratedSshKey(
      privateKeyPem: pair.toPem(),
      publicKeyOpenSsh: '${pair.name} ${base64.encode(publicBlob)} $comment',
    );
  }
}
