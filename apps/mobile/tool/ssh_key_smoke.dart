import 'dart:convert';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:eve_legion_app/data/remote_host_profile.dart';
import 'package:eve_legion_app/data/ssh_key_tools.dart';

/// Pure-Dart check for App-generated Ed25519 SSH keys and profile JSON.
Future<void> main() async {
  final key = SshKeyTools.generateEd25519(comment: 'eve-legion-smoke');
  final parsed = SSHKeyPair.fromPem(key.privateKeyPem);
  if (parsed.length != 1 || parsed.first.name != 'ssh-ed25519') {
    throw StateError('Generated SSH key did not round-trip as Ed25519.');
  }
  final parts = key.publicKeyOpenSsh.split(' ');
  if (parts.length < 2 || parts[0] != 'ssh-ed25519') {
    throw StateError('Generated public key is not OpenSSH Ed25519 format.');
  }
  final blob = base64.decode(parts[1]);
  final serialized = parsed.first.toPublicKey().encode();
  if (!_bytesEqual(blob, serialized)) {
    throw StateError('Public key does not match the generated private key.');
  }
  final profile = RemoteHostProfile(
    id: 'smoke',
    label: 'Smoke host',
    host: '127.0.0.1',
    sshPort: 22,
    username: 'evelegion',
    remoteApiPort: 17321,
    publicKeyOpenSsh: key.publicKeyOpenSsh,
    createdAt: DateTime.utc(2026, 1, 1),
    knownHostKeyType: 'ssh-ed25519',
    knownHostKeyFingerprint: 'SHA256:smoke',
  );
  final roundTrip = RemoteHostProfile.fromJson(
    jsonDecode(jsonEncode(profile.toJson())) as Map<String, dynamic>,
  );
  if (roundTrip.id != profile.id || !roundTrip.isTrusted) {
    throw StateError('Remote host profile JSON did not round-trip.');
  }
  stdout.writeln(
    'ssh key and profile smoke: ok (${key.publicKeyOpenSsh.split(' ')[0]})',
  );
}

bool _bytesEqual(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
