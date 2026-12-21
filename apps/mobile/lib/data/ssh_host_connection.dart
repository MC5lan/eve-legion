import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';

import 'remote_host_profile.dart';
import '../l10n/l10n.dart';

class SshHostKeyUnknownException implements Exception {
  const SshHostKeyUnknownException({
    required this.keyType,
    required this.fingerprint,
  });

  final String keyType;
  final String fingerprint;

  @override
  String toString() => 'SshHostKeyUnknownException: $keyType $fingerprint';
}

class SshHostKeyMismatchException implements Exception {
  const SshHostKeyMismatchException({
    required this.keyType,
    required this.expectedFingerprint,
    required this.actualFingerprint,
  });

  final String keyType;
  final String expectedFingerprint;
  final String actualFingerprint;

  @override
  String toString() => 'SshHostKeyMismatchException: $actualFingerprint';
}

class SshConnectionException implements Exception {
  const SshConnectionException(this.message);

  final String message;

  @override
  String toString() => 'SshConnectionException: $message';
}

/// An SSH connection with a local loopback-only forward to the host API.
class SshHostConnection {
  SshHostConnection._({
    required this.profile,
    required this.client,
    required this.forward,
  });

  final RemoteHostProfile profile;
  final SSHClient client;
  final SSHPortForward forward;

  Uri get baseUri => Uri.parse('http://127.0.0.1:${forward.port}');

  static Future<SshHostConnection> connect({
    required RemoteHostProfile profile,
    required String privateKeyPem,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final List<SSHKeyPair> keys;
    try {
      keys = SSHKeyPair.fromPem(privateKeyPem);
    } on Object {
      throw SshConnectionException(tr('SSH 私钥无法解析，请重新生成主机密钥。'));
    }
    if (keys.isEmpty) {
      throw SshConnectionException(tr('SSH 私钥中没有可用的密钥。'));
    }

    String? presentedType;
    String? presentedFingerprint;
    SSHSocket? socket;
    SSHClient? client;
    try {
      socket = await SSHSocket.connect(
        profile.host,
        profile.sshPort,
        timeout: timeout,
      );
      client = SSHClient(
        socket,
        username: profile.username,
        identities: keys,
        onVerifyHostKeyBlob: (type, fingerprint, _) {
          final presented = utf8.decode(fingerprint);
          if (profile.knownHostKeyFingerprint == presented) return true;
          presentedType = type;
          presentedFingerprint = presented;
          return false;
        },
      );
      await client.authenticated.timeout(timeout);
      final forward = await client
          .forwardLocalPort(
            '127.0.0.1',
            profile.remoteApiPort,
            bindHost: '127.0.0.1',
            bindPort: 0,
          )
          .timeout(timeout);
      return SshHostConnection._(
        profile: profile,
        client: client,
        forward: forward,
      );
    } on Object catch (error) {
      await _closeQuietly(client, socket);
      if (presentedFingerprint != null) {
        final type = presentedType ?? 'unknown';
        if (profile.knownHostKeyFingerprint == null) {
          throw SshHostKeyUnknownException(
            keyType: type,
            fingerprint: presentedFingerprint!,
          );
        }
        throw SshHostKeyMismatchException(
          keyType: type,
          expectedFingerprint: profile.knownHostKeyFingerprint!,
          actualFingerprint: presentedFingerprint!,
        );
      }
      if (error is SshConnectionException) rethrow;
      if (error is SSHAuthFailError) {
        throw SshConnectionException(
          tr('SSH 公钥认证失败。请确认主机管理员已把 App 公钥加入 authorized_keys。'),
        );
      }
      if (error is SocketException || error is SSHAuthAbortError) {
        throw SshConnectionException(
          trf('无法连接 SSH 主机：{0}:{1}。', [profile.host, profile.sshPort]),
        );
      }
      if (error is TimeoutException) {
        throw SshConnectionException(tr('SSH 连接超时，请检查网络与主机地址。'));
      }
      throw SshConnectionException(trf('SSH 连接失败：{0}', [error]));
    }
  }

  Future<void> close() async {
    try {
      await forward.close();
    } on Object {
      // The SSH session may already be gone.
    }
    try {
      await client.disconnect();
    } on Object {
      // The socket may already be closed.
    }
  }

  static Future<void> _closeQuietly(
    SSHClient? client,
    SSHSocket? socket,
  ) async {
    try {
      if (client != null) {
        await client.disconnect();
      } else if (socket != null) {
        await socket.close();
      }
    } on Object {
      // Best effort cleanup before surfacing the original connection error.
    }
  }
}
