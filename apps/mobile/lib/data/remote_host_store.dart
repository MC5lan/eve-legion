import 'dart:convert';

import 'package:eve_client/eve_client.dart';

import '../core/storage/secret_store.dart';
import 'remote_host_profile.dart';

/// Secure persistence for remote host connection profiles, SSH keys, and
/// per-host session material.
class RemoteHostStore {
  const RemoteHostStore(this.storage);

  final SecretStore storage;

  Future<List<RemoteHostProfile>> listProfiles() async {
    final raw = await storage.read(SecretKeys.remoteHostProfiles);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final item in decoded)
          if (item is Map) RemoteHostProfile.fromJson(item.cast()),
      ];
    } on Object {
      return const [];
    }
  }

  Future<void> saveProfiles(List<RemoteHostProfile> profiles) {
    return storage.write(
      SecretKeys.remoteHostProfiles,
      jsonEncode([for (final profile in profiles) profile.toJson()]),
    );
  }

  Future<List<RemoteHostProfile>> upsert(RemoteHostProfile profile) async {
    final profiles = await listProfiles();
    final next = [
      for (final existing in profiles)
        if (existing.id != profile.id) existing,
      profile,
    ];
    await saveProfiles(next);
    return next;
  }

  Future<List<RemoteHostProfile>> delete(String id) async {
    final profiles = await listProfiles();
    final next = [
      for (final existing in profiles)
        if (existing.id != id) existing,
    ];
    await saveProfiles(next);
    await storage.delete(SecretKeys.sshPrivateKeyPrefix + id);
    await deleteSession(id);
    await deleteSelectedWorkspace(id);
    return next;
  }

  Future<String?> readPrivateKey(String id) =>
      storage.read(SecretKeys.sshPrivateKeyPrefix + id);

  Future<void> writePrivateKey(String id, String pem) =>
      storage.write(SecretKeys.sshPrivateKeyPrefix + id, pem);

  Future<HostSession?> readSession(String id) async {
    final raw = await storage.read(SecretKeys.remoteHostSessionPrefix + id);
    if (raw == null || raw.isEmpty) return null;
    try {
      return HostSession.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      await deleteSession(id);
      return null;
    }
  }

  Future<void> writeSession(String id, HostSession? session) {
    final key = SecretKeys.remoteHostSessionPrefix + id;
    if (session == null) return storage.delete(key);
    return storage.write(key, jsonEncode(session.toJson()));
  }

  Future<void> deleteSession(String id) =>
      storage.delete(SecretKeys.remoteHostSessionPrefix + id);

  Future<String?> readSelectedWorkspace(String id) =>
      storage.read(SecretKeys.remoteHostWorkspacePrefix + id);

  Future<void> writeSelectedWorkspace(String id, String? workspaceId) {
    final key = SecretKeys.remoteHostWorkspacePrefix + id;
    if (workspaceId == null) return storage.delete(key);
    return storage.write(key, workspaceId);
  }

  Future<void> deleteSelectedWorkspace(String id) =>
      storage.delete(SecretKeys.remoteHostWorkspacePrefix + id);

  Future<String?> readSelectedRemoteHost() =>
      storage.read(SecretKeys.selectedRemoteHost);

  Future<void> writeSelectedRemoteHost(String? id) {
    if (id == null) return storage.delete(SecretKeys.selectedRemoteHost);
    return storage.write(SecretKeys.selectedRemoteHost, id);
  }
}
