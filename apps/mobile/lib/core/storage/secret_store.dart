import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecretStore {
  SecretStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  Future<String?> read(String key) => _storage.read(key: key);

  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  Future<void> delete(String key) => _storage.delete(key: key);
}

abstract final class SecretKeys {
  static const localHostTokenKey = 'eve_legion.local_host.token_key.v1';
  static const localHostSession = 'eve_legion.local_host.session.v1';
  static const selectedWorkspace = 'eve_legion.workspace.selected.v1';
  static const selectedRemoteHost = 'eve_legion.remote_host.selected.v1';
  static const sshPrivateKeyPrefix = 'eve_legion.ssh.private_key.';
  static const remoteHostProfiles = 'eve_legion.remote_host.profiles.v1';
  static const remoteHostSessionPrefix = 'eve_legion.remote_host.session.';
  static const remoteHostWorkspacePrefix = 'eve_legion.remote_host.workspace.';
}
