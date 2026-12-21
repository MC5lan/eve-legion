import 'dart:io';

import 'package:eve_client/eve_client.dart';
import 'package:eve_legion_app/data/local_host_manager.dart';
import 'package:eve_legion_app/data/remote_host_profile.dart';
import 'package:eve_legion_app/data/ssh_host_connection.dart';
import 'package:eve_legion_app/data/ssh_key_tools.dart';

/// End-to-end check of App-generated SSH keys, host-key pinning, and the
/// loopback HTTP tunnel.
///
/// Requires a local sshd that permits root public-key login and accepts the
/// path passed as the first argument for AuthorizedKeysFile.
Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    stderr.writeln(
      'Usage: dart run tool/ssh_tunnel_smoke.dart <authorized_keys_path>',
    );
    exitCode = 2;
    return;
  }
  final authorizedKeys = File(args.first);
  final directory = await Directory.systemTemp.createTemp('eve_legion_ssh_');
  final manager = LocalHostManager();
  try {
    final hostInfo = await manager.start(
      clientId: 'smoke-client',
      dbPath: '${directory.path}/host.sqlite3',
      tokenEncryptionKey: List<int>.generate(32, (i) => i),
      localSecret: 'smoke-secret',
    );
    final key = SshKeyTools.generateEd25519(comment: 'eve-legion-ssh-smoke');
    await authorizedKeys.writeAsString(
      '${key.publicKeyOpenSsh}\n',
      mode: FileMode.append,
      flush: true,
    );
    final baseProfile = RemoteHostProfile(
      id: 'smoke',
      label: 'SSH smoke',
      host: '127.0.0.1',
      sshPort: 2222,
      username: 'root',
      remoteApiPort: hostInfo.port,
      publicKeyOpenSsh: key.publicKeyOpenSsh,
      createdAt: DateTime.now().toUtc(),
    );

    late String fingerprint;
    late String keyType;
    try {
      await SshHostConnection.connect(
        profile: baseProfile,
        privateKeyPem: key.privateKeyPem,
      );
      throw StateError('Untrusted host key was accepted unexpectedly.');
    } on SshHostKeyUnknownException catch (error) {
      fingerprint = error.fingerprint;
      keyType = error.keyType;
    }
    final wrongProfile = baseProfile.withKnownHostKey(
      type: keyType,
      fingerprint: 'SHA256:deliberately-wrong',
    );
    try {
      await SshHostConnection.connect(
        profile: wrongProfile,
        privateKeyPem: key.privateKeyPem,
      );
      throw StateError('Mismatched host key was accepted unexpectedly.');
    } on SshHostKeyMismatchException {
      // Expected: the pin must reject a changed host key.
    }

    final trustedProfile = baseProfile.withKnownHostKey(
      type: keyType,
      fingerprint: fingerprint,
    );
    final connection = await SshHostConnection.connect(
      profile: trustedProfile,
      privateKeyPem: key.privateKeyPem,
    );
    try {
      final client = HostApiClient(
        baseUri: connection.baseUri,
        localSecret: hostInfo.secret,
      );
      try {
        await client.health();
      } finally {
        client.close();
      }
    } finally {
      await connection.close();
    }
    stdout.writeln(
      'ssh tunnel smoke: ok (host key $keyType $fingerprint, local port ${connection.forward.port})',
    );
  } finally {
    await manager.dispose();
    try {
      await directory.delete(recursive: true);
    } on FileSystemException {
      // Best-effort cleanup of the temporary host database.
    }
  }
}
